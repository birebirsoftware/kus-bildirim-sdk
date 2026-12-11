package com.birebirsoft.kus

import android.annotation.SuppressLint
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import android.os.Build
import android.os.Bundle
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import java.io.ByteArrayOutputStream
import java.net.HttpURLConnection
import java.net.URL
import org.json.JSONArray
import org.json.JSONException

/**
 * Bildirimi SDK'nın kendisinin gösterdiği yol: SDK'lı cihaza gelen veri mesajı ve uygulama açıkken gelen bildirim. Eski
 * biçimde (bildirim bloğu) uygulama arka plandayken bildirimi Android gösterir; ikisi aynı kanalı ve ikonu kullanır.
 */
internal object Display {
    /** FCM'in kanalsız bildirimler için kullandığı kanal. SDK onu önceden, yüksek önemle açar; iki yol aynı kanala düşer. */
    const val FALLBACK_CHANNEL = "fcm_fallback_notification_channel"

    const val EXTRA_PAYLOAD = "com.birebirsoft.kus.PAYLOAD"
    const val EXTRA_TITLE = "com.birebirsoft.kus.TITLE"
    const val EXTRA_BODY = "com.birebirsoft.kus.BODY"
    const val EXTRA_ANDROID_ID = "com.birebirsoft.kus.ANDROID_ID"
    const val EXTRA_NOTIFICATION_ID = "com.birebirsoft.kus.NOTIFICATION_ID"
    const val EXTRA_ACTION_ID = "com.birebirsoft.kus.ACTION_ID"

    /** Android bildirimde en fazla 3 buton gösterir. */
    private const val MAX_BUTTONS = 3

    private const val IMAGE_TIMEOUT_MS = 10_000
    private const val IMAGE_MAX_BYTES = 5 * 1024 * 1024
    private const val IMAGE_MAX_SIDE = 1024

    /** Uygulama kendi varsayılan kanalını tanımlamadıysa FCM'in kanalını yüksek önemle (açılır bildirim) oluşturur. */
    // Kaynak adıyla aranır: FCM'in ve uygulamanın kaynaklarına derleme zamanında erişim yok
    @SuppressLint("DiscouragedApi")
    fun ensureDefaultChannel(context: Context) {
        if (Build.VERSION.SDK_INT < 26) return
        val manager = context.getSystemService(NotificationManager::class.java) ?: return
        if (manager.getNotificationChannel(FALLBACK_CHANNEL) != null) return
        // FCM'in kendi (çevrilmiş) kanal adı; kütüphane kaynakları uygulamanın paketine birleşir
        val labelId = context.resources.getIdentifier("fcm_fallback_notification_channel_label", "string", context.packageName)
        val name = if (labelId != 0) context.getString(labelId) else "Misc"
        manager.createNotificationChannel(NotificationChannel(FALLBACK_CHANNEL, name, NotificationManager.IMPORTANCE_HIGH))
    }

    private fun channel(context: Context, requested: String?): String {
        if (Build.VERSION.SDK_INT < 26) return requested ?: FALLBACK_CHANNEL
        val manager = context.getSystemService(NotificationManager::class.java)
        val exists = { id: String? -> id != null && manager?.getNotificationChannel(id) != null }
        if (exists(requested)) return requested!!
        val appDefault = metaData(context)?.getString("com.google.firebase.messaging.default_notification_channel_id")
        if (exists(appDefault)) return appDefault!!
        ensureDefaultChannel(context)
        return FALLBACK_CHANNEL
    }

    @Volatile private var metaData: Bundle? = null

    /** Manifest'teki uygulama meta-data'sı; süreç boyunca değişmez, bir kez okunur. */
    internal fun metaData(context: Context): Bundle? = metaData ?: try {
        context.packageManager.getApplicationInfo(context.packageName, PackageManager.GET_META_DATA).metaData?.also { metaData = it }
    } catch (e: Exception) {
        null
    }

    @SuppressLint("DiscouragedApi")
    private fun drawable(context: Context, name: String): Int =
        context.resources.getIdentifier(name, "drawable", context.packageName)

