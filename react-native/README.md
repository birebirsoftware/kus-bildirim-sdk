# @birebirsoft/kus-react-native

Kuş Bildirim'in React Native SDK'sı. Bildirim izni ister, cihazın push token'ını Kuş'a kaydeder, bildirime tıklanınca haber verir ve bildirimin görüntülenip tıklandığını Kuş'a bildirir.

Token'ı `expo-notifications` alır: Android'de FCM token'ı, iOS'ta APNs token'ı. iOS'ta Firebase SDK'sı gerekmez; Kuş iOS'a doğrudan Apple üzerinden gönderir.

## Kurulum

Expo olmayan (bare) React Native uygulamasında önce Expo modülleri eklenir: `npx install-expo-modules`.

```bash
npx expo install expo-notifications expo-application
```

- **Android:** Firebase'deki `google-services.json` uygulamaya eklenir (Expo'da `app.json` → `android.googleServicesFile`).
- **iOS:** Xcode'da Push Notifications yeteneği açılır (Expo'da `expo-notifications` plugin'i bunu kendisi yapar).

## Kullanım

```ts
import Kus from "@birebirsoft/kus-react-native";

Kus.initialize({ appId: "…", publicKey: "kus_pub_…", apiUrl: "https://push.ornek.com" });
await Kus.requestPermission(); // izin penceresi; verilirse cihaz kaydolur

await Kus.login("musteri-123"); // cihazı kendi kullanıcınıza bağlar
await Kus.logout();

Kus.addOpenedListener((notification) => {
  if (notification.url) Linking.openURL(notification.url);
});
```

`publicKey` uygulamanın içine gömülebilir: yalnızca cihaz kaydı yapabilir ve bildirim olaylarını bildirebilir. Bildirim gönderen `kus_sk_` anahtarı sunucuda kalır.

Diğer çağrılar:

