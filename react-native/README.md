# @birebirsoft/kus-react-native

Kuş Bildirim'in React Native SDK'sı. Kuş'un Android ve iOS SDK'larının üzerinde ince bir katmandır. Bildirim iznini ister ve cihazı Kuş'a kaydeder. Bildirimleri gösterir, tıklanınca haber verir ve görüntülenme, tıklanma, kapatılma olaylarını Kuş'a bildirir. Bu işler native tarafta yapıldığı için uygulama kapalıyken de çalışır.

`react-native-onesignal` yerine geçer: aynı `OneSignal` nesnesi dışa açılır (bkz. "OneSignal'den geçiş").

## Gereksinimler

- React Native 0.80 veya üstü, New Architecture (0.82'den beri tek mimari). Expo SDK 54 ve üstü.
- Android: minSdk 24, Firebase projesi (`google-services.json`).
- iOS: 15.1, Push Notifications yeteneği. iOS'ta Firebase gerekmez: Kuş doğrudan Apple'a gönderir.

## Kurulum

```bash
npm install @birebirsoft/kus-react-native
```

### Expo

`app.json`:

```json
{
  "expo": {
    "android": { "googleServicesFile": "./google-services.json" },
    "plugins": [
      ["@birebirsoft/kus-react-native", { "mode": "production", "apiUrl": "https://push.ornek.com", "publicKey": "kus_pub_…" }]
    ]
  }
}
```

Ardından `npx expo prebuild`. Expo Go'da çalışmaz, development build gerekir. Plugin seçenekleri:

| Seçenek | Anlamı |
| --- | --- |
| `mode` | APNs ortamı: geliştirmede `development` (varsayılan), mağaza ve TestFlight için `production` |
| `apiUrl`, `publicKey` | Verilirse `initialize`'a yalnızca uygulama id'si yazılır |
| `appGroup` | Notification Service Extension ile paylaşılan App Group (bkz. "iOS: arka planda görüntülenme ve görsel") |
| `suppressLaunchURLs` | `true`: bildirim adresleri SDK tarafından açılmaz (bkz. "Adresler") |
| `disableSwizzling` | `true`: iOS'ta AppDelegate yöntemleri otomatik bağlanmaz (bkz. "AppDelegate") |

### Expo olmayan (bare) uygulama

- **Android:** Firebase'deki `google-services.json` `android/app/` altına konur ve Google Services Gradle eklentisi eklenir (Firebase belgesindeki adımlar). İsteğe bağlı olarak adres ve anahtar `AndroidManifest.xml`'e yazılır:

  ```xml
  <application>
    <meta-data android:name="com.birebirsoft.kus.apiUrl" android:value="https://push.ornek.com" />
    <meta-data android:name="com.birebirsoft.kus.publicKey" android:value="kus_pub_…" />
  </application>
  ```

- **iOS:** Xcode'da hedefin **Signing & Capabilities** sekmesinde **Push Notifications** ve **Background Modes → Remote notifications** açılır. Sonra `cd ios && pod install`. İsteğe bağlı olarak `Info.plist`'e `KusApiUrl` ve `KusPublicKey` yazılır.

## Kullanım

```ts
import Kus from "@birebirsoft/kus-react-native";

Kus.initialize({ appId: "…", publicKey: "kus_pub_…", apiUrl: "https://push.ornek.com" });
await Kus.requestPermission(); // izin penceresi; verilirse cihaz kaydolur

Kus.login("musteri-123"); // cihazı kendi kullanıcınıza bağlar
Kus.logout();

const stop = Kus.addClickListener(({ notification, url }) => {
  console.log(notification.notificationId, notification.data);
});
```

`publicKey` uygulamanın içine gömülebilir: yalnızca cihaz kaydı yapabilir ve bildirim olaylarını bildirebilir. Bildirim gönderen `kus_sk_` anahtarı sunucuda kalır. Native yapılandırmada adres ve anahtar varsa `Kus.initialize({ appId })` yeterlidir.

`initialize`'dan önce yapılan çağrılar (etiket, `login`...) bekletilir ve başlatılınca uygulanır. Durum (abonelik id'si, etiketler, kararlar) cihazda saklanır; uygulama yeniden açıldığında kaldığı yerden devam eder. Cihaz kaydı yalnızca bir şey değişince (token, kullanıcı, etiket, dil, izin, uygulama sürümü...) ve en az günde bir kez gider; her açılışta sunucuya istek atılmaz.

