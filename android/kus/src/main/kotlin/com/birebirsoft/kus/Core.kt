package com.birebirsoft.kus

import android.Manifest
import android.app.Activity
import android.app.ActivityManager
import android.app.Application
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.app.OnNewIntentProvider
import androidx.core.util.Consumer
import com.google.firebase.FirebaseApp
import com.google.firebase.messaging.FirebaseMessaging
import com.google.firebase.messaging.RemoteMessage
import java.lang.ref.WeakReference
import java.util.Locale
import java.util.TimeZone
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import org.json.JSONArray
import org.json.JSONObject

/**
 * SDK'nın işleyişi. Durum değiştiren her iş tek bir arka plan iş parçacığında (worker) sırayla yürür: kayıt, olay
 * gönderimi, etiketler. Uygulamanın dinleyicileri ana iş parçacığında çağrılır. Uygulama kodu Core'u görmez; `Kus` kullanır.
 */
internal class Core(val context: Context) {
    val storage: Storage = PrefsStorage(context)
    private val worker = Executors.newSingleThreadScheduledExecutor { Thread(it, "kus-worker").apply { isDaemon = true } }
    private val main = Handler(Looper.getMainLooper())

    /** Manifest'teki bildirim kancası (`KusNotificationServiceExtension`); ilk bildirimde bir kez yüklenir. */
    private val serviceExtension: KusNotificationServiceExtension? by lazy {
        val name = Display.metaData(context)?.getString(ServiceExtension.META_DATA)
        ServiceExtension.load(name, context.classLoader).also {
            if (it == null && !name.isNullOrBlank()) Logger.error("Bildirim kancası yüklenemedi: $name (KusNotificationServiceExtension, parametresiz kurucu)")
        }
    }

    @Volatile
    var config: KusConfig? = storage.get(Keys.APP_ID)?.let { appId ->
        val publicKey = storage.get(Keys.PUBLIC_KEY)
        val apiUrl = storage.get(Keys.API_URL)
        if (publicKey != null && apiUrl != null) KusConfig(appId, publicKey, apiUrl) else null
    }
        private set

    /** Bu açılışta `initialize` çağrıldı mı. Arka planda (bildirimle) uyanan süreç son yapılandırmayla olay gönderir. */
    @Volatile
    private var started = false

    val tags = TagStore(storage) { Logger.warn(it) }
    val events = EventQueue(
        storage = storage,
        post = { body -> config!!.let { postJson(Protocol.eventsUrl(it.apiUrl, it.appId), it.publicKey, body).status } },
        subscriptionId = { storage.get(Keys.SUBSCRIPTION_ID) },
        canSend = ::canSend,
        schedule = { delay, task -> worker.schedule({ guarded(task) }, delay, TimeUnit.MILLISECONDS) },
        log = { Logger.warn(it) },
        // Sunucu bu aboneliği tanımıyor (silinmiş, başka uygulamaya geçilmiş): cihaz yeniden kaydolur
        onUnknownSubscription = {
            storage.put(Keys.LAST_REGISTRATION, null)
            requestRegistration()
        },
    )

    private val clickListeners = CopyOnWriteArrayList<KusClickListener>()
    private val foregroundListeners = CopyOnWriteArrayList<KusForegroundListener>()
    private val permissionObservers = CopyOnWriteArrayList<KusPermissionObserver>()
    private val subscriptionObservers = CopyOnWriteArrayList<KusSubscriptionObserver>()

    /** Dinleyici eklenmeden gelen tıklama (uygulama bildirime tıklanarak açılırken); ilk dinleyiciye verilir. Ana iş parçacığı. */
    private var pendingClick: KusClickEvent? = null
    /** İzin isteği veya Ayarlar'dan dönüş bekleyen geri çağırmalar. Ana iş parçacığı. */
    private val permissionCallbacks = mutableListOf<(Boolean) -> Unit>()
    private var waitingSettings = false
    private var resumedActivity: WeakReference<Activity>? = null
    /** Intent dinleyicisi eklenmiş etkinlikler. Ana iş parçacığı. */
    private val attachedActivities = java.util.WeakHashMap<Activity, Boolean>()

