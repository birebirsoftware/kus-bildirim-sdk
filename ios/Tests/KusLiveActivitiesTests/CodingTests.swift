import Foundation
import XCTest
@testable import KusLiveActivities

/// Sunucunun APNs gövdesine koyduğu `kus` alanı widget türlerinde çözülüyor mu (kus-bildirim/packages/providers/src/apns.ts).
final class CodingTests: XCTestCase {
    private struct State: Codable, Hashable {
        var durum: String
        var kus: KusLiveActivityContentStateData?
    }

    private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
        try JSONDecoder().decode(type, from: Data(json.utf8))
    }

    func testContentStateKusAlaniCozulur() throws {
        let state = try decode(State.self, #"{"durum":"yolda","kus":{"nid":"n1"}}"#)
        XCTAssertEqual(state.durum, "yolda")
        XCTAssertEqual(state.kus?.nid, "n1")
    }

    func testKusAlaniYoksaDaCozulur() throws {
        XCTAssertNil(try decode(State.self, #"{"durum":"yolda"}"#).kus)
    }

    func testAttributeDataAktiviteKimligiTasir() throws {
        let data = try decode(KusLiveActivityAttributeData.self, #"{"activityId":"siparis-42"}"#)
        XCTAssertEqual(data, KusLiveActivityAttributeData.create(activityId: "siparis-42"))
    }

    func testAnyCodableIcIceSozluguKorur() throws {
        let value = try decode([String: AnyCodable].self, #"{"message":{"en":"Merhaba"},"adet":3,"oran":0.5,"acik":true,"yok":null,"liste":[1,"a"]}"#)
        XCTAssertEqual(value["message"]?.asDict()?["en"]?.asString(), "Merhaba")
        XCTAssertEqual(value["adet"]?.asInt(), 3)
        XCTAssertEqual(value["oran"]?.asDouble(), 0.5)
        XCTAssertEqual(value["acik"]?.asBool(), true)
        XCTAssertEqual(value["yok"], .null)
        XCTAssertEqual(value["liste"]?.asArray()?.count, 2)

        let again = try decode([String: AnyCodable].self, String(decoding: try JSONEncoder().encode(value), as: UTF8.self))
        XCTAssertEqual(again, value)
    }
}