```ts
await Kus.addTags({ seviye: "gold", sehir: "izmir" }); // etiketlere göre hedefleme (OneSignal filtreleri)
await Kus.removeTag("sehir");
Kus.getTags(); // { seviye: "gold" }

await Kus.optOut(); // bildirimleri uygulama içinden kapatır
await Kus.optIn();

await Kus.setLanguage("en"); // çok dilli bildirimde cihazın dili yerine bu dil kullanılır
await Kus.clearNotifications(); // bildirim merkezini ve simgedeki sayıyı temizler

// Uygulama açıkken gelen bildirimi göster/gösterme (3 sn içinde karar verilmezse gösterilir)
Kus.setForegroundHandler((notification) => notification.data.sessiz !== "1");
```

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
await Kus.login(user.id, authHash);
```

İmza eksik ya da yanlışsa cihaz yine kaydolur ve herkese giden bildirimleri alır, ama kullanıcıya bağlanmaz: `externalIds` ile gönderilen bildirim ona gitmez. Böylece imzayı henüz göndermeyen eski uygulama sürümleri bozulmaz. OneSignal'in eski Identity Verification'ını kullandıysanız hesap aynıdır, yalnızca anahtar değişir; `setExternalUserId(id, authHash)` bu imzayı gönderir.

### Etiketler

Etiketler cihaz kaydıyla birlikte gider (`tags`). Sunucu gelenleri var olanlarla birleştirir, bu yüzden SDK yalnızca değişiklikleri gönderir; silme boş metin olarak gider. Sayı ve mantıksal değerler metne çevrilir. Sunucunun sınırlarını aşan anahtar (128 karakter) ve değerler (255 karakter) uyarıyla atlanır.

- İzin verilmeden veya `initialize`'dan önce eklenen etiketler, cihaz kaydolunca gönderilir.
- `getTags()` yalnızca bu oturumda SDK ile eklenenleri bilir. Kopya kalıcı değildir; sunucudaki etiketler (OneSignal'den aktarılanlar dahil) yerinde kalır ama okunmaz.
- Ağ veya sunucu hatasında değişiklik sonraki kayıtla tekrar gider. Sunucunun reddettiği (4xx) değişiklik atılır, sonraki kayıtları düşürmesin diye.

### Bildirimleri kapatma

`optOut()` cihazı silmez: kayıt `subscribed: false` ile gider, cihaz `unsubscribed` olur ve bildirim almaz. `optIn()` kaydı `subscribed: true` ile gönderir ve cihazı yeniden etkinleştirir.

**Karar sunucuda kalır.** Alanı göndermeyen kayıtlar (uygulamanın her açılışı) cihazın son durumunu değiştirmez: kullanıcı bir kez kapattıysa, uygulama yeniden açıldığında da kapalı kalır, ta ki `optIn()` çağrılana kadar. OneSignal'de bildirimleri kapatmış olup Kuş'a `unsubscribed` aktarılan cihazlar da Kuş SDK'lı sürümde kapalı kalır. `isOptedOut()` yalnızca bu oturumda verilen kararı bilir; uygulama ayar ekranında kendi sakladığı tercihi göstermelidir.

## Olay takibi

SDK, panelde "gönderildi → görüntülendi → tıklandı" sayılarının çıkması için olayları kendiliğinden Kuş'a bildirir (`POST /v1/apps/:appId/events`). Ek kod gerekmez.

| Olay | iOS | Android |
| --- | --- | --- |
| Tıklandı | Her durumda: uygulama açıkken, arka plandayken veya kapalıyken bildirime dokunulunca | Aynı |
| Görüntülendi | Yalnızca uygulama **açıkken** gelen ve gösterilen bildirim | Aynı |
| Kapatıldı | Bildirilmez | Bildirilmez |

Bu yüzden görüntülenme sayısı, tıklama sayısından az görünebilir: arka planda gösterilip tıklanan bildirim yalnızca tıklama olarak sayılır.

Native eklenti olmadan izlenemeyenler (şimdilik yapılmadı):

- **iOS, uygulama arka plandayken/kapalıyken görüntülenme:** bildirimi işletim sistemi gösterir, JavaScript çalışmaz. Bunun için uygulamaya bir **Notification Service Extension** eklenmesi gerekir.
- **Android, uygulama arka plandayken/kapalıyken görüntülenme:** Kuş FCM'e `notification` alanlı mesaj gönderir; uygulama ön planda değilken bunu Android kendisi gösterir ve uygulama koduna haber vermez. Bunun için native bir `FirebaseMessagingService` (veya yalnızca veri taşıyan mesaj ve bildirimi uygulamanın kendisinin göstermesi) gerekir.
- **Kapatılma (kaydırıp silme):** iOS'ta yalnızca `customDismissAction` seçenekli bildirim kategorisiyle, Android'de native `deleteIntent` ile gelir. API `dismissed` türünü kabul eder; SDK henüz göndermez.

Kurallar:

- Uygulama açıkken gösterilmeyen bildirim (`showInForeground: false`, `setForegroundHandler` false döndü, OneSignal katmanında `preventDefault`) görüntülenmiş sayılmaz. Sonradan gösterilirse o an sayılır.
- Aynı bildirim aynı cihazda her olay türü için bir kez sayılır; tekrar eden dokunuşlar ve yeniden denemeler sayıyı değiştirmez (sunucu da tekrarı ayıklar).
- Olaylar bellekte birikir ve cihaz kaydı (abonelik id'si) tamamlanınca tek istekte gönderilir. Bildirime tıklanarak açılışta kayıt birkaç saniye sonra biter; olay o ana kadar bekler. Bildirim izni yoksa cihaz kaydolmadığı için olay da gönderilmez.
- Ağ hatasında ve sunucu hatalarında 2 sn'den 5 dk'ya kadar artan aralıklarla 10 kez denenir, sonra atılır. Kuyrukta en fazla 100 olay bekler; dolunca en eskisi atılır.
- Kuyruk kalıcı değildir: olay gönderilemeden uygulama sonlandırılırsa olay kaybolur.
- Olay gönderimi hiçbir zaman hata fırlatmaz ve bildirim dinleyicilerini bekletmez.

## OneSignal'dan geçiş

`react-native-onesignal` kullanan uygulamada kod büyük ölçüde aynı kalır: SDK, OneSignal'in v5 yüzeyini (ve v4'ün sık kullanılan çağrılarını) taklit eden bir `OneSignal` nesnesi dışa açar. Değişen iki şey var: import satırı ve `initialize`. OneSignal'de yalnızca App ID verilir; Kuş'ta sunucu adresi ve public key de gerekir, bunlar ikinci argümandır.

Önce (v5):

```ts
import { LogLevel, OneSignal } from "react-native-onesignal";

