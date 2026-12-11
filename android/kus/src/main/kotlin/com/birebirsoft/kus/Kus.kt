package com.birebirsoft.kus

import android.annotation.SuppressLint
import android.app.Activity
import android.content.Context
import android.content.Intent
import com.google.firebase.messaging.RemoteMessage

/**
 * Kuş Bildirim Android SDK'sı.
 *
 * ```
 * Kus.initialize(this, KusConfig(appId = "…", publicKey = "kus_pub_…", apiUrl = "https://push.ornek.com"))
 * Kus.requestPermission(fallbackToSettings = true) { granted -> }
 * Kus.login("musteri-123")
 * Kus.addClickListener { event -> }
 * ```
 *
 * Çağrılar beklemez ve hata fırlatmaz; ağ işi arka planda yürür, sonuç günlüğe ("Kus" etiketi) yazılır. `initialize`'dan
 * önce yapılan çağrılar (etiket, login...) SDK başlayınca uygulanır.
 */
object Kus {
    // Core yalnızca uygulama context'ini tutar; etkinlik sızmaz
    @SuppressLint("StaticFieldLeak")
    @Volatile
    private var core: Core? = null
    private val beforeCore = mutableListOf<(Core) -> Unit>()

    internal fun core(context: Context): Core = core ?: synchronized(this) {
        core ?: Core(context.applicationContext).also { created ->
            core = created
            beforeCore.forEach { it(created) }
            beforeCore.clear()
        }
    }

    /** Core varsa hemen, yoksa oluşunca çalıştırır. */
    private fun withCore(action: (Core) -> Unit) {
        val existing = synchronized(this) {
            core ?: run {
                beforeCore += action
                null
            }
        } ?: return
        action(existing)
    }

    /** Günlük seviyesi (`android.util.Log.VERBOSE` … `Log.ERROR`); varsayılan `Log.WARN`. */
    @JvmStatic
    var logLevel: Int
        get() = Logger.level
        set(value) {
            Logger.level = value
        }

    /** Uygulama açılışında, tercihen `Application.onCreate`'te bir kez çağrılır. */
    @JvmStatic
    fun initialize(context: Context, config: KusConfig) {
        val core = core(context)
        if (context is Activity) core.attach(context)
        core.start(config)
    }

    /**
     * OneSignal'deki gibi yalnızca uygulama id'siyle: verilmeyen `publicKey` ve `apiUrl` manifest'teki
     * `com.birebirsoft.kus.publicKey` ve `com.birebirsoft.kus.apiUrl` meta-data'sından okunur.
     */
    @JvmStatic
    @JvmOverloads
    fun initialize(context: Context, appId: String, publicKey: String? = null, apiUrl: String? = null) {
        val metaData = Display.metaData(context)
        val key = publicKey?.ifEmpty { null } ?: metaData?.getString("com.birebirsoft.kus.publicKey").orEmpty()
        val url = apiUrl?.ifEmpty { null } ?: metaData?.getString("com.birebirsoft.kus.apiUrl").orEmpty()
        initialize(context, KusConfig(appId, key, url))
    }

    // --- Rıza (consent) ---

    /** true ise `consentGiven = true` olana kadar hiçbir istek gitmez; çağrılar saklanır. `initialize`'dan önce verilir. */
    @JvmStatic
    var consentRequired: Boolean
        get() = core?.consentRequired == true
        set(value) = withCore { it.setConsentRequired(value) }

    /** Kullanıcının rızası. Kalıcıdır; sonraki açılışlarda yeniden verilmesi gerekmez. */
    @JvmStatic
    var consentGiven: Boolean
        get() = core?.consentGiven == true
        set(value) = withCore { it.setConsentGiven(value) }

    // --- Kullanıcı ---

    /**
     * Cihazı kendi sisteminizdeki kullanıcıya bağlar; o kullanıcıya externalIds ile bildirim gönderilir. Panelde kullanıcı
     * doğrulaması açıksa `authHash` gerekir: sunucunuzun ürettiği `HMAC-SHA256(kimlik anahtarı, externalId)` (hex).
     * Verilmezse cihaz kaydolur ama kullanıcıya bağlanmaz.
     */
    @JvmStatic
    @JvmOverloads
    fun login(externalId: String, authHash: String? = null) = withCore { it.login(externalId, authHash) }

    /** Cihazın kullanıcıyla bağını koparır. */
    @JvmStatic
    fun logout() = withCore { it.logout() }

    /** Son `login` değeri; çıkış yapıldıysa veya bu kurulumda hiç login olmadıysa null. */
    @JvmStatic
    val externalId: String?
        get() = core?.storage?.get(Keys.EXTERNAL_ID)

    /** Cihazın dili yerine kullanılacak dil ("tr", "en"); çok dilli bildirimde içerik buna göre seçilir. */
    @JvmStatic
    fun setLanguage(language: String) = withCore { it.setLanguage(language) }

    // --- Etiketler ---

    @JvmStatic
    fun addTag(key: String, value: Any) = addTags(mapOf(key to value))

    /** Etiket ekler veya günceller; boş metin anahtarı siler. Değer metin, sayı veya mantıksal değer olabilir. */
    @JvmStatic
    fun addTags(values: Map<String, Any?>) = withCore { it.addTags(values) }

    @JvmStatic
    fun removeTag(key: String) = removeTags(listOf(key))

    @JvmStatic
    fun removeTags(keys: Collection<String>) = withCore { it.removeTags(keys) }

