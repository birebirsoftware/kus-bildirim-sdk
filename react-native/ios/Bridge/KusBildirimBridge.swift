import Foundation
import UserNotifications

/// Objective-C++ TurboModule'ün (KusBildirimModule.mm) Kuş iOS SDK'sına kapısı: Swift türlerini köprünün sözlüklerine
/// çevirir. İş SDK'dadır.
@objc(KusBildirimBridge)
public final class KusBildirimBridge: NSObject {
    @objc public static func setupEarly() {
        Kus.setupEarly()
    }

    @objc public static func initialize(appId: String, publicKey: String, apiUrl: String) {
        Kus.initialize(appId: appId, publicKey: publicKey, apiUrl: apiUrl)
    }

    @objc public static func setConsentRequired(_ required: Bool) {
        Kus.consentRequired = required
    }

    @objc public static func setConsentGiven(_ given: Bool) {
        Kus.consentGiven = given
    }

    /// Log ölçeği (0 hiçbiri … 6 ayrıntılı).
    @objc public static func setLogLevel(_ level: Int) {
        Kus.logLevel = [0: .none, 1: .error, 2: .error, 3: .warn, 4: .info, 5: .debug][level] ?? .verbose
    }

    @objc public static func login(_ externalId: String, authHash: String?) { Kus.login(externalId, authHash: authHash) }
    @objc public static func logout() { Kus.logout() }
    @objc public static var externalId: String? { Kus.externalId }
    @objc public static func setLanguage(_ language: String) { Kus.setLanguage(language) }

    @objc public static func addTags(_ tags: [String: Any]) { Kus.addTags(tags) }
    @objc public static func removeTags(_ keys: [String]) { Kus.removeTags(keys) }
    @objc public static func getTags() -> [String: String] { Kus.getTags() }

    @objc public static var subscriptionId: String? { Kus.subscriptionId }
    @objc public static var pushToken: String? { Kus.pushToken }
    @objc public static var optedIn: Bool { Kus.optedIn }
    @objc public static func optIn() { Kus.optIn() }
    @objc public static func optOut() { Kus.optOut() }

    @objc public static func getPermissionStatus(_ completion: @escaping (Int) -> Void) {
        Kus.getPermissionStatus { completion($0.rawValue) }
    }

    @objc public static func requestPermission(_ fallbackToSettings: Bool, completion: @escaping (Bool) -> Void) {
        Kus.requestPermission(fallbackToSettings: fallbackToSettings, completion: completion)
    }

    @objc public static func registerForProvisionalAuthorization(_ completion: @escaping (Bool) -> Void) {
        Kus.registerForProvisionalAuthorization(completion)
    }

    @objc public static func clearAll() { Kus.clearAll() }

    // MARK: - Live Activity

    @objc public static func liveActivityEnter(_ activityId: String, token: String) { Kus.LiveActivities.enter(activityId, withToken: token) }
    @objc public static func liveActivityExit(_ activityId: String) { Kus.LiveActivities.exit(activityId) }
    @objc public static func liveActivitySetPushToStartToken(_ activityType: String, token: String) {
        Kus.LiveActivities.setPushToStartToken(activityType, withToken: token)
    }
    @objc public static func liveActivityRemovePushToStartToken(_ activityType: String) {
        Kus.LiveActivities.removePushToStartToken(activityType)
    }

    @objc public static func liveActivitySetupDefault(_ enablePushToStart: Bool, enablePushToUpdate: Bool) {
        guard #available(iOS 16.1, *) else { return Logger.warn("Live Activity iOS 16.1 ister; setupDefault yok sayıldı") }
        Kus.LiveActivities.setupDefault(options: KusLiveActivitySetupOptions(enablePushToStart: enablePushToStart, enablePushToUpdate: enablePushToUpdate))
    }

    @objc public static func liveActivityStartDefault(_ activityId: String, attributes: [String: Any], content: [String: Any]) {
        guard #available(iOS 16.1, *) else { return Logger.warn("Live Activity iOS 16.1 ister; startDefault yok sayıldı") }
        Kus.LiveActivities.startDefault(activityId, attributes: attributes, content: content)
    }

    @objc public static func addClickListener(_ listener: @escaping ([String: Any]) -> Void) -> KusListenerHandle {
        Kus.addClickListener { event in
            listener(["notification": dictionary(event.notification), "actionId": event.actionId ?? NSNull(), "url": event.url ?? NSNull()])
        }
    }

    /// Bildirim gösterilmeden JS'e gelir; JS `display` çağırır ya da süre dolar.
    @objc public static func addForegroundListener(_ listener: @escaping (KusForegroundDecision, [String: Any]) -> Void) -> KusListenerHandle {
        Kus.addForegroundListener { event in
            event.preventDefault()
            listener(KusForegroundDecision(event), dictionary(event.notification))
        }
    }

    @objc public static func addPermissionObserver(_ observer: @escaping (Bool) -> Void) -> KusListenerHandle {
        Kus.addPermissionObserver(observer)
    }

    @objc public static func addSubscriptionObserver(_ observer: @escaping ([String: Any]) -> Void) -> KusListenerHandle {
        Kus.addSubscriptionObserver { previous, current in
            observer(["previous": dictionary(previous), "current": dictionary(current)])
        }
    }

    private static func dictionary(_ state: KusSubscriptionState) -> [String: Any] {
        ["id": state.id ?? NSNull(), "token": state.token ?? NSNull(), "optedIn": state.optedIn]
    }

    private static func dictionary(_ notification: KusNotification) -> [String: Any] {
        var raw: [String: Any] = [:]
        for (key, value) in notification.rawPayload { raw["\(key)"] = value }
        return [
            "notificationId": notification.notificationId ?? NSNull(),
            "title": notification.title ?? NSNull(),
            "subtitle": notification.subtitle ?? NSNull(),
            "body": notification.body ?? NSNull(),
            "url": notification.url ?? NSNull(),
            "imageUrl": notification.imageUrl ?? NSNull(),
            "data": notification.data,
            "rawPayload": raw,
            "androidNotificationId": 0,
        ]
    }
}

/// JS'in kararını bekleyen ön plan bildirimi.
@objc(KusForegroundDecision)
public final class KusForegroundDecision: NSObject {
    private let event: KusForegroundEvent

    init(_ event: KusForegroundEvent) {
        self.event = event
    }

    @objc public func display() {
        event.display()
    }
}
