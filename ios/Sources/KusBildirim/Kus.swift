#if os(iOS)
import UIKit

/// Kuş Bildirim iOS SDK'sı.
///
/// ```swift
/// // AppDelegate.application(_:didFinishLaunchingWithOptions:)
/// Kus.initialize(KusConfig(appId: "…", publicKey: "kus_pub_…", apiUrl: "https://push.ornek.com"))
/// Kus.requestPermission(fallbackToSettings: true) { granted in }
/// Kus.login("musteri-123")
/// Kus.addClickListener { event in }
/// ```
///
/// Çağrılar beklemez ve hata fırlatmaz; ağ işi arka planda yürür, sonuç günlüğe ("com.birebirsoft.kus") yazılır.
/// AppDelegate'e token kodu gerekmez (bkz. `KusDisableSwizzling`).
@available(iOSApplicationExtension, unavailable)
public enum Kus {
    private static var core: Core { Core.shared }

    /// Günlük seviyesi; varsayılan yalnızca uyarı ve hatalar.
    public static var logLevel: KusLogLevel {
        get { Logger.level }
        set { Logger.level = newValue }
    }

    /// Uygulama açılışında, `application(_:didFinishLaunchingWithOptions:)` içinde bir kez çağrılır. Daha geç çağrılırsa
    /// bildirime tıklanarak açılıştaki tıklama kaçabilir.
    public static func initialize(_ config: KusConfig) {
        core.start(config)
    }

    /// OneSignal'deki gibi yalnızca uygulama id'siyle: verilmeyen `publicKey` ve `apiUrl` Info.plist'teki `KusPublicKey`
    /// ve `KusApiUrl` anahtarlarından okunur.
    public static func initialize(appId: String, publicKey: String? = nil, apiUrl: String? = nil) {
        let info = { (key: String, given: String?) in
            given.flatMap { $0.isEmpty ? nil : $0 } ?? Bundle.main.object(forInfoDictionaryKey: key) as? String ?? ""
        }
        initialize(KusConfig(appId: appId, publicKey: info("KusPublicKey", publicKey), apiUrl: info("KusApiUrl", apiUrl)))
    }

    /// Bildirim merkezi delegesini ve token kancasını `initialize`'dan önce kurar (React Native köprüsü açılışta çağırır).
    public static func setupEarly() {
        core.install()
    }

    // MARK: - Rıza (consent)

    /// true ise `consentGiven = true` olana kadar hiçbir istek gitmez. `initialize`'dan önce verilir.
    public static var consentRequired: Bool {
        get { core.consentRequired }
        set { core.setConsentRequired(newValue) }
    }

    /// Kullanıcının rızası. Kalıcıdır; sonraki açılışlarda yeniden verilmesi gerekmez.
    public static var consentGiven: Bool {
        get { core.consentGiven }
        set { core.setConsentGiven(newValue) }
    }

    // MARK: - Kullanıcı

    /// Cihazı kendi sisteminizdeki kullanıcıya bağlar. Panelde kullanıcı doğrulaması açıksa `authHash` gerekir: sunucunuzun
    /// ürettiği `HMAC-SHA256(kimlik anahtarı, externalId)` (hex). Verilmezse cihaz kaydolur ama kullanıcıya bağlanmaz.
    public static func login(_ externalId: String, authHash: String? = nil) {
        core.login(externalId, authHash: authHash)
    }

    public static func logout() {
        core.logout()
    }

    /// Son `login` değeri; çıkış yapıldıysa veya bu kurulumda hiç login olmadıysa nil.
    public static var externalId: String? { core.storage.get(Keys.externalId) }

    /// Cihazın dili yerine kullanılacak dil ("tr", "en"); çok dilli bildirimde içerik buna göre seçilir.
    public static func setLanguage(_ language: String) {
        core.setLanguage(language)
    }

    // MARK: - Etiketler

    public static func addTag(_ key: String, _ value: Any) {
        addTags([key: value])
    }

