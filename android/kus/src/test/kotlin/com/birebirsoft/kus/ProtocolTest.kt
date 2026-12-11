package com.birebirsoft.kus

import java.io.File
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Test

class ProtocolTest {
    private val contract = JSONObject(File(System.getProperty("kus.contract")!!).readText())

    @Test
    fun pushVerisindekiKusAlanlari() {
        val keys = contract.getJSONObject("dataKeys")
        assertEquals(keys.getString("notificationId"), Protocol.DATA_NOTIFICATION_ID)
        assertEquals(keys.getString("url"), Protocol.DATA_URL)
        assertEquals(keys.getString("imageUrl"), Protocol.DATA_IMAGE_URL)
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
    }
}