    // Yalnızca worker
    private var registrationQueued = false
    private var registrationRetryScheduled = false
    private var registrationFailures = 0
    private var fetchingToken = false

    init {
        (context as? Application)?.registerActivityLifecycleCallbacks(Lifecycle())
    }

    private fun guarded(task: () -> Unit) {
        try {
            task()
        } catch (e: Throwable) {
            Logger.error("Beklenmeyen hata", e)
        }
    }

    private fun work(task: () -> Unit) = worker.execute { guarded(task) }

    private fun onMain(task: () -> Unit) {
        if (Looper.myLooper() == Looper.getMainLooper()) guarded(task) else main.post { guarded(task) }
    }

    /** Uygulamanın verdiği kod hata fırlatsa da SDK akışı bozulmaz. */
    private inline fun <T> notifyEach(listeners: List<T>, name: String, call: (T) -> Unit) {
        for (listener in listeners) {
            try {
                call(listener)
            } catch (e: Throwable) {
                Logger.error("$name dinleyicisi hata fırlattı", e)
            }
        }
    }

    // --- Başlatma ve rıza ---

    val consentRequired get() = storage.getBoolean(Keys.CONSENT_REQUIRED) == true
    val consentGiven get() = storage.getBoolean(Keys.CONSENT_GIVEN) == true

    fun canSend() = config != null && (!consentRequired || consentGiven)

    fun start(config: KusConfig) {
        config.problem()?.let {
            Logger.error("Kus.initialize: $it")
            return
        }
        // Başka uygulamaya veya sunucuya geçen cihaz aynı gövdeyle de yeniden kaydolur
        if (storage.get(Keys.APP_ID) != config.appId || storage.get(Keys.API_URL) != config.apiUrl) storage.put(Keys.LAST_REGISTRATION, null)
        this.config = config
        storage.put(Keys.APP_ID, config.appId)
        storage.put(Keys.PUBLIC_KEY, config.publicKey)
        storage.put(Keys.API_URL, config.apiUrl)
        started = true
        Display.ensureDefaultChannel(context)
        work {
            checkPermission()
            // Token her açılışta FCM'den okunur: uygulama kapalıyken değişmiş olabilir. Okununca cihaz kaydolur.
            fetchToken()
            events.flush()
        }
    }

    fun setConsentRequired(required: Boolean) {
        storage.putBoolean(Keys.CONSENT_REQUIRED, required)
    }

    fun setConsentGiven(given: Boolean) {
        storage.putBoolean(Keys.CONSENT_GIVEN, given)
        if (given && started) work {
            fetchToken()
            events.flush()
        }
    }

    // --- Cihaz kaydı ---

    private fun fetchToken() {
        if (fetchingToken || !canSend()) return
        if (FirebaseApp.getApps(context).isEmpty()) {
            Logger.error("Firebase başlatılmamış: uygulamaya google-services.json ve com.google.gms.google-services eklentisi eklenmeli")
            // Token uygulamanın kendi FirebaseMessagingService'inden (Kus.handleNewToken) gelmiş olabilir
            if (storage.get(Keys.TOKEN) != null) requestRegistration()
            return
        }
        fetchingToken = true
        FirebaseMessaging.getInstance().token.addOnCompleteListener(worker) { task ->
            fetchingToken = false
            if (task.isSuccessful && !task.result.isNullOrEmpty()) {
                onToken(task.result)
            } else {
                Logger.warn("Push token alınamadı (Google Play Hizmetleri yok veya ağ hatası)", task.exception)
                scheduleRegistrationRetry()
            }
        }
    }

    fun onToken(token: String) = work {
        if (storage.get(Keys.TOKEN) != token) {
            storage.put(Keys.TOKEN, token)
            publishSubscriptionState()
        }
        requestRegistration()
    }

    /** Kayıt isteğini sıraya koyar. Art arda gelen istekler (birkaç etiket, login) tek kayıtta birleşir. */
    fun requestRegistration() = work {
        if (registrationQueued) return@work
        registrationQueued = true
        work {
            registrationQueued = false
            register()
        }
    }

