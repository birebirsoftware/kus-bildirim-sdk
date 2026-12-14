import Foundation
import XCTest
@testable import KusBildirim
@testable import KusLiveActivities

/// Live Activity token kuyruğu: sözleşmedeki gövde, abonelik beklemesi, son token'ın kalması, ağ hatasında yeniden deneme.
final class LiveActivityTokensTests: XCTestCase {
    private var storage: MemoryStorage!
    private var tokens: LiveActivityTokens!
    private var sent: [(method: String, body: [String: Any])] = []

    override func setUp() {
        storage = MemoryStorage()
        tokens = LiveActivityTokens(storage: storage)
        sent = []
    }

    private func reply(_ status: Int?) -> (LiveActivityTokens.Change, [String: Any]) -> HttpResult? {
        { change, body in
            self.sent.append((change.method, body))
            return status.map { HttpResult(status: $0, body: Data()) }
        }
    }

    func testGovdeSozlesmeyleAyni() throws {
        let liveActivity = try XCTUnwrap(try KusProtocolTests.contract()["liveActivity"] as? [String: Any])
        let example = try XCTUnwrap(liveActivity["tokenExample"] as? [String: String])
        let start = try XCTUnwrap(liveActivity["startTokenExample"] as? [String: String])
        let update = LiveActivityTokens.body(.set(kind: "update", activityType: nil, activityId: example["activityId"], token: example["token"]!), subscriptionId: example["subscriptionId"]!)
        XCTAssertEqual(update as? [String: String], example)
        let pushToStart = LiveActivityTokens.body(.set(kind: "start", activityType: start["activityType"], activityId: nil, token: start["token"]!), subscriptionId: start["subscriptionId"]!)
        XCTAssertEqual(pushToStart as? [String: String], start)
        XCTAssertNil(LiveActivityTokens.body(.remove(kind: "update", activityType: nil, activityId: "a"), subscriptionId: "7")["token"])
    }

    func testAbonelikIdsiYokkenTokenBekletilir() {
        tokens.enqueue(.set(kind: "update", activityType: nil, activityId: "a1", token: "t1"))
        XCTAssertEqual(tokens.flush(subscriptionId: nil, send: reply(204)), .waiting)
        XCTAssertTrue(sent.isEmpty)
        XCTAssertEqual(tokens.pending.count, 1)
        // Kuyruk kalıcı: SDK yeniden başlasa da token kaybolmaz
        XCTAssertEqual(LiveActivityTokens(storage: storage).pending.count, 1)
    }

    func testAyniAktivitininSonTokeniKalir() {
        tokens.enqueue(.set(kind: "update", activityType: nil, activityId: "a1", token: "t1"))
        tokens.enqueue(.set(kind: "update", activityType: nil, activityId: "a1", token: "t2"))
        tokens.enqueue(.set(kind: "start", activityType: "SiparisAttributes", activityId: nil, token: "s1"))
        XCTAssertEqual(tokens.pending.count, 2)
        XCTAssertEqual(tokens.flush(subscriptionId: "7", send: reply(204)), .done)
        XCTAssertEqual(sent.map { $0.body["token"] as? String }, ["t2", "s1"])
        XCTAssertEqual(sent.map(\.method), ["PUT", "PUT"])
    }

    func testAgHatasindaTokenKuyruktaKalir() {
        tokens.enqueue(.set(kind: "update", activityType: nil, activityId: "a1", token: "t1"))
        XCTAssertEqual(tokens.flush(subscriptionId: "7", send: reply(nil)), .retry)
        XCTAssertEqual(tokens.pending.count, 1)
        XCTAssertEqual(tokens.flush(subscriptionId: "7", send: reply(500)), .retry)
        XCTAssertEqual(tokens.pending.count, 1)
        XCTAssertEqual(tokens.flush(subscriptionId: "7", send: reply(204)), .done)
        XCTAssertTrue(tokens.pending.isEmpty)
    }

    func testAbonelikBilinmiyorsaYenidenKayitIstenir() {
        tokens.enqueue(.set(kind: "update", activityType: nil, activityId: "a1", token: "t1"))
        XCTAssertEqual(tokens.flush(subscriptionId: "7", send: reply(404)), .unknownSubscription)
        XCTAssertEqual(tokens.pending.count, 1)
    }

    func testYenidenKayittanSonraGelen404YenidenDenemeSayilir() {
        tokens.enqueue(.set(kind: "update", activityType: nil, activityId: "a1", token: "t1"))
        XCTAssertEqual(tokens.flush(subscriptionId: "7", send: reply(404)), .unknownSubscription)
        // Kayıt yenilendi ama sunucu yine 404 (uç yok, proxy): kayıt döngüsü yerine bekleyip yeniden dener
        XCTAssertEqual(tokens.flush(subscriptionId: "7", send: reply(404)), .retry)
        XCTAssertEqual(tokens.flush(subscriptionId: "7", send: reply(204)), .done)
        tokens.enqueue(.set(kind: "update", activityType: nil, activityId: "a2", token: "t2"))
        XCTAssertEqual(tokens.flush(subscriptionId: "7", send: reply(404)), .unknownSubscription)
    }

    func testReddedilenDegisiklikAtilir() {
        tokens.enqueue(.set(kind: "update", activityType: nil, activityId: "a1", token: "t1"))
        XCTAssertEqual(tokens.flush(subscriptionId: "7", send: reply(400)), .done)
        XCTAssertTrue(tokens.pending.isEmpty)
    }

    func testRemoveBekleyenSetiSiler() {
        tokens.enqueue(.set(kind: "update", activityType: nil, activityId: "a1", token: "t1"))
        tokens.enqueue(.remove(kind: "update", activityType: nil, activityId: "a1"))
        XCTAssertEqual(tokens.pending, [.remove(kind: "update", activityType: nil, activityId: "a1")])
        _ = tokens.flush(subscriptionId: "7", send: reply(204))
        XCTAssertEqual(sent.map(\.method), ["DELETE"])
    }

    func testTiklamaAdresiMevcutSorguyuKorur() {
        let url = KusLiveActivityLink.url(URL(string: "app://siparis?x=1")!, state: KusLiveActivityContentStateData(nid: "n1"))
        XCTAssertEqual(url.absoluteString, "app://siparis?x=1&kus_nid=n1")
        XCTAssertEqual(KusLiveActivityLink.notificationId(in: url), "n1")
        XCTAssertEqual(KusLiveActivityLink.stripped(url).absoluteString, "app://siparis?x=1")
        // Kuş bilgisi yoksa adres aynen kalır
        XCTAssertEqual(KusLiveActivityLink.url(URL(string: "app://a")!, state: nil).absoluteString, "app://a")
        XCTAssertEqual(KusLiveActivityLink.stripped(URL(string: "app://a?kus_nid=n1")!).absoluteString, "app://a")
        // Kodlanmış değerler olduğu gibi kalır
        let encoded = URL(string: "app://a?x=%2B1&next=https%3A%2F%2Fx.com%3Fa%3D1")!
        let linked = KusLiveActivityLink.url(encoded, state: KusLiveActivityContentStateData(nid: "n1"))
        XCTAssertEqual(linked.absoluteString, "app://a?x=%2B1&next=https%3A%2F%2Fx.com%3Fa%3D1&kus_nid=n1")
        XCTAssertEqual(KusLiveActivityLink.stripped(linked).absoluteString, encoded.absoluteString)
    }
}
