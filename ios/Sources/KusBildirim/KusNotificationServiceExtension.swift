#if os(iOS)
import UserNotifications

/// Notification Service Extension'ın tabanı: bildirim gösterilmeden önce görseli ekler ve uygulama kapalıyken bile
/// "görüntülendi" olayını Kuş'a bildirir. Uygulamada yeni bir Notification Service Extension hedefi açılır ve sınıfı:
///
/// ```swift
/// import KusBildirim
/// class NotificationService: KusNotificationServiceExtension {}
/// ```
///
/// Olay için uygulama ile eklenti aynı App Group'ta olmalı ve ikisinin Info.plist'inde `KusAppGroup` grubun adını taşımalı.
/// Sunucu her görünür bildirime `mutable-content` koyar. Eklenti ayrıca bildirimin butonlarını ve rozet artışını uygular.
open class KusNotificationServiceExtension: UNNotificationServiceExtension {
    private var contentHandler: ((UNNotificationContent) -> Void)?
    private var content: UNMutableNotificationContent?

    override open func didReceive(_ request: UNNotificationRequest, withContentHandler contentHandler: @escaping (UNNotificationContent) -> Void) {
        self.contentHandler = contentHandler
        guard let content = request.content.mutableCopy() as? UNMutableNotificationContent else { return contentHandler(request.content) }
        self.content = content
        let userInfo = request.content.userInfo
        let notification = Payload.parse(userInfo, requestIdentifier: request.identifier)
        Self.applyBadge(userInfo, to: content)

        // Olay, görsel ve butonlar aynı anda: eklentinin süresi (~30 sn) hepsini sırayla beklemeye yetmeyebilir
        let group = DispatchGroup()
        if let category = Self.buttonCategory(userInfo, current: content.categoryIdentifier) {
            group.enter()
            Categories.add(category) {
                content.categoryIdentifier = category.identifier
                group.leave()
            }
        }
        DispatchQueue.global(qos: .utility).async(group: group) { Self.reportDisplayed(notification.notificationId) }
        DispatchQueue.global(qos: .userInitiated).async(group: group) {
            if let link = notification.imageUrl, let attachment = Self.attachment(link) { content.attachments = [attachment] }
        }
        group.notify(queue: .global()) { self.finish() }
    }

    override open func serviceExtensionTimeWillExpire() {
        // Süre dolarsa bildirim görselsiz gösterilir
        finish()
    }

    private func finish() {
        let handler: ((UNNotificationContent) -> Void)?
        objc_sync_enter(self)
        handler = contentHandler
        contentHandler = nil
        objc_sync_exit(self)
        if let handler, let content { handler(content) }
    }

    /// `kus_badge_inc` kadar rozeti artırır (negatifse azaltır). iOS rozetin değerini vermez; sayaç App Group'ta tutulur.
    // shortcut: uygulamanın kendi koyduğu rozet sayaca yansımaz (clearAll sıfırlar); gerekirse uygulama rozeti Kus üzerinden ayarlasın
    static func applyBadge(_ userInfo: [AnyHashable: Any], to content: UNMutableNotificationContent, storage: KusStorage = DefaultsStorage()) {
        if let increment = userInfo[KusProtocol.DataKey.badgeIncrement] as? Int {
            let count = max(0, (storage.get(Keys.badgeCount).flatMap { Int($0) } ?? 0) + increment)
            storage.put(Keys.badgeCount, String(count))
            content.badge = NSNumber(value: count)
        } else if let badge = content.badge {
            storage.put(Keys.badgeCount, badge.stringValue)
        }
    }

