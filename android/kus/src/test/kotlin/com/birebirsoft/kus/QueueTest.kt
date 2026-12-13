package com.birebirsoft.kus

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Olay kuyruğu ve etiket deposunun gözle görülemeyen kuralları: yeniden deneme, ayırma, kalıcılık. */
class QueueTest {
    private class Harness(val storage: MemoryStorage = MemoryStorage(), var subscriptionId: String? = "7") {
        val requests = mutableListOf<JSONObject>()
        val statuses = ArrayDeque<Int>()
        val timers = mutableListOf<Pair<Long, () -> Unit>>()
        val queue = EventQueue(
            storage = storage,
            post = { body ->
                requests += body
                statuses.removeFirstOrNull() ?: 202
            },
            subscriptionId = { subscriptionId },
            canSend = { true },
            schedule = { delay, task -> timers += delay to task },
            log = {},
            random = { 1.0 },
        )

        fun sentIds() = requests.flatMap { r -> (0 until r.getJSONArray("events").length()).map { r.getJSONArray("events").getJSONObject(it).getString("notificationId") } }

        fun runTimer() = timers.removeAt(0).second()
    }

    @Test
    fun kayitBitinceGonderilirVeTekrarSayilmaz() {
        val h = Harness(subscriptionId = null)
        h.queue.add(Protocol.EVENT_CLICKED, "n1")
        h.queue.add(Protocol.EVENT_CLICKED, "n1")
        h.queue.add(Protocol.EVENT_DISPLAYED, null)
        assertEquals(0, h.requests.size)

        h.subscriptionId = "7"
        h.queue.flush()
        assertEquals(1, h.requests.size)
        assertEquals("7", h.requests[0].getJSONArray("events").getJSONObject(0).getString("subscriptionId"))
        assertEquals(listOf("n1"), h.sentIds())
    }

    @Test
    fun uygulamaKapansaDaOlayKaybolmaz() {
        val storage = MemoryStorage()
        Harness(storage, subscriptionId = null).queue.add(Protocol.EVENT_CLICKED, "n1")
        val restarted = Harness(storage)
        restarted.queue.add(Protocol.EVENT_CLICKED, "n1")
        restarted.queue.flush()
        assertEquals(listOf("n1"), restarted.sentIds())
    }

    @Test
    fun sunucuHatasindaArtanAraliklaDenenirSonraAtilir() {
        val h = Harness()
        repeat(EventQueue.ATTEMPTS) { h.statuses.addLast(503) }
        h.queue.add(Protocol.EVENT_CLICKED, "n1")
        val delays = mutableListOf<Long>()
        while (h.timers.isNotEmpty()) {
            delays += h.timers[0].first
            h.runTimer()
        }
        assertEquals(EventQueue.ATTEMPTS, h.requests.size)
        assertEquals(listOf(2_000L, 4_000L, 8_000L), delays.take(3))
        assertEquals(EventQueue.MAX_DELAY_MS, delays.last())
        assertEquals(0, h.queue.size)
    }

    @Test
    fun bulunamayanOlayPartiyiDusurmez() {
        val h = Harness(subscriptionId = null)
        h.queue.add(Protocol.EVENT_CLICKED, "n1")
        h.queue.add(Protocol.EVENT_CLICKED, "silinmis")
        h.queue.add(Protocol.EVENT_CLICKED, "n3")
        h.subscriptionId = "7"
        h.statuses.addAll(listOf(404, 202, 404, 202))
        h.queue.flush()
        // Parti 404 alınca tek tek denenir; yalnızca tutmayan atılır
        assertEquals(listOf("n1", "silinmis", "n3", "n1", "silinmis", "n3"), h.sentIds())
        assertEquals(0, h.queue.size)
    }

    @Test
    fun abonelikDurumuKurallari() {
        assertEquals(false, Registration.subscribed(permission = false, choice = true, permissionOffSent = false))
        assertEquals(false, Registration.subscribed(permission = true, choice = false, permissionOffSent = true))
        assertEquals(true, Registration.subscribed(permission = true, choice = null, permissionOffSent = true))
        // Karar yoksa alan gönderilmez: başka sistemden kapalı aktarılan cihaz kapalı kalır
        assertNull(Registration.subscribed(permission = true, choice = null, permissionOffSent = false))
        assertEquals("ab", Registration.truncated("ab\uD83D\uDE00", 3))
        assertEquals("abc", Registration.truncated("abc", 3))
    }

    @Test
    fun etiketlerParcaliGiderVeHatadaGeriKonur() {
        val storage = MemoryStorage()
        val tags = TagStore(storage) {}
        tags.add((1..Protocol.TAGS_PER_REQUEST + 1).associate { "k$it" to it })
        tags.add(mapOf("bos" to Any(), "" to "x", "uzun" to "x".repeat(Protocol.TAG_VALUE_MAX + 1)))
        val first = tags.take()!!
        assertEquals(Protocol.TAGS_PER_REQUEST, first.size)

        tags.remove(listOf("k1"))
        tags.restore(first)
        // Gönderilemeyen "k1" değeri, arada yapılan silmeyi ezmez
        assertEquals("", TagStore(storage) {}.take()!!["k1"])
        assertTrue("k1" !in tags.get())
        assertNull(tags.get()["bos"])
    }
}