OneSignal.Debug.setLogLevel(LogLevel.Verbose);
OneSignal.initialize("ONESIGNAL_APP_ID");
OneSignal.Notifications.requestPermission(true);
OneSignal.login(user.id);
OneSignal.User.addTags({ seviye: "gold" });

OneSignal.Notifications.addEventListener("click", (event) => {
  const url = event.result.url ?? event.notification.launchURL;
  if (url) Linking.openURL(url);
});
OneSignal.Notifications.addEventListener("foregroundWillDisplay", (event) => {
  event.preventDefault();
  if (event.getNotification().additionalData?.sessiz !== "1") event.getNotification().display();
});
```

Sonra:

```ts
import { LogLevel, OneSignal } from "@birebirsoft/kus-react-native";

OneSignal.Debug.setLogLevel(LogLevel.Verbose); // etkisiz, kalabilir
OneSignal.initialize("KUS_APP_ID", { apiUrl: "https://push.ornek.com", publicKey: "kus_pub_…" });
OneSignal.Notifications.requestPermission(true);
OneSignal.login(user.id);
OneSignal.User.addTags({ seviye: "gold" });

// dinleyiciler değişmez
```

v4 uygulamasında (`import OneSignal from "react-native-onesignal"`) import `import { OneSignal } from "@birebirsoft/kus-react-native"` olur ve `OneSignal.setAppId(appId)` → `OneSignal.setAppId(appId, { apiUrl, publicKey })`. Gerisi (`setNotificationOpenedHandler`, `sendTags`...) aynı kalır.

Adımlar:

1. `react-native-onesignal` paketini ve (Expo'da) `app.json`'daki `onesignal-expo-plugin`'i kaldırın; iki SDK aynı anda token ve bildirim işleyicisi için yarışır. Ardından "Kurulum" bölümündeki adımlar.
2. Android'de OneSignal'in kullandığı Firebase projesinin `google-services.json`'ı kalır; Kuş'a da aynı projenin service account'u yüklenir (panelde Uygulama ayarları → "Android anahtarı (Firebase)"; OneSignal'deki cihazlar panelden aktarılır: Aboneler → OneSignal'den aktar).
3. Uygulama id'si ve public key panelde Uygulama ayarları'ndadır.

### Desteklenenler

| Çağrı | Kuş'taki karşılığı |
| --- | --- |
| `initialize(appId, { apiUrl, publicKey, showInForeground? })` | `Kus.initialize` |
| `login`, `logout` | `Kus.login`, `Kus.logout` |
| `setConsentRequired`, `setConsentGiven` | İzin verilene kadar Kus başlatılmaz, hiçbir istek gitmez |
| `Notifications.requestPermission`, `getPermissionAsync`, `hasPermission`, `canRequestPermission`, `permissionNative` | expo-notifications izni. `fallbackToSettings` yok sayılır |
| `Notifications.addEventListener("click")` | `{ notification: { notificationId, title, body, additionalData, launchURL, rawPayload }, result: { url } }`. Dinleyici eklenmeden gelen tıklama (bildirimle açılış) ilk dinleyiciye verilir |
| `Notifications.addEventListener("foregroundWillDisplay")` | `preventDefault()`, `getNotification().display()`. Bkz. aşağıdaki fark |
| `Notifications.clearAll` | `Kus.clearNotifications` |
| `User.addTag`, `addTags`, `removeTag`, `removeTags`, `getTags` | `Kus` etiket çağrıları (bkz. "Etiketler") |
| `User.setLanguage` | `Kus.setLanguage` |
| `User.getExternalId` | Son `login` değeri |
| `User.pushSubscription.getIdAsync`, `getTokenAsync`, `getOptedInAsync`, `optIn`, `optOut` | Kuş abonelik id'si, push token'ı, `Kus.optIn`/`optOut`. `optIn` izin yoksa izin ister |
| v4: `setAppId`, `setExternalUserId`, `removeExternalUserId`, `sendTag`, `sendTags`, `deleteTag`, `deleteTags`, `getTags(callback)`, `setLanguage`, `setNotificationOpenedHandler`, `setNotificationWillShowInForegroundHandler`, `promptForPushNotificationsWithUserResponse`, `getDeviceState`, `disablePush`, `clearOneSignalNotifications`, `setRequiresUserPrivacyConsent`, `provideUserConsent`, `clearHandlers` | Aynı anlamda |

Etkisiz olanlar hata fırlatmaz. `Debug.setLogLevel`, `Debug.setAlertLevel` ve v4 `setLogLevel` sessizce yok sayılır. Diğerleri `__DEV__`'de bir kez `[Kuş] OneSignal.… desteklenmiyor` uyarısı yazar ve yok sayılır:

- `InAppMessages.*`, `Location.*`, `Session.*` (outcome), `LiveActivities.*`, e-posta ve SMS (`User.addEmail`, `addSms`...), alias'lar (`User.addAlias`...)
- `Notifications.addEventListener("permissionChange")`, `User.pushSubscription.addEventListener("change")`, `User.addEventListener("change")`, v4 observer'ları: değişiklik izlenmez; gerekirse `getPermissionAsync` / `getIdAsync` ile okunur
- `Notifications.removeNotification`, `removeGroupedNotifications`: yalnızca `clearAll`
- `User.getOnesignalId`: `null` döner (Kuş'ta kullanıcı id'si yok)
- `registerForProvisionalAuthorization`: geri çağırma `false` ile çağrılır
- v4 `postNotification`: bildirim sunucudan `kus_sk_` anahtarıyla gönderilir

### Davranış farkları

- **`optOut` kararı sunucuda kalır** (bkz. "Bildirimleri kapatma"); OneSignal'de kapatılmış cihazlar Kuş'ta da kapalı kalır. `getOptedInAsync`/`isOptedOut` yalnızca bu oturumdaki kararı bilir.
- **`getTags`** yalnızca bu oturumda eklenen etiketleri döner; OneSignal sunucudan okurdu.
- **`foregroundWillDisplay`:** `preventDefault()` sonrası `display()` 2 sn içinde gelirse bildirim normal gösterilir. Daha geç gelirse bildirim yerel bildirim olarak yeniden gösterilir (tıklaması aynı bildirim gibi işlenir). expo-notifications 3 sn içinde karar ister; bu yüzden süre daha kısadır. v4 handler'ı `complete()` çağırmazsa bildirim 2 sn sonra gösterilir.
- **Abonelik id'si** (`getIdAsync`, v4 `getDeviceState().userId`) Kuş'un id'sidir. OneSignal uyumlu API'de `include_subscription_ids` / `include_player_ids` ile hedeflenir.
- **`notificationId`** Kuş'un bildirim id'sidir; Kuş dışından gelen bildirimde boş metin. `title` gelmezse `undefined`, `body` gelmezse boş metin.
- Bildirim butonları (`actionId`), görsel ve platforma özel alanlar (`groupKey`, `badge`...) olay nesnesinde yoktur.

## Sunucudan gönderme

```bash
curl -X POST https://push.ornek.com/v1/apps/<appId>/notifications \
  -H "authorization: Bearer kus_sk_…" -H "content-type: application/json" \
  -d '{"category":"transactional","title":"Siparişiniz kargoda","body":"…","target":{"externalIds":["musteri-123"]}}'
```

Hedef `{"all": true}`, `{"externalIds": [...]}` veya `{"subscriptionIds": [...]}` olabilir.