Diğer çağrılar:

```ts
Kus.addTags({ seviye: "gold", sehir: "izmir" }); // etiketlere göre hedefleme (OneSignal filtreleri)
Kus.removeTag("sehir");
await Kus.getTags(); // { seviye: "gold" }

Kus.optOut(); // bildirimleri uygulama içinden kapatır
Kus.optIn(); // açar; izin yoksa ister

Kus.setLanguage("en"); // çok dilli bildirimde cihazın dili yerine bu dil kullanılır
Kus.clearAll(); // bildirim merkezini ve simgedeki sayıyı temizler

await Kus.getSubscriptionId(); // Kuş abonelik id'si; kayıt bitene kadar null
Kus.addSubscriptionObserver((previous, current) => {}); // id, token veya optedIn değişince
Kus.addPermissionObserver((granted) => {}); // izin değişince (uygulama ön plana dönünce de denetlenir)

// Uygulama açıkken gelen bildirim: dinleyici döndükten sonra gösterilir, preventDefault durdurur
Kus.addForegroundListener((event) => {
  if (event.notification.data.sessiz === "1") event.preventDefault();
});
```

Rıza (GDPR) gerekiyorsa `Kus.setConsentRequired(true)` `initialize`'dan önce çağrılır. `Kus.setConsentGiven(true)` gelene kadar hiçbir istek gitmez. Karar cihazda saklanır.

### Adresler

Bildirimin `url`'si tıklanınca SDK tarafından açılır: deep link uygulamanın kendisinde, web adresi tarayıcıda. Güvenlik için `file:`, `content:`, `intent:` ve `javascript:` adresleri açılmaz. Uygulama adresi kendisi yönetecekse otomatik açma kapatılır: Expo plugin'de `suppressLaunchURLs: true`, Android'de `com.birebirsoft.kus.suppressLaunchURLs` meta-data'sı (`true`), iOS'ta `Info.plist`'te `KusSuppressLaunchURLs` (`YES`). Adres tıklama olayında (`url`) yine gelir. Uygulama kapalıyken tıklanan deep link, JavaScript henüz yüklenmediği için iOS'ta React Native `Linking`'e ulaşmayabilir. Yönlendirmeyi tıklama dinleyicisindeki `url` ile yapan uygulama otomatik açmayı kapatmalıdır: aksi halde adres iki kez işlenir.

### Kullanıcı doğrulaması

