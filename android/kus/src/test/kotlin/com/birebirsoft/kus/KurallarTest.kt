package com.birebirsoft.kus

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.IOException

/** Denetimde bulunan hataların kuralları: tekrarlanan kayıt, adres güvenliği, sayı etiketleri, ağsız olaylar, ön plan kararı. */
class KurallarTest {
    @Test
    fun ayniKayitBirGunIcindeTekrarGitmez() {
        val stamp = Registration.stamp("{\"a\":1}", now = 1_000)
        assertTrue(Registration.isRecent("{\"a\":1}", stamp, now = 1_000 + Registration.REFRESH_MS - 1))
        assertFalse(Registration.isRecent("{\"a\":1}", stamp, now = 1_000 + Registration.REFRESH_MS))
        assertFalse(Registration.isRecent("{\"a\":2}", stamp, now = 2_000))
        // Saat geri alındıysa da yeniden gönderilir
        assertFalse(Registration.isRecent("{\"a\":1}", stamp, now = 500))
        assertFalse(Registration.isRecent("{\"a\":1}", null, now = 1_000))
    }

    @Test
    fun yalnizcaGuvenliAdreslerAcilir() {
        for (url in listOf("https://ornek.com/a", "http://ornek.com", "ornek://siparis/42", "tel:+905551112233")) {
            assertTrue(url, Payload.isOpenable(url))
        }
        for (url in listOf("file:///data/data/x/db", "content://x.provider/a", "intent://#Intent;end", "android.resource://x/raw/a", "JavaScript:alert(1)", "/yol", "")) {
            assertFalse(url, Payload.isOpenable(url))
        }
    }

    @Test
    fun tamSayiOlanDoubleEtiketNoktasizGider() {
        val tags = TagStore(MemoryStorage()) {}
        tags.add(mapOf("seviye" to 3.0, "oran" to 2.5, "adet" to 7, "aktif" to true))
        assertEquals(mapOf("seviye" to "3", "oran" to "2.5", "adet" to "7", "aktif" to "true"), tags.get())
    }

    @Test
    fun kayitYanitiEtiketleriVeDurumuEsitler() {
        val tags = TagStore(MemoryStorage()) {}
        tags.add(mapOf("a" to "1"))
        tags.take()
        // Gönderilmemiş değişiklikler sunucunun halinin üstüne uygulanır
        tags.add(mapOf("b" to "yeni", "eski" to ""))
        tags.sync(mapOf("a" to "1", "b" to "2", "eski" to "x", "aktarilan" to "y"))
        assertEquals(mapOf("a" to "1", "b" to "yeni", "aktarilan" to "y"), tags.get())

        assertEquals(false, Registration.optedIn(permission = true, choice = null, serverSubscribed = false))
        assertEquals(true, Registration.optedIn(permission = true, choice = true, serverSubscribed = false))
        assertEquals(true, Registration.optedIn(permission = true, choice = null, serverSubscribed = null))
        assertEquals(false, Registration.optedIn(permission = false, choice = true, serverSubscribed = true))
    }

    @Test
    fun aboneligiTanimayanSunucuYenidenKaydettirir() {
        var reRegister = 0
        val queue = EventQueue(MemoryStorage(), { 410 }, { "7" }, { true }, { _, _ -> }, {}, onUnknownSubscription = { reRegister++ })
        queue.add(Protocol.EVENT_DISPLAYED, "n1")
        assertEquals(1, reRegister)
        assertEquals(0, queue.size)
    }

    @Test
    fun agYokkenOlayAtilmaz() {
        val timers = mutableListOf<() -> Unit>()
        var online = false
        val sent = mutableListOf<JSONObject>()
        val statuses = ArrayDeque(listOf(503))
        val queue = EventQueue(
            storage = MemoryStorage(),
            post = { body -> if (!online) throw IOException("ağ yok"); statuses.removeFirstOrNull() ?: run { sent += body; 202 } },
            subscriptionId = { "7" },
            canSend = { true },
            schedule = { _, task -> timers += task },
            log = {},
            random = { 1.0 },
        )
        queue.add(Protocol.EVENT_CLICKED, "n1")
        repeat(EventQueue.ATTEMPTS * 2) { timers.removeAt(0)() }
        assertEquals(1, queue.size)
        online = true
        // Uzun kesintiden sonraki ilk sunucu hatası olayı atmaz
        timers.removeAt(0)()
        assertEquals(1, queue.size)
        timers.removeAt(0)()
        assertEquals(1, sent.size)
        assertEquals(0, queue.size)
    }

    @Test
    fun onPlanKarariBirKezUygulanir() {
        val notification = Payload.parse(mapOf(Protocol.DATA_NOTIFICATION_ID to "n1"), title = "t", body = null)
        var shown = 0

        KusForegroundEvent(notification) { shown++ }.apply { afterListeners(); display() }
        assertEquals("engellenmeyen bildirim bir kez gösterilir", 1, shown)

        KusForegroundEvent(notification) { shown++ }.apply { preventDefault(); afterListeners(); display(); display() }
        assertEquals("engellenip sonradan gösterilen bir kez", 2, shown)

        KusForegroundEvent(notification) { shown++ }.apply { preventDefault(); afterListeners(); expire(); display() }
        assertEquals("süresi geçen gösterilmez", 2, shown)
    }
}
