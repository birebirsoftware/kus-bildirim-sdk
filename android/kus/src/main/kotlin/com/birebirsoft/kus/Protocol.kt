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
    )

    private fun appUrl(apiUrl: String, appId: String) =
        "${apiUrl.trimEnd('/')}/v1/apps/${URLEncoder.encode(appId, "UTF-8")}"

    fun subscriptionsUrl(apiUrl: String, appId: String) = "${appUrl(apiUrl, appId)}/subscriptions"

    fun eventsUrl(apiUrl: String, appId: String) = "${appUrl(apiUrl, appId)}/events"
}
