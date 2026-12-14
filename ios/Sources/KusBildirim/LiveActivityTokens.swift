import Foundation

/// Live Activity token'larının sunucuya gidiş kuyruğu (`PUT/DELETE /v1/apps/:appId/live-activities/tokens`). Kalıcıdır:
/// cihaz henüz kaydolmadıysa ya da ağ yoksa token kaybolmaz. Aynı tür/aktivite için yalnızca son değişiklik tutulur.
final class LiveActivityTokens {
    struct Change: Codable, Equatable {
        var kind: String
        var activityType: String?
        var activityId: String?
        /// nil: token silinir (aktivite bitti ya da push-to-start kapatıldı).
        var token: String?

        static func set(kind: String, activityType: String?, activityId: String?, token: String) -> Change {
            Change(kind: kind, activityType: activityType, activityId: activityId, token: token)
        }

        static func remove(kind: String, activityType: String?, activityId: String?) -> Change {
            Change(kind: kind, activityType: activityType, activityId: activityId, token: nil)
        }

        var method: String { token == nil ? "DELETE" : "PUT" }
        fileprivate var key: String { "\(kind):\(activityType ?? ""):\(activityId ?? "")" }
    }

    enum Outcome: Equatable {
        case done
        /// Abonelik id'si yok: kayıt bitince yeniden denenir.
        case waiting
        /// Ağ hatası, 408, 429 veya 5xx: kuyruk durur, sonra yeniden denenir.
        case retry
        /// Sunucu aboneliği tanımıyor (404): cihaz yeniden kaydolmalı.
        case unknownSubscription
    }

    private let storage: KusStorage
    private(set) var pending: [Change]
    /// Son 404'te yeniden kayıt istendi; bir sonraki 404 yeniden deneme sayılır (sonsuz kayıt döngüsü olmasın).
    private var reRegistrationRequested = false

    init(storage: KusStorage) {
        self.storage = storage
        pending = storage.get(Keys.liveActivityTokens)
            .flatMap { try? JSONDecoder().decode([Change].self, from: Data($0.utf8)) } ?? []
    }

    func enqueue(_ change: Change) {
        pending.removeAll { $0.key == change.key }
        pending.append(change)
        save()
    }

    static func body(_ change: Change, subscriptionId: String) -> [String: Any] {
        var body: [String: Any] = ["subscriptionId": subscriptionId, "kind": change.kind]
        if let activityType = change.activityType { body["activityType"] = activityType }
        if let activityId = change.activityId { body["activityId"] = activityId }
        if let token = change.token { body["token"] = token }
        return body
    }

    /// Bekleyenleri sırayla gönderir. `send` isteği atar, ağ hatasında nil döner.
    func flush(subscriptionId: String?, send: (Change, [String: Any]) -> HttpResult?) -> Outcome {
        guard let subscriptionId else { return pending.isEmpty ? .done : .waiting }
        while let change = pending.first {
            let status = send(change, Self.body(change, subscriptionId: subscriptionId))?.status ?? 0
            switch status {
            case 200...299:
                reRegistrationRequested = false
            case 404:
                if reRegistrationRequested { return .retry }
                reRegistrationRequested = true
                return .unknownSubscription
            case 0, 408, 429, 500...:
                return .retry
            default:
                // Gövde reddedildi (400, 422): tekrar göndermek düzeltmez
                Logger.error("Live Activity token'ı reddedildi: HTTP \(status)")
            }
            pending.removeFirst()
            save()
        }
        return .done
    }

    private func save() {
        storage.put(Keys.liveActivityTokens, pending.isEmpty ? nil : (try? JSONEncoder().encode(pending)).flatMap { String(data: $0, encoding: .utf8) })
    }
}