    /** Bu kurulumda SDK ile eklenen etiketler; sunucudaki diğer etiketleri (ör. OneSignal'den aktarılanlar) içermez. */
    @JvmStatic
    fun getTags(): Map<String, String> = core?.tags?.get().orEmpty()

    // --- Push aboneliği ---

    /** Kuş'taki abonelik id'si; cihaz ilk kez kaydolana kadar null. */
    @JvmStatic
    val subscriptionId: String?
        get() = core?.storage?.get(Keys.SUBSCRIPTION_ID)

    @JvmStatic
    val pushToken: String?
        get() = core?.storage?.get(Keys.TOKEN)

    /** Bildirim izni var ve uygulama içinden kapatılmamış. */
    @JvmStatic
    val optedIn: Boolean
        get() = core?.subscriptionState()?.optedIn == true

    /** Bildirimleri uygulama içinden açar; izin yoksa ister. */
    @JvmStatic
    fun optIn() = withCore { it.optIn() }

    /** Bildirimleri uygulama içinden kapatır: cihaz kayıtlı kalır, bildirim gönderilmez. Karar sunucuda da saklanır. */
    @JvmStatic
    fun optOut() = withCore { it.optOut() }

    @JvmStatic
    fun addSubscriptionObserver(observer: KusSubscriptionObserver) = withCore { it.addSubscriptionObserver(observer) }

    @JvmStatic
    fun removeSubscriptionObserver(observer: KusSubscriptionObserver) = withCore { it.removeSubscriptionObserver(observer) }

    // --- Bildirim izni ---

    @JvmStatic
    val hasPermission: Boolean
        get() = core?.hasPermission() == true

    /** İzin penceresi açılabilir mi (Android 13+, kullanıcı kalıcı olarak reddetmemiş). */
    @JvmStatic
    val canRequestPermission: Boolean
        get() = core?.canRequestPermission() == true

    /**
     * İzin penceresini gösterir; sonuç ana iş parçacığında döner. `fallbackToSettings`: pencere açılamıyorsa (kalıcı
     * red, Android 12 ve öncesinde kapatılmış bildirimler) uygulamanın bildirim ayarlarını açar, dönüşte sonucu verir.
     */
    @JvmStatic
    @JvmOverloads
    fun requestPermission(fallbackToSettings: Boolean = false, callback: ((Boolean) -> Unit)? = null) =
        withCore { it.requestPermission(fallbackToSettings, callback) }

    @JvmStatic
    fun addPermissionObserver(observer: KusPermissionObserver) = withCore { it.addPermissionObserver(observer) }

    @JvmStatic
    fun removePermissionObserver(observer: KusPermissionObserver) = withCore { it.removePermissionObserver(observer) }

    // --- Bildirimler ---

    /** Bildirime tıklanınca ana iş parçacığında çağrılır. Uygulama tıklamayla açıldıysa tıklama ilk dinleyiciye verilir. */
    @JvmStatic
    fun addClickListener(listener: KusClickListener) = withCore { it.addClickListener(listener) }

    @JvmStatic
    fun removeClickListener(listener: KusClickListener) = withCore { it.removeClickListener(listener) }

    /** Uygulama açıkken gelen bildirim için; bkz. [KusForegroundEvent]. */
    @JvmStatic
    fun addForegroundListener(listener: KusForegroundListener) = withCore { it.addForegroundListener(listener) }

    @JvmStatic
    fun removeForegroundListener(listener: KusForegroundListener) = withCore { it.removeForegroundListener(listener) }

    /** Uygulamanın bütün bildirimlerini bildirim merkezinden kaldırır. */
    @JvmStatic
    fun clearAll() = withCore { it.clearAll() }

    /** [KusNotification.androidNotificationId] ile tek bildirimi kaldırır. */
    @JvmStatic
    fun removeNotification(androidNotificationId: Int) = withCore { it.removeNotification(androidNotificationId) }

    @JvmStatic
    fun removeGroupedNotifications(group: String) = withCore { it.removeGroupedNotifications(group) }

    // --- Uygulamanın kendi FirebaseMessagingService'i varsa ---

    /**
     * Uygulamanın kendi `FirebaseMessagingService`'i varsa `onMessageReceived`'dan çağrılır. Mesaj Kuş'unsa işler ve
     * true döner; değilse uygulama kendisi işler.
     */
    @JvmStatic
    fun handleMessage(context: Context, message: RemoteMessage): Boolean = core(context).onMessage(message)

    /** Uygulamanın kendi `FirebaseMessagingService`'i varsa `onNewToken`'dan çağrılır. */
    @JvmStatic
    fun handleNewToken(context: Context, token: String) = core(context).onToken(token)

    /** React Native gibi SDK'yı etkinlik açıldıktan sonra başlatan köprüler için: açılış intent'ini işler. */
    @JvmStatic
    fun attachActivity(activity: Activity) = core(activity).attach(activity)

    /**
     * Arka plandaki uygulama sistemin gösterdiği bildirime tıklanarak öne gelince etkinliğin `onNewIntent`'i çağırır.
     * SDK bunu kendisi dinler; `super.onNewIntent`'i çağırmayan etkinlikler (React Native'in ReactActivity'si) için gerekir.
     * Aynı tıklama iki kez işlenmez.
     */
    @JvmStatic
    fun handleIntent(context: Context, intent: Intent?) = core(context).onActivityIntent(intent)
}
