@testable import KusBildirim

/// Testlerde kalıcı durum: bellekte bir sözlük.
final class MemoryStorage: KusStorage {
    var map: [String: String] = [:]

    func get(_ key: String) -> String? { map[key] }

    func put(_ key: String, _ value: String?) { map[key] = value }
}
