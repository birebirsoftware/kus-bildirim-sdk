#if os(iOS)
import UIKit
import UserNotifications
import XCTest
@testable import KusBildirim

/// Notification Service Extension uçtan uca: görsel ekleniyor ve "görüntülendi" olayı uygulamanın son kaydıyla gidiyor.
/// Simülatörde `simctl push` eklentiyi çalıştırmadığı için ağ sahte bir URLProtocol'le karşılanır. Yalnızca iOS'ta
/// (`xcodebuild test`) çalışır.
final class ServiceExtensionTests: XCTestCase {
    final class FakeNetwork: URLProtocol {
        static var events: [[String: Any]] = []
        static var authorization: String?

        override class func canInit(with request: URLRequest) -> Bool { request.url?.host?.hasSuffix("kus.test") == true }
        override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

        override func startLoading() {
            let url = request.url!
            if url.path.hasSuffix("/events") {
                Self.authorization = request.value(forHTTPHeaderField: "authorization")
                // URLProtocol'e gövde akış olarak gelir
                if let stream = request.httpBodyStream {
                    stream.open()
                    var data = Data()
                    var buffer = [UInt8](repeating: 0, count: 4096)
                    while true {
                        let read = stream.read(&buffer, maxLength: buffer.count)
                        if read <= 0 { break }
                        data.append(buffer, count: read)
                    }
                    stream.close()
                    if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] { Self.events.append(json) }
                }
                respond(202, mime: "application/json", Data())
            } else {
                // Adres uzantı taşımıyor ("render.php"); tür sunucunun bildirdiği MIME'dan anlaşılmalı
                let png = UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4)).pngData { context in
                    UIColor.red.setFill()
                    context.fill(CGRect(x: 0, y: 0, width: 4, height: 4))
                }
                respond(200, mime: "image/png", png)
            }
        }

        override func stopLoading() {}

        private func respond(_ status: Int, mime: String, _ body: Data) {
            let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": mime])!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: body)
            client?.urlProtocolDidFinishLoading(self)
        }
    }

    override func setUp() {
        URLProtocol.registerClass(FakeNetwork.self)
        FakeNetwork.events = []
        let storage = DefaultsStorage()
        storage.put(Keys.appId, "ornek-app")
        storage.put(Keys.publicKey, "kus_pub_ornek")
        storage.put(Keys.apiUrl, "https://kus.test")
        storage.put(Keys.subscriptionId, "7")
    }

    override func tearDown() {
        URLProtocol.unregisterClass(FakeNetwork.self)
        let storage = DefaultsStorage()
        [Keys.appId, Keys.publicKey, Keys.apiUrl, Keys.subscriptionId].forEach { storage.put($0, nil) }
    }

    func testGorselEklenirVeGoruntulenmeBildirilir() {
        let content = UNMutableNotificationContent()
        content.title = "Kampanya"
        content.userInfo = [
            KusProtocol.DataKey.notificationId: "8f14e45f-ceea-467f-a0e6-1c2d3b4a5f6e",
            KusProtocol.DataKey.imageUrl: "https://gorsel.kus.test/render.php?id=1",
        ]
        let request = UNNotificationRequest(identifier: "r1", content: content, trigger: nil)
        let delivered = expectation(description: "bildirim teslim edildi")
        var result: UNNotificationContent?
        let service = KusNotificationServiceExtension()
        service.didReceive(request) { final in
            result = final
            delivered.fulfill()
        }
        wait(for: [delivered], timeout: 30)

        XCTAssertEqual(result?.title, "Kampanya")
        XCTAssertEqual(result?.attachments.map(\.identifier), ["kus_image"])
        XCTAssertEqual(result?.attachments.first?.url.pathExtension, "png")
        XCTAssertEqual(FakeNetwork.authorization, "Bearer kus_pub_ornek")
        let events = FakeNetwork.events.first?["events"] as? [[String: String]]
        XCTAssertEqual(events ?? [], [["notificationId": "8f14e45f-ceea-467f-a0e6-1c2d3b4a5f6e", "subscriptionId": "7", "type": "displayed"]])
    }

    func testKusDisiBildirimeDokunulmaz() {
        let content = UNMutableNotificationContent()
        content.title = "Başka sağlayıcı"
        let request = UNNotificationRequest(identifier: "r2", content: content, trigger: nil)
        let delivered = expectation(description: "bildirim teslim edildi")
        KusNotificationServiceExtension().didReceive(request) { final in
            XCTAssertEqual(final.title, "Başka sağlayıcı")
            XCTAssertTrue(final.attachments.isEmpty)
            delivered.fulfill()
        }
        wait(for: [delivered], timeout: 30)
        XCTAssertTrue(FakeNetwork.events.isEmpty)
    }

    func testRozetArtisiSayactanHesaplanir() {
        let storage = MemoryStorage()
        let content = UNMutableNotificationContent()
        KusNotificationServiceExtension.applyBadge(["kus_badge_inc": 2], to: content, storage: storage)
        XCTAssertEqual(content.badge, 2)
        KusNotificationServiceExtension.applyBadge(["kus_badge_inc": -5], to: content, storage: storage)
        XCTAssertEqual(content.badge, 0)
        content.badge = 4
        KusNotificationServiceExtension.applyBadge([:], to: content, storage: storage)
        KusNotificationServiceExtension.applyBadge(["kus_badge_inc": 1], to: content, storage: storage)
        XCTAssertEqual(content.badge, 5)
    }

    func testButonlarKategoriOlur() throws {
        let buttons: [AnyHashable: Any] = ["kus_buttons": [["id": "takip", "text": "Takip et"], ["id": "iptal", "text": "İptal", "icon": "x"]]]
        let category = try XCTUnwrap(KusNotificationServiceExtension.buttonCategory(buttons, current: "kus"))
        XCTAssertEqual(category.actions.map(\.identifier), ["takip", "iptal"])
        XCTAssertTrue(category.options.contains(.customDismissAction))
        // Aynı butonlar aynı kategori; müşterinin kendi kategorisine dokunulmaz
        XCTAssertEqual(KusNotificationServiceExtension.buttonCategory(buttons, current: "")?.identifier, category.identifier)
        XCTAssertNil(KusNotificationServiceExtension.buttonCategory(buttons, current: "musteri"))
        XCTAssertNil(KusNotificationServiceExtension.buttonCategory([:], current: "kus"))
    }
}
#endif
