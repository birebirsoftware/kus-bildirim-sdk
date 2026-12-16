package com.birebirsoft.kus

import java.util.concurrent.ConcurrentHashMap

/** Testlerde kalıcı durum: bellekte bir sözlük. */
internal class MemoryStorage : Storage {
    val map = ConcurrentHashMap<String, String>()

    override fun get(key: String) = map[key]

    override fun put(key: String, value: String?) {
        if (value == null) map.remove(key) else map[key] = value
    }
}
