package com.birebirsoft.kus

/**
 * Kuş sunucusuyla sözleşme: push verisine Kuş'un koyduğu alanlar, bildirilebilen olay türleri ve sunucunun sınırları.
 * Değerler protocol/contract.json ile aynı kalmalı; ProtocolTest karşılaştırır.
 */
internal object Protocol {
    const val DATA_NOTIFICATION_ID = "kus_nid"
    const val DATA_URL = "kus_url"
    const val DATA_IMAGE_URL = "kus_image"

    val REPORTED_EVENT_TYPES = listOf("displayed", "clicked", "dismissed")

    const val TAG_KEY_MAX = 128
    const val TAG_VALUE_MAX = 255
    const val TAGS_PER_REQUEST = 200
    const val EVENTS_PER_REQUEST = 100
}
