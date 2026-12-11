package com.birebirsoft.kus

import java.util.concurrent.atomic.AtomicInteger

/**
 * Kuş'a bağlantı bilgileri. `publicKey` (kus_pub_…) uygulamaya gömülebilir: yalnızca cihaz kaydı ve bildirim olayı
 * gönderebilir. Bildirim gönderen kus_sk_ anahtarı sunucuda kalır.
 */
class KusConfig(
    /** Paneldeki uygulama id'si. */
    val appId: String,
    val publicKey: String,
    /** Kuş API adresi, örn. https://push.ornek.com */
    val apiUrl: String,
) {
    /** Geçersizse nedeni, geçerliyse null. */
    internal fun problem(): String? = when {
        appId.isBlank() -> "appId boş"
        publicKey.isBlank() -> "publicKey boş"
        !apiUrl.startsWith("https://") && !apiUrl.startsWith("http://") -> "apiUrl http(s):// ile başlamalı: $apiUrl"
        else -> null
    }
}

/** Kuş'tan (veya başka bir kaynaktan) gelen push bildirimi. */
class KusNotification internal constructor(
    /** Kuş'taki bildirim id'si; Kuş dışından gelen bildirimde null. */
    val notificationId: String?,
    /** Uygulama arka plandayken sistemin gösterdiği bildirime tıklanınca Android başlığı ve metni iletmez: null. */
    val title: String?,
    val body: String?,
    /** Gönderirken verilen url (deep link veya web adresi). */
    val url: String?,
    val imageUrl: String?,
    /** Gönderirken verilen `data`. FCM yalnızca metin taşıdığı için metin olmayan değerler JSON metni olarak gelir. */
    val data: Map<String, String>,
    /** Bildirimi bu SDK gösterdiyse Android bildirim id'si (`removeNotification` için), göstermediyse 0. */
    val androidNotificationId: Int,
    /** Push verisinin tamamı (Kuş alanları dahil). */
    val rawPayload: Map<String, String>,
)

/** Bildirime tıklandı. `actionId` bildirim butonları için ayrılmıştır; Kuş henüz buton göndermez, her zaman null. */
class KusClickEvent internal constructor(
    val notification: KusNotification,
    val actionId: String?,
) {
    val url: String? get() = notification.url
}

/**
 * Uygulama açıkken bildirim geldi. Dinleyiciler döndükten sonra bildirim gösterilir; `preventDefault()` gösterimi
 * durdurur, `display()` sonradan gösterir. Karar [FOREGROUND_DECISION_MS] içinde verilmezse bildirim atılır.
 */
class KusForegroundEvent internal constructor(
    val notification: KusNotification,
    private val show: () -> Unit,
) {
    private val state = AtomicInteger(WAITING)

    /** Bildirimi göstermez; `display()` ile sonradan gösterilebilir. */
    fun preventDefault() {
        state.compareAndSet(WAITING, PREVENTED)
    }

    /** Bildirimi gösterir. Bir kez çalışır; süresi geçmiş olayda etkisizdir. */
    fun display() {
        if (state.compareAndSet(WAITING, SHOWN) || state.compareAndSet(PREVENTED, SHOWN)) show()
    }

    internal val isPrevented get() = state.get() == PREVENTED

    /** Dinleyiciler döndü: engellenmediyse gösterilir. */
    internal fun afterListeners() {
        if (state.compareAndSet(WAITING, SHOWN)) show()
    }

    internal fun expire() {
        state.compareAndSet(PREVENTED, EXPIRED)
    }

    companion object {
        /** OneSignal'in Android'deki süresiyle aynı. */
        const val FOREGROUND_DECISION_MS = 30_000L
        private const val WAITING = 0
        private const val PREVENTED = 1
        private const val SHOWN = 2
        private const val EXPIRED = 3
    }
}

/** Push aboneliğinin durumu. `optedIn`: bildirim izni var ve uygulama içinden kapatılmamış. */
data class KusSubscriptionState(val id: String?, val token: String?, val optedIn: Boolean)

fun interface KusClickListener {
    fun onClick(event: KusClickEvent)
}

fun interface KusForegroundListener {
    fun onWillDisplay(event: KusForegroundEvent)
}

fun interface KusPermissionObserver {
    fun onPermissionChange(granted: Boolean)
}

fun interface KusSubscriptionObserver {
    fun onSubscriptionChange(previous: KusSubscriptionState, current: KusSubscriptionState)
}
