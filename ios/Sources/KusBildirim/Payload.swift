import Foundation

/// APNs verisini (`userInfo`) `KusNotification`'a çevirir. UIKit'e bağlı değildir.
enum Payload {
    static func parse(_ userInfo: [AnyHashable: Any], requestIdentifier: String? = nil) -> KusNotification {
        let aps = userInfo["aps"] as? [String: Any] ?? [:]
        var title: String?
        var subtitle: String?
        var body: String?
        if let alert = aps["alert"] as? [String: Any] {
            title = alert["title"] as? String
            subtitle = alert["subtitle"] as? String
            body = alert["body"] as? String
        } else {
            body = aps["alert"] as? String
        }
        let ownKeys: Set<String> = ["aps", KusProtocol.DataKey.notificationId, KusProtocol.DataKey.url, KusProtocol.DataKey.imageUrl]
        var data: [String: Any] = [:]
        for (key, value) in userInfo {
            if let key = key as? String, !ownKeys.contains(key) { data[key] = value }
        }
        let string = { (key: String) -> String? in (userInfo[key] as? String).flatMap { $0.isEmpty ? nil : $0 } }
        return KusNotification(
            notificationId: string(KusProtocol.DataKey.notificationId),
            title: title,
            subtitle: subtitle,
            body: body,
            url: string(KusProtocol.DataKey.url),
            imageUrl: string(KusProtocol.DataKey.imageUrl),
            data: data,
            badge: aps["badge"] as? Int,
            sound: aps["sound"] as? String,
            threadId: aps["thread-id"] as? String,
            requestIdentifier: requestIdentifier,
            rawPayload: userInfo
        )
    }
}
