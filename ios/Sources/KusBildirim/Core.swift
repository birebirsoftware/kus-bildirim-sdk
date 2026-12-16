#if os(iOS)
import UIKit
import UserNotifications

/// SDK'nın işleyişi. Durum değiştiren her iş tek bir sıralı kuyrukta yürür: kayıt, olay gönderimi, etiketler. Uygulamanın
/// dinleyicileri ana iş parçacığında çağrılır. Uygulama kodu Core'u görmez; `Kus` kullanır.
@available(iOSApplicationExtension, unavailable)
final class Core: NSObject {
    static let shared = Core()

    let storage: KusStorage = DefaultsStorage()
    let queue = DispatchQueue(label: "com.birebirsoft.kus")
    private let lock = NSLock()
    private var _config: KusConfig?
    var config: KusConfig? {
        lock.lock()
        defer { lock.unlock() }
        return _config
    }

    private(set) lazy var tags = TagStore(storage: storage) { Logger.warn($0) }
    private(set) lazy var events = EventQueue(
        storage: storage,
        post: { [unowned self] body in
            guard let config else { return nil }
            return Http.post(KusProtocol.eventsUrl(apiUrl: config.apiUrl, appId: config.appId), publicKey: config.publicKey, body: body)?.status
        },
        subscriptionId: { [unowned self] in storage.get(Keys.subscriptionId) },
        canSend: { [unowned self] in canSend },
        schedule: { [unowned self] delay, task in queue.asyncAfter(deadline: .now() + delay, execute: task) },
        log: { Logger.warn($0) },
        // Sunucu bu aboneliği tanımıyor (silinmiş, başka uygulamaya geçilmiş): cihaz yeniden kaydolur
        onUnknownSubscription: { [unowned self] in
            storage.put(Keys.lastRegistration, nil)
            requestRegistration()
        }
    )

    private(set) lazy var liveActivityTokens = LiveActivityTokens(storage: storage)
    private var liveActivityRetryScheduled = false

    // Ana iş parçacığı
    private var installed = false
    private var previousDelegate: UNUserNotificationCenterDelegate?
    private var clickListeners: [(id: UUID, call: (KusClickEvent) -> Void)] = []
    private var foregroundListeners: [(id: UUID, call: (KusForegroundEvent) -> Void)] = []
    private var permissionObservers: [(id: UUID, call: (Bool) -> Void)] = []
    private var subscriptionObservers: [(id: UUID, call: (KusSubscriptionState, KusSubscriptionState) -> Void)] = []
    /// Dinleyici eklenmeden gelen tıklama (uygulama bildirime tıklanarak açılırken); ilk dinleyiciye verilir.
    private var pendingClick: KusClickEvent?
    /// Ayarlar'dan dönüş bekleyen izin geri çağırmaları.
    private var settingsCallbacks: [(Bool) -> Void] = []

    /// Son okunan izin durumu; `Kus.hasPermission` eşzamanlı döner. Kuyruk ve ana iş parçacığı okur.
    private var _authorization: UNAuthorizationStatus = .notDetermined
    var authorization: UNAuthorizationStatus {
        lock.lock()
        defer { lock.unlock() }
        return _authorization
    }

    var hasPermission: Bool { Self.granted(authorization) }

    // Yalnızca kuyruk
    private var registrationQueued = false
    private var registrationRetryScheduled = false
    private var registrationFailures = 0

    private override init() {
        super.init()
        if let raw = storage.getBool(Keys.permission) { _authorization = raw ? .authorized : .denied }
        if let appId = storage.get(Keys.appId), let key = storage.get(Keys.publicKey), let url = storage.get(Keys.apiUrl) {
            _config = KusConfig(appId: appId, publicKey: key, apiUrl: url)
        }
        // lazy değerler ilk erişimde kurulur; ana iş parçacığı ve kuyruk aynı anda ilk kez erişip iki kopya yaratmasın
        _ = tags
        _ = events
    }

    static func granted(_ status: UNAuthorizationStatus) -> Bool {
        switch status {
        case .authorized, .provisional, .ephemeral: return true
        default: return false
        }
    }

    private func onMain(_ task: @escaping () -> Void) {
        if Thread.isMainThread { task() } else { DispatchQueue.main.async(execute: task) }
    }

    private static func infoBool(_ key: String) -> Bool { Bundle.main.object(forInfoDictionaryKey: key) as? Bool == true }

