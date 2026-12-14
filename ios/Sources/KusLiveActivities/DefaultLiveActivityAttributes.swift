#if canImport(ActivityKit) && os(iOS)
import ActivityKit
import Foundation

/// Hazır attributes türü: widget kendi türünü tanımlamadan `data` sözlüğünden okur. Sunucuda başlatırken
/// `activityType: "DefaultLiveActivityAttributes"`, `eventAttributes: { "data": {...} }`, `eventUpdates: { "data": {...} }`.
///
/// ```swift
/// Text(context.state.data["message"]?.asDict()?["en"]?.asString() ?? "")
/// ```
@available(iOS 16.1, *)
public struct DefaultLiveActivityAttributes: KusLiveActivityAttributes {
    public struct ContentState: KusLiveActivityContentState {
        public var data: [String: AnyCodable]
        public var kus: KusLiveActivityContentStateData?

        public init(data: [String: AnyCodable], kus: KusLiveActivityContentStateData? = nil) {
            self.data = data
            self.kus = kus
        }
    }

    public var data: [String: AnyCodable]
    public var kus: KusLiveActivityAttributeData

    public init(data: [String: AnyCodable], kus: KusLiveActivityAttributeData) {
        self.data = data
        self.kus = kus
    }
}
#endif
