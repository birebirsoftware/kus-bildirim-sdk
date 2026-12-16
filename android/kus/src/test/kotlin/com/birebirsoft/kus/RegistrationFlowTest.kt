package com.birebirsoft.kus

import android.content.ContextWrapper
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import java.io.InputStream
import java.net.InetAddress
import java.net.ServerSocket
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import kotlin.concurrent.thread
import org.json.JSONObject
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** Çıkış her durumda sunucuya gitmeli: yoksa cihaz çıkış yapan kullanıcının bildirimlerini alır. iOS'taki RegistrationFlowTests ile aynı. */
class RegistrationFlowTest {
    /** Sunucu taklidi: kayıtları alır. `loseResponse` doğruysa kaydı işler ama yanıt vermeden bağlantıyı kapatır. */
    private class FakeServer : AutoCloseable {
        private val socket = ServerSocket(0, 50, InetAddress.getLoopbackAddress())
        val url = "http://127.0.0.1:${socket.localPort}"
        val requests = CopyOnWriteArrayList<JSONObject>()

        @Volatile
        var loseResponse: (JSONObject) -> Boolean = { false }

        @Volatile
        var beforeResponse: (JSONObject) -> Unit = {}

        init {
            thread(isDaemon = true) {
                while (!socket.isClosed) {
                    val client = runCatching { socket.accept() }.getOrNull() ?: break
                    client.use {
                        val body = JSONObject(readBody(it.getInputStream()))
                        requests += body
                        beforeResponse(body)
                        if (loseResponse(body)) return@use
                        val json = """{"id":"1","subscribed":true,"tags":{}}"""
                        it.getOutputStream().write("HTTP/1.1 200 OK\r\nContent-Length: ${json.length}\r\nConnection: close\r\n\r\n$json".toByteArray())
                    }
                }
            }
        }

        private fun readBody(input: InputStream): String {
            val header = StringBuilder()
            while (!header.endsWith("\r\n\r\n")) header.append(input.read().toChar())
            val length = Regex("content-length: (\\d+)", RegexOption.IGNORE_CASE).find(header)!!.groupValues[1].toInt()
            val bytes = ByteArray(length)
            var read = 0
            while (read < length) read += input.read(bytes, read, length - read)
            return String(bytes)
        }

        /** Son kaydın bağladığı kullanıcı; çıkış kaydında null. */
        fun user(): String? = requests.lastOrNull()?.let { if (it.isNull("externalId")) null else it.getString("externalId") }

        fun waitFor(what: String, condition: () -> Boolean) {
            val end = System.nanoTime() + TimeUnit.SECONDS.toNanos(5)
            while (!condition()) {
                assertTrue("$what sunucuya gelmedi; gelenler: $requests", System.nanoTime() < end)
                Thread.sleep(5)
            }
        }

        override fun close() = socket.close()
    }

    private class FakeContext : ContextWrapper(null) {
        override fun getApplicationContext() = this
        override fun getApplicationInfo() = ApplicationInfo()
        override fun getPackageName() = "com.ornek"
        override fun getSystemService(name: String): Any? = null
        override fun getPackageManager(): PackageManager = throw PackageManager.NameNotFoundException()
    }

    private val server = FakeServer()
    private val core = Core(
        FakeContext(),
        MemoryStorage().apply {
            put(Keys.APP_ID, "app")
            put(Keys.PUBLIC_KEY, "pk")
            put(Keys.API_URL, server.url)
            put(Keys.TOKEN, "t")
        },
    )

    @After
    fun kapat() = server.close()

    private fun cikisYap(requestCount: Int) {
        core.logout()
        server.waitFor("Çıkış") { server.requests.size >= requestCount && server.user() == null }
    }

    @Test
    fun yanitiKaybolanGiristenSonraCikisGonderilir() {
        cikisYap(requestCount = 1)
        server.loseResponse = { it.optString("externalId") == "musteri-1" }
        core.login("musteri-1", null)
        server.waitFor("Giriş") { server.user() == "musteri-1" }
        cikisYap(requestCount = 3)
    }

    @Test
    fun etiketlerleBirlesenGiristenSonraCikisGonderilir() {
        cikisYap(requestCount = 1)
        // Önceki kayıt yanıt beklerken gelen login ve etiketler tek kayıtta birleşir
        val release = CountDownLatch(1)
        server.beforeResponse = { release.await(5, TimeUnit.SECONDS) }
        core.setLanguage("tr")
        server.waitFor("Dil") { server.requests.size == 2 }
        core.login("musteri-1", null)
        core.addTags(mapOf("sehir" to "ankara"))
        release.countDown()
        server.waitFor("Giriş") { server.user() == "musteri-1" }
        assertEquals("ankara", server.requests[2].getJSONObject("tags").getString("sehir"))
        cikisYap(requestCount = 4)
    }
}
