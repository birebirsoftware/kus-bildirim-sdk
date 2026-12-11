package com.birebirsoft.kus

/** Testlerde kalıcı durum: bellekte bir sözlük. */
internal class MemoryStorage : Storage {
    val map = HashMap<String, String>()

    override fun get(key: String) = map[key]

    override fun put(key: String, value: String?) {
        if (value == null) map.remove(key) else map[key] = value
    }
}
