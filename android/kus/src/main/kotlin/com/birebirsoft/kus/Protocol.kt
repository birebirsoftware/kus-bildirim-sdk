package com.birebirsoft.kus

import java.net.URLEncoder

/**
 * Kuş sunucusuyla sözleşme: push verisine Kuş'un koyduğu alanlar, bildirilebilen olay türleri, sunucunun sınırları ve
 * adresler. Değerler protocol/contract.json ile aynı kalmalı; ProtocolTest karşılaştırır.
 */
internal object Protocol {
    const val DATA_NOTIFICATION_ID = "kus_nid"
    const val DATA_URL = "kus_url"
    const val DATA_IMAGE_URL = "kus_image"
    // SDK'yla kaydolan cihazın veri mesajı: bildirimi SDK gösterir
    const val DATA_TITLE = "kus_title"
    const val DATA_BODY = "kus_body"
    const val DATA_CHANNEL = "kus_channel"
    const val DATA_COLLAPSE = "kus_collapse"
    const val DATA_SOUND = "kus_sound"
    const val DATA_SMALL_ICON = "kus_small_icon"
    const val DATA_LARGE_ICON = "kus_large_icon"
    const val DATA_ACCENT_COLOR = "kus_accent_color"
    const val DATA_LED_COLOR = "kus_led_color"
    const val DATA_GROUP = "kus_group"
    const val DATA_CUSTOM = "kus_data"
    const val DATA_BUTTONS = "kus_buttons"
    const val DATA_BADGE_INCREMENT = "kus_badge_inc"
    /** Bütün Kuş anahtarları bu önekle başlar; müşterinin `data`'sına karışmaz. */
    const val DATA_PREFIX = "kus_"
    /** `kus_sound` bu değerse bildirim sessizdir. */
    const val SILENT_SOUND = "nil"

    /** contract.json `dataKeys` ile aynı. */
    val DATA_KEYS = mapOf(
        "notificationId" to DATA_NOTIFICATION_ID, "url" to DATA_URL, "imageUrl" to DATA_IMAGE_URL, "title" to DATA_TITLE,
        "body" to DATA_BODY, "androidChannelId" to DATA_CHANNEL, "collapseKey" to DATA_COLLAPSE, "androidSound" to DATA_SOUND,
        "smallIcon" to DATA_SMALL_ICON, "largeIcon" to DATA_LARGE_ICON, "accentColor" to DATA_ACCENT_COLOR,
        "ledColor" to DATA_LED_COLOR, "androidGroup" to DATA_GROUP, "data" to DATA_CUSTOM, "buttons" to DATA_BUTTONS,
        "badgeIncrement" to DATA_BADGE_INCREMENT,
    )

    const val EVENT_DISPLAYED = "displayed"
    const val EVENT_CLICKED = "clicked"
    const val EVENT_DISMISSED = "dismissed"
    val REPORTED_EVENT_TYPES = listOf(EVENT_DISPLAYED, EVENT_CLICKED, EVENT_DISMISSED)

    const val TAG_KEY_MAX = 128
    const val TAG_VALUE_MAX = 255
    const val TAGS_PER_REQUEST = 200
    const val EVENTS_PER_REQUEST = 100

    /** Cihaz kaydındaki alanların sunucu sınırları. Sınırı aşan tek bir alan kaydın tamamını 400 ile düşürür. */
    val SUBSCRIPTION_LIMITS = mapOf(
        "token" to 4096,
        "externalId" to 255,
        "externalIdAuth" to 64,
        "language" to 16,
        "country" to 2,
        "timezone" to 64,
        "appVersion" to 64,
        "osVersion" to 64,
        "deviceModel" to 128,
        "webKey" to 128,
        "sdk" to 64,
    )

    private fun appUrl(apiUrl: String, appId: String) =
        "${apiUrl.trimEnd('/')}/v1/apps/${URLEncoder.encode(appId, "UTF-8")}"

    fun subscriptionsUrl(apiUrl: String, appId: String) = "${appUrl(apiUrl, appId)}/subscriptions"

    fun eventsUrl(apiUrl: String, appId: String) = "${appUrl(apiUrl, appId)}/events"
}
