import Foundation

/// SDK'nın kalıcı durumu. Testler bellekte bir sözlükle değiştirir.
protocol KusStorage: AnyObject {
    func get(_ key: String) -> String?
    /// nil anahtarı siler.
    func put(_ key: String, _ value: String?)
}

extension KusStorage {
    func getBool(_ key: String) -> Bool? { get(key).flatMap { $0 == "true" ? true : $0 == "false" ? false : nil } }

    func putBool(_ key: String, _ value: Bool?) { put(key, value.map { $0 ? "true" : "false" }) }
}

/// UserDefaults. Info.plist'te `KusAppGroup` varsa uygulama grubunun ortak alanı: Notification Service Extension
/// görüntülenme olayını aynı abonelik id'siyle bildirebilsin diye.
final class DefaultsStorage: KusStorage {
    private let defaults: UserDefaults
    private let prefix = "com.birebirsoft.kus."

    init() {
        let group = Bundle.main.object(forInfoDictionaryKey: "KusAppGroup") as? String
        defaults = group.flatMap { UserDefaults(suiteName: $0) } ?? .standard
    }

    func get(_ key: String) -> String? { defaults.string(forKey: prefix + key) }

    func put(_ key: String, _ value: String?) {
        if let value { defaults.set(value, forKey: prefix + key) } else { defaults.removeObject(forKey: prefix + key) }
    }
}

/// Anahtarlar Android'dekilerle aynı adları taşır; biri yeniden adlandırılırsa eski kurulumların durumu kaybolur.
enum Keys {
    static let appId = "app_id"
    static let publicKey = "public_key"
    static let apiUrl = "api_url"
    static let consentRequired = "consent_required"
    static let consentGiven = "consent_given"
    static let token = "token"
    static let subscriptionId = "subscription_id"
    /// login/logout bu kurulumda hiç çağrılmadıysa yok: sunucudaki bağ (ör. başka sistemden aktarılan) korunur.
    static let externalIdSet = "external_id_set"
    static let externalId = "external_id"
    static let externalIdAuth = "external_id_auth"
    static let language = "language"
    /// optIn/optOut kararı; hiç verilmediyse yok ve sunucu cihazın son durumunu korur.
    static let subscribedChoice = "subscribed_choice"
    /// Son kayıt yanıtındaki `subscribed`: karar verilmediyse optedIn bunu gösterir (ör. başka sistemde kapatılıp aktarılmış cihaz).
    static let serverSubscribed = "server_subscribed"
    /// İzin kalkınca sunucuya `subscribed: false` gönderildi; izin dönünce `true` gönderilir.
    static let permissionOffSent = "permission_off_sent"
    static let permission = "permission"
    static let subscriptionState = "subscription_state"
    static let tags = "tags"
    static let tagsPending = "tags_pending"
    static let events = "events"
    static let eventsSeen = "events_seen"
    /// Son başarılı etiketsiz kaydın gövdesi ve zamanı: değişmeyen kayıt her açılışta tekrar gönderilmez.
    static let lastRegistration = "last_registration"
    /// NSE'nin `kus_badge_inc` ile artırdığı rozet sayısı.
    static let badgeCount = "badge_count"
    /// Sunucuya gönderilmeyi bekleyen Live Activity token değişiklikleri (`LiveActivityTokens`).
    static let liveActivityTokens = "live_activity_tokens"
}