    private fun scheduleRegistrationRetry() {
        if (registrationRetryScheduled) return
        registrationFailures++
        val delay = EventQueue.backoffMs(registrationFailures, Math.random())
        registrationRetryScheduled = true
        worker.schedule({
            guarded {
                registrationRetryScheduled = false
                if (storage.get(Keys.TOKEN) == null) fetchToken() else register()
            }
        }, delay, TimeUnit.MILLISECONDS)
    }

    private fun register() {
        val config = config ?: return
        if (!canSend()) return
        val token = storage.get(Keys.TOKEN) ?: return fetchToken()
        val permission = hasPermission()
        val subscriptionId = storage.get(Keys.SUBSCRIPTION_ID)
        // İzinsiz cihaz kaydedilmez; kayıtlıyken izni kalkan cihaz sunucuya kapalı olarak bildirilir
        if (!permission && subscriptionId == null) return

        val subscribed = Registration.subscribed(
            permission = permission,
            choice = storage.getBoolean(Keys.SUBSCRIBED_CHOICE),
            permissionOffSent = storage.getBoolean(Keys.PERMISSION_OFF_SENT) == true,
        )

        val sentTags = tags.take()
        val body = Registration.body(storage, "android", token, subscribed, sentTags, deviceInfo())
        val signature = body.toString()
        if (sentTags == null && Registration.isRecent(signature, storage.get(Keys.LAST_REGISTRATION), System.currentTimeMillis())) return

        // Yanıtı kaybolan veya etiketli istek de sunucuyu değiştirir: eski iz kalsaydı önceki duruma dönüş (login → logout) gönderilmezdi
        storage.put(Keys.LAST_REGISTRATION, null)
        val result = try {
            postJson(Protocol.subscriptionsUrl(config.apiUrl, config.appId), config.publicKey, body)
        } catch (e: Exception) {
            Logger.warn("Kuş'a ulaşılamadı; kayıt yeniden denenecek", e)
            null
        }
        val status = result?.status ?: 0
        when {
            status in 200..299 -> {
                registrationFailures = 0
                val response = runCatching { JSONObject(result!!.body) }.getOrNull()
                storage.put(Keys.SUBSCRIPTION_ID, response?.optString("id")?.ifEmpty { null } ?: subscriptionId)
                // Sunucudaki durum (eski sunucu yalnızca id döner): getTags ve optedIn onu gösterir
                if (response?.opt("subscribed") is Boolean) storage.putBoolean(Keys.SERVER_SUBSCRIBED, response.getBoolean("subscribed"))
                response?.optJSONObject("tags")?.let { t -> tags.sync(t.keys().asSequence().associateWith { t.getString(it) }) }
                storage.putBoolean(Keys.PERMISSION_OFF_SENT, if (permission) null else true)
                if (sentTags == null) storage.put(Keys.LAST_REGISTRATION, Registration.stamp(signature, System.currentTimeMillis()))
                Logger.debug("Cihaz kaydedildi: ${storage.get(Keys.SUBSCRIPTION_ID)}")
                publishSubscriptionState()
                // Kayıt bitmeden gelen olaylar (bildirime tıklanarak açılış gibi) şimdi gönderilebilir
                events.flush()
                // Bir isteğe sığmayan etiketler
                if (tags.hasPending) requestRegistration()
            }
            result == null || status == 408 || status == 429 || status >= 500 -> {
                sentTags?.let(tags::restore)
                if (result != null) Logger.warn("Kayıt başarısız: HTTP $status; yeniden denenecek")
                scheduleRegistrationRetry()
            }
            status == 400 && sentTags != null -> {
                // Etiketler kaydın tamamını düşürmesin: atılır, kayıt etiketsiz tekrarlanır
                Logger.error("Kayıt reddedildi (HTTP 400), gönderilen etiketler atıldı: ${result.body}")
                requestRegistration()
            }
            else -> {
                // Etiketler bir sonraki kayıtla gider; sorun (anahtar, adres) düzelince kaybolmamış olurlar
                sentTags?.let(tags::restore)
                Logger.error("Kayıt reddedildi: HTTP $status ${result.body} (appId, publicKey ve apiUrl'i kontrol edin)")
            }
        }
    }

    /** Süreç boyunca değişmez. */
    private val appVersion: String? by lazy {
        try {
            context.packageManager.getPackageInfo(context.packageName, 0).versionName
        } catch (e: PackageManager.NameNotFoundException) {
            null
        }
    }

