import Foundation

/// Türü önceden bilinmeyen JSON değeri (`DefaultLiveActivityAttributes.data`).
public enum AnyCodable: Codable, Hashable {
    case string(String)
    case int(Int)
    case double(Double)
    case bool(Bool)
    case array([AnyCodable])
    case dict([String: AnyCodable])
    case null

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Int.self) {
            self = .int(value)
        } else if let value = try? container.decode(Double.self) {
            self = .double(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode([AnyCodable].self) {
            self = .array(value)
        } else {
            self = .dict(try container.decode([String: AnyCodable].self))
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .string(let value): try container.encode(value)
        case .int(let value): try container.encode(value)
        case .double(let value): try container.encode(value)
        case .bool(let value): try container.encode(value)
        case .array(let value): try container.encode(value)
        case .dict(let value): try container.encode(value)
        case .null: try container.encodeNil()
        }
    }

    public func asString() -> String? { if case .string(let value) = self { value } else { nil } }
    public func asInt() -> Int? { if case .int(let value) = self { value } else { nil } }
    /// Tam sayı da ondalıklı sayı olarak okunur.
    public func asDouble() -> Double? {
        switch self {
        case .double(let value): value
        case .int(let value): Double(value)
        default: nil
        }
    }
    public func asBool() -> Bool? { if case .bool(let value) = self { value } else { nil } }
    public func asArray() -> [AnyCodable]? { if case .array(let value) = self { value } else { nil } }
    public func asDict() -> [String: AnyCodable]? { if case .dict(let value) = self { value } else { nil } }
}
