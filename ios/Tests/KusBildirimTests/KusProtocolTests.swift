import Foundation
import XCTest
@testable import KusBildirim

final class KusProtocolTests: XCTestCase {
    private func contract() throws -> [String: Any] {
        // ios/Tests/KusBildirimTests/ → repo kökü → protocol/contract.json
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("protocol/contract.json")
        return try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    }

    func testPushVerisindekiKusAlanlari() throws {
        let keys = try XCTUnwrap(try contract()["dataKeys"] as? [String: String])
        XCTAssertEqual(keys["notificationId"], KusProtocol.DataKey.notificationId)
        XCTAssertEqual(keys["url"], KusProtocol.DataKey.url)
        XCTAssertEqual(keys["imageUrl"], KusProtocol.DataKey.imageUrl)
    }

    func testOlayTurleri() throws {
        XCTAssertEqual(try contract()["reportedEventTypes"] as? [String], KusProtocol.reportedEventTypes)
    }

    func testSinirlar() throws {
        let limits = try XCTUnwrap(try contract()["limits"] as? [String: Any])
        let tags = try XCTUnwrap(limits["tags"] as? [String: Int])
        XCTAssertEqual(tags["key"], KusProtocol.tagKeyMax)
        XCTAssertEqual(tags["value"], KusProtocol.tagValueMax)
        XCTAssertEqual(tags["perRequest"], KusProtocol.tagsPerRequest)
        XCTAssertEqual(limits["eventsPerRequest"] as? Int, KusProtocol.eventsPerRequest)
    }
}