`publicKey` uygulamanın içinde durduğu için herkes okuyabilir. Doğrulama kapalıyken biri kendi telefonunu başka bir müşterinizin kimliğiyle (`login("musteri-123")`) kaydedip ona giden bildirimleri alabilir. Kullanıcı numaralarınız tahmin edilebiliyorsa (sıralı veritabanı id'si gibi) doğrulamayı açın.

Panelde **Uygulama ayarları → Kullanıcı doğrulaması → Aç** bir kimlik anahtarı (`kus_id_…`) üretir. Anahtar sunucunuzda kalır. Kullanıcı giriş yapınca sunucunuz imzayı hesaplar ve uygulamaya döner:

```ts
// sunucu (Node.js)
import { createHmac } from "node:crypto";
const authHash = createHmac("sha256", process.env.KUS_IDENTITY_SECRET).update(user.id).digest("hex");
```

```ts
// uygulama
Kus.login(user.id, authHash);
```

İmza eksik ya da yanlışsa cihaz yine kaydolur ve herkese giden bildirimleri alır, ama kullanıcıya bağlanmaz: `externalIds` ile gönderilen bildirim ona gitmez. Böylece imzayı henüz göndermeyen eski uygulama sürümleri bozulmaz. OneSignal'in eski Identity Verification'ını kullandıysanız hesap aynıdır, yalnızca anahtar değişir. `setExternalUserId(id, authHash)` ve `OneSignal.login(id, authHash)` bu imzayı gönderir.

### Etiketler

Etiketler cihaz kaydıyla birlikte gider (`tags`). Sunucu gelenleri var olanlarla birleştirir. Bu yüzden SDK yalnızca değişiklikleri gönderir; silme boş metin olarak gider. Sayı ve mantıksal değerler metne çevrilir. Sunucunun sınırlarını aşan anahtar (128 karakter) ve değerler (255 karakter) uyarıyla atlanır.

- Bekleyen değişiklikler cihazda saklanır. İzin verilmeden, `initialize`'dan önce veya çevrimdışıyken eklenenler cihaz kaydolunca gönderilir.
- `getTags()` cihazın sunucudaki etiketlerini (OneSignal'den aktarılanlar dahil) son kayıt yanıtından döner; henüz gönderilmemiş değişiklikler de üstüne yansır. Müşteri sunucusunun kullanıcıya yazdığı etiketler bu listede yoktur.
- Ağ veya sunucu hatasında değişiklik sonraki denemede tekrar gider. Sunucu etiketleri reddederse (400) etiketsiz kayıt bir kez denenir. Böylece hatalı bir etiket cihaz kaydını durdurmaz.

### Bildirimleri kapatma

`optOut()` cihazı silmez: kayıt `subscribed: false` ile gider, cihaz `unsubscribed` olur ve bildirim almaz. `optIn()` kaydı `subscribed: true` ile gönderir ve cihazı yeniden etkinleştirir. Karar cihazda saklanır. Kullanıcı sistem ayarlarından izni kaldırırsa cihaz `subscribed: false` olarak bildirilir; izin geri gelince yeniden açılır.

Hiç karar verilmemişse kayıt `subscribed` alanını göndermez ve sunucu cihazın son durumunu korur. OneSignal'de bildirimleri kapatmış olup Kuş'a `unsubscribed` aktarılan cihazlar, Kuş SDK'lı sürümde de `optIn()` çağrılana kadar kapalı kalır.

### iOS: arka planda görüntülenme ve görsel

Uygulama kapalıyken gelen bildirimi iOS kendisi gösterir. "Görüntülendi" olayı ve bildirimdeki görsel için uygulamaya bir **Notification Service Extension** eklenir:

1. Xcode: **File → New → Target → Notification Service Extension** (ör. `NotificationService`).
2. Uygulama ve eklenti hedeflerine aynı App Group eklenir (`group.com.ornek.uygulama`). Her ikisinin `Info.plist`'ine `KusAppGroup` anahtarı bu değerle yazılır (Expo'da plugin'in `appGroup` seçeneği uygulama tarafını yazar).
3. `ios/Podfile`:

   ```ruby
   target 'NotificationService' do
     pod 'KusBildirimExtension', :path => '../node_modules/@birebirsoft/kus-react-native'
   end
   ```

4. Eklentinin sınıfı:

   ```swift
   import KusBildirim

   class NotificationService: KusNotificationServiceExtension {}
   ```

Eklenti olmadan bildirimler yine gelir ve tıklanır. Yalnızca arka planda görüntülenme sayılmaz ve görsel gösterilmez. iOS eklentiyi yalnızca push `mutable-content` taşıdığında çalıştırır; Kuş bunu bugün yalnızca görselli bildirimde koyar, bu yüzden görselsiz bildirimin arka plandaki görüntülenmesi henüz sayılmaz.

### AppDelegate

iOS SDK'sı, push token'ını almak için uygulamanın AppDelegate'ine kendiliğinden bağlanır (OneSignal gibi). Bu kapatılırsa (`KusDisableSwizzling`), AppDelegate'te token SDK'ya verilir:

```swift
func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
  Kus.didRegisterForRemoteNotifications(deviceToken: deviceToken)
}
```

Bildirim merkezinin delegesi de SDK'dır. Uygulamanın önceden kurduğu delege korunur ve Kuş dışı bildirimler ona iletilir.

## Olay takibi

SDK, panelde "gönderildi → görüntülendi → tıklandı" sayılarının çıkması için olayları kendiliğinden Kuş'a bildirir (`POST /v1/apps/:appId/events`). Ek kod gerekmez.

| Olay | Android | iOS |
| --- | --- | --- |
| Tıklandı | Her durumda | Her durumda |
| Görüntülendi | Bildirimi SDK gösterdiğinde: uygulama açıkken her zaman, kapalıyken sunucu yalnızca veri gönderirse | Uygulama açıkken; kapalıyken Notification Service Extension ile |
| Kapatıldı | Bildirimi SDK gösterdiğinde, kaydırıp silinince | Bildirilmez |

Kurallar:

- Uygulama açıkken gösterilmeyen bildirim (`preventDefault` sonrası `display` çağrılmadı) görüntülenmiş sayılmaz.
- Aynı bildirim aynı cihazda her olay türü için bir kez sayılır. Tekrar eden dokunuşlar ve yeniden denemeler sayıyı değiştirmez (sunucu da tekrarı ayıklar).
- Olaylar cihazda saklanır ve cihaz kaydı (abonelik id'si) tamamlanınca toplu gönderilir.
- Ağ hatasında ve sunucu hatalarında 2 sn'den 5 dk'ya kadar artan aralıklarla 10 kez denenir, sonra atılır. Kuyrukta en fazla 100 olay bekler; dolunca en eskisi atılır.
- Olay gönderimi hiçbir zaman hata fırlatmaz ve bildirim dinleyicilerini bekletmez.

## OneSignal'den geçiş

`react-native-onesignal` kullanan uygulamada kod aynı kalır: SDK, OneSignal'in v5 yüzeyini ve v4'ün çağrılarını taşıyan bir `OneSignal` nesnesi dışa açar. Değişen iki şey var: import satırı ve `initialize`'a verilen uygulama id'si. Adres ve anahtar native yapılandırmadan (Expo plugin, meta-data, Info.plist) ya da `initialize`'ın ikinci argümanından gelir.

Önce (v5):

```ts
import { LogLevel, OneSignal } from "react-native-onesignal";

OneSignal.Debug.setLogLevel(LogLevel.Verbose);
OneSignal.initialize("ONESIGNAL_APP_ID");
OneSignal.Notifications.requestPermission(true);
OneSignal.login(user.id);
OneSignal.User.addTags({ seviye: "gold" });

OneSignal.Notifications.addEventListener("click", (event) => {
  console.log(event.notification.additionalData);
});
OneSignal.Notifications.addEventListener("foregroundWillDisplay", (event) => {
  event.preventDefault();
  if (event.getNotification().additionalData?.sessiz !== "1") event.getNotification().display();
});
```

Sonra:

```ts
import { LogLevel, OneSignal } from "@birebirsoft/kus-react-native";

OneSignal.Debug.setLogLevel(LogLevel.Verbose);
OneSignal.initialize("KUS_APP_ID"); // ya da initialize("KUS_APP_ID", { apiUrl, publicKey })
// gerisi aynı
```

Import satırının da değişmemesi istenirse `package.json`'da npm takma adı kullanılabilir: `"react-native-onesignal": "npm:@birebirsoft/kus-react-native@^0.1.0"`.

v4 uygulamasında (`import OneSignal from "react-native-onesignal"`) import `import { OneSignal } from "@birebirsoft/kus-react-native"` olur. `OneSignal.setAppId(appId)` ve gerisi (`setNotificationOpenedHandler`, `sendTags`...) aynı kalır.

Adımlar:

1. `react-native-onesignal` paketini ve (Expo'da) `app.json`'daki `onesignal-expo-plugin`'i kaldırın. İki SDK aynı anda token ve bildirim işleyicisi için yarışır. Ardından "Kurulum" bölümündeki adımlar.
2. Android'de OneSignal'in kullandığı Firebase projesinin `google-services.json`'ı kalır. Kuş'a da aynı projenin service account'u yüklenir (panelde Uygulama ayarları → "Android anahtarı (Firebase)"). OneSignal'deki cihazlar panelden aktarılır: Aboneler → OneSignal'den aktar.
3. Uygulama id'si ve public key panelde Uygulama ayarları'ndadır.
4. OneSignal'in Notification Service Extension'ı varsa `OneSignalExtension` yerine `KusBildirimExtension` pod'u ve `KusNotificationServiceExtension` sınıfı kullanılır.

### Desteklenenler

| Çağrı | Karşılığı |
| --- | --- |
| `initialize`, `login`, `logout`, `setConsentRequired`, `setConsentGiven` | Aynı. `login`'in ikinci argümanı kullanıcı doğrulaması imzasıdır |
| `Debug.setLogLevel` | Native günlük seviyesi. `setAlertLevel` etkisizdir |
| `Notifications.requestPermission(fallbackToSettings)`, `getPermissionAsync`, `hasPermission`, `canRequestPermission`, `permissionNative`, `registerForProvisionalAuthorization` | Aynı. `fallbackToSettings`: izin önceden reddedildiyse ayarlar ekranı açılır |
| `Notifications.addEventListener("click" \| "foregroundWillDisplay" \| "permissionChange")` | Aynı. Dinleyici eklenmeden gelen tıklama (bildirimle açılış) ilk dinleyiciye verilir |
| `Notifications.clearAll`, `removeNotification`, `removeGroupedNotifications` | Aynı (son ikisi yalnızca Android) |
| `User.addTag(s)`, `removeTag(s)`, `getTags`, `setLanguage`, `getExternalId`, `addEventListener("change")` | Aynı (bkz. "Etiketler") |
| `User.pushSubscription.getIdAsync`, `getTokenAsync`, `getOptedInAsync`, `optIn`, `optOut`, `addEventListener("change")` ve eskimiş eşzamanlı okumalar | Kuş abonelik id'si, push token'ı, karar |
| v4: `setAppId`, `setLogLevel`, `setExternalUserId`, `removeExternalUserId`, `sendTag(s)`, `deleteTag(s)`, `getTags`, `setLanguage`, `setNotificationOpenedHandler`, `setNotificationWillShowInForegroundHandler`, `promptForPushNotificationsWithUserResponse`, `getDeviceState`, `disablePush`, `clearOneSignalNotifications`, `removeNotification`, `removeGroupedNotifications`, `setRequiresUserPrivacyConsent`, `provideUserConsent`, `requiresUserPrivacyConsent`, `userProvidedPrivacyConsent`, `addPermissionObserver`, `addSubscriptionObserver`, `clear…` | Aynı |

Karşılığı olmayanlar hata fırlatmaz. `__DEV__`'de bir kez `[Kuş] OneSignal.… desteklenmiyor` uyarısı yazar ve yok sayılır:

- `InAppMessages.*`, `Location.*`, `Session.*` (outcome), `LiveActivities.*`, e-posta ve SMS (`User.addEmail`, `addSms`...), alias'lar (`User.addAlias`...), `User.trackEvent`
- `User.getOnesignalId`: `null` döner (Kuş'ta kullanıcı id'si yok)
- v4 `postNotification`: bildirim sunucudan `kus_sk_` anahtarıyla gönderilir

### Davranış farkları

- **`getTags`** sunucudaki etiketleri son kayıt yanıtından döner (OneSignal her çağrıda sunucuya sorardı); ilk kayıttan önce yalnızca bu kurulumda eklenenleri bilir.
- **Ön plan kararı:** `preventDefault` sonrası `display` Android'de 30, iOS'ta 25 sn içinde çağrılmazsa bildirim atılır (OneSignal'deki gibi). v4 handler'ı `complete()` çağırmazsa bildirim 20 sn sonra gösterilir.
- **Abonelik id'si** (`getIdAsync`, v4 `getDeviceState().userId`) Kuş'un id'sidir. OneSignal uyumlu API'de `include_subscription_ids` / `include_player_ids` ile hedeflenir.
- **`notificationId`** Kuş'un bildirim id'sidir; Kuş dışından gelen bildirimde boş metin.
- **`additionalData`** Android'de metin değerler taşır (FCM verisi metindir); iOS'ta JSON türleriyle gelir.
- Android'de uygulama kapalıyken sistemin gösterdiği bildirime tıklanınca başlık ve metin iletilmez (FCM vermez).
- Bildirim butonları (`actionId`) ve platforma özel alanlar (`groupKey`, `badge`...) olay nesnesinde yoktur.

## Sunucudan gönderme

```bash
curl -X POST https://push.ornek.com/v1/apps/<appId>/notifications \
  -H "authorization: Bearer kus_sk_…" -H "content-type: application/json" \
  -d '{"category":"transactional","title":"Siparişiniz kargoda","body":"…","target":{"externalIds":["musteri-123"]}}'
```

Hedef `{"all": true}`, `{"externalIds": [...]}` veya `{"subscriptionIds": [...]}` olabilir.