    /** Arka planda sistemin gösterdiği bildirimle aynı ikon: önce FCM'in meta-data'sı, sonra bilinen adlar, sonra uygulama ikonu. */
    private fun smallIcon(context: Context): Int =
        metaData(context)?.getInt("com.google.firebase.messaging.default_notification_icon")?.takeIf { it != 0 }
            ?: drawable(context, "ic_stat_kus_default").takeIf { it != 0 }
            ?: drawable(context, "ic_stat_onesignal_default").takeIf { it != 0 }
            ?: context.applicationInfo.icon

    /** `kus_accent_color` / `kus_led_color`: ARGB hex ("FF9900FF"); bozuksa yok sayılır. */
    private fun argb(value: String?): Int? = value?.takeIf { it.length == 8 }?.toLongOrNull(16)?.toInt()

    /** Büyük ikon: https adresi ya da uygulamadaki drawable adı. */
    private fun largeIcon(context: Context, value: String?): Bitmap? = when {
        value.isNullOrEmpty() -> null
        value.startsWith("https://") || value.startsWith("http://") -> downloadImage(value)
        else -> drawable(context, value).takeIf { it != 0 }?.let { BitmapFactory.decodeResource(context.resources, it) }
    }

    /** `kus_buttons`: `[{id, text, icon?}]` JSON'u. */
    private fun buttons(value: String?): List<Triple<String, String, String?>> = try {
        val array = JSONArray(value ?: return emptyList())
        (0 until minOf(array.length(), MAX_BUTTONS)).map { i ->
            array.getJSONObject(i).let { Triple(it.getString("id"), it.getString("text"), it.optString("icon").ifEmpty { null }) }
        }
    } catch (e: JSONException) {
        Logger.warn("Bildirimin butonları okunamadı", e)
        emptyList()
    }

    private fun accentColor(context: Context): Int? =
        metaData(context)?.getInt("com.google.firebase.messaging.default_notification_color")?.takeIf { it != 0 }
            ?.let { ContextCompat.getColor(context, it) }

    /** Görseli indirir; olmazsa bildirim görselsiz gösterilir. Ana iş parçacığında çağrılmaz. */
    private fun downloadImage(url: String): Bitmap? {
        try {
            val connection = URL(url).openConnection() as HttpURLConnection
            try {
                connection.connectTimeout = IMAGE_TIMEOUT_MS
                connection.readTimeout = IMAGE_TIMEOUT_MS
                if (connection.responseCode !in 200..299) return null
                val buffer = ByteArrayOutputStream()
                // Okuma zaman aşımı her parçaya ayrı işler; yavaş akan sunucu SDK'nın tek iş parçacığını uzun tutmasın
                val deadline = System.currentTimeMillis() + IMAGE_TIMEOUT_MS
                connection.inputStream.use { input ->
                    val chunk = ByteArray(8192)
                    while (true) {
                        val read = input.read(chunk)
                        if (read < 0) break
                        if (System.currentTimeMillis() > deadline) return null
                        // Sınırı aşan görsel belleğe alınmadan bırakılır
                        if (buffer.size() + read > IMAGE_MAX_BYTES) return null
                        buffer.write(chunk, 0, read)
                    }
                }
                return decode(buffer.toByteArray())
            } finally {
                connection.disconnect()
            }
        } catch (e: Exception) {
            Logger.warn("Bildirim görseli indirilemedi", e)
            return null
        }
    }

    /** Büyük görseli bellek taşırmadan küçülterek açar. */
    private fun decode(bytes: ByteArray): Bitmap? {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
        var sample = 1
        while (maxOf(bounds.outWidth, bounds.outHeight) / sample > IMAGE_MAX_SIDE * 2) sample *= 2
        return BitmapFactory.decodeByteArray(bytes, 0, bytes.size, BitmapFactory.Options().apply { inSampleSize = sample })
    }

    fun payloadExtras(notification: KusNotification): Bundle = Bundle().apply {
        putBundle(EXTRA_PAYLOAD, Bundle().apply { notification.rawPayload.forEach { (key, value) -> putString(key, value) } })
        putString(EXTRA_TITLE, notification.title)
        putString(EXTRA_BODY, notification.body)
        putInt(EXTRA_ANDROID_ID, notification.androidNotificationId)
    }

