#if os(iOS)
import XCTest
@testable import KusBildirim

/// Sunucu taklidi: gelen kayıtla kullanıcı bağını değiştirir; `loseResponse` ise işler ama yanıtı düşürür.
private final class FakeServer: URLProtocol {
    static var externalId: String?
    static var loseResponse = false

    override class func canInit(with request: URLRequest) -> Bool { request.url?.host == "kayit.invalid" }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        guard let stream = request.httpBodyStream else { return XCTFail("gövde yok") }
        stream.open()
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while case let count = stream.read(&buffer, maxLength: buffer.count), count > 0 { data.append(contentsOf: buffer[..<count]) }
        let body = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        if let value = body["externalId"] { Self.externalId = value as? String }
        if Self.loseResponse {
            Self.loseResponse = false
            client?.urlProtocol(self, didFailWithError: URLError(.networkConnectionLost))
            return
        }
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(#"{"id":"1","subscribed":true,"tags":{}}"#.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}

/// Çıkış her durumda sunucuya gitmeli: yoksa cihaz çıkış yapan kullanıcının bildirimlerini alır.
final class RegistrationFlowTests: XCTestCase {
    private static let core: Core = {
        let storage = DefaultsStorage()
        for (key, value) in [Keys.appId: "app", Keys.publicKey: "pk", Keys.apiUrl: "https://kayit.invalid", Keys.token: "t", Keys.permission: "true"] {
            storage.put(key, value)
        }
        URLProtocol.registerClass(FakeServer.self)
        return Core.shared
    }()
    private var core: Core { Self.core }

    /// Kayıt isteği kuyruğa birkaç adımda girer; istek kuyrukta eşzamanlı yürür.
    private func drain() { for _ in 0..<8 { core.queue.sync {} } }

    override func setUp() {
        core.storage.put(Keys.lastRegistration, nil)
        core.logout()
        drain()
        XCTAssertNil(FakeServer.externalId)
        XCTAssertNotNil(core.storage.get(Keys.lastRegistration))
    }

    func testLogoutIsSentAfterLoginWithLostResponse() {
        FakeServer.loseResponse = true
        core.login("musteri-1", authHash: nil)
        drain()
        XCTAssertEqual(FakeServer.externalId, "musteri-1")
        core.logout()
        drain()
        XCTAssertNil(FakeServer.externalId)
    }

    func testLogoutIsSentAfterLoginMergedWithTags() {
        // Kuyruk bekletilir: login ve etiketler tek kayıtta birleşir
        core.queue.suspend()
        core.login("musteri-1", authHash: nil)
        core.addTags(["sehir": "ankara"])
        core.queue.resume()
        drain()
        XCTAssertEqual(FakeServer.externalId, "musteri-1")
        core.logout()
        drain()
        XCTAssertNil(FakeServer.externalId)
    }
}
#endif
