import Foundation

/// Kuş sunucusuyla sözleşme: push verisine Kuş'un koyduğu alanlar, bildirilebilen olay türleri, sunucunun sınırları ve
/// adresler. Değerler protocol/contract.json ile aynı kalmalı; KusProtocolTests karşılaştırır.
enum KusProtocol {
    enum DataKey {
        static let notificationId = "kus_nid"
        static let url = "kus_url"
        static let imageUrl = "kus_image"
        /// `[{id, text}]` JSON dizisi; NSE bunlardan kategori kurar.
        static let buttons = "kus_buttons"
        static let badgeIncrement = "kus_badge_inc"
        /// Bütün Kuş anahtarları bu önekle başlar; müşterinin `data`'sına karışmaz.
        static let prefix = "kus_"
    }

    /// Sunucunun her görünür bildirime koyduğu `aps.category` (müşteri kendi kategorisini vermediyse).
    static let iosCategory = "kus"

    enum Event {
        static let displayed = "displayed"
        static let clicked = "clicked"
        static let dismissed = "dismissed"
    }

    static let reportedEventTypes = [Event.displayed, Event.clicked, Event.dismissed]

    static let tagKeyMax = 128
    static let tagValueMax = 255
    static let tagsPerRequest = 200
    static let eventsPerRequest = 100

    /// Cihaz kaydındaki alanların sunucu sınırları. Sınırı aşan tek bir alan kaydın tamamını 400 ile düşürür.
    static let subscriptionLimits: [String: Int] = [
        "token": 4096,
        "externalId": 255,
        "externalIdAuth": 64,
        "language": 16,
        "country": 2,
        "timezone": 64,
        "appVersion": 64,
        "osVersion": 64,
        "deviceModel": 128,
        "webKey": 128,
        "sdk": 64,
    ]

    /// Live Activity: APNs gövdesindeki Kuş alanı (`attributes.kus`, `content-state.kus`) ve token kaydının sınırları.
    enum LiveActivity {
        static let key = "kus"
        static let limits: [String: Int] = ["activityId": 128, "activityType": 128, "token": 4096]
    }

    /// RFC 3986'nın kodlanmayan karakterleri (yalnızca ASCII).
    private static let unreserved = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")

    private static func appUrl(_ apiUrl: String, _ appId: String) -> String {
        var base = apiUrl
        while base.hasSuffix("/") { base.removeLast() }
        let id = appId.addingPercentEncoding(withAllowedCharacters: unreserved) ?? appId
        return "\(base)/v1/apps/\(id)"
    }

    static func subscriptionsUrl(apiUrl: String, appId: String) -> String { appUrl(apiUrl, appId) + "/subscriptions" }

    static func eventsUrl(apiUrl: String, appId: String) -> String { appUrl(apiUrl, appId) + "/events" }

    static func liveActivityTokensUrl(apiUrl: String, appId: String) -> String { appUrl(apiUrl, appId) + "/live-activities/tokens" }
}