    // MARK: - Başlatma ve rıza

    var consentRequired: Bool { storage.getBool(Keys.consentRequired) == true }
    var consentGiven: Bool { storage.getBool(Keys.consentGiven) == true }
    var canSend: Bool { config != nil && (!consentRequired || consentGiven) }

    /// Bildirim merkezi delegesini ve token kancasını kurar. Bildirime tıklanarak açılışta tıklamanın kaçmaması için
    /// uygulamanın açılışı bitmeden çağrılmalı: `initialize` veya React Native köprüsünün açılış kancası.
    func install() {
        onMain { [self] in
            // AppDelegate henüz yoksa (SwiftUI App.init gibi) didBecomeActive'de yeniden denenir; kendisi bir kez kurar
            if !Self.infoBool("KusDisableSwizzling") { AppDelegateHooks.install() }
            guard !installed else { return }
            installed = true
            // Delege bir kez alınır: sonradan değiştiren kütüphane Kuş'u kendi önceki delegesi saklayıp ileteceği için geri
            // almak iki delege arasında sonsuz iletim döngüsü kurabilir
            let center = UNUserNotificationCenter.current()
            if let existing = center.delegate, existing !== self { previousDelegate = existing }
            center.delegate = self
            // Kapatılma olayı için: sunucu her görünür bildirimi bu kategoriyle gönderir
            Categories.add(UNNotificationCategory(identifier: KusProtocol.iosCategory, actions: [], intentIdentifiers: [], options: .customDismissAction))
            NotificationCenter.default.addObserver(self, selector: #selector(didBecomeActive), name: UIApplication.didBecomeActiveNotification, object: nil)
        }
    }

    func start(_ config: KusConfig) {
        if let problem = config.problem {
            Logger.error("Kus.initialize: \(problem)")
            return
        }
        // Başka uygulamaya veya sunucuya geçen cihaz aynı gövdeyle de yeniden kaydolur
        if storage.get(Keys.appId) != config.appId || storage.get(Keys.apiUrl) != config.apiUrl { storage.put(Keys.lastRegistration, nil) }
        lock.lock()
        _config = config
        lock.unlock()
        storage.put(Keys.appId, config.appId)
        storage.put(Keys.publicKey, config.publicKey)
        storage.put(Keys.apiUrl, config.apiUrl)
        install()
        refreshPermission()
        onMain {
            // Token izinden bağımsız alınır; cihaz izin verilince kaydolur
            if self.canSend { UIApplication.shared.registerForRemoteNotifications() }
        }
        queue.async { self.events.flush() }
    }

    func setConsentRequired(_ required: Bool) { storage.putBool(Keys.consentRequired, required) }

    func setConsentGiven(_ given: Bool) {
        storage.putBool(Keys.consentGiven, given)
        guard given, config != nil else { return }
        onMain { UIApplication.shared.registerForRemoteNotifications() }
        queue.async { self.events.flush() }
    }

    // MARK: - Cihaz kaydı

    func onToken(_ deviceToken: Data) {
        let token = deviceToken.map { String(format: "%02x", $0) }.joined()
        queue.async { [self] in
            if storage.get(Keys.token) != token {
                storage.put(Keys.token, token)
                publishSubscriptionState()
            }
            requestRegistration()
        }
    }

    /// Kayıt isteğini sıraya koyar. Art arda gelen istekler (birkaç etiket, login) tek kayıtta birleşir.
    func requestRegistration() {
        queue.async { [self] in
            guard !registrationQueued else { return }
            registrationQueued = true
            queue.async { [self] in
                registrationQueued = false
                register()
            }
        }
    }

    private func scheduleRegistrationRetry() {
        guard !registrationRetryScheduled else { return }
        registrationFailures += 1
        let delay = EventQueue.backoff(failures: registrationFailures, random: Double.random(in: 0...1))
        registrationRetryScheduled = true
        queue.asyncAfter(deadline: .now() + delay) { [self] in
            registrationRetryScheduled = false
            register()
        }
    }

    private func register() {
        guard let config, canSend, let token = storage.get(Keys.token) else { return }
        let permission = hasPermission
        let subscriptionId = storage.get(Keys.subscriptionId)
        // İzinsiz cihaz kaydedilmez; kayıtlıyken izni kalkan cihaz sunucuya kapalı olarak bildirilir
        if !permission && subscriptionId == nil { return }

        let sentTags = tags.take()
        let body = Registration.body(
            storage: storage,
            platform: "ios",
            token: token,
            environment: Self.apnsEnvironment,
            subscribed: Registration.subscribed(
                permission: permission,
                choice: storage.getBool(Keys.subscribedChoice),
                permissionOffSent: storage.getBool(Keys.permissionOffSent) == true
            ),
            tags: sentTags,
            device: deviceInfo()
        )
        let signature = Registration.signature(body)
        if sentTags == nil, Registration.isRecent(signature, stamp: storage.get(Keys.lastRegistration), now: Date().timeIntervalSince1970) { return }
        // Yanıtı kaybolan veya etiketli istek de sunucuyu değiştirir: eski iz kalsaydı önceki duruma dönüş (login → logout) gönderilmezdi
        storage.put(Keys.lastRegistration, nil)
        let result = Http.post(KusProtocol.subscriptionsUrl(apiUrl: config.apiUrl, appId: config.appId), publicKey: config.publicKey, body: body)
        let status = result?.status ?? 0
        let text = result.flatMap { String(data: $0.body, encoding: .utf8) } ?? ""
        switch status {
        case 200...299:
            registrationFailures = 0
            let json = result.flatMap { try? JSONSerialization.jsonObject(with: $0.body) as? [String: Any] }
            storage.put(Keys.subscriptionId, (json?["id"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? subscriptionId)
            // Sunucudaki durum (eski sunucu yalnızca id döner): getTags ve optedIn onu gösterir
            if let subscribed = json?["subscribed"] as? Bool { storage.putBool(Keys.serverSubscribed, subscribed) }
            if let serverTags = json?["tags"] as? [String: String] { tags.sync(serverTags) }
            storage.putBool(Keys.permissionOffSent, permission ? nil : true)
            if sentTags == nil { storage.put(Keys.lastRegistration, Registration.stamp(signature, now: Date().timeIntervalSince1970)) }
            Logger.debug("Cihaz kaydedildi: \(storage.get(Keys.subscriptionId) ?? "-")")
            publishSubscriptionState()
            // Kayıt bitmeden gelen olaylar (bildirime tıklanarak açılış gibi) ve Live Activity token'ları şimdi gönderilebilir
            events.flush()
            flushLiveActivityTokens()
            // Bir isteğe sığmayan etiketler
            if tags.hasPending { requestRegistration() }
        case 0, 408, 429, 500...:
            if let sentTags { tags.restore(sentTags) }
            Logger.warn(status == 0 ? "Kuş'a ulaşılamadı; kayıt yeniden denenecek" : "Kayıt başarısız: HTTP \(status); yeniden denenecek")
            scheduleRegistrationRetry()
        case 400 where sentTags != nil:
            // Etiketler kaydın tamamını düşürmesin: atılır, kayıt etiketsiz tekrarlanır
            Logger.error("Kayıt reddedildi (HTTP 400), gönderilen etiketler atıldı: \(text)")
            requestRegistration()
        default:
            // Etiketler bir sonraki kayıtla gider; sorun (anahtar, adres) düzelince kaybolmamış olurlar
            if let sentTags { tags.restore(sentTags) }
            Logger.error("Kayıt reddedildi: HTTP \(status) \(text) (appId, publicKey ve apiUrl'i kontrol edin)")
        }
    }

    // MARK: - Live Activity

    func liveActivityChange(_ change: LiveActivityTokens.Change) {
        queue.async { [self] in
            liveActivityTokens.enqueue(change)
            flushLiveActivityTokens()
        }
    }

    /// `queue` üzerinde çağrılır. Abonelik id'si yoksa kayıt başarısından sonra yeniden çağrılır.
    func flushLiveActivityTokens() {
        guard let config, canSend else { return }
        let url = KusProtocol.liveActivityTokensUrl(apiUrl: config.apiUrl, appId: config.appId)
        let outcome = liveActivityTokens.flush(subscriptionId: storage.get(Keys.subscriptionId)) { change, body in
            Http.send(url, method: change.method, publicKey: config.publicKey, body: body)
        }
        switch outcome {
        case .done, .waiting:
            break
        case .unknownSubscription:
            storage.put(Keys.lastRegistration, nil)
            requestRegistration()
        case .retry:
            guard !liveActivityRetryScheduled else { return }
            liveActivityRetryScheduled = true
            queue.asyncAfter(deadline: .now() + 60) { [self] in
                liveActivityRetryScheduled = false
                flushLiveActivityTokens()
            }
        }
    }

    private func deviceInfo() -> [String: String?] {
        var system = utsname()
        uname(&system)
        let model = withUnsafeBytes(of: &system.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        return [
            "language": storage.get(Keys.language) ?? Locale.preferredLanguages.first,
            "timezone": TimeZone.current.identifier,
            "appVersion": Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
            "osVersion": UIDevice.current.systemVersion,
            "deviceModel": model,
            "sdk": Registration.sdk,
        ]
    }

    /// Uygulamanın imzasındaki APNs ortamı: geliştirme profili sandbox'a, App Store/TestFlight production'a kaydolur.
    static let apnsEnvironment: String = {
        #if targetEnvironment(simulator)
        return "sandbox"
        #else
        // App Store kurulumunda gömülü profil yoktur
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url),
              let text = String(data: data, encoding: .isoLatin1),
              let start = text.range(of: "<plist"), let end = text.range(of: "</plist>"),
              let plist = try? PropertyListSerialization.propertyList(from: Data(text[start.lowerBound..<end.upperBound].utf8), format: nil) as? [String: Any],
              let entitlements = plist["Entitlements"] as? [String: Any]
        else { return "production" }
        return entitlements["aps-environment"] as? String == "development" ? "sandbox" : "production"
        #endif
    }()

    // MARK: - Kullanıcı, dil, etiketler, abonelik

    func login(_ externalId: String, authHash: String?) {
        let limit = KusProtocol.subscriptionLimits["externalId"]!
        guard !externalId.isEmpty, externalId.utf16.count <= limit else {
            Logger.error("Kus.login: externalId 1-\(limit) karakter olmalı; çağrı yok sayıldı")
            return
        }
        let authLimit = KusProtocol.subscriptionLimits["externalIdAuth"]!
        if let authHash, authHash.utf16.count > authLimit { Logger.error("Kus.login: authHash \(authLimit) karakterden uzun; gönderilmedi") }
        // Kayıt kuyrukta okunur: kimlik ve imza aynı kuyrukta birlikte değişir
        queue.async { [self] in
            storage.putBool(Keys.externalIdSet, true)
            storage.put(Keys.externalId, externalId)
            storage.put(Keys.externalIdAuth, authHash.flatMap { $0.utf16.count <= authLimit ? $0 : nil })
            requestRegistration()
        }
    }

    func logout() {
        queue.async { [self] in
            storage.putBool(Keys.externalIdSet, true)
            storage.put(Keys.externalId, nil)
            storage.put(Keys.externalIdAuth, nil)
            requestRegistration()
        }
    }

    func setLanguage(_ language: String) {
        queue.async { [self] in
            storage.put(Keys.language, language.isEmpty ? nil : language)
            requestRegistration()
        }
    }

    func addTags(_ values: [String: Any]) {
        tags.add(values)
        requestRegistration()
    }

    func removeTags(_ keys: [String]) {
        tags.remove(keys)
        requestRegistration()
    }

    func optIn() {
        queue.async { [self] in
            storage.putBool(Keys.subscribedChoice, true)
            requestRegistration()
            publishSubscriptionState()
        }
        // İzin yoksa izin istenir, reddedildiyse Ayarlar açılır
        if !hasPermission { requestPermission(fallbackToSettings: true, completion: nil) }
    }

    func optOut() {
        queue.async { [self] in
            storage.putBool(Keys.subscribedChoice, false)
            requestRegistration()
            publishSubscriptionState()
        }
    }

    func subscriptionState() -> KusSubscriptionState {
        KusSubscriptionState(
            id: storage.get(Keys.subscriptionId),
            token: storage.get(Keys.token),
            optedIn: Registration.optedIn(
                permission: hasPermission, choice: storage.getBool(Keys.subscribedChoice), serverSubscribed: storage.getBool(Keys.serverSubscribed)
            )
        )
    }

    /// Durum değiştiyse gözlemcilere bildirir. Kuyruk.
    private func publishSubscriptionState() {
        let current = subscriptionState()
        var previous = KusSubscriptionState(id: nil, token: nil, optedIn: false)
        if let data = storage.get(Keys.subscriptionState)?.data(using: .utf8),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            previous = KusSubscriptionState(id: json["id"] as? String, token: json["token"] as? String, optedIn: json["optedIn"] as? Bool == true)
        }
        guard previous != current else { return }
        var json: [String: Any] = ["optedIn": current.optedIn]
        json["id"] = current.id
        json["token"] = current.token
        storage.put(Keys.subscriptionState, (try? JSONSerialization.data(withJSONObject: json)).flatMap { String(data: $0, encoding: .utf8) })
        onMain { self.subscriptionObservers.forEach { $0.call(previous, current) } }
    }

    // MARK: - Bildirim izni

    /// İzni okur; değiştiyse gözlemcilere haber verir ve sunucuya bildirir.
    func refreshPermission(_ completion: ((UNAuthorizationStatus) -> Void)? = nil) {
        UNUserNotificationCenter.current().getNotificationSettings { [self] settings in
            let status = settings.authorizationStatus
            lock.lock()
            _authorization = status
            lock.unlock()
            queue.async { [self] in
                let now = Self.granted(status)
                let before = storage.getBool(Keys.permission)
                if before != now {
                    storage.putBool(Keys.permission, now)
                    if before != nil { onMain { self.permissionObservers.forEach { $0.call(now) } } }
                    publishSubscriptionState()
                    requestRegistration()
                }
            }
            if let completion { onMain { completion(status) } }
        }
    }

    func requestPermission(fallbackToSettings: Bool, provisional: Bool = false, completion: ((Bool) -> Void)?) {
        let done = { (granted: Bool) in self.onMain { completion?(granted) } }
        refreshPermission { [self] status in
            switch status {
            case .notDetermined, .provisional:
                var options: UNAuthorizationOptions = [.alert, .sound, .badge]
                if provisional { options.insert(.provisional) }
                UNUserNotificationCenter.current().requestAuthorization(options: options) { [self] granted, error in
                    if let error { Logger.warn("Bildirim izni istenemedi: \(error.localizedDescription)") }
                    if granted, canSend { onMain { UIApplication.shared.registerForRemoteNotifications() } }
                    // Çağıran sonuçta hasPermission / optedIn okuyabilir: önce durum güncellenir
                    refreshPermission { _ in done(granted) }
                }
            case .denied where fallbackToSettings:
                openSettings(done)
            default:
                done(Self.granted(status))
            }
        }
    }

    private func openSettings(_ completion: @escaping (Bool) -> Void) {
        onMain { [self] in
            let target: String
            if #available(iOS 16.0, *) { target = UIApplication.openNotificationSettingsURLString } else { target = UIApplication.openSettingsURLString }
            guard let url = URL(string: target), UIApplication.shared.canOpenURL(url) else { return completion(hasPermission) }
            settingsCallbacks.append(completion)
            UIApplication.shared.open(url)
        }
    }

    @objc private func didBecomeActive() {
        install()
        queue.async { self.flushLiveActivityTokens() }
        let callbacks = settingsCallbacks
        settingsCallbacks.removeAll()
        refreshPermission { status in callbacks.forEach { $0(Self.granted(status)) } }
    }

    // MARK: - Dinleyiciler

    /// Dinleyiciyi ana iş parçacığında listeye ekler (`added` ardından çalışır); tutamaç onu yine ana iş parçacığında çıkarır.
    private func listen<T>(_ list: ReferenceWritableKeyPath<Core, [(id: UUID, call: T)]>, _ call: T, added: (() -> Void)? = nil) -> KusListenerHandle {
        let id = UUID()
        onMain { [self] in
            self[keyPath: list].append((id, call))
            added?()
        }
        return KusListenerHandle { [weak self] in self?.onMain { self?[keyPath: list].removeAll { $0.id == id } } }
    }

    func addClickListener(_ call: @escaping (KusClickEvent) -> Void) -> KusListenerHandle {
        listen(\.clickListeners, call) { [self] in
            guard let event = pendingClick else { return }
            pendingClick = nil
            call(event)
        }
    }

    func addForegroundListener(_ call: @escaping (KusForegroundEvent) -> Void) -> KusListenerHandle { listen(\.foregroundListeners, call) }

    func addPermissionObserver(_ call: @escaping (Bool) -> Void) -> KusListenerHandle { listen(\.permissionObservers, call) }

    func addSubscriptionObserver(_ call: @escaping (KusSubscriptionState, KusSubscriptionState) -> Void) -> KusListenerHandle {
        listen(\.subscriptionObservers, call)
    }

    // MARK: - Tıklama ve bildirim merkezi

    private func click(_ notification: KusNotification, actionId: String?) {
        queue.async { self.events.add(KusProtocol.Event.clicked, notificationId: notification.notificationId) }
        let event = KusClickEvent(notification: notification, actionId: actionId)
        onMain { [self] in
            if clickListeners.isEmpty { pendingClick = event } else { clickListeners.forEach { $0.call(event) } }
            // Tıklanan bildirimin adresi açılır; Info.plist'te KusSuppressLaunchURLs kapatır
            if !Self.infoBool("KusSuppressLaunchURLs"), let link = notification.url, let url = URL(string: link) {
                UIApplication.shared.open(url) { opened in if !opened { Logger.warn("Bildirimin adresini açacak uygulama yok (\(url.scheme ?? "-"))") } }
            }
        }
    }

    func clearAll() {
        storage.put(Keys.badgeCount, nil)
        let center = UNUserNotificationCenter.current()
        center.removeAllDeliveredNotifications()
        if #available(iOS 16.0, *) {
            center.setBadgeCount(0) { error in if let error { Logger.warn("Rozet sıfırlanamadı: \(error.localizedDescription)") } }
        } else {
            onMain { UIApplication.shared.applicationIconBadgeNumber = 0 }
        }
    }
}

@available(iOSApplicationExtension, unavailable)
extension Core: UNUserNotificationCenterDelegate {
    private static let presentation: UNNotificationPresentationOptions = [.banner, .list, .sound, .badge]

