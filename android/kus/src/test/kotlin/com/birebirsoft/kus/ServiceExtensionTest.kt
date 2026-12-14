package com.birebirsoft.kus

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Bildirim kancası (OneSignal `INotificationServiceExtension` karşılığı): göster/gösterme kararı ve hatalı kanca. */
class ServiceExtensionTest {
    private val notification = KusNotification(
        notificationId = "n1",
        title = "Sipariş",
        body = "Yolda",
        url = null,
        imageUrl = null,
        data = mapOf("live_notification" to "{\"event\":\"update\"}"),
        androidNotificationId = 0,
        rawPayload = emptyMap(),
    )
    private fun event() = KusNotificationReceivedEvent({ error("testte Context yok") }, notification)

    @Test
    fun kancaYoksaBildirimGosterilir() {
        assertTrue(ServiceExtension.run(null, event()))
    }

    @Test
    fun preventDefaultGosterimiDurdurur() {
        var seen: KusNotification? = null
        val shown = ServiceExtension.run({ event ->
            seen = event.notification
            event.preventDefault()
        }, event())
        assertFalse(shown)
        assertEquals("{\"event\":\"update\"}", seen?.data?.get("live_notification"))
    }

    @Test
    fun kancaHataVerirseBildirimGosterilir() {
        assertTrue(ServiceExtension.run({ error("müşteri kodu çöktü") }, event()))
    }

    @Test
    fun gecersizSinifAdiNullDoner() {
        val loader = javaClass.classLoader!!
        assertNull(ServiceExtension.load("yok.Sinif", loader))
        assertNull(ServiceExtension.load(String::class.java.name, loader))
        assertNull(ServiceExtension.load(null, loader))
        assertTrue(ServiceExtension.load(OrnekKanca::class.java.name, loader) is OrnekKanca)
    }
}

class OrnekKanca : KusNotificationServiceExtension {
    override fun onNotificationReceived(event: KusNotificationReceivedEvent) = event.preventDefault()
}
