package com.birebirsoft.kus

import java.io.File
import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Sabitler ve push verisi okuması protocol/contract.json ile aynı mı. */
class ProtocolTest {
    /** JSON'u sırası önemsiz karşılaştırılabilir sözlük ve listelere çevirir. */
    private fun plain(value: Any?): Any? = when (value) {
        is JSONObject -> value.keys().asSequence().associateWith { plain(value.get(it)) }
        is JSONArray -> (0 until value.length()).map { plain(value.get(it)) }
        JSONObject.NULL -> null
        else -> value
    }

    private val contract = JSONObject(File(System.getProperty("kus.contract")!!).readText())

    @Test
    fun pushVerisindekiKusAlanlari() {
        val keys = contract.getJSONObject("dataKeys")
        assertEquals(keys.keys().asSequence().associateWith { keys.getString(it) }, Protocol.DATA_KEYS)
        assertEquals(contract.getString("silentSound"), Protocol.SILENT_SOUND)
        assertTrue(Protocol.DATA_KEYS.values.all { it.startsWith(Protocol.DATA_PREFIX) })
    }

    @Test
    fun veriMesajiAyniBildirimeDoner() {
        val example = contract.getJSONObject("nativeDataExample")
        val message = example.getJSONObject("message")
        val androidData = example.getJSONObject("androidData")
        val raw = androidData.keys().asSequence().associateWith { androidData.getString(it) }

        val notification = Payload.parse(raw, title = null, body = null)

        assertEquals(message.getString("notificationId"), notification.notificationId)
        assertEquals(message.getString("title"), notification.title)
        assertEquals(message.getString("body"), notification.body)
        assertEquals(message.getString("url"), notification.url)
        // Müşterinin data'sı kus_data'dan, eski biçimdeki gibi metin olarak; Kuş alanları karışmaz
        assertEquals(mapOf("siparis" to "42", "adet" to "3", "ozel" to "{\"renk\":\"mavi\"}"), notification.data)
    }

    @Test
    fun olayTurleri() {
        val types = contract.getJSONArray("reportedEventTypes")
        assertEquals((0 until types.length()).map { types.getString(it) }, Protocol.REPORTED_EVENT_TYPES)
    }

    @Test
    fun sinirlar() {
        val limits = contract.getJSONObject("limits")
        val tags = limits.getJSONObject("tags")
        assertEquals(tags.getInt("key"), Protocol.TAG_KEY_MAX)
        assertEquals(tags.getInt("value"), Protocol.TAG_VALUE_MAX)
        assertEquals(tags.getInt("perRequest"), Protocol.TAGS_PER_REQUEST)
        assertEquals(limits.getInt("eventsPerRequest"), Protocol.EVENTS_PER_REQUEST)
        val subscription = limits.getJSONObject("subscription")
        assertEquals(subscription.keys().asSequence().associateWith { subscription.getInt(it) }, Protocol.SUBSCRIPTION_LIMITS)
    }

    @Test
    fun sunucununYazdigiVeriAyniBildirimeDoner() {
        val example = contract.getJSONObject("pushDataExample")
        val message = example.getJSONObject("message")
        val androidData = example.getJSONObject("androidData")
        // Sistemin açtığı etkinliğin extras'ında FCM kendi alanlarını da taşır; müşterinin verisine karışmamalı
        val raw = androidData.keys().asSequence().associateWith { androidData.getString(it) } +
            mapOf("google.message_id" to "0:1", "from" to "123", "collapse_key" to "com.ornek")

        val notification = Payload.parse(raw, title = "T", body = null)

        assertEquals(message.getString("notificationId"), notification.notificationId)
        assertEquals(message.getString("url"), notification.url)
        assertEquals(message.getString("imageUrl"), notification.imageUrl)
        assertEquals(mapOf("siparis" to "42", "adet" to "3", "ozel" to "{\"renk\":\"mavi\"}"), notification.data)
        assertEquals("T", notification.title)
        assertNull(notification.body)
    }

    @Test
    fun kusDisiBildirimdeIdYok() {
        val notification = Payload.parse(mapOf("a" to "1"), title = null, body = null)
        assertNull(notification.notificationId)
        assertEquals(mapOf("a" to "1"), notification.data)
    }

    @Test
    fun kayitGovdesiOrnekleAyni() {
        val example = contract.getJSONObject("registrationExample").getJSONObject("android")
        val storage = MemoryStorage()
        storage.putBoolean(Keys.EXTERNAL_ID_SET, true)
        storage.put(Keys.EXTERNAL_ID, example.getString("externalId"))
        storage.put(Keys.EXTERNAL_ID_AUTH, example.getString("externalIdAuth"))
        val device = listOf("language", "timezone", "appVersion", "osVersion", "deviceModel", "sdk").associateWith { example.getString(it) }
        val tags = example.getJSONObject("tags").let { t -> t.keys().asSequence().associateWith { t.getString(it) } }

        val body = Registration.body(storage, "android", example.getString("token"), subscribed = true, tags = tags, device = device)

        assertEquals(plain(example), plain(body))
    }

    @Test
    fun olayGovdesiOrnekleAyni() {
        val example = contract.getJSONObject("eventsExample")
        val event = example.getJSONArray("events").getJSONObject(0)
        var sent: JSONObject? = null
        val queue = EventQueue(MemoryStorage(), { sent = it; 202 }, { event.getString("subscriptionId") }, { true }, { _, _ -> }, {})
        queue.add(event.getString("type"), event.getString("notificationId"))
        assertEquals(plain(example), plain(sent!!))
    }

    @Test
    fun adresler() {
        assertEquals("https://push.ornek.com/v1/apps/a%2Fb/subscriptions", Protocol.subscriptionsUrl("https://push.ornek.com/", "a/b"))
        assertEquals("https://push.ornek.com/v1/apps/app/events", Protocol.eventsUrl("https://push.ornek.com", "app"))
    }
}
