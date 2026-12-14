#if os(iOS)
import Foundation
#if canImport(ActivityKit)
import ActivityKit
#endif
#if canImport(KusLiveActivities)
import KusLiveActivities
#endif

/// `Kus.LiveActivities.setup` seçenekleri.
public struct KusLiveActivitySetupOptions {
    /// Push-to-start token'ını (iOS 17.2+) kaydeder: sunucu aktiviteyi uzaktan başlatabilir.
    public var enablePushToStart: Bool
    /// Her aktivitenin güncelleme token'ını kaydeder: sunucu aktiviteyi güncelleyip bitirebilir.
    public var enablePushToUpdate: Bool

    public init(enablePushToStart: Bool = true, enablePushToUpdate: Bool = true) {
        self.enablePushToStart = enablePushToStart
        self.enablePushToUpdate = enablePushToUpdate
    }
}

@available(iOSApplicationExtension, unavailable)
extension Kus {
    /// iOS Live Activity. Çoğu uygulama için `setup(SiparisAttributes.self)` yeter: SDK aktiviteleri izler, token'ları
    /// Kuş'a kaydeder, aktivite bitince siler. Gönderim sunucudan yapılır (Kuş API'si veya OneSignal uyumlu API).
    public enum LiveActivities {
        private static var core: Core { Core.shared }

        /// Aktivite kimliğini güncelleme token'ıyla Kuş'a bağlar (aktiviteyi kendiniz izliyorsanız).
        public static func enter(_ activityId: String, withToken token: String) {
            guard valid(activityId) else { return }
            core.liveActivityChange(.set(kind: "update", activityType: nil, activityId: activityId, token: token))
        }

        /// Aktivitenin Kuş'taki token'ını siler; sonraki güncellemeler bu cihaza gitmez.
        public static func exit(_ activityId: String) {
            guard valid(activityId) else { return }
            core.liveActivityChange(.remove(kind: "update", activityType: nil, activityId: activityId))
        }

        /// Push-to-start token'ını attributes türünün adıyla kaydeder (iOS 17.2+ token'ı).
        public static func setPushToStartToken(_ activityType: String, withToken token: String) {
            core.liveActivityChange(.set(kind: "start", activityType: activityType, activityId: nil, token: token))
        }

        public static func removePushToStartToken(_ activityType: String) {
            core.liveActivityChange(.remove(kind: "start", activityType: activityType, activityId: nil))
        }

        /// Widget adresiyle açılan uygulamada çağrılır: tıklamayı gönderime yazar, Kuş parametresi silinmiş adresi döner.
        public static func trackClick(_ url: URL) -> URL {
            if let nid = KusLiveActivityLink.notificationId(in: url) {
                core.queue.async { core.events.add(KusProtocol.Event.clicked, notificationId: nid) }
            }
            return KusLiveActivityLink.stripped(url)
        }

        private static func valid(_ activityId: String) -> Bool {
            if activityId.isEmpty || activityId.contains("/") {
                Logger.error("Live Activity kimliği boş olamaz ve '/' içeremez: \(activityId)")
                return false
            }
            return true
        }

        #if canImport(ActivityKit)
        @available(iOS 16.1, *)
        public static func setPushToStartToken<A: ActivityAttributes>(_ type: A.Type, withToken token: String) {
            setPushToStartToken(String(describing: type), withToken: token)
        }

        @available(iOS 16.1, *)
        public static func removePushToStartToken<A: ActivityAttributes>(_ type: A.Type) {
            removePushToStartToken(String(describing: type))
        }

        /// Aktiviteleri izler ve token'larını kaydeder. Uygulama her açılışta, `initialize`'dan sonra bir kez çağırır.
        @available(iOS 16.1, *)
        public static func setup<A: KusLiveActivityAttributes>(_ type: A.Type, options: KusLiveActivitySetupOptions = .init()) {
            Observer.shared.setup(type, options: options)
        }

        /// Hazır `DefaultLiveActivityAttributes` için `setup`.
        @available(iOS 16.1, *)
        public static func setupDefault(options: KusLiveActivitySetupOptions = .init()) {
            setup(DefaultLiveActivityAttributes.self, options: options)
        }

        /// Uygulama içinden hazır türle aktivite başlatır (uygulama ön plandayken). Sözlükler JSON'a çevrilebilir olmalı.
        @available(iOS 16.1, *)
        public static func startDefault(_ activityId: String, attributes: [String: Any], content: [String: Any]) {
            guard valid(activityId) else { return }
            guard let attributes = anyCodable(attributes), let content = anyCodable(content) else {
                Logger.error("Live Activity başlatılamadı: attributes ve content JSON'a çevrilemiyor")
                return
            }
            let value = DefaultLiveActivityAttributes(data: attributes, kus: .create(activityId: activityId))
            let state = DefaultLiveActivityAttributes.ContentState(data: content)
            do {
                if #available(iOS 16.2, *) {
                    _ = try Activity.request(attributes: value, content: ActivityContent(state: state, staleDate: nil), pushType: .token)
                } else {
                    _ = try Activity.request(attributes: value, contentState: state, pushType: .token)
                }
            } catch {
                Logger.error("Live Activity başlatılamadı: \(error.localizedDescription)")
            }
        }

        private static func anyCodable(_ value: [String: Any]) -> [String: AnyCodable]? {
            guard JSONSerialization.isValidJSONObject(value), let data = try? JSONSerialization.data(withJSONObject: value) else { return nil }
            return try? JSONDecoder().decode([String: AnyCodable].self, from: data)
        }
        #endif
    }
}

#if canImport(ActivityKit)
/// ActivityKit akışlarını dinler. Aynı aktivite iki kez izlenmez (`activities` ve `activityUpdates` ikisi de verebilir).
@available(iOSApplicationExtension, unavailable)
private final class Observer {
    static let shared = Observer()
    private let lock = NSLock()
    private var observed = Set<String>()
    private var types = Set<String>()

    @available(iOS 16.1, *)
    func setup<A: KusLiveActivityAttributes>(_ type: A.Type, options: KusLiveActivitySetupOptions) {
        let name = String(describing: type)
        guard claim(&types, name) else { return }
        for activity in Activity<A>.activities { observe(activity, options: options) }
        Task { for await activity in Activity<A>.activityUpdates { self.observe(activity, options: options) } }
        if options.enablePushToStart, #available(iOS 17.2, *) {
            Task {
                for await data in Activity<A>.pushToStartTokenUpdates {
                    Kus.LiveActivities.setPushToStartToken(name, withToken: Self.hex(data))
                }
            }
        }
    }

    @available(iOS 16.1, *)
    private func observe<A: KusLiveActivityAttributes>(_ activity: Activity<A>, options: KusLiveActivitySetupOptions) {
        guard claim(&observed, activity.id) else { return }
        let activityId = activity.attributes.kus.activityId
        if options.enablePushToUpdate {
            Task { for await data in activity.pushTokenUpdates { Kus.LiveActivities.enter(activityId, withToken: Self.hex(data)) } }
        }
        Task {
            for await state in activity.activityStateUpdates where state == .ended || state == .dismissed {
                Kus.LiveActivities.exit(activityId)
                break
            }
        }
    }

    private func claim(_ set: inout Set<String>, _ value: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return set.insert(value).inserted
    }

    private static func hex(_ data: Data) -> String { data.map { String(format: "%02x", $0) }.joined() }
}
#endif
#endif