    fun fromExtras(extras: Bundle?): KusNotification? {
        val payload = extras?.getBundle(EXTRA_PAYLOAD) ?: return null
        val raw = payload.keySet().mapNotNull { key -> payload.getString(key)?.let { key to it } }.toMap()
        return Payload.parse(raw, extras.getString(EXTRA_TITLE), extras.getString(EXTRA_BODY), extras.getInt(EXTRA_ANDROID_ID))
    }

    /**
     * Bildirimi gösterir. `tag` aynı olan yeni bildirim eskisinin yerine geçer (`collapseKey`). `silent`: sunucu sessiz
     * istedi (iOS `ios_sound: nil`); Android 8+ sesi kanal belirlediği için yalnızca bu bildirim sessizleştirilir.
     * Gösterildiyse true döner (izin kapalıysa Android sessizce göstermez).
     */
    fun show(context: Context, notification: KusNotification, channelId: String?, tag: String?, silent: Boolean): Boolean {
        val manager = NotificationManagerCompat.from(context)
        if (!manager.areNotificationsEnabled()) return false
        val id = notification.androidNotificationId
        val flags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        val open = Intent(context, KusOpenActivity::class.java).putExtras(payloadExtras(notification))
        val dismiss = Intent(context, KusDismissReceiver::class.java).putExtra(EXTRA_NOTIFICATION_ID, notification.notificationId)
        val image = notification.imageUrl?.let(::downloadImage)
        // Veri mesajındaki görünüm alanları; sistemin de gösterebildiği biçimde yoktur
        val style = notification.rawPayload

        val builder = NotificationCompat.Builder(context, channel(context, channelId))
            .setSmallIcon(style[Protocol.DATA_SMALL_ICON]?.let { drawable(context, it) }?.takeIf { it != 0 } ?: smallIcon(context))
            .setContentTitle(notification.title)
            .setContentText(notification.body)
            .setStyle(
                if (image != null) {
                    NotificationCompat.BigPictureStyle().bigPicture(image).setSummaryText(notification.body)
                } else {
                    NotificationCompat.BigTextStyle().bigText(notification.body)
                },
            )
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setAutoCancel(true)
            .setSilent(silent)
            .setContentIntent(PendingIntent.getActivity(context, id, open, flags))
            .setDeleteIntent(PendingIntent.getBroadcast(context, id, dismiss, flags))
        (argb(style[Protocol.DATA_ACCENT_COLOR]) ?: accentColor(context))?.let(builder::setColor)
        largeIcon(context, style[Protocol.DATA_LARGE_ICON])?.let(builder::setLargeIcon)
        style[Protocol.DATA_GROUP]?.let(builder::setGroup)
        // Android 8+ ışığı ve sesi kanal belirler; bu ikisi yalnızca eski sürümlerde işler
        if (Build.VERSION.SDK_INT < 26) {
            argb(style[Protocol.DATA_LED_COLOR])?.let { builder.setLights(it, 1000, 1000) }
            style[Protocol.DATA_SOUND]?.takeIf { !silent && it != Protocol.SILENT_SOUND }?.let {
                builder.setSound(Uri.parse("android.resource://${context.packageName}/raw/$it"))
            }
        }
        buttons(style[Protocol.DATA_BUTTONS]).forEachIndexed { index, (actionId, text, icon) ->
            // Her buton ayrı PendingIntent olmalı: Android, eylemi ve isteği aynı intent'leri tek kayıt sayar
            val action = Intent(context, KusOpenActivity::class.java)
                .setAction("com.birebirsoft.kus.BUTTON.$id.$index")
                .putExtras(payloadExtras(notification))
                .putExtra(EXTRA_ACTION_ID, actionId)
            val iconId = icon?.let { drawable(context, it) } ?: 0
            builder.addAction(iconId, text, PendingIntent.getActivity(context, id, action, flags))
        }

        return try {
            manager.notify(tag, id, builder.build())
            true
        } catch (e: SecurityException) {
            // İzin tam bu arada kaldırıldıysa
            Logger.warn("Bildirim gösterilemedi: bildirim izni yok", e)
            false
        }
    }
}
