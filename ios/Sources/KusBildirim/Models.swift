import Foundation

/// Kuş'a bağlantı bilgileri. `publicKey` (kus_pub_…) uygulamaya gömülebilir: yalnızca cihaz kaydı ve bildirim olayı
/// gönderebilir. Bildirim gönderen kus_sk_ anahtarı sunucuda kalır.
public struct KusConfig: Equatable {
    /// Paneldeki uygulama id'si.
    public let appId: String
    public let publicKey: String
    /// Kuş API adresi, örn. https://push.ornek.com
    public let apiUrl: String

    public init(appId: String, publicKey: String, apiUrl: String) {
        self.appId = appId
        self.publicKey = publicKey
        self.apiUrl = apiUrl
    }

    /// Geçersizse nedeni, geçerliyse nil.
    var problem: String? {
        if appId.isEmpty { return "appId boş" }
        if publicKey.isEmpty { return "publicKey boş" }
        if !apiUrl.hasPrefix("https://") && !apiUrl.hasPrefix("http://") { return "apiUrl http(s):// ile başlamalı: \(apiUrl)" }
        return nil
    }
}

/// Kuş'tan (veya başka bir kaynaktan) gelen push bildirimi.
public struct KusNotification {
    /// Kuş'taki bildirim id'si; Kuş dışından gelen bildirimde nil.
    public let notificationId: String?
    public let title: String?
    public let subtitle: String?
    public let body: String?
    /// Gönderirken verilen url (deep link veya web adresi).
    public let url: String?
    public let imageUrl: String?
    /// Gönderirken verilen `data`; değerler JSON türleriyle gelir.
    public let data: [String: Any]
    public let badge: Int?
    public let sound: String?
    public let threadId: String?
    /// Bildirim merkezindeki kimlik (`UNNotificationRequest.identifier`).
    public let requestIdentifier: String?
    /// APNs verisinin tamamı (`aps` ve Kuş alanları dahil).
    public let rawPayload: [AnyHashable: Any]
}

/// Bildirime tıklandı. `actionId` bildirim butonları için ayrılmıştır; Kuş henüz buton göndermez, her zaman nil.
public struct KusClickEvent {
    public let notification: KusNotification
    public let actionId: String?
    public var url: String? { notification.url }
}

/// Uygulama açıkken bildirim geldi. Dinleyiciler döndükten sonra bildirim gösterilir; `preventDefault()` gösterimi
/// durdurur, `display()` sonradan gösterir. Karar `KusForegroundEvent.decisionSeconds` içinde verilmezse bildirim atılır.
public final class KusForegroundEvent {
    /// OneSignal'in iOS'taki süresiyle aynı.
    public static let decisionSeconds: TimeInterval = 25

    public let notification: KusNotification
    private let show: (Bool) -> Void
    private let lock = NSLock()
    private var state = State.waiting

    private enum State { case waiting, prevented, done }

    /// `show(true)` bildirimi gösterir, `show(false)` göstermeden kapatır; tam bir kez çağrılır.
    init(notification: KusNotification, show: @escaping (Bool) -> Void) {
        self.notification = notification
        self.show = show
    }

    private func transition(from allowed: [State], to next: State) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard allowed.contains(state) else { return false }
        state = next
        return true
    }

    /// Bildirimi göstermez; `display()` ile sonradan gösterilebilir.
    public func preventDefault() {
        _ = transition(from: [.waiting], to: .prevented)
    }

    /// Bildirimi gösterir. Bir kez çalışır; süresi geçmiş olayda etkisizdir.
    public func display() {
        if transition(from: [.waiting, .prevented], to: .done) { show(true) }
    }

    var isPrevented: Bool {
        lock.lock()
        defer { lock.unlock() }
        return state == .prevented
    }

    /// Dinleyiciler döndü: engellenmediyse gösterilir.
    func afterListeners() {
        if transition(from: [.waiting], to: .done) { show(true) }
    }

    /// Karar süresi doldu: bildirim gösterilmeden kapatılır.
    func expire() {
        if transition(from: [.prevented], to: .done) { show(false) }
    }
}

/// Push aboneliğinin durumu. `optedIn`: bildirim izni var ve uygulama içinden kapatılmamış.
public struct KusSubscriptionState: Equatable {
    public let id: String?
    public let token: String?
    public let optedIn: Bool
}

/// `add…Listener` / `add…Observer` dönüşü: `remove()` dinlemeyi bırakır.
@objc(KusListenerHandle)
public final class KusListenerHandle: NSObject {
    private let onRemove: () -> Void

    init(onRemove: @escaping () -> Void) {
        self.onRemove = onRemove
    }

    @objc public func remove() {
        onRemove()
    }
}
