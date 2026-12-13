import Foundation
import XCTest
@testable import KusBildirim

/// Olay kuyruğu, etiket deposu ve kayıt gövdesinin gözle görülemeyen kuralları. Android'deki QueueTest ile aynı durumlar.
final class QueueTests: XCTestCase {
    private final class Harness {
        let storage: MemoryStorage
        var subscriptionId: String?
        var requests: [[String: Any]] = []
        var statuses: [Int?] = []
        var timers: [(TimeInterval, () -> Void)] = []
        lazy var queue = EventQueue(
            storage: storage,
            post: { [unowned self] body in
                requests.append(body)
                return statuses.isEmpty ? 202 : statuses.removeFirst()
            },
            subscriptionId: { [unowned self] in subscriptionId },
            canSend: { true },
            schedule: { [unowned self] delay, task in timers.append((delay, task)) },
            log: { _ in },
            random: { 1 }
        )

        init(storage: MemoryStorage = MemoryStorage(), subscriptionId: String? = "7") {
            self.storage = storage
            self.subscriptionId = subscriptionId
        }

        var sentIds: [String] {
            requests.flatMap { ($0["events"] as? [[String: Any]] ?? []).compactMap { $0["notificationId"] as? String } }
        }
    }

    func testKayitBitinceGonderilirVeTekrarSayilmaz() {
        let h = Harness(subscriptionId: nil)
        h.queue.add(KusProtocol.Event.clicked, notificationId: "n1")
        h.queue.add(KusProtocol.Event.clicked, notificationId: "n1")
        h.queue.add(KusProtocol.Event.displayed, notificationId: nil)
        XCTAssertTrue(h.requests.isEmpty)

        h.subscriptionId = "7"
        h.queue.flush()
        XCTAssertEqual(h.sentIds, ["n1"])
        XCTAssertEqual((h.requests[0]["events"] as? [[String: Any]])?.first?["subscriptionId"] as? String, "7")
    }

    func testUygulamaKapansaDaOlayKaybolmaz() {
        let storage = MemoryStorage()
        let first = Harness(storage: storage, subscriptionId: nil)
        first.queue.add(KusProtocol.Event.clicked, notificationId: "n1")
        let restarted = Harness(storage: storage)
        restarted.queue.flush()
        XCTAssertEqual(restarted.sentIds, ["n1"])
    }

    func testSunucuHatasindaArtanAraliklaDenenirSonraAtilir() {
        let h = Harness()
        h.statuses = Array(repeating: 503, count: EventQueue.attempts)
        h.queue.add(KusProtocol.Event.clicked, notificationId: "n1")
        var delays: [TimeInterval] = []
        while !h.timers.isEmpty {
            let (delay, task) = h.timers.removeFirst()
            delays.append(delay)
            task()
        }
        XCTAssertEqual(h.requests.count, EventQueue.attempts)
        XCTAssertEqual(Array(delays.prefix(3)), [2, 4, 8])
        XCTAssertEqual(delays.last, EventQueue.maxDelay)
        XCTAssertEqual(h.queue.size, 0)
    }

    func testBulunamayanOlayPartiyiDusurmez() {
        let h = Harness(subscriptionId: nil)
        ["n1", "silinmis", "n3"].forEach { h.queue.add(KusProtocol.Event.clicked, notificationId: $0) }
        h.subscriptionId = "7"
        h.statuses = [404, 202, 404, 202]
        h.queue.flush()
        // Parti 404 alınca tek tek denenir; yalnızca tutmayan atılır
        XCTAssertEqual(h.sentIds, ["n1", "silinmis", "n3", "n1", "silinmis", "n3"])
        XCTAssertEqual(h.queue.size, 0)
    }

    func testEtiketlerParcaliGiderVeHatadaGeriKonur() {
        let storage = MemoryStorage()
        let tags = TagStore(storage: storage) { _ in }
        var many: [String: Any] = [:]
        for i in 1...(KusProtocol.tagsPerRequest + 1) { many["k\(i)"] = i }
        tags.add(many)
        tags.add(["nesne": [1], "": "x", "uzun": String(repeating: "x", count: KusProtocol.tagValueMax + 1), "evet": true])
        let first = tags.take()!
        XCTAssertEqual(first.count, KusProtocol.tagsPerRequest)

        tags.remove(["k1"])
        tags.restore(first)
        // Gönderilemeyen "k1" değeri, arada yapılan silmeyi ezmez (yeniden açılışta da)
        let reopened = TagStore(storage: storage) { _ in }
        var sent: [String: String] = [:]
        while let batch = reopened.take() { sent.merge(batch) { $1 } }
        XCTAssertEqual(sent["k1"], "")
        XCTAssertEqual(sent.count, KusProtocol.tagsPerRequest + 2)
        XCTAssertNil(tags.get()["k1"])
        XCTAssertNil(tags.get()["nesne"])
        XCTAssertEqual(tags.get()["evet"], "true")
    }

    func testAbonelikDurumuKurallari() {
        XCTAssertEqual(Registration.subscribed(permission: false, choice: true, permissionOffSent: false), false)
        XCTAssertEqual(Registration.subscribed(permission: true, choice: false, permissionOffSent: true), false)
        XCTAssertEqual(Registration.subscribed(permission: true, choice: nil, permissionOffSent: true), true)
        // Karar yoksa alan gönderilmez: başka sistemden kapalı aktarılan cihaz kapalı kalır
        XCTAssertNil(Registration.subscribed(permission: true, choice: nil, permissionOffSent: false))
    }

    func testKayitGovdesi() throws {
        let storage = MemoryStorage()
        let device: [String: String?] = ["deviceModel": String(repeating: "x", count: 200), "language": "tr-TR", "appVersion": nil]
        var body = Registration.body(storage: storage, platform: "ios", token: "t", environment: "sandbox", subscribed: nil, tags: nil, device: device)
        // login hiç çağrılmadıysa sunucudaki bağ korunur
        XCTAssertNil(body["externalId"])
        XCTAssertNil(body["subscribed"])
        XCTAssertEqual((body["deviceModel"] as? String)?.count, KusProtocol.subscriptionLimits["deviceModel"])
        XCTAssertNil(body["appVersion"])

        storage.putBool(Keys.externalIdSet, true)
        body = Registration.body(storage: storage, platform: "ios", token: "t", environment: nil, subscribed: false, tags: ["a": ""], device: [:])
        XCTAssertTrue(body["externalId"] is NSNull)
        XCTAssertEqual(body["subscribed"] as? Bool, false)
        XCTAssertEqual(Registration.truncated("ab😀", 3), "ab")
    }
}
