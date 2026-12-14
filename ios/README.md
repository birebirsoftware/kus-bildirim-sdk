# Kuş Bildirim iOS SDK'sı

Swift Package Manager: bu repo, ürün `KusBildirim`, güncel sürüm `0.1.1`. iOS 14+.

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

## Live Activity

Live Activity desteği 0.1.1'den sonraki sürümle gelir; 0.1.1 paketlerinde yok.

Live Activity, kilit ekranında ve Dynamic Island'da duran canlı karttır (sipariş durumu, maç skoru gibi). SDK aktivitelerin push token'larını Kuş'a kaydeder. Aktiviteyi başlatan, güncelleyen ve bitiren gönderimler sunucudan, Kuş API'siyle ya da OneSignal uyumlu API ile yapılır.

Şartlar:

- Uygulama içinden başlatılan aktivitenin uzaktan güncellenmesi iOS 16.1, uzaktan başlatma (push-to-start) iOS 17.2 ister.
- Kuş'taki uygulamaya APNs `.p8` anahtarı yüklenmiş olmalı. Apple Live Activity push'unu sertifikayla göndermeye izin vermiyor.
- Uygulamanın `Info.plist`'inde `NSSupportsLiveActivities` = `YES`.

### Widget eklentisi

1. Widget eklentisi hedefine `KusLiveActivities` ürünü eklenir (**File → Add Package Dependencies…** sırasında ya da hedefin **Frameworks** listesinden). Bu modülde yalnızca türler var, eklentide güvenle kullanılır.
2. Attributes türü `KusLiveActivityAttributes`'a uyar ve `kus` alanını taşır. Sunucu bu alanı uzaktan başlatmada kendisi doldurur:

   ```swift
   import ActivityKit
   import KusLiveActivities

   struct SiparisAttributes: KusLiveActivityAttributes {
       struct ContentState: KusLiveActivityContentState {
           var durum: String
           var kus: KusLiveActivityContentStateData?
       }
       var no: String
       var kus: KusLiveActivityAttributeData
   }
   ```

   Sunucudaki `activityType` bu türün adıdır (`SiparisAttributes`). `eventAttributes` attributes'un, `eventUpdates` `ContentState`'in alanlarına çözülür.

3. Karta dokunulunca tıklamanın sayılması için widget'ın adresine Kuş'un bildirim id'si eklenir:

   ```swift
   .widgetURL(KusLiveActivityLink.url(URL(string: "uygulama://siparis/42")!, state: context.state.kus))
   ```

### Uygulama

`Kus.initialize`'dan sonra, her açılışta bir kez:

```swift
if #available(iOS 16.1, *) {
    Kus.LiveActivities.setup(SiparisAttributes.self)
}
```

SDK o türün aktivitelerini izler. Push-to-start token'ını ve her aktivitenin güncelleme token'ını Kuş'a kaydeder, aktivite bitince token'ı siler. Cihaz henüz Kuş'a kaydolmadıysa ya da ağ yoksa token'lar saklanır ve sonra gönderilir.

Uygulama içinden başlatırken aktivite kimliği verilir. Sunucu güncellemeleri bu kimliğe gönderir:

```swift
let attributes = SiparisAttributes(no: "42", kus: .create(activityId: "siparis-42"))
_ = try Activity.request(attributes: attributes, content: .init(state: .init(durum: "hazırlanıyor"), staleDate: nil), pushType: .token)
```

Widget adresiyle açılan uygulamada tıklama bildirilir. `trackClick` Kuş parametresini silip adresi geri verir:

```swift
.onOpenURL { url in
    let url = Kus.LiveActivities.trackClick(url)
    // url ile sayfayı aç
}
```

Kendi attributes türünü yazmak istemeyen uygulama hazır `DefaultLiveActivityAttributes` türünü kullanır. Alanlar `data` sözlüğünden okunur (`context.state.data["message"]?.asDict()?["en"]?.asString()`). Uygulamada `Kus.LiveActivities.setupDefault()` çağrılır, uygulama içinden başlatmak için `Kus.LiveActivities.startDefault("siparis-42", attributes: [...], content: [...])` kullanılır. Sunucuda `activityType` `DefaultLiveActivityAttributes`, `eventAttributes` ve `eventUpdates` `{ "data": { ... } }` biçimindedir.

Token'ları kendisi izleyen uygulama `setup` yerine şu çağrıları kullanır: `Kus.LiveActivities.enter(activityId, withToken:)`, `exit(activityId)`, `setPushToStartToken(SiparisAttributes.self, withToken:)`, `removePushToStartToken(SiparisAttributes.self)`. Token, `Data`'nın onaltılık metnidir. Aktivite kimliği boş olamaz, `/` içeremez. Güncellemeler Kuş API'siyle gönderilecekse kimlik `start` da olamaz.

Live Activity bildirim izni gerektirmez, ama Kuş yalnızca kayıtlı ve aboneliği açık iOS cihaza gönderir. Panelde Live Activity gönderimi, olay (Başlat, Güncelle, Bitir) ve aktivite kimliğiyle Bildirimler listesinde görünür. Cihazda "görüntülendi" sayılmaz. Gönderim, başarısız ve tıklama sayıları tutulur.

### OneSignal'den geçiş

| OneSignal | Kuş |
| --- | --- |
| `import OneSignalLiveActivities` | `import KusLiveActivities` |
| `OneSignalLiveActivityAttributes` | `KusLiveActivityAttributes` |
| `OneSignalLiveActivityContentState` | `KusLiveActivityContentState` |
| `onesignal` alanı | `kus` alanı |
| `OneSignalLiveActivityAttributeData.create(activityId:)` | `KusLiveActivityAttributeData.create(activityId:)` |
| `OneSignalLiveActivityContentStateData` | `KusLiveActivityContentStateData` |
| `OneSignal.LiveActivities.setup(...)` / `enter` / `exit` | `Kus.LiveActivities.setup(...)` / `enter` / `exit` |
| `DefaultLiveActivityAttributes` | Aynı adla `KusLiveActivities` modülünde |

Sunucu tarafında yalnızca adres ve anahtar değişir. Kuş, OneSignal'in "Start Live Activity" ve "Update Live Activity" gövdelerini aynen kabul eder.
