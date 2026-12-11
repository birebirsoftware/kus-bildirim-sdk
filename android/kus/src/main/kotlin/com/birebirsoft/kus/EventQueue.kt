package com.birebirsoft.kus

import org.json.JSONArray
import org.json.JSONObject
import kotlin.math.min
import kotlin.math.pow

/**
 * Bildirim olaylarının (görüntülendi, tıklandı, kapatıldı) kuyruğu. Olaylar kalıcı biriktirilir ve abonelik id'si
 * bilinince tek istekte gönderilir; ağ ve sunucu hatasında artan aralıklarla yeniden denenir. Bütün çağrılar tek bir
 * iş parçacığından (SDK'nın worker'ı) yapılır.
 */
internal class EventQueue(
    private val storage: Storage,
    /** Olayları gönderir ve HTTP durum kodunu döner; ağ hatasında fırlatır. */
    private val post: (JSONObject) -> Int,
    private val subscriptionId: () -> String?,
    /** Gönderim izni (consent) ve yapılandırma hazır mı. */
    private val canSend: () -> Boolean,
    private val schedule: (delayMs: Long, task: () -> Unit) -> Unit,
    private val log: (String) -> Unit,
    private val random: () -> Double = Math::random,
    /** Sunucu partideki aboneliği tanımıyor (410): olaylar atılır, cihaz yeniden kaydolmalı. */
    private val onUnknownSubscription: () -> Unit = {},
) {
    private class Event(val notificationId: String, val type: String)

    private val pending = ArrayDeque<Event>()
    /** Aynı (bildirim, tür) bir kez kuyruğa girer. Sunucu da tekrarı saymaz; bu yalnızca trafiği azaltır. */
    private val seen = LinkedHashSet<String>()
    /** Art arda başarısız gönderimler: bekleme süresini büyütür. */
    private var failures = 0
    /** Bunların sunucu hatası olanları: olay yalnızca bunlar ATTEMPTS'e ulaşınca atılır, ağ yokken hiç atılmaz. */
    private var serverFailures = 0
    private var waitingRetry = false
    /** 404 alan partinin olayları tek tek gönderilirken kalan olay sayısı. */
    private var isolate = 0

    init {
        try {
            storage.get(Keys.EVENTS)?.let { json ->
                val array = JSONArray(json)
                for (i in 0 until array.length()) {
                    val item = array.getJSONObject(i)
                    pending.addLast(Event(item.getString("notificationId"), item.getString("type")))
                }
            }
            storage.get(Keys.EVENTS_SEEN)?.let { json -> JSONArray(json).let { a -> for (i in 0 until a.length()) seen.add(a.getString(i)) } }
        } catch (e: Exception) {
            log("Kayıtlı olaylar okunamadı; sıfırlandı")
        }
    }

    /** Bekleyen olayları yazar; görülenler listesi yalnızca `enqueue`'da değişir ve orada yazılır. */
    private fun save() {
        val events = JSONArray()
        pending.forEach { events.put(JSONObject().put("notificationId", it.notificationId).put("type", it.type)) }
        storage.put(Keys.EVENTS, events.toString())
    }

    private fun trim() {
        val overflow = pending.size - CAPACITY
        if (overflow > 0) {
            repeat(overflow) { pending.removeFirst() }
            log("Olay kuyruğu dolu; en eski $overflow olay atıldı")
        }
    }

    /** Olayı kuyruğa ekler ve göndermeyi dener. */
    fun add(type: String, notificationId: String?) {
        enqueue(type, notificationId)
        flush()
    }

    /** Olayı yalnızca kalıcı kuyruğa ekler. Kuş dışından gelen (notificationId'siz) bildirim yok sayılır. */
    fun enqueue(type: String, notificationId: String?) {
        if (notificationId.isNullOrEmpty()) return
        if (!seen.add("$notificationId:$type")) return
        if (seen.size > REMEMBERED) seen.remove(seen.first())
        pending.addLast(Event(notificationId, type))
        trim()
        save()
        storage.put(Keys.EVENTS_SEEN, JSONArray(seen).toString())
    }

    val size get() = pending.size

    /** Bekleyen olayları gönderir; abonelik id'si yoksa kayıttan sonra yeniden çağrılır. */
    fun flush() {
        while (pending.isNotEmpty() && !waitingRetry) {
            val subscription = subscriptionId() ?: return
            if (!canSend()) return
            val batch = List(min(if (isolate > 0) 1 else Protocol.EVENTS_PER_REQUEST, pending.size)) { pending.removeFirst() }
            val body = JSONObject().put(
                "events",
                JSONArray(batch.map {
                    JSONObject().put("notificationId", it.notificationId).put("subscriptionId", subscription).put("type", it.type)
                }),
            )
            val outcome = try {
                val status = post(body)
                if (status == 410) onUnknownSubscription()
                outcomeOf(status, batch.size).also { if (it == Outcome.REJECTED) log("Olaylar reddedildi: HTTP $status") }
            } catch (e: Exception) {
                log("Olaylar gönderilemedi: ${e.message}")
                Outcome.OFFLINE
            }

            when (outcome) {
                Outcome.SPLIT -> {
                    batch.asReversed().forEach { pending.addFirst(it) }
                    isolate = batch.size
                    continue
                }
                // Ağ yokken olay atılmaz (kuyruk zaten CAPACITY ile sınırlı); yalnızca sunucu hataları sayılır
                Outcome.OFFLINE -> return retryLater(batch)
                Outcome.RETRY -> {
                    if (++serverFailures < ATTEMPTS) return retryLater(batch)
                    log("${batch.size} olay $serverFailures denemede gönderilemedi; atıldı")
                }
                else -> Unit
            }
            failures = 0
            serverFailures = 0
            if (isolate > 0) isolate--
            save()
        }
    }

    private fun retryLater(batch: List<Event>) {
        batch.asReversed().forEach { pending.addFirst(it) }
        trim()
        save()
        failures++
        scheduleRetry()
    }

    private fun scheduleRetry() {
        val delay = backoffMs(failures, random())
        waitingRetry = true
        schedule(delay) {
            waitingRetry = false
            flush()
        }
    }

    private enum class Outcome { SENT, REJECTED, SPLIT, RETRY, OFFLINE }

    private fun outcomeOf(status: Int, size: Int) = when {
        status in 200..299 -> Outcome.SENT
        // Sunucu partideki hangi olayın tutmadığını söylemez; olaylar tek tek denenip yalnızca tutmayan atılır
        status == 404 && size > 1 -> Outcome.SPLIT
        status == 408 || status == 429 || status >= 500 -> Outcome.RETRY
        // Geçersiz anahtar, askıdaki organizasyon, bozuk gövde, silinmiş bildirim: tekrar denemek sonucu değiştirmez
        else -> Outcome.REJECTED
    }

    companion object {
        /** Artan bekleme: 2, 4, 8... sn, en çok MAX_DELAY_MS. Aynı anda kopan cihazlar sunucuya aynı anda dönmesin. */
        fun backoffMs(failures: Int, random: Double): Long =
            (min(BASE_DELAY_MS * 2.0.pow(failures - 1), MAX_DELAY_MS.toDouble()) * (0.5 + random / 2)).toLong()

        const val CAPACITY = 100
        const val REMEMBERED = 200
        /** İlk denemeyle birlikte; aralıklar 2 sn'den 5 dk'ya iki katına çıkar (toplam ~13 dk), sonra olaylar atılır. */
        const val ATTEMPTS = 10
        const val BASE_DELAY_MS = 2_000L
        const val MAX_DELAY_MS = 5 * 60_000L
    }
}
