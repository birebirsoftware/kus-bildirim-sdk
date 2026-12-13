package com.birebirsoft.kus

import android.content.Context

/** SDK'nın kalıcı durumu. Testler bellekte bir sözlükle değiştirir. */
internal interface Storage {
    fun get(key: String): String?

    /** null anahtarı siler. */
    fun put(key: String, value: String?)

    fun getBoolean(key: String): Boolean? = get(key)?.toBooleanStrictOrNull()

    fun putBoolean(key: String, value: Boolean?) = put(key, value?.toString())
}

internal class PrefsStorage(context: Context) : Storage {
    private val prefs = context.getSharedPreferences("com.birebirsoft.kus", Context.MODE_PRIVATE)

    override fun get(key: String): String? = prefs.getString(key, null)

    override fun put(key: String, value: String?) {
        prefs.edit().apply { if (value == null) remove(key) else putString(key, value) }.apply()
    }
}

/** Anahtarlar tek yerde: biri yeniden adlandırılırsa eski kurulumların durumu kaybolur. */
internal object Keys {
    const val APP_ID = "app_id"
    const val PUBLIC_KEY = "public_key"
    const val API_URL = "api_url"
    const val CONSENT_REQUIRED = "consent_required"
    const val CONSENT_GIVEN = "consent_given"
    const val TOKEN = "token"
    const val SUBSCRIPTION_ID = "subscription_id"
    /** login/logout bu kurulumda hiç çağrılmadıysa yok: sunucudaki bağ (ör. başka sistemden aktarılan) korunur. */
    const val EXTERNAL_ID_SET = "external_id_set"
    const val EXTERNAL_ID = "external_id"
    const val EXTERNAL_ID_AUTH = "external_id_auth"
    const val LANGUAGE = "language"
    /** optIn/optOut kararı; hiç verilmediyse yok ve sunucu cihazın son durumunu korur. */
    const val SUBSCRIBED_CHOICE = "subscribed_choice"
    /** Son kayıt yanıtındaki `subscribed`: karar verilmediyse optedIn bunu gösterir (ör. başka sistemde kapatılıp aktarılmış cihaz). */
    const val SERVER_SUBSCRIBED = "server_subscribed"
    /** İzin kalkınca sunucuya `subscribed: false` gönderildi; izin dönünce `true` gönderilir. */
    const val PERMISSION_OFF_SENT = "permission_off_sent"
    const val PERMISSION = "permission"
    const val PERMISSION_ASKED = "permission_asked"
    const val SUBSCRIPTION_STATE = "subscription_state"
    const val TAGS = "tags"
    const val TAGS_PENDING = "tags_pending"
    const val EVENTS = "events"
    const val EVENTS_SEEN = "events_seen"
    const val HANDLED_MESSAGES = "handled_messages"
    /** Son başarılı etiketsiz kaydın gövdesi ve zamanı: değişmeyen kayıt her açılışta tekrar gönderilmez. */
    const val LAST_REGISTRATION = "last_registration"
}
