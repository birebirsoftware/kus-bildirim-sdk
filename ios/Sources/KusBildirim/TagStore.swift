import Foundation

/// Cihaz etiketleri (OneSignal addTags/removeTags). Sunucu gelen etiketleri var olanlarla birleştirdiği için yalnızca
/// değişiklikler gönderilir; boş metin o anahtarı siler. Bilinen etiketler ve gönderilmemiş değişiklikler kalıcıdır.
/// `get()` son kayıt yanıtındaki sunucu etiketlerini ve henüz gitmemiş değişiklikleri gösterir.
final class TagStore {
    private let storage: KusStorage
    private let log: (String) -> Void
    private let lock = NSLock()
    private var tags: [String: String]
    /// Henüz sunucuya gitmemiş değişiklikler, eklenme sırasıyla; "" silme demektir.
    private var pending: [(key: String, value: String)]

    init(storage: KusStorage, log: @escaping (String) -> Void) {
        self.storage = storage
        self.log = log
        tags = Self.decode(storage.get(Keys.tags)).reduce(into: [:]) { $0[$1.key] = $1.value }
        pending = Self.decode(storage.get(Keys.tagsPending))
    }

    private static func decode(_ json: String?) -> [(key: String, value: String)] {
        guard let data = json?.data(using: .utf8), let array = try? JSONSerialization.jsonObject(with: data) as? [[String]] else { return [] }
        return array.compactMap { $0.count == 2 ? ($0[0], $0[1]) : nil }
    }

    private static func encode(_ pairs: [(key: String, value: String)]) -> String {
        let data = try? JSONSerialization.data(withJSONObject: pairs.map { [$0.key, $0.value] })
        return data.flatMap { String(data: $0, encoding: .utf8) } ?? "[]"
    }

    private func save() {
        storage.put(Keys.tags, Self.encode(tags.sorted { $0.key < $1.key }.map { ($0.key, $0.value) }))
        storage.put(Keys.tagsPending, Self.encode(pending))
    }

    private func setPending(_ key: String, _ value: String) {
        pending.removeAll { $0.key == key }
        pending.append((key, value))
    }

    private func change(_ key: String, _ value: String) {
        // Sunucu uzunluğu UTF-16 birimiyle ölçer (JavaScript)
        guard !key.isEmpty, key.utf16.count <= KusProtocol.tagKeyMax else {
            log("Geçersiz etiket anahtarı atlandı (1-\(KusProtocol.tagKeyMax) karakter olmalı): \(key.prefix(40))")
            return
        }
        guard value.utf16.count <= KusProtocol.tagValueMax else {
            log("\"\(key)\" etiketinin değeri \(KusProtocol.tagValueMax) karakterden uzun; atlandı")
            return
        }
        tags[key] = value.isEmpty ? nil : value
        setPending(key, value)
    }

    /// Ekler veya günceller; boş metin anahtarı siler. Sayı ve mantıksal değerler metne çevrilir.
    func add(_ values: [String: Any]) {
        lock.lock()
        defer { lock.unlock() }
        for (key, value) in values.sorted(by: { $0.key < $1.key }) {
            switch value {
            case let text as String: change(key, text)
            // NSNumber hem sayıyı hem Bool'u taşır (Objective-C ve React Native köprüsü)
            case let number as NSNumber:
                change(key, CFGetTypeID(number) == CFBooleanGetTypeID() ? (number.boolValue ? "true" : "false") : number.stringValue)
            default: log("\"\(key)\" etiketinin değeri metin, sayı veya mantıksal değer olmalı; atlandı")
            }
        }
        save()
    }

    func remove(_ keys: [String]) {
        lock.lock()
        defer { lock.unlock() }
        keys.forEach { change($0, "") }
        save()
    }

    func get() -> [String: String] {
        lock.lock()
        defer { lock.unlock() }
        return tags
    }

    /// Sunucuya gidecek değişiklikler; bir isteğe sığmayanlar sonraki kayda kalır.
    func take() -> [String: String]? {
        lock.lock()
        defer { lock.unlock() }
        guard !pending.isEmpty else { return nil }
        let batch = pending.prefix(KusProtocol.tagsPerRequest)
        pending.removeFirst(batch.count)
        save()
        return batch.reduce(into: [:]) { $0[$1.key] = $1.value }
    }

    /// Gönderilemeyen değişiklikleri geri koyar; arada yapılmış daha yeni değişiklikler korunur.
    func restore(_ sent: [String: String]) {
        lock.lock()
        defer { lock.unlock() }
        let missing = sent.sorted { $0.key < $1.key }.filter { item in !pending.contains { $0.key == item.key } }
        pending.insert(contentsOf: missing.map { ($0.key, $0.value) }, at: 0)
        save()
    }

    /// Kayıt yanıtındaki etiketler sunucunun güncel halidir; gitmemiş değişiklikler üstüne uygulanır.
    func sync(_ server: [String: String]) {
        lock.lock()
        defer { lock.unlock() }
        tags = server
        for (key, value) in pending { tags[key] = value.isEmpty ? nil : value }
        save()
    }

    var hasPending: Bool {
        lock.lock()
        defer { lock.unlock() }
        return !pending.isEmpty
    }
}