    private fun deviceInfo(): Map<String, String?> {
        return mapOf(
            "language" to (storage.get(Keys.LANGUAGE) ?: Locale.getDefault().toLanguageTag()),
            "timezone" to TimeZone.getDefault().id,
            "appVersion" to appVersion,
            "osVersion" to Build.VERSION.RELEASE,
            "deviceModel" to Build.MODEL,
            "sdk" to Registration.SDK,
        )
    }

    // --- Kullanıcı, dil, etiketler, abonelik ---

    fun login(externalId: String, authHash: String?) {
        if (externalId.isEmpty() || externalId.length > Protocol.SUBSCRIPTION_LIMITS.getValue("externalId")) {
            Logger.error("Kus.login: externalId 1-${Protocol.SUBSCRIPTION_LIMITS.getValue("externalId")} karakter olmalı; çağrı yok sayıldı")
            return
        }
        val authLimit = Protocol.SUBSCRIPTION_LIMITS.getValue("externalIdAuth")
        if (authHash != null && authHash.length > authLimit) Logger.error("Kus.login: authHash $authLimit karakterden uzun; gönderilmedi")
        // Kayıt worker'da okunur: kimlik ve imza aynı iş parçacığında birlikte değişir
        work {
            storage.putBoolean(Keys.EXTERNAL_ID_SET, true)
            storage.put(Keys.EXTERNAL_ID, externalId)
            storage.put(Keys.EXTERNAL_ID_AUTH, authHash?.takeIf { it.length <= authLimit })
            requestRegistration()
        }
    }

    fun logout() = work {
        storage.putBoolean(Keys.EXTERNAL_ID_SET, true)
        storage.put(Keys.EXTERNAL_ID, null)
        storage.put(Keys.EXTERNAL_ID_AUTH, null)
        requestRegistration()
    }

    fun setLanguage(language: String) = work {
        storage.put(Keys.LANGUAGE, language.ifEmpty { null })
        requestRegistration()
    }

    fun addTags(values: Map<String, Any?>) {
        tags.add(values)
        requestRegistration()
    }

    fun removeTags(keys: Collection<String>) {
        tags.remove(keys)
        requestRegistration()
    }

    fun optIn() {
        work {
            storage.putBoolean(Keys.SUBSCRIBED_CHOICE, true)
            requestRegistration()
            publishSubscriptionState()
        }
        // İzin yoksa izin istenir, kalıcı reddedildiyse Ayarlar açılır
        if (!hasPermission()) requestPermission(fallbackToSettings = true, callback = null)
    }

    fun optOut() = work {
        storage.putBoolean(Keys.SUBSCRIBED_CHOICE, false)
        requestRegistration()
        publishSubscriptionState()
    }

    fun subscriptionState() = KusSubscriptionState(
        id = storage.get(Keys.SUBSCRIPTION_ID),
        token = storage.get(Keys.TOKEN),
        optedIn = Registration.optedIn(hasPermission(), storage.getBoolean(Keys.SUBSCRIBED_CHOICE), storage.getBoolean(Keys.SERVER_SUBSCRIBED)),
    )

    private fun publishSubscriptionState() {
        val current = subscriptionState()
        val previous = storage.get(Keys.SUBSCRIPTION_STATE)?.let {
            try {
                val o = JSONObject(it)
                KusSubscriptionState(o.optString("id").ifEmpty { null }, o.optString("token").ifEmpty { null }, o.optBoolean("optedIn"))
            } catch (e: Exception) {
                null
            }
        } ?: KusSubscriptionState(null, null, false)
        if (previous == current) return
        storage.put(Keys.SUBSCRIPTION_STATE, JSONObject().put("id", current.id).put("token", current.token).put("optedIn", current.optedIn).toString())
        Logger.debug("Abonelik durumu değişti: id ${previous.id} → ${current.id}, optedIn ${previous.optedIn} → ${current.optedIn}")
        onMain { notifyEach(subscriptionObservers, "Abonelik") { it.onSubscriptionChange(previous, current) } }
    }

