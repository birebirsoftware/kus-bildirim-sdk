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
/// Sunucu `mutable-content` bayrağını koyduğunda çalışır.
open class KusNotificationServiceExtension: UNNotificationServiceExtension {
    private var contentHandler: ((UNNotificationContent) -> Void)?
    private var content: UNMutableNotificationContent?

    override open func didReceive(_ request: UNNotificationRequest, withContentHandler contentHandler: @escaping (UNNotificationContent) -> Void) {
        self.contentHandler = contentHandler
        guard let content = request.content.mutableCopy() as? UNMutableNotificationContent else { return contentHandler(request.content) }
        self.content = content
        let notification = Payload.parse(request.content.userInfo, requestIdentifier: request.identifier)

        // Olay ve görsel aynı anda: eklentinin süresi (~30 sn) ikisini sırayla beklemeye yetmeyebilir
        let group = DispatchGroup()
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
#endif
