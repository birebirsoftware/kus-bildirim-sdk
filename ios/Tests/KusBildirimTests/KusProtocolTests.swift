import Foundation
import XCTest
@testable import KusBildirim

/// Sabitler ve push verisi okuması protocol/contract.json ile aynı mı.
final class KusProtocolTests: XCTestCase {
    static func contract() throws -> [String: Any] {
        // ios/Tests/KusBildirimTests/ → repo kökü → protocol/contract.json
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("protocol/contract.json")
        return try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    }

    func testPushVerisindekiKusAlanlari() throws {
        let keys = try XCTUnwrap(try Self.contract()["dataKeys"] as? [String: String])
        XCTAssertEqual(keys["notificationId"], KusProtocol.DataKey.notificationId)
        XCTAssertEqual(keys["url"], KusProtocol.DataKey.url)
        XCTAssertEqual(keys["imageUrl"], KusProtocol.DataKey.imageUrl)
        XCTAssertEqual(keys["buttons"], KusProtocol.DataKey.buttons)
        XCTAssertEqual(keys["badgeIncrement"], KusProtocol.DataKey.badgeIncrement)
        XCTAssertEqual(try Self.contract()["iosCategory"] as? String, KusProtocol.iosCategory)
        XCTAssertTrue(keys.values.allSatisfy { $0.hasPrefix(KusProtocol.DataKey.prefix) })
    }

    func testLiveActivitySozlesmesi() throws {
        let liveActivity = try XCTUnwrap(try Self.contract()["liveActivity"] as? [String: Any])
        XCTAssertEqual(liveActivity["key"] as? String, KusProtocol.LiveActivity.key)
        XCTAssertEqual(liveActivity["limits"] as? [String: Int], KusProtocol.LiveActivity.limits)
        XCTAssertEqual(
            KusProtocol.liveActivityTokensUrl(apiUrl: "https://x.com/", appId: "a b"),
            "https://x.com/v1/apps/a%20b/live-activities/tokens"
        )
    }

    func testOlayTurleri() throws {
        XCTAssertEqual(try Self.contract()["reportedEventTypes"] as? [String], KusProtocol.reportedEventTypes)
    }

    func testSinirlar() throws {
        let limits = try XCTUnwrap(try Self.contract()["limits"] as? [String: Any])
        let tags = try XCTUnwrap(limits["tags"] as? [String: Int])
        XCTAssertEqual(tags["key"], KusProtocol.tagKeyMax)
        XCTAssertEqual(tags["value"], KusProtocol.tagValueMax)
        XCTAssertEqual(tags["perRequest"], KusProtocol.tagsPerRequest)
        XCTAssertEqual(limits["eventsPerRequest"] as? Int, KusProtocol.eventsPerRequest)
        XCTAssertEqual(limits["subscription"] as? [String: Int], KusProtocol.subscriptionLimits)
    }

    /// Sunucu iOS'a `data`yı APNs verisinin köküne, JSON türleriyle yazar (packages/providers/src/apns.ts).
    func testApnsVerisiAyniBildirimeDoner() throws {
        let example = try XCTUnwrap(try Self.contract()["pushDataExample"] as? [String: Any])
        let message = try XCTUnwrap(example["message"] as? [String: Any])
        var userInfo: [AnyHashable: Any] = message["data"] as? [String: Any] ?? [:]
        userInfo["kus_nid"] = message["notificationId"]
        userInfo["kus_url"] = message["url"]
        userInfo["kus_image"] = message["imageUrl"]
        userInfo["kus_buttons"] = [["id": "takip", "text": "Takip et"]]
        userInfo["aps"] = ["alert": ["title": "T", "body": "B"], "badge": 2, "mutable-content": 1]

        let notification = Payload.parse(userInfo)

        XCTAssertEqual(notification.notificationId, message["notificationId"] as? String)
        XCTAssertEqual(notification.url, message["url"] as? String)
        XCTAssertEqual(notification.imageUrl, message["imageUrl"] as? String)
        XCTAssertEqual(notification.title, "T")
        XCTAssertEqual(notification.body, "B")
        XCTAssertEqual(notification.badge, 2)
        XCTAssertEqual(Set(notification.data.keys), ["siparis", "adet", "ozel"])
        XCTAssertEqual(notification.data["adet"] as? Int, 3)
    }

    func testKayitGovdesiOrnekleAyni() throws {
        let example = try XCTUnwrap((try Self.contract()["registrationExample"] as? [String: Any])?["ios"] as? [String: Any])
        let storage = MemoryStorage()
        storage.putBool(Keys.externalIdSet, true)
        var device: [String: String?] = [:]
        for key in ["language", "timezone", "appVersion", "osVersion", "deviceModel", "sdk"] { device[key] = example[key] as? String }

        let body = Registration.body(
            storage: storage, platform: "ios", token: example["token"] as! String, environment: "sandbox",
            subscribed: false, tags: nil, device: device
        )

        XCTAssertEqual(body as NSDictionary, example as NSDictionary)
    }

    func testOlayGovdesiOrnekleAyni() throws {
        let example = try XCTUnwrap(try Self.contract()["eventsExample"] as? [String: Any])
        let event = try XCTUnwrap((example["events"] as? [[String: Any]])?.first)
        var sent: [String: Any]?
        let queue = EventQueue(
            storage: MemoryStorage(), post: { sent = $0; return 202 }, subscriptionId: { event["subscriptionId"] as? String },
            canSend: { true }, schedule: { _, _ in }, log: { _ in }
        )
        queue.add(event["type"] as! String, notificationId: event["notificationId"] as? String)
        XCTAssertEqual(sent.map { $0 as NSDictionary }, example as NSDictionary)
    }

    func testAdresler() {
        XCTAssertEqual(KusProtocol.subscriptionsUrl(apiUrl: "https://push.ornek.com/", appId: "a/b"), "https://push.ornek.com/v1/apps/a%2Fb/subscriptions")
        XCTAssertEqual(KusProtocol.eventsUrl(apiUrl: "https://push.ornek.com", appId: "app"), "https://push.ornek.com/v1/apps/app/events")
    }
}
