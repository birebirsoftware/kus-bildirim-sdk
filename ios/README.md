# Kuş Bildirim iOS SDK'sı

Swift Package Manager: bu repo, ürün `KusBildirim`, sürüm `0.1.0`'dan itibaren. iOS 14+.

React Native uygulamaları bu paketi ayrıca kurmaz: `@birebirsoft/kus-react-native` aynı kaynakları içerir.

## Kurulum

1. Xcode: **File → Add Package Dependencies…** → `https://github.com/birebirsoftware/kus-bildirim-sdk`, ürün `KusBildirim`.
2. Hedefin **Signing & Capabilities** sekmesinde **Push Notifications** ve **Background Modes → Remote notifications**.
3. `application(_:didFinishLaunchingWithOptions:)`:

   ```swift
   import KusBildirim

   Kus.initialize(KusConfig(appId: "…", publicKey: "kus_pub_…", apiUrl: "https://push.ornek.com"))
   ```

   Adres ve anahtar `Info.plist`'te (`KusApiUrl`, `KusPublicKey`) durabilir; o zaman `Kus.initialize(appId: "…")` yeterlidir.

SDK, push token'ı için AppDelegate'e kendiliğinden bağlanır ve bildirim merkezinin delegesi olur. Önceki delege korunur, Kuş dışı bildirimler ona iletilir. Otomatik bağlama `Info.plist`'te `KusDisableSwizzling` = `YES` ile kapatılır; o zaman token elle verilir:

```swift
func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
    Kus.didRegisterForRemoteNotifications(deviceToken: deviceToken)
}
```

## Kullanım

```swift
Kus.requestPermission(fallbackToSettings: true) { granted in }
Kus.login("musteri-123")
Kus.addTags(["seviye": "gold"])
let handle = Kus.addClickListener { event in /* event.notification.data, event.url */ }
Kus.addForegroundListener { event in if event.notification.data["sessiz"] as? String == "1" { event.preventDefault() } }
```

Bildirimin `url`'si tıklanınca açılır; `Info.plist`'te `KusSuppressLaunchURLs` = `YES` ise açılmaz.

## Notification Service Extension

Uygulama kapalıyken "görüntülendi" olayı, bildirimdeki görsel, butonlar (`buttons`) ve rozet artışı (`ios_badgeType: "Increase"`) için. Butona tıklanınca tıklama olayında `actionId` butonun id'sidir. Rozet sayacı App Group'ta tutulur; `clearAllNotifications` sıfırlar.

1. **File → New → Target → Notification Service Extension**; eklenti hedefine de `KusBildirim` ürünü eklenir.
2. İki hedefe aynı App Group eklenir; iki `Info.plist`'e `KusAppGroup` anahtarı bu değerle yazılır.
3. Eklentinin sınıfı:

   ```swift
   import KusBildirim

   class NotificationService: KusNotificationServiceExtension {}
   ```
