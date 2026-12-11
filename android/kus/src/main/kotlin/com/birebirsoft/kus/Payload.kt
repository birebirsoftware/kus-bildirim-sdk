package com.birebirsoft.kus

import org.json.JSONException
import org.json.JSONObject

/** Push verisini (FCM `data`, sistemin açtığı aktivitenin extras'ı) [KusNotification]'a çevirir. Android'e bağlı değildir. */
internal object Payload {
    /** FCM'in aktivite extras'ına kendi koyduğu alanlar; müşterinin `data`'sına ait değildir. */
    private val TRANSPORT_KEYS = setOf("from", "collapse_key", "message_type")
    private val TRANSPORT_PREFIXES = listOf("google.", "gcm.")

    private fun isTransportKey(key: String) = key in TRANSPORT_KEYS || TRANSPORT_PREFIXES.any { key.startsWith(it) }

    /**
     * `title`/`body` verilmezse veri mesajındaki `kus_title`/`kus_body`. Müşterinin `data`'sı eski biçimde düz anahtarlar,
     * veri mesajında `kus_data` JSON'u; ikisinde de metin olmayan değerler JSON metnidir.
     */
    fun parse(raw: Map<String, String>, title: String?, body: String?, androidNotificationId: Int = 0): KusNotification {
        val data = LinkedHashMap(raw.filterKeys { !isTransportKey(it) && !it.startsWith(Protocol.DATA_PREFIX) })
        raw[Protocol.DATA_CUSTOM]?.let { json ->
            try {
                val custom = JSONObject(json)
                for (key in custom.keys()) data[key] = custom.get(key).let { if (it is String) it else it.toString() }
            } catch (e: JSONException) {
                Logger.warn("Bildirimin data alanı okunamadı", e)
            }
        }
        return KusNotification(
            notificationId = raw[Protocol.DATA_NOTIFICATION_ID]?.ifEmpty { null },
            title = title ?: raw[Protocol.DATA_TITLE],
            body = body ?: raw[Protocol.DATA_BODY],
            url = raw[Protocol.DATA_URL]?.ifEmpty { null },
            imageUrl = raw[Protocol.DATA_IMAGE_URL]?.ifEmpty { null },
            data = data,
            androidNotificationId = androidNotificationId,
            rawPayload = raw,
        )
    }

    /**
     * Push'taki adres açılabilir mi. Etkinliği başka bir uygulama da sahte extras'la açabildiği için uygulamanın kendi
     * dosyalarına ve içerik sağlayıcılarına giden ya da başka intent taşıyan adresler açılmaz.
     */
    fun isOpenable(url: String): Boolean {
        val scheme = url.substringBefore(':', "").lowercase()
        return SCHEME.matches(scheme) && scheme !in BLOCKED_SCHEMES
    }

    private val SCHEME = Regex("[a-z][a-z0-9+.-]*")
    private val BLOCKED_SCHEMES = setOf("file", "content", "intent", "android-app", "android.resource", "javascript", "data", "jar")
}