    /// `kus_buttons`'tan bildirime özel kategori. Müşteri kendi kategorisini verdiyse (`ios_category`) dokunulmaz.
    static func buttonCategory(_ userInfo: [AnyHashable: Any], current: String) -> UNNotificationCategory? {
        guard current.isEmpty || current == KusProtocol.iosCategory,
              let buttons = userInfo[KusProtocol.DataKey.buttons] as? [[String: Any]] else { return nil }
        let actions = buttons.compactMap { button -> UNNotificationAction? in
            guard let id = button["id"] as? String, let text = button["text"] as? String else { return nil }
            return UNNotificationAction(identifier: id, title: text, options: [.foreground])
        }
        guard !actions.isEmpty else { return nil }
        // Aynı butonlar aynı kategoriyi kullanır: kategori sayısı farklı buton takımı kadar kalır
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in actions.map({ "\($0.identifier)\u{1}\($0.title)" }).joined(separator: "\u{2}").utf8 { hash = (hash ^ UInt64(byte)) &* 0x100_0000_01b3 }
        return UNNotificationCategory(
            identifier: "\(KusProtocol.iosCategory)_\(String(hash, radix: 16))", actions: actions, intentIdentifiers: [], options: .customDismissAction
        )
    }

    /// Uygulamanın son kaydıyla (App Group) tek olay gönderir; kuyruk yok, eklentinin ömrü kısa.
    private static func reportDisplayed(_ notificationId: String?) {
        let storage = DefaultsStorage()
        guard let notificationId, let appId = storage.get(Keys.appId), let key = storage.get(Keys.publicKey),
              let api = storage.get(Keys.apiUrl), let subscriptionId = storage.get(Keys.subscriptionId) else { return }
        if storage.getBool(Keys.consentRequired) == true && storage.getBool(Keys.consentGiven) != true { return }
        let body = EventQueue.body([(notificationId, KusProtocol.Event.displayed)], subscriptionId: subscriptionId)
        _ = Http.post(KusProtocol.eventsUrl(apiUrl: api, appId: appId), publicKey: key, body: body)
    }

    private static func attachment(_ link: String) -> UNNotificationAttachment? {
        guard let url = URL(string: link), url.scheme == "https" || url.scheme == "http" else { return nil }
        let done = DispatchSemaphore(value: 0)
        var file: URL?
        URLSession.shared.downloadTask(with: URLRequest(url: url, timeoutInterval: 15)) { location, response, _ in
            defer { done.signal() }
            guard let location, (response as? HTTPURLResponse).map({ (200...299).contains($0.statusCode) }) == true else { return }
            // Sistem eki uzantısından tanır; adres "render.php?id=1" gibi olabilir, önce sunucunun bildirdiği tür
            let ext = Self.fileExtension(response?.mimeType) ?? (url.pathExtension.isEmpty ? "jpg" : url.pathExtension)
            let target = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathExtension(ext)
            if (try? FileManager.default.moveItem(at: location, to: target)) != nil { file = target }
        }.resume()
        done.wait()
        guard let file else { return nil }
        return try? UNNotificationAttachment(identifier: "kus_image", url: file)
    }

    private static func fileExtension(_ mime: String?) -> String? {
        switch mime {
        case "image/png": return "png"
        case "image/gif": return "gif"
        case "image/jpeg", "image/jpg": return "jpg"
        case "image/webp": return "webp"
        case "image/heic": return "heic"
        default: return nil
        }
    }
}
/// Bildirim kategorileri uygulamanın tamamında tek liste: yenisi eklenirken uygulamanın kendi kategorileri korunur.
enum Categories {
    static func add(_ category: UNNotificationCategory, done: (() -> Void)? = nil) {
        let center = UNUserNotificationCenter.current()
        center.getNotificationCategories { existing in
            if existing.contains(where: { $0.identifier == category.identifier && $0.actions == category.actions }) {
                done?()
                return
            }
            center.setNotificationCategories(existing.filter { $0.identifier != category.identifier }.union([category]))
            // Ayar eşzamansız uygulanır; okuma onu bekler, bildirim kategorisi kayıtlıyken gösterilir
            center.getNotificationCategories { _ in done?() }
        }
    }
}
#endif
