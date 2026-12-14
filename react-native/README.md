# @birebirsoft/kus-react-native

Kuş Bildirim'in React Native SDK'sı. Kuş'un Android ve iOS SDK'larının üzerinde ince bir katmandır. Bildirim iznini ister ve cihazı Kuş'a kaydeder. Bildirimleri gösterir, tıklanınca haber verir ve görüntülenme, tıklanma, kapatılma olaylarını Kuş'a bildirir. Bu işler native tarafta yapıldığı için uygulama kapalıyken de çalışır.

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
Kus.addTags({ seviye: "gold", sehir: "izmir" }); // etiketlere göre hedefleme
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

İmza eksik ya da yanlışsa cihaz yine kaydolur ve herkese giden bildirimleri alır, ama kullanıcıya bağlanmaz: `externalIds` ile gönderilen bildirim ona gitmez. Böylece imzayı henüz göndermeyen eski uygulama sürümleri bozulmaz.

### Etiketler

Etiketler cihaz kaydıyla birlikte gider (`tags`). Sunucu gelenleri var olanlarla birleştirir. Bu yüzden SDK yalnızca değişiklikleri gönderir; silme boş metin olarak gider. Sayı ve mantıksal değerler metne çevrilir. Sunucunun sınırlarını aşan anahtar (128 karakter) ve değerler (255 karakter) uyarıyla atlanır.

- Bekleyen değişiklikler cihazda saklanır. İzin verilmeden, `initialize`'dan önce veya çevrimdışıyken eklenenler cihaz kaydolunca gönderilir.
- `getTags()` cihazın sunucudaki etiketlerini (başka sistemden aktarılanlar dahil) son kayıt yanıtından döner; henüz gönderilmemiş değişiklikler de üstüne yansır. Müşteri sunucusunun kullanıcıya yazdığı etiketler bu listede yoktur.
- Ağ veya sunucu hatasında değişiklik sonraki denemede tekrar gider. Sunucu etiketleri reddederse (400) etiketsiz kayıt bir kez denenir. Böylece hatalı bir etiket cihaz kaydını durdurmaz.

### Bildirimleri kapatma

`optOut()` cihazı silmez: kayıt `subscribed: false` ile gider, cihaz `unsubscribed` olur ve bildirim almaz. `optIn()` kaydı `subscribed: true` ile gönderir ve cihazı yeniden etkinleştirir. Karar cihazda saklanır. Kullanıcı sistem ayarlarından izni kaldırırsa cihaz `subscribed: false` olarak bildirilir; izin geri gelince yeniden açılır.

Hiç karar verilmemişse kayıt `subscribed` alanını göndermez ve sunucu cihazın son durumunu korur. Başka sistemden `unsubscribed` olarak aktarılan cihazlar, Kuş SDK'lı sürümde de `optIn()` çağrılana kadar kapalı kalır.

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

Eklenti olmadan bildirimler yine gelir ve tıklanır. Yalnızca arka planda görüntülenme sayılmaz ve görsel gösterilmez. iOS eklentiyi yalnızca push `mutable-content` taşıdığında çalıştırır; Kuş bunu her görünür bildirime koyar. Eklenti butonları ve rozet artışını da uygular.

### iOS: Live Activity

Live Activity desteği 0.1.1'den sonraki sürümle gelir; 0.1.1 paketlerinde yok. SDK aktivitelerin push token'larını Kuş'a kaydeder. Gönderim sunucudan yapılır. Şartlar, widget kurulumu ve sunucu tarafı için [iOS README → Live Activity](../ios/README.md#live-activity).

Widget eklentisi hedefi Kuş türlerini ayrı bir pod'dan alır (`ios/Podfile`):

```ruby
target 'SiparisWidget' do
  pod 'KusLiveActivities', :path => '../node_modules/@birebirsoft/kus-react-native'
end
```

JS tarafında hazır `DefaultLiveActivityAttributes` türü kullanılır:

```ts
import { Kus } from "@birebirsoft/kus-react-native";

Kus.liveActivities.setupDefault(); // her açılışta, initialize'dan sonra
Kus.liveActivities.startDefault("siparis-42", { no: "42" }, { message: { en: "Hazırlanıyor" } });
```

Token'ları kendisi izleyen uygulama `enter(activityId, token)`, `exit(activityId)`, `setPushToStartToken(activityType, token)` ve `removePushToStartToken(activityType)` çağrılarını kullanır. OneSignal katmanındaki `OneSignal.LiveActivities.*` ile v4'ün `enterLiveActivity` ve `exitLiveActivity` çağrıları da Kuş'a gider, kodun değişmesi gerekmez. Android'de bu çağrıların hepsi etkisizdir. Android'de canlı güncellenen bildirim için native bildirim kancası kullanılır: [Android README → Bildirim kancası](../android/README.md#bildirim-kancası).

### AppDelegate

iOS SDK'sı, push token'ını almak için uygulamanın AppDelegate'ine kendiliğinden bağlanır. Bu kapatılırsa (`KusDisableSwizzling`), AppDelegate'te token SDK'ya verilir:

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

## Sunucudan gönderme

```bash
curl -X POST https://push.ornek.com/v1/apps/<appId>/notifications \
  -H "authorization: Bearer kus_sk_…" -H "content-type: application/json" \
  -d '{"category":"transactional","title":"Siparişiniz kargoda","body":"…","target":{"externalIds":["musteri-123"]}}'
```

Hedef `{"all": true}`, `{"externalIds": [...]}` veya `{"subscriptionIds": [...]}` olabilir.
