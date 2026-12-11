import Foundation

/// Cihaz kaydının gövdesi (`POST /v1/apps/:appId/subscriptions`). Android'deki kayıtla aynı kurallar; UIKit'e bağlı değildir.
enum Registration {
    /// Kayıtta gönderilen SDK sürümü.
    static let sdk = "kus-ios/0.1.1"

    /// İzin varsa: kullanıcının kararı, karar yoksa sunucudaki durum, o da yoksa açık.
    static func optedIn(permission: Bool, choice: Bool?, serverSubscribed: Bool?) -> Bool {
        permission && (choice ?? serverSubscribed ?? true)
    }

    /// Sunucuya gidecek `subscribed`: izin yoksa false; karar verildiyse karar; izin kalkıp geri geldiyse true. Hiçbiri
    /// değilse nil (alan gönderilmez): sunucu cihazın son durumunu korur, OneSignal'de kapatılıp aktarılan cihaz kapalı kalır.
    static func subscribed(permission: Bool, choice: Bool?, permissionOffSent: Bool) -> Bool? {
        if !permission { return false }
        if let choice { return choice }
        return permissionOffSent ? true : nil
    }

    /// Aynı gövde bu süre içinde tekrar gönderilmez; süre dolunca kayıt cihazın hâlâ kullanıldığını sunucuya bildirir.
    static let refreshSeconds: TimeInterval = 24 * 60 * 60

    /// Gövdenin sıralı JSON hali: aynı içerik her zaman aynı metin.
    static func signature(_ body: [String: Any]) -> String {
        (try? JSONSerialization.data(withJSONObject: body, options: [.sortedKeys])).map { String(decoding: $0, as: UTF8.self) } ?? ""
    }

    static func stamp(_ signature: String, now: TimeInterval) -> String { "\(Int64(now))|\(signature)" }

    /// `stamp`la saklanan son kayıt aynı gövdeyle ve `refreshSeconds` içinde mi.
    static func isRecent(_ signature: String, stamp: String?, now: TimeInterval) -> Bool {
        guard let stamp, let bar = stamp.firstIndex(of: "|"), let at = TimeInterval(stamp[..<bar]) else { return false }
        let age = now - at
        return stamp[stamp.index(after: bar)...] == signature && age >= 0 && age < refreshSeconds
    }

    /// Sunucu uzunluğu UTF-16 birimiyle ölçer (JavaScript); karakter (emoji) bölünmeden kısaltılır.
    static func truncated(_ value: String, _ limit: Int) -> String {
        var result = value
        while result.utf16.count > limit { result.removeLast() }
        return result
    }

    static func body(
        storage: KusStorage,
        platform: String,
        token: String,
        environment: String?,
        subscribed: Bool?,
        tags: [String: String]?,
        device: [String: String?]
    ) -> [String: Any] {
        var body: [String: Any] = ["platform": platform, "token": token]
        if let environment { body["environment"] = environment }
        if storage.getBool(Keys.externalIdSet) == true {
            let externalId = storage.get(Keys.externalId)
            body["externalId"] = externalId ?? NSNull()
            if externalId != nil, let auth = storage.get(Keys.externalIdAuth) { body["externalIdAuth"] = auth }
        }
        for (key, value) in device {
            if let value, let limit = KusProtocol.subscriptionLimits[key] { body[key] = truncated(value, limit) }
        }
        if let tags { body["tags"] = tags }
        if let subscribed { body["subscribed"] = subscribed }
        return body
    }
}