    fun addSubscriptionObserver(observer: KusSubscriptionObserver) = subscriptionObservers.addIfAbsent(observer)

    fun removeSubscriptionObserver(observer: KusSubscriptionObserver) = subscriptionObservers.remove(observer)

    // --- Bildirim izni ---

    fun hasPermission() = NotificationManagerCompat.from(context).areNotificationsEnabled()

    /** İzin penceresi açılabilir mi: Android 13+ ve kullanıcı kalıcı olarak reddetmemiş. */
    fun canRequestPermission(): Boolean {
        if (Build.VERSION.SDK_INT < 33 || hasPermission()) return false
        if (storage.getBoolean(Keys.PERMISSION_ASKED) != true) return true
        // Bir kez reddedilince sistem gerekçe gösterilmesini ister; ikinci retten sonra pencere bir daha açılmaz
        val activity = resumedActivity?.get() ?: return false
        return ActivityCompat.shouldShowRequestPermissionRationale(activity, Manifest.permission.POST_NOTIFICATIONS)
    }

    fun requestPermission(fallbackToSettings: Boolean, callback: ((Boolean) -> Unit)?) = onMain {
        val done = callback ?: {}
        when {
            hasPermission() -> done(true)
            // Android arka plandaki uygulamanın etkinlik açmasını sessizce engeller; sonuç hiç gelmezdi
            !isForeground() -> done(false)
            canRequestPermission() -> {
                permissionCallbacks += { granted ->
                    if (!granted && fallbackToSettings && !canRequestPermission()) openSettings(done) else done(granted)
                }
                if (permissionCallbacks.size == 1) {
                    storage.putBoolean(Keys.PERMISSION_ASKED, true)
                    context.startActivity(Intent(context, KusPermissionActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                }
            }
            fallbackToSettings -> openSettings(done)
            else -> done(false)
        }
    }

    /** KusPermissionActivity'nin sonucu. */
    fun onPermissionResult() = onMain {
        val granted = hasPermission()
        val callbacks = permissionCallbacks.toList()
        permissionCallbacks.clear()
        callbacks.forEach { guarded { it(granted) } }
        work { checkPermission() }
    }

    private fun openSettings(callback: (Boolean) -> Unit) {
        val intent = if (Build.VERSION.SDK_INT >= 26) {
            Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName)
        } else {
            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", context.packageName, null))
        }
        try {
            context.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            // Sonuç kullanıcı uygulamaya dönünce okunur
            permissionCallbacks += callback
            waitingSettings = true
        } catch (e: ActivityNotFoundException) {
            Logger.warn("Bildirim ayarları açılamadı", e)
            callback(hasPermission())
        }
    }

    /** İzin değiştiyse gözlemcilere haber verir ve sunucuya bildirir. Worker. */
    private fun checkPermission() {
        val now = hasPermission()
        val before = storage.getBoolean(Keys.PERMISSION)
        if (before == now) return
        storage.putBoolean(Keys.PERMISSION, now)
        if (before != null) onMain { notifyEach(permissionObservers, "İzin") { it.onPermissionChange(now) } }
        publishSubscriptionState()
        requestRegistration()
    }

    fun addPermissionObserver(observer: KusPermissionObserver) = permissionObservers.addIfAbsent(observer)

    fun removePermissionObserver(observer: KusPermissionObserver) = permissionObservers.remove(observer)

    // --- Gelen bildirim ---

    private fun isForeground(): Boolean {
        val state = ActivityManager.RunningAppProcessInfo()
        ActivityManager.getMyMemoryState(state)
        return state.importance <= ActivityManager.RunningAppProcessInfo.IMPORTANCE_FOREGROUND
    }

    /**
     * FCM mesajı. Sunucu görünür bildirimi `notification` alanıyla gönderir; Android onu uygulama arka plandayken kendisi
     * gösterir ve buraya yalnızca uygulama açıkken gelir. `notification` alanı olmayan mesaj arka plan (sessiz)
     * bildirimidir: gösterilmez. Kuş dışından gelen mesaj için false döner.
     */
    fun onMessage(message: RemoteMessage): Boolean {
        // Kuş dışı mesajlar (başka bir sağlayıcı, Firebase konsolu) uygulamanın kendi koduna kalır
        val notificationId = message.data[Protocol.DATA_NOTIFICATION_ID] ?: return false
        val androidId = notificationId.hashCode()
        // İki biçim: SDK'lı cihaza veri mesajı (görünüm kus_* alanlarında) ya da sistemin de gösterebildiği bildirim bloğu
        val visible = message.notification
        val notification = Payload.parse(message.data, visible?.title, visible?.body, androidId)
        // Müşterinin kancası (Android Live Update gibi bildirimi kendisi çizen uygulama) gösterimi durdurabilir
        val received = KusNotificationReceivedEvent({ context }, notification)
        if (!ServiceExtension.run(serviceExtension, received) { Logger.error("Bildirim kancası hata verdi", it) }) return true
        // Başlık ve metin yoksa sessiz push: gösterilecek bir şey yok
        if (notification.title == null && notification.body == null) return true
        val channelId = visible?.channelId ?: message.data[Protocol.DATA_CHANNEL]
        val tag = visible?.tag ?: message.data[Protocol.DATA_COLLAPSE]
        val silent = if (visible != null) visible.sound == null else message.data[Protocol.DATA_SOUND] == Protocol.SILENT_SOUND
        val show = {
            work {
                if (Display.show(context, notification, channelId, tag, silent)) {
                    events.add(Protocol.EVENT_DISPLAYED, notification.notificationId)
                }
            }
        }
        if (!isForeground() || foregroundListeners.isEmpty()) {
            show()
            return true
        }
        onMain {
            val event = KusForegroundEvent(notification, show)
            notifyEach(foregroundListeners, "foregroundWillDisplay") { it.onWillDisplay(event) }
            // Dinleyici engellemediyse gösterilir; engellediyse display() için süre tanınır, sonra bildirim atılır
            event.afterListeners()
            if (event.isPrevented) main.postDelayed({ event.expire() }, KusForegroundEvent.FOREGROUND_DECISION_MS)
        }
        return true
    }

    fun addForegroundListener(listener: KusForegroundListener) = foregroundListeners.addIfAbsent(listener)

    fun removeForegroundListener(listener: KusForegroundListener) = foregroundListeners.remove(listener)

    // --- Tıklama ---

    /** SDK'nın gösterdiği bildirime tıklandı (KusOpenActivity). */
    fun onOpened(activity: Activity, notification: KusNotification, actionId: String?) {
        // autoCancel yalnızca bildirimin kendisine tıklanınca kapatır; butonda SDK kapatır
        if (actionId != null) {
            NotificationManagerCompat.from(context).cancel(notification.rawPayload[Protocol.DATA_COLLAPSE], notification.androidNotificationId)
        }
        click(notification, actionId)
        if (!openUrl(notification.url)) {
            context.packageManager.getLaunchIntentForPackage(context.packageName)?.let {
                activity.startActivity(it.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_RESET_TASK_IF_NEEDED))
            }
        }
    }

