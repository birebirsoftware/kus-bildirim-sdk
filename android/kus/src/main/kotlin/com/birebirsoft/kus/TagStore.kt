package com.birebirsoft.kus

import org.json.JSONObject

/**
 * Cihaz etiketleri (OneSignal addTags/removeTags). Sunucu gelen etiketleri var olanlarla birleştirdiği için yalnızca
 * değişiklikler gönderilir; boş metin o anahtarı siler. Bilinen etiketler ve gönderilmemiş değişiklikler kalıcıdır.
 * `get()` son kayıt yanıtındaki sunucu etiketlerini ve henüz gitmemiş değişiklikleri gösterir.
 */
internal class TagStore(private val storage: Storage, private val log: (String) -> Unit) {
    private val tags = load(Keys.TAGS)
    /** Henüz sunucuya gitmemiş değişiklikler; "" silme demektir. */
    private val pending = load(Keys.TAGS_PENDING)

    private fun load(key: String): LinkedHashMap<String, String> {
        val map = LinkedHashMap<String, String>()
        try {
            storage.get(key)?.let { json -> JSONObject(json).let { o -> o.keys().forEach { map[it] = o.getString(it) } } }
        } catch (e: Exception) {
            log("Kayıtlı etiketler okunamadı; sıfırlandı")
        }
        return map
    }

    private fun save() {
        storage.put(Keys.TAGS, JSONObject(tags as Map<*, *>).toString())
        savePending()
    }

    private fun savePending() = storage.put(Keys.TAGS_PENDING, JSONObject(pending as Map<*, *>).toString())

    private fun change(key: String, value: String) {
        if (key.isEmpty() || key.length > Protocol.TAG_KEY_MAX) {
            log("Geçersiz etiket anahtarı atlandı (1-${Protocol.TAG_KEY_MAX} karakter olmalı): ${key.take(40)}")
            return
        }
        if (value.length > Protocol.TAG_VALUE_MAX) {
            log("\"$key\" etiketinin değeri ${Protocol.TAG_VALUE_MAX} karakterden uzun; atlandı")
            return
        }
        if (value.isEmpty()) tags.remove(key) else tags[key] = value
        pending[key] = value
    }

    /** Ekler veya günceller; boş metin anahtarı siler. Sayı ve mantıksal değerler metne çevrilir. */
    @Synchronized
    fun add(values: Map<String, Any?>) {
        for ((key, value) in values) {
            when (value) {
                is String -> change(key, value)
                // React Native her sayıyı Double verir: 3.0 sunucuda "3" ile eşleşsin
                is Double, is Float -> change(key, value.toDouble().let { if (it % 1.0 == 0.0 && Math.abs(it) < 1e15) it.toLong().toString() else it.toString() })
                is Number, is Boolean -> change(key, value.toString())
                else -> log("\"$key\" etiketinin değeri metin, sayı veya mantıksal değer olmalı; atlandı")
            }
        }
        save()
    }

    @Synchronized
    fun remove(keys: Collection<String>) {
        keys.forEach { change(it, "") }
        save()
    }

    @Synchronized
    fun get(): Map<String, String> = LinkedHashMap(tags)

    /** Sunucuya gidecek değişiklikler; bir isteğe sığmayanlar sonraki kayda kalır. */
    @Synchronized
    fun take(): Map<String, String>? {
        if (pending.isEmpty()) return null
        val batch = LinkedHashMap<String, String>()
        val iterator = pending.entries.iterator()
        while (iterator.hasNext() && batch.size < Protocol.TAGS_PER_REQUEST) {
            val (key, value) = iterator.next()
            batch[key] = value
            iterator.remove()
        }
        savePending()
        return batch
    }

    /** Gönderilemeyen değişiklikleri geri koyar; arada yapılmış daha yeni değişiklikler korunur. */
    @Synchronized
    fun restore(sent: Map<String, String>) {
        for ((key, value) in sent) if (key !in pending) pending[key] = value
        savePending()
    }

    /** Kayıt yanıtındaki etiketler sunucunun güncel halidir; gitmemiş değişiklikler üstüne uygulanır. */
    @Synchronized
    fun sync(server: Map<String, String>) {
        tags.clear()
        tags.putAll(server)
        for ((key, value) in pending) if (value.isEmpty()) tags.remove(key) else tags[key] = value
        save()
    }

    val hasPending: Boolean
        @Synchronized get() = pending.isNotEmpty()
}
