package com.birebirsoft.kus

import android.content.Context

/**
 * Her Kuş bildirimi gösterilmeden önce, uygulama açık ya da kapalı, çağrılır (OneSignal `INotificationServiceExtension`
 * karşılığı). Manifest'te tanımlanır:
 *
 * ```xml
 * <meta-data android:name="com.birebirsoft.kus.NotificationServiceExtension" android:value="com.ornek.BildirimKancasi" />
 * ```
 *
 * Sınıfın parametresiz kurucusu olmalı. FCM servisinin iş parçacığında çağrılır; uzun iş yapılmaz.
 * Android Live Update gibi bildirimi uygulamanın kendisinin çizdiği durumlarda `event.preventDefault()` ile SDK'nın
 * gösterimi durdurulur.
 */
fun interface KusNotificationServiceExtension {
    fun onNotificationReceived(event: KusNotificationReceivedEvent)
}

class KusNotificationReceivedEvent internal constructor(
    private val contextOf: () -> Context,
    val notification: KusNotification,
) {
    val context: Context get() = contextOf()

    internal var isPrevented = false
        private set

    /** SDK bildirimi göstermez. */
    fun preventDefault() {
        isPrevented = true
    }
}

internal object ServiceExtension {
    /** Manifest meta-data'sının adı. */
    const val META_DATA = "com.birebirsoft.kus.NotificationServiceExtension"

    /** Sınıfı yükler; yoksa, arayüzü uygulamıyorsa veya kurulamıyorsa null (bildirimler yine gösterilir). */
    fun load(className: String?, loader: ClassLoader): KusNotificationServiceExtension? {
        if (className.isNullOrBlank()) return null
        return try {
            Class.forName(className, true, loader).getDeclaredConstructor().newInstance() as? KusNotificationServiceExtension
        } catch (e: Throwable) {
            null
        }
    }

    /** Kancayı çalıştırır; bildirim gösterilecekse true. Kancanın hatası bildirimi düşürmez. */
    fun run(extension: KusNotificationServiceExtension?, event: KusNotificationReceivedEvent, onError: (Throwable) -> Unit = {}): Boolean {
        if (extension == null) return true
        try {
            extension.onNotificationReceived(event)
        } catch (e: Throwable) {
            onError(e)
            return true
        }
        return !event.isPrevented
    }
}
