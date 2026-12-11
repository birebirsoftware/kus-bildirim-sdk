package com.birebirsoft.kus

import java.net.HttpURLConnection
import java.net.URL
import org.json.JSONObject

internal class HttpResult(val status: Int, val body: String)

/** Kuş API'sine JSON gönderir. Ağ hatasında IOException fırlatır; HTTP hataları sonuçta döner. */
internal fun postJson(url: String, publicKey: String, body: JSONObject): HttpResult {
    val connection = URL(url).openConnection() as HttpURLConnection
    try {
        connection.requestMethod = "POST"
        // Yanıt gelmeyen istek worker'ı kilitlemesin
        connection.connectTimeout = 15_000
        connection.readTimeout = 15_000
        connection.doOutput = true
        connection.setRequestProperty("authorization", "Bearer $publicKey")
        connection.setRequestProperty("content-type", "application/json")
        connection.outputStream.use { it.write(body.toString().toByteArray(Charsets.UTF_8)) }
        val status = connection.responseCode
        val stream = if (status >= 400) connection.errorStream else connection.inputStream
        val text = stream?.bufferedReader(Charsets.UTF_8)?.use { it.readText() }.orEmpty()
        return HttpResult(status, text)
    } finally {
        connection.disconnect()
    }
}