    /**
     * Uygulama arka plandayken sistemin gösterdiği bildirime tıklandı: Android uygulamayı push verisi extras'ta olacak
     * şekilde açar. Aynı mesaj (rotasyon, yeniden oluşturma) bir kez işlenir.
     */
    fun onActivityIntent(intent: Intent?) {
        val extras = intent?.extras ?: return
        val messageId = extras.getString("google.message_id") ?: return
        val handled = storage.get(Keys.HANDLED_MESSAGES)?.let { runCatching { JSONArray(it) }.getOrNull() } ?: JSONArray()
        for (i in 0 until handled.length()) if (handled.optString(i) == messageId) return
        handled.put(messageId)
        while (handled.length() > 50) handled.remove(0)
        storage.put(Keys.HANDLED_MESSAGES, handled.toString())

        @Suppress("DEPRECATION")
        val raw = extras.keySet().mapNotNull { key -> extras.get(key)?.let { key to it.toString() } }.toMap()
        val notification = Payload.parse(raw, title = null, body = null)
        // Etkinliği başka bir uygulama da bu extras'la açabilir; Kuş bildirimi değilse dokunulmaz
        if (notification.notificationId == null) return
        click(notification)
        openUrl(notification.url)
    }

    private fun click(notification: KusNotification, actionId: String? = null) {
        work { events.add(Protocol.EVENT_CLICKED, notification.notificationId) }
        val event = KusClickEvent(notification, actionId)
        onMain {
            if (clickListeners.isEmpty()) pendingClick = event
            else notifyEach(clickListeners, "click") { it.onClick(event) }
        }
    }

