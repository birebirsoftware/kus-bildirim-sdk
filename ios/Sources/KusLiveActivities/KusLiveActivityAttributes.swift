import Foundation
#if canImport(ActivityKit) && os(iOS)
import ActivityKit
#endif

/// Live Activity'nin Kuş'taki kimliği. Uzaktan başlatılan aktivitede sunucu `attributes.kus` olarak yazar; uygulama içinden
/// başlatılanda `create(activityId:)` ile verilir. SDK aktivitenin token'ını bu kimlikle kaydeder, güncellemeler buna gider.
public struct KusLiveActivityAttributeData: Codable, Hashable {
    public let activityId: String

    public init(activityId: String) {
        self.activityId = activityId
    }

    public static func create(activityId: String) -> KusLiveActivityAttributeData {
        KusLiveActivityAttributeData(activityId: activityId)
    }
}

/// Sunucunun her olayda `content-state.kus` olarak yazdığı alan: gönderimin Kuş'taki id'si (tıklama bu gönderime yazılır).
public struct KusLiveActivityContentStateData: Codable, Hashable {
    public let nid: String?

    public init(nid: String?) {
        self.nid = nid
    }
}

#if canImport(ActivityKit) && os(iOS)
/// Widget'taki attributes türü bu protokole uyar:
///
/// ```swift
/// struct SiparisAttributes: KusLiveActivityAttributes {
///     struct ContentState: KusLiveActivityContentState {
///         var durum: String
///         var kus: KusLiveActivityContentStateData?
///     }
///     var no: String
///     var kus: KusLiveActivityAttributeData
/// }
/// ```
@available(iOS 16.1, *)
public protocol KusLiveActivityAttributes: ActivityAttributes where ContentState: KusLiveActivityContentState {
    var kus: KusLiveActivityAttributeData { get set }
}

/// `kus` isteğe bağlıdır: sunucu her olayda yazar, uygulama içinden başlatılan ilk durumda olmayabilir.
public protocol KusLiveActivityContentState: Codable, Hashable {
    var kus: KusLiveActivityContentStateData? { get set }
}
#endif