    private func isKus(_ notification: UNNotification) -> Bool {
        notification.request.content.userInfo[KusProtocol.DataKey.notificationId] != nil
    }

    /// Uygulama açıkken gelen bildirim. Kuş dışındaki bildirim, varsa uygulamanın önceki delegesine bırakılır.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        guard isKus(notification) else {
            // Önceki delege yoksa iOS'un varsayılanı: uygulama açıkken gösterilmez
            guard let previous = previousDelegate,
                  previous.responds(to: #selector(UNUserNotificationCenterDelegate.userNotificationCenter(_:willPresent:withCompletionHandler:)))
            else { return completionHandler([]) }
            previous.userNotificationCenter?(center, willPresent: notification, withCompletionHandler: completionHandler)
            return
        }
        // Dinleyici listeleri ana iş parçacığına ait; iOS bu geri çağırmanın iş parçacığını belgelemez
        onMain { [self] in presentKus(notification, completionHandler: completionHandler) }
    }

    private func presentKus(_ notification: UNNotification, completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        let parsed = Payload.parse(notification.request.content.userInfo, requestIdentifier: notification.request.identifier)
        let show = { [self] (shown: Bool) in
            if shown { queue.async { self.events.add(KusProtocol.Event.displayed, notificationId: parsed.notificationId) } }
            completionHandler(shown ? Self.presentation : [])
        }
        guard !foregroundListeners.isEmpty else { return show(true) }
        let event = KusForegroundEvent(notification: parsed, show: show)
        foregroundListeners.forEach { $0.call(event) }
        // Dinleyici engellemediyse gösterilir; engellediyse display() için süre tanınır, sonra bildirim atılır
        event.afterListeners()
        if event.isPrevented {
            DispatchQueue.main.asyncAfter(deadline: .now() + KusForegroundEvent.decisionSeconds) { event.expire() }
        }
    }

    /// Bildirime tıklandı veya (customDismissAction kategorili bildirim) kapatıldı.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        guard isKus(response.notification) else {
            guard let previous = previousDelegate,
                  previous.responds(to: #selector(UNUserNotificationCenterDelegate.userNotificationCenter(_:didReceive:withCompletionHandler:)))
            else { return completionHandler() }
            previous.userNotificationCenter?(center, didReceive: response, withCompletionHandler: completionHandler)
            return
        }
        let notification = Payload.parse(response.notification.request.content.userInfo, requestIdentifier: response.notification.request.identifier)
        switch response.actionIdentifier {
        case UNNotificationDismissActionIdentifier:
            queue.async { self.events.add(KusProtocol.Event.dismissed, notificationId: notification.notificationId) }
        case UNNotificationDefaultActionIdentifier:
            click(notification, actionId: nil)
        default:
            click(notification, actionId: response.actionIdentifier)
        }
        completionHandler()
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, openSettingsFor notification: UNNotification?) {
        previousDelegate?.userNotificationCenter?(center, openSettingsFor: notification)
    }
}
#endif
