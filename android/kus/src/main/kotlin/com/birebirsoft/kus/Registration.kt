package com.birebirsoft.kus

import org.json.JSONObject

/** Cihaz kaydının kuralları. iOS'taki Registration ile aynı; Android'e bağlı değildir. */
internal object Registration {
    /** Kayıtta gönderilen SDK sürümü. Sunucu bunu görünce Android'e veri mesajı gönderir; bildirimi SDK gösterir. */
    const val SDK = "kus-android/0.1.1"

    /** İzin varsa: kullanıcının kararı, karar yoksa sunucudaki durum, o da yoksa açık. */
    fun optedIn(permission: Boolean, choice: Boolean?, serverSubscribed: Boolean?) = permission && (choice ?: serverSubscribed ?: true)

    /**
     * Sunucuya gidecek `subscribed`: izin yoksa false; karar verildiyse karar; izin kalkıp geri geldiyse true. Hiçbiri
     * değilse null (alan gönderilmez): sunucu cihazın son durumunu korur, OneSignal'de kapatılıp aktarılan cihaz kapalı kalır.
     */
    fun subscribed(permission: Boolean, choice: Boolean?, permissionOffSent: Boolean): Boolean? = when {
        !permission -> false
        choice != null -> choice
        permissionOffSent -> true
        else -> null
    }

    fun body(
        storage: Storage,
        platform: String,
        token: String,
        subscribed: Boolean?,
        tags: Map<String, String>?,
        device: Map<String, String?>,
    ): JSONObject {
        val body = JSONObject().put("platform", platform).put("token", token)
        if (storage.getBoolean(Keys.EXTERNAL_ID_SET) == true) {
            val externalId = storage.get(Keys.EXTERNAL_ID)
            body.put("externalId", externalId ?: JSONObject.NULL)
            if (externalId != null) storage.get(Keys.EXTERNAL_ID_AUTH)?.let { body.put("externalIdAuth", it) }
        }
        for ((key, value) in device) {
            val limit = Protocol.SUBSCRIPTION_LIMITS[key]
            if (value != null && limit != null) body.put(key, truncated(value, limit))
        }
        tags?.let { body.put("tags", JSONObject(it as Map<*, *>)) }
        subscribed?.let { body.put("subscribed", it) }
        return body
    }

    /** Aynı gövde bu süre içinde tekrar gönderilmez; süre dolunca kayıt cihazın hâlâ kullanıldığını sunucuya bildirir. */
    const val REFRESH_MS = 24 * 60 * 60 * 1000L

    fun stamp(signature: String, now: Long) = "$now|$signature"

    /** `stamp`la saklanan son kayıt aynı gövdeyle ve `REFRESH_MS` içinde mi. */
    fun isRecent(signature: String, stamp: String?, now: Long): Boolean {
        val at = stamp?.substringBefore('|')?.toLongOrNull() ?: return false
        return stamp.substringAfter('|') == signature && now - at in 0 until REFRESH_MS
    }

    /** Sunucu uzunluğu UTF-16 birimiyle ölçer (JavaScript); emoji gibi çift birimli karakter bölünmez. */
    fun truncated(value: String, limit: Int): String {
        if (value.length <= limit) return value
        val end = if (Character.isHighSurrogate(value[limit - 1])) limit - 1 else limit
        return value.substring(0, end)
    }
}
