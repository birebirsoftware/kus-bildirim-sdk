#if os(iOS)
import ObjectiveC
import UIKit

/// APNs token'ı uygulamanın AppDelegate'ine kod eklemeden almak için token geri çağırmalarına (OneSignal'deki gibi) kanca
/// atar: SDK token'ı alır, sonra uygulamanın kendi kodu (varsa) aynen çalışır. Info.plist'te `KusDisableSwizzling` kapatır;
/// o zaman uygulama `Kus.didRegisterForRemoteNotifications(deviceToken:)` çağırır.
@available(iOSApplicationExtension, unavailable)
enum AppDelegateHooks {
    private typealias TokenFn = @convention(c) (AnyObject, Selector, UIApplication, Data) -> Void
    private typealias FailFn = @convention(c) (AnyObject, Selector, UIApplication, Error) -> Void

    private static var installed = false

    /// Ana iş parçacığında, bir kez.
    static func install() {
        guard !installed else { return }
        guard let delegate = UIApplication.shared.delegate else {
            Logger.warn("AppDelegate bulunamadı; token için Kus.didRegisterForRemoteNotifications(deviceToken:) çağrılmalı")
            return
        }
        installed = true
        let cls: AnyClass = type(of: delegate)

        let tokenSelector = #selector(UIApplicationDelegate.application(_:didRegisterForRemoteNotificationsWithDeviceToken:))
        let originalToken = class_getInstanceMethod(cls, tokenSelector).map { unsafeBitCast(method_getImplementation($0), to: TokenFn.self) }
        let token: @convention(block) (AnyObject, UIApplication, Data) -> Void = { target, application, deviceToken in
            Core.shared.onToken(deviceToken)
            originalToken?(target, tokenSelector, application, deviceToken)
        }
        replace(cls, tokenSelector, imp_implementationWithBlock(token), types: "v@:@@")

        let failSelector = #selector(UIApplicationDelegate.application(_:didFailToRegisterForRemoteNotificationsWithError:))
        let originalFail = class_getInstanceMethod(cls, failSelector).map { unsafeBitCast(method_getImplementation($0), to: FailFn.self) }
        let fail: @convention(block) (AnyObject, UIApplication, Error) -> Void = { target, application, error in
            Logger.warn("APNs token alınamadı: \(error.localizedDescription) (Push Notifications yeteneği açık mı?)")
            originalFail?(target, failSelector, application, error)
        }
        replace(cls, failSelector, imp_implementationWithBlock(fail), types: "v@:@@")
    }

    /// Sınıf metodu kendisi tanımlamıyorsa eklenir (üst sınıfın metodu yukarıda yakalanıp çağrılır), tanımlıyorsa değiştirilir.
    private static func replace(_ cls: AnyClass, _ selector: Selector, _ imp: IMP, types: String) {
        if !class_addMethod(cls, selector, imp, types), let method = class_getInstanceMethod(cls, selector) {
            method_setImplementation(method, imp)
        }
    }
}
#endif