    /** Tıklanan bildirimin adresini açar; `com.birebirsoft.kus.suppressLaunchURLs` meta-data'sı kapatır. */
    private fun openUrl(url: String?): Boolean {
        if (url.isNullOrEmpty()) return false
        if (!Payload.isOpenable(url)) {
            Logger.warn("Bildirimin adresi güvenli değil; açılmadı")
            return false
        }
        if (Display.metaData(context)?.getBoolean("com.birebirsoft.kus.suppressLaunchURLs") == true) return false
        return try {
            context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            true
        } catch (e: ActivityNotFoundException) {
            Logger.warn("Bildirimin adresini açacak uygulama yok (${Uri.parse(url).scheme})", e)
            false
        }
    }

    fun addClickListener(listener: KusClickListener) = onMain {
        if (!clickListeners.addIfAbsent(listener)) return@onMain
        pendingClick?.let { event ->
            pendingClick = null
            notifyEach(listOf(listener), "click") { it.onClick(event) }
        }
    }

    fun removeClickListener(listener: KusClickListener) = clickListeners.remove(listener)

    /** `done` olay diske yazılınca çağrılır; gönderim alıcıyı (goAsync) ağ süresince bekletmez. */
    fun onDismissed(notificationId: String?, done: () -> Unit) = work {
        try {
            events.enqueue(Protocol.EVENT_DISMISSED, notificationId)
        } finally {
            done()
        }
        events.flush()
    }

    // --- Bildirim merkezi ---

    fun clearAll() = NotificationManagerCompat.from(context).cancelAll()

    fun removeNotification(androidNotificationId: Int) {
        val manager = NotificationManagerCompat.from(context)
        manager.activeNotifications.filter { it.id == androidNotificationId }.forEach { manager.cancel(it.tag, it.id) }
    }

    fun removeGroupedNotifications(group: String) {
        val manager = NotificationManagerCompat.from(context)
        manager.activeNotifications.filter { it.notification.group == group }.forEach { manager.cancel(it.tag, it.id) }
    }

    // --- Uygulama yaşam döngüsü ---

    /**
     * Uygulamanın etkinliğini izler: sistemin açtığı bildirim tıklaması (intent extras) ve izin penceresi için. Core
     * etkinlikten sonra oluştuysa (React Native) köprü çağırır. Aynı etkinlik için bir kez işler. Ana iş parçacığı.
     */
    fun attach(activity: Activity) {
        if (activity is KusOpenActivity || activity is KusPermissionActivity) return
        if (!activity.isFinishing) resumedActivity = WeakReference(activity)
        if (attachedActivities.put(activity, true) != null) return
        // Yeniden oluşturulan etkinlik aynı intent'i taşır; mesaj id'siyle bir kez işlenir
        guarded { onActivityIntent(activity.intent) }
        // singleTask/singleTop etkinlik (React Native'in MainActivity'si gibi) arka plandan açılırken intent onNewIntent'e gelir
        (activity as? OnNewIntentProvider)?.addOnNewIntentListener(Consumer { guarded { onActivityIntent(it) } })
    }

    private inner class Lifecycle : Application.ActivityLifecycleCallbacks {
        override fun onActivityCreated(activity: Activity, savedInstanceState: Bundle?) = attach(activity)

        override fun onActivityResumed(activity: Activity) {
            if (activity is KusOpenActivity || activity is KusPermissionActivity) return
            attach(activity)
            if (waitingSettings) {
                waitingSettings = false
                onPermissionResult()
            }
            work { checkPermission() }
        }

        override fun onActivityStarted(activity: Activity) = Unit
        override fun onActivityPaused(activity: Activity) = Unit
        override fun onActivityStopped(activity: Activity) = Unit
        override fun onActivitySaveInstanceState(activity: Activity, outState: Bundle) = Unit
        override fun onActivityDestroyed(activity: Activity) = Unit
    }
}