    /// Etiket ekler veya günceller; boş metin anahtarı siler. Değer metin, sayı veya mantıksal değer olabilir.
    public static func addTags(_ values: [String: Any]) {
        core.addTags(values)
    }

    public static func removeTag(_ key: String) {
        removeTags([key])
    }

    public static func removeTags(_ keys: [String]) {
        core.removeTags(keys)
    }

    /// Bu kurulumda SDK ile eklenen etiketler; sunucudaki diğer etiketleri (ör. OneSignal'den aktarılanlar) içermez.
    public static func getTags() -> [String: String] {
        core.tags.get()
    }

    // MARK: - Push aboneliği

    /// Kuş'taki abonelik id'si; cihaz ilk kez kaydolana kadar nil.
    public static var subscriptionId: String? { core.storage.get(Keys.subscriptionId) }

    public static var pushToken: String? { core.storage.get(Keys.token) }

    /// Bildirim izni var ve uygulama içinden kapatılmamış.
    public static var optedIn: Bool { core.subscriptionState().optedIn }

    /// Bildirimleri uygulama içinden açar; izin yoksa ister.
    public static func optIn() {
        core.optIn()
    }

    /// Bildirimleri uygulama içinden kapatır: cihaz kayıtlı kalır, bildirim gönderilmez. Karar sunucuda da saklanır.
    public static func optOut() {
        core.optOut()
    }

    @discardableResult
    public static func addSubscriptionObserver(_ observer: @escaping (_ previous: KusSubscriptionState, _ current: KusSubscriptionState) -> Void) -> KusListenerHandle {
        core.addSubscriptionObserver(observer)
    }

    // MARK: - Bildirim izni

    /// Son okunan izin durumu (uygulama her öne geldiğinde yenilenir).
    public static var hasPermission: Bool { core.hasPermission }

    /// İzin durumunu sistemden okur.
    public static func getPermissionStatus(_ completion: @escaping (UNAuthorizationStatus) -> Void) {
        core.refreshPermission(completion)
    }

    /// İzin penceresini gösterir; sonuç ana iş parçacığında döner. `fallbackToSettings`: daha önce reddedildiyse
    /// uygulamanın bildirim ayarlarını açar, kullanıcı dönünce sonucu verir.
    public static func requestPermission(fallbackToSettings: Bool = false, completion: ((Bool) -> Void)? = nil) {
        core.requestPermission(fallbackToSettings: fallbackToSettings, completion: completion)
    }

    /// Kullanıcıya sormadan, bildirim merkezine sessizce gelen geçici izin (iOS 12+).
    public static func registerForProvisionalAuthorization(_ completion: ((Bool) -> Void)? = nil) {
        core.requestPermission(fallbackToSettings: false, provisional: true, completion: completion)
    }

    @discardableResult
    public static func addPermissionObserver(_ observer: @escaping (Bool) -> Void) -> KusListenerHandle {
        core.addPermissionObserver(observer)
    }

    // MARK: - Bildirimler

    /// Bildirime tıklanınca ana iş parçacığında çağrılır. Uygulama tıklamayla açıldıysa tıklama ilk dinleyiciye verilir.
    @discardableResult
    public static func addClickListener(_ listener: @escaping (KusClickEvent) -> Void) -> KusListenerHandle {
        core.addClickListener(listener)
    }

    /// Uygulama açıkken gelen bildirim için; bkz. `KusForegroundEvent`.
    @discardableResult
    public static func addForegroundListener(_ listener: @escaping (KusForegroundEvent) -> Void) -> KusListenerHandle {
        core.addForegroundListener(listener)
    }

    /// Bildirim merkezindeki bildirimleri kaldırır ve uygulama simgesindeki sayıyı sıfırlar.
    public static func clearAll() {
        core.clearAll()
    }

    // MARK: - Swizzling kapalıysa

    /// Info.plist'te `KusDisableSwizzling` açıksa AppDelegate'in token geri çağırmasından çağrılır.
    public static func didRegisterForRemoteNotifications(deviceToken: Data) {
        core.onToken(deviceToken)
    }
}
#endif
