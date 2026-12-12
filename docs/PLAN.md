# Kuş Bildirim SDK'ları: envanter ve plan

Tarih: 2026-12-11. Durum: Android, iOS ve React Native 0.1.0 yazıldı (§6); kararlar §5'te.

Hedef: OneSignal kullanan bir müşteri uygulaması Kuş'a geçerken yalnızca bağımlılığı, import satırını ve `initialize`'ı
değiştirsin; geri kalan kod aynı davranışla çalışsın. Lisans sınırı: [LISANS-KARARI.md](../LISANS-KARARI.md).

Kısaltmalar: **RN** mevcut React Native SDK'sı (`kus-bildirim/sdks/react-native`), **Sunucu** `kus-bildirim` API'si.
Durum işaretleri: ✅ var, 🟡 kısmen / farklı davranış, ❌ yok, ➖ gerekmiyor.

## 1. Envanter

OneSignal v5 yüzeyi Android, iOS, React Native ve Flutter'da aynı namespace'leri taşır (Flutter'da dinleyiciler
`addClickListener`, `addForegroundLifecycleListener`, `addPermissionObserver` gibi adlarla); Web v16 aynı şemayı izler,
farkları ayrıca yazıldı. Kaynak: OneSignal belgeleri ve herkese açık API listeleri
(bkz. `docs/onesignal-yuzey.md`).

### 1.1 Başlatma, rıza, kullanıcı

| OneSignal | RN | Sunucu | Gereken |
| --- | --- | --- | --- |
| `initialize(appId)` | 🟡 `initialize(appId, { apiUrl, publicKey })` | ✅ | `apiUrl` ve `publicKey` native yapılandırmadan okunursa (AndroidManifest `meta-data`, Info.plist, Expo config plugin) imza OneSignal'inkiyle birebir olur |
| `setConsentRequired`, `setConsentGiven` | ✅ | ➖ | `setConsentGiven(false)` sonrası durdurma (bugün yalnızca uyarı) |
| `login(externalId)` | ✅ | ✅ `externalId` | — |
| `login(externalId, jwt)` (v5 Identity Verification) | ➖ RN'de OneSignal'de de yok | ❌ yalnızca v4 HMAC | Yalnızca native Android (5.9+), iOS (5.8+) ve Web'de var; RN ve Flutter'da OneSignal'de de "yakında". Sunucu: JWT doğrulama modu (bkz. §4). SDK: `updateUserJwt`, `userJwtInvalidated` |
| `User.trackEvent(name, properties)` | ❌ | ❌ | Yeni v5 çağrısı; faz dışı, uyarıyla yok sayılır |
| v4 `setExternalUserId(id, authHash)` | ✅ | ✅ `externalIdAuth` | — |
| `logout` | ✅ | ✅ `externalId: null` | — |
| `User.onesignalId` / `getOnesignalId` | 🟡 `null` | ➖ | Kuş'ta kullanıcı id'si yok; `null` kalır |
| `User.externalId` / `getExternalId` | 🟡 yalnızca oturumdaki değer | 🟡 | Kalıcı saklama (cihazda) |
| `User.addEventListener("change")` | ❌ | ➖ | SDK'da `login`/`logout` sonrası tetiklenir |
| `User.addAlias(es)`, `removeAlias(es)` | ❌ uyarı | ❌ | Faz dışı; uyarı kalır |
| `User.addEmail`, `addSms`, `remove…` | ❌ uyarı | ❌ (API 400) | Kuş e-posta/SMS göndermez; uyarı kalır |
| `User.setLanguage` | ✅ | ✅ `language` | — |

### 1.2 Etiketler

| OneSignal | RN | Sunucu | Gereken |
| --- | --- | --- | --- |
| `User.addTag(s)`, `removeTag(s)` | ✅ | ✅ `tags` (birleşir, boş metin siler) | Bekleyen değişikliklerin cihazda kalıcı kuyruğu (bugün bellekte) |
| `User.getTags()` | ✅ son kayıt yanıtındaki etiketler (0.1.1) | ✅ kayıt yanıtında `tags` | — |
| v4 `sendTag(s)`, `deleteTag(s)`, `getTags(cb)` | ✅ | ✅ | Aynı `getTags` sorunu |

### 1.3 Push aboneliği

| OneSignal | RN | Sunucu | Gereken |
| --- | --- | --- | --- |
| `pushSubscription.id` / `getIdAsync` | ✅ (kayıttan sonra) | ✅ `SubscriptionResponse.id` | Cihazda kalıcı saklama (açılışta kayıt bitmeden de dönsün) |
| `pushSubscription.token` / `getTokenAsync` | ✅ | ➖ | — |
| `pushSubscription.optedIn` / `getOptedInAsync` | ✅ karar, yoksa sunucudaki durum (0.1.1) | ✅ kayıt yanıtında `subscribed` | — |
| `optIn`, `optOut` | ✅ | ✅ `subscribed` | — |
| `pushSubscription.addEventListener("change")` | ❌ uyarı | ➖ | SDK: id, token, optedIn değişince `{ previous, current }` |
| v4 `disablePush`, `getDeviceState`, `addSubscriptionObserver` | 🟡 observer yok | ➖ | Observer = yukarıdaki `change` |
| Huawei (HMS) token'ı | ❌ | ✅ `platform: "huawei"` | Android SDK'ya HMS Push Kit istemcisi |
| Web aboneliği | ❌ SDK yok | ✅ `webKeys`, `GET /web-push` | Web SDK; sunucuda CORS (bkz. §4) |

### 1.4 Bildirimler ve izin

| OneSignal | RN | Sunucu | Gereken |
| --- | --- | --- | --- |
| `Notifications.requestPermission(fallbackToSettings)` | 🟡 `fallbackToSettings` yok sayılır | ➖ | Reddedilmişse ayarlar ekranını açma |
| `hasPermission`, `getPermissionAsync`, `canRequestPermission`, `permissionNative` | ✅ | ➖ | — |
| `registerForProvisionalAuthorization` (iOS) | ❌ `false` döner | ➖ | iOS SDK'da `.provisional` izni |
| `addEventListener("permissionChange")`, v4 `addPermissionObserver` | ❌ uyarı | ➖ | SDK: uygulama ön plana dönünce izni karşılaştırıp tetikle |
| `addEventListener("click")` | ✅ | ✅ `kus_nid`, `kus_url`, `data` | `result.actionId` için butonlar (aşağıda) |
| `addEventListener("foregroundWillDisplay")`, `preventDefault`, `display` | 🟡 2 sn sınırı, geç `display` yerel kopya | ➖ | Native SDK'da sınır yok (bildirimi SDK gösterir) |
| `clearAll` | ✅ | ➖ | — |
| `removeNotification(id)`, `removeGroupedNotifications(group)` | ❌ uyarı | ➖ | Android SDK (bildirimi SDK gösterdiğinde id bilinir) |
| Bildirim butonları: `actionButtons`, `result.actionId` | ❌ | ❌ `buttons` yok sayılıyor | Sunucu: `buttons` → push verisi; SDK: Android aksiyonları, iOS kategori, web `actions` |
| `OSNotification` alanları: `groupKey`, `badge`, `sound`, `bigPicture`, `smallIcon`, `largeIcon`, `ledColor`, `collapseId`, `priority`, `launchURL`... | 🟡 `notificationId`, `title`, `body`, `additionalData`, `launchURL`, `rawPayload` | 🟡 bazı alanlar API'de var, push verisine gitmiyor | Sunucu: Android görünüm alanlarını veriye koy; SDK: alanları doldur |
| Arka planda gösterilen bildirimin "görüntülendi" olayı | ❌ | ✅ `/events` | Android: bildirimi SDK gösterir (sunucuda veri-mesaj, §4); iOS: Notification Service Extension |
| "Kapatıldı" (`dismissed`) olayı | ❌ | ✅ `/events` kabul ediyor | Android `deleteIntent`, iOS `customDismissAction` kategorisi |
| Görsel (Android büyük resim, iOS ek) | 🟡 Android sistem gösterirse var, iOS yok | ✅ `kus_image` | iOS: NSE görseli indirir; Android: SDK gösterir |
| Rozet (badge) `Increase` | ❌ | ❌ yalnızca `SetTo` | Sunucu: artış değeri veriye; iOS NSE uygular |
| Android Notification Service Extension (`INotificationServiceExtension`) | ❌ | ➖ | Android SDK'da müşteri sınıfı için `meta-data` kancası |
| iOS Notification Service Extension | ❌ | 🟡 `mutable-content` yalnızca görselde | Sunucu: her zaman `mutable-content: 1`; SDK: `KusNotificationService` |

### 1.5 Faz dışı (uyarıyla yok sayılır, sunucuda büyük iş)

| OneSignal | Sunucuda gereken |
| --- | --- |
| `InAppMessages.*` (tetikleyiciler, olaylar, `paused`) | Mesaj düzenleyici, hedefleme, gösterim sayıları: ayrı bir ürün |
| `Location.requestPermission`, `isShared` | Konum alanı, konum filtresi |
| `Session.addOutcome`, `addUniqueOutcome`, `addOutcomeWithValue` (v4 `sendOutcome…`) | `POST /outcomes`, outcome raporları |
| `LiveActivities.*` (iOS) | Live Activity token kaydı, APNs `liveactivity` gönderimi |
| `Debug.setLogLevel`, `setAlertLevel` | ➖ SDK'da gerçek log seviyesi yapılabilir (sunucu gerekmez) |

### 1.6 Web v16 farkları

| OneSignal Web | Gereken |
| --- | --- |
| `OneSignalDeferred.push(async (OneSignal) => …)`, `OneSignal.init({ appId, … })` | Aynı küresel nesne ve kuyruk; `init`'e `apiUrl`, `publicKey` |
| `OneSignalSDKWorker.js` service worker | Bizim `kus-sw.js`; müşteri dosya adını değiştirir veya aynı adla barındırır |
| Slidedown / bell / native prompt seçenekleri | Faz 1: yalnızca tarayıcının kendi izin penceresi; slidedown sonra |
| `Notifications.permission`, `isPushSupported`, `addEventListener` (`click`, `foregroundWillDisplay`, `dismiss`, `permissionChange`) | SDK'da; `dismiss` service worker'ın `notificationclose` olayıyla |
| `User.PushSubscription.*` | Mobille aynı |

## 2. Mevcut React Native SDK'sı: taşınmalı mı?

Öneri: **taşı, ama taşıma katmanını değiştir.**

- **Taşınacaklar** (platformdan bağımsız, testli, OneSignal'e uyumluluğu zaten kurulmuş): `protocol.ts`, `tags.ts`,
  `events.ts` (olay kuyruğu), `onesignal.ts` (v5 + v4 katmanı, `KusBridge` arayüzü sayesinde altındaki taşımadan
  bağımsız), `types.ts`, README'nin "Desteklenenler" ve "Davranış farkları" bölümleri.
- **Yeniden yazılacak:** `index.ts`. Bugün token ve bildirim gösterimi `expo-notifications` üzerinden. Bunun iki
  sorunu var:
  1. Expo kullanmayan (bare) bir OneSignal uygulaması önce `npx install-expo-modules` çalıştırmak zorunda. "Yalnızca
     import ve initialize" hedefini bozuyor; `react-native-onesignal` Expo istemez.
  2. Sadakat boşluklarının çoğu (arka planda görüntülenme, butonlar, kapatılma, `groupKey`, görsel, HMS, iOS NSE,
     `removeNotification`) native kod ister; expo-notifications bunları vermez.
- Yeni `index.ts`, aşağıdaki native Android/iOS SDK'larına ince bir köprü (TurboModule) olur; `KusBridge`'i o karşılar.
  Etiket ve olay kuyruğu native tarafa geçer (her platformda tek uygulama), JS kopyaları köprüde gereksizleşirse silinir.
- Taşıma yapıldı (`kus-bildirim` commit `3ae5b09`), git geçmişi taşınmadı: eski commit mesajları sunucunun iç
  ayrıntılarını içeriyor ve bu repo herkese açık. `kus-bildirim/sdks/` sunucu tarafında silinecek (§4). Sözleşme
  testi §3'teki düzene geçti.

## 3. Mimari ve repo yapısı

Model OneSignal'in kendi düzeniyle aynı (davranış, kod değil): asıl iş native SDK'larda, React Native ve Flutter
onların üstünde ince köprü. Böylece bir davranış iki platformda bir kez yazılır, köprüler dört kez yazılmaz.

```
kus-bildirim-sdk/
  Package.swift         Swift Package Manager paketi kökte olmak zorunda; kaynakları ios/ altında
  protocol/             contract.json: sunucu sözleşmesi (alan adları, sınırlar, örnek push verisi) ve sunucu karşılaştırması
  android/              Kotlin kütüphanesi: FCM + HMS token, bildirimi gösterme, olaylar, etiketler, OneSignal v5 uyumlu sınıflar
  ios/                  Swift kaynakları: APNs token, Notification Service Extension yardımcısı, olaylar, OneSignal v5 uyumlu sınıflar
  react-native/         taşınan SDK; TurboModule köprüsü, onesignal.ts katmanı, Expo config plugin
  web/                  TypeScript SDK + service worker (bağımsız, native yok)
  flutter/              Dart eklentisi, android/ ve ios/ üzerine köprü
  docs/                 plan, OneSignal yüzey envanteri, geçiş rehberleri
```

Sözleşme kontrolü: SDK'lar sunucu paketlerini import etmez. Sunucunun beklentileri dilden bağımsız
`protocol/contract.json`'da durur; her SDK kendi sabitlerini bu dosyayla karşılaştıran bir test taşır.
`protocol/server.test.ts` dosyayı, `protocol/server-types.ts` gövde tiplerini sunucunun tanımlarıyla karşılaştırır;
sunucu reposu private olduğu için bu ikisi yalnızca yerelde (kardeş klasör `../kus-bildirim`) çalışır, CI'da atlanır.

### Platform sırası (öneri)

1. **Android (Kotlin)**: müşteri tabanında en çok cihaz; HMS ve arka plan olayları burada çözülür.
2. **iOS (Swift)**: NSE ile görüntülenme, görsel, rozet.
3. **React Native**: mevcut SDK'nın taşınması, köprünün 1 ve 2'ye bağlanması. Bugünkü müşteri RN kullanıyorsa 3, 1 ve
   2 ile paralel ilerler: önce Android köprüsü, sonra iOS.
4. **Web**: sunucu tarafı hazır, CORS dışında bağımsız; istenirse öne alınabilir.
5. **Flutter**: 1 ve 2 bitince ince köprü.

### Dağıtım

| Platform | Kanal | Not |
| --- | --- | --- |
| React Native, Web | npm: `@birebirsoft/kus-react-native`, `@birebirsoft/kus-web` | npm'de `birebirsoft` org'u açılmalı (kapsam henüz kontrol edilmedi) |
| Android | Maven Central: `com.birebirsoft.kus:kus-android` | `birebirsoft.com` alan adı doğrulaması ve GPG imzası gerekir |
| iOS | Swift Package Manager: bu repo, Git etiketiyle; ürün `KusBildirim` | CocoaPods trunk 2 Aralık 2026'da salt-okunur oldu, yeni pod yayımlanamıyor. React Native ve Flutter köprüleri CocoaPods'u yerel podspec ile kullanır (trunk gerekmez): iOS kaynakları npm/pub paketine kopyalanıp köprüyle birlikte derlenir |
| Flutter | pub.dev: `kus_bildirim` | Doğrulanmış yayıncı (`birebirsoft.com`) |

### Geçişte "en az değişiklik" seçenekleri

- **React Native:** müşteri `package.json`'da npm takma adı kullanırsa import satırı da değişmez:
  `"react-native-onesignal": "npm:@birebirsoft/kus-react-native@^1"`. `initialize("KUS_APP_ID")` ve `apiUrl`/`publicKey`
  Expo config plugin'den veya native yapılandırmadan gelir. Böylece kodda yalnızca App ID değişir. (OneSignal adını
  biz yayımlamayız; takma ad müşterinin kendi dosyasındadır.)
- **Android/iOS native:** `com.birebirsoft.kus.OneSignal` / `KusOneSignal` sınıfı OneSignal v5 adlarını taşır; import
  satırı ve `initialize` değişir.
- **Web:** `<script>` adresi ve service worker dosyası değişir, `OneSignalDeferred` kodu aynı kalır.

## 4. Sunucuda gereken değişiklikler (kus-bildirim reposunda)

2026-12-12: 1, 2, 3, 4, 6, 7, 9 ve 10 sunucuda yazıldı; ayrıca `/events`, partideki aboneliklerin hiçbiri yoksa 410
döner. SDK 0.1.1 bunlara göre güncellendi: kayıtta `sdk`, Android'de veri mesajını SDK gösterir (görünüm alanları,
butonlar, `kus_data`), iOS'ta `kus` kategorisi (kapatılma olayı), NSE'de butonlar ve rozet artışı, 410'da yeniden kayıt.
Açık: 5 (CORS, Web SDK ile), 8 (JWT), `/events`'te `actionId`.

Önem sırasıyla:

1. **Android'de veri-mesaj (data-only) gönderimi.** Bugün FCM ve Huawei mesajları `notification` alanı taşıyor;
   uygulama arka plandayken bildirimi sistem gösteriyor ve SDK haberdar olmuyor. Bu yüzden arka plan "görüntülendi",
   "kapatıldı", butonlar, `groupKey`, büyük görsel ve küçük ikon yapılamıyor. Native SDK'yla kaydolan cihazlar için
   (kayıtta yeni bir alan, örn. `sdk: "kus-android/1.0"`) yalnızca `data` gönderilmeli, bildirimi SDK göstermeli.
   Expo tabanlı eski SDK'lı cihazlar bugünkü biçimde kalmalı.
2. **APNs'te her zaman `mutable-content: 1`** (bugün yalnızca görsel varken). NSE'nin görüntülenme olayı, görsel ve
   butonlar için gerekli. Ayrıca butonlar ve kapatılma olayı için `category`.
3. **Butonlar:** OneSignal API'sindeki `buttons` (`id`, `text`, `icon`) ve `web_buttons` bugün uyarıyla yok sayılıyor.
   Saklanıp push verisine (`kus_buttons`) yazılmalı. İsteğe bağlı: `/events`'e `actionId`.
4. **Kayıt yanıtı genişlemeli:** `POST /subscriptions` yanıtı `{ id }` yerine `{ id, subscribed, tags }`. Böylece
   `getTags` ve `getOptedInAsync` sunucudaki gerçek durumu gösterir. Ayrı bir okuma ucu yerine bu tercih edilmeli:
   kayıt isteği push token'ını taşıdığı için cihazın sahipliğini zaten kanıtlıyor.
5. **CORS:** Web SDK'sı müşterinin sitesinde ve service worker'ında çalışır; `/v1/apps/:appId/subscriptions`,
   `/web-push` ve `/events` için `Access-Control-Allow-Origin` (uygulamaya tanımlı site adresleriyle sınırlı) gerekir.
6. **Android görünüm alanları:** `small_icon`, `large_icon`, `android_accent_color`, `android_group`,
   `android_led_color`, `android_sound` bugün yok sayılıyor; veri-mesajla SDK'ya taşınmalı.
7. **Rozet artışı:** `ios_badgeType: "Increase"` bugün uyarı veriyor; artış değeri veriye konup iOS NSE'de
   uygulanabilir.
8. **v5 Identity Verification (JWT):** müşteri anahtarı ile imzalı JWT'yi (`iss` = App ID, `exp` ≤ 1 saat,
   `identity.external_id`) doğrulayan mod; süresi dolan token için ayırt edilebilir 401 (SDK `userJwtInvalidated`
   olayını buna bağlar). v4 HMAC desteği kalır. OneSignal'in RN ve Flutter SDK'larında da yok; yalnızca native ve Web
   müşterisi için gerekir, bu yüzden geç faz.
9. **Sözleşme testi:** SDK taşınınca `kus-bildirim/sdks/` silinir, `protocol.test.ts` yerine §3'teki kardeş klasör
   karşılaştırması; README'deki `sdks/react-native` atıfları güncellenir.
10. **Android'de veri türleri:** FCM `data` değerleri metindir; iOS'ta `data` JSON türleriyle gelir. OneSignal'deki
    gibi aynı türler için Android'de `data`'nın JSON hali tek bir alanda (örn. `kus_data`) da gönderilebilir; SDK
    varsa onu okur.
11. **Faz dışı:** outcome'lar, konum, In-App Messages, Live Activities (§1.5).

## 5. Kararlar (2026-12-11)

1. Başlangıç: native Android + iOS, üstüne React Native köprüsü. Web ve Flutter sonra.
2. GitHub reposu: `birebirsoftware/kus-bildirim-sdk`, **public** (oluşturuldu).
3. Dağıtım: açık kayıtlar (npm `@birebirsoft` kapsamı, Maven Central, SPM, pub.dev).
4. SDK lisansı: Apache-2.0 (gerekçe: LISANS-KARARI.md, "Bu reponun lisansı").
5. Native SDK'lar: Android minSdk 23, Kotlin, `firebase-messaging` ve `androidx.core` dışında bağımlılık yok (ikisi
   2026-12-11'de onaylandı; OneSignal'in Android SDK'sı da ikisini taşır); iOS 14,
   yalnızca sistem çatıları. Bütün durum ve ağ işi tek bir arka plan iş parçacığında/kuyruğunda, dinleyiciler ana iş
   parçacığında. Durum cihazda saklanır (SharedPreferences, UserDefaults; iOS'ta isteğe bağlı App Group).
6. React Native köprüsü: TurboModule (New Architecture), en düşük React Native 0.80 (`CodegenTypes` ad alanını codegen
   0.80'den beri tanır; 0.82'den beri eski mimari yok). Native SDK kaynakları npm paketine kopyalanır, Maven ve
   CocoaPods trunk gerekmez. Expo config plugin pakette.
7. Bildirim adresleri (`url`) OneSignal'deki gibi SDK tarafından açılır; manifest/Info.plist ayarıyla kapatılır.

## 6. Durum (2026-12-11)

Yapıldı:

- Android ve iOS SDK'ları: §1'deki ✅/🟡 satırların native karşılıkları; ayrıca izin ve abonelik gözlemcileri,
  `fallbackToSettings`, iOS geçici izin, `removeNotification`/`removeGroupedNotifications` (Android), kalıcı etiket ve
  olay kuyrukları, kayıt yeniden denemesi, rıza, iOS Notification Service Extension (görsel, arka planda görüntülenme),
  Android kapatılma olayı ve büyük görsel (bildirimi SDK gösterdiğinde).
- React Native: köprü, OneSignal v5/v4 katmanı (bütün dinleyiciler dahil), Expo config plugin.
- Testler: protokol ve kayıt/olay gövdeleri `contract.json` ile (Android, iOS), sunucu türleriyle (`check:server`),
  OneSignal katmanı (Bun).
- Örnek React Native 0.88 uygulamasında elle doğrulandı: Android ve iOS derlemesi; iOS simülatöründe izin, gerçek APNs
  token'ı, kayıt/giriş/etiket gövdeleri, ön plan kararı, tıklama, görüntülenme ve tıklanma olayları. Android
  emülatöründe izin, kayıt, ön plan, sıcak ve soğuk başlatmada tıklama, arka plandaki uygulamada sistem bildirimi
  tıklaması. iOS'ta uygulama kapalıyken (soğuk başlatma) tıklama.
- Notification Service Extension: görsel eki (türü MIME'dan) ve arka planda görüntülenme olayı iOS simülatöründe
  otomatik testle (CI'da `xcodebuild test`).
- Gerçek iPhone'da (iOS 27, SPM'den `v0.1.0`, Apple'ın sandbox APNs'i) 2026-12-12: kayıt (token, imza profilinden
  `sandbox`, cihaz modeli), uygulama kapalıyken Notification Service Extension'ın görseli eklemesi (uzantısız adres,
  tür MIME'dan) ve App Group'taki abonelik id'siyle "görüntülendi" olayı, kapalı uygulamaya dokununca "tıklandı" olayı.
  Deneme uygulaması UIScene yaşam döngüsüyle (SceneDelegate) yazıldı; iOS 27 bunu benimsemeyen uygulamayı açılışta
  durduruyor, SDK iki yapıyla da çalışır.
- Denetim, inceleme ve sadeleştirme: değişmeyen kayıt günde bir kez gider; ağ yokken olay atılmaz; sahte intent'le
  tehlikeli adres (`file:`, `content:`, `intent:`...) açılmaz; Kuş dışı FCM mesajı uygulamaya kalır; kullanıcı durumu
  tek iş parçacığında yazılır; React Native'de arka plandan tıklama (`ReactActivity.onNewIntent`) yakalanır.

Kalan:

- Paket yayını (2026-12-12): `v0.1.1` etiketi gönderildi. SPM 0.1.1 ve npm `@birebirsoft/kus-react-native` 0.1.1
  yayında (npm ilk sürümü elle, 2FA ile). Maven Central bekliyor: Central Portal hesabı açıldı, `com.birebirsoft` ad
  alanı eklendi; Natro DNS'ine TXT kaydı (doğrulama kodu panelde) girilip doğrulanacak, sonra user token
  (`CENTRAL_USERNAME`/`CENTRAL_PASSWORD`) ve GPG anahtarı (`SIGNING_KEY`, açık anahtar keyserver.ubuntu.com'a) secret
  olarak eklenecek ve v0.1.1 Release çalıştırmasının başarısız `maven` işi yeniden çalıştırılacak. npm'in Trusted
  Publisher ayarı (repo, `release.yml`, npm publish izni) bir sonraki sürüm etiketinden hemen önce yapılmalı: ayar 2 gün
  içinde CI'dan yayınla doğrulanmazsa geçersiz olur.
- Sunucunun §4 değişikliklerinin yayına alınması; SDK 0.1.1 onlarla uyumlu, eski sunucuyla da çalışır (`sdk` alanını
  tanımayan sunucu bildirimi eski biçimde gönderir).
- Bilinen küçük işler: Android'de `Core` ilk oluşurken ayarları ana iş parçacığında okur (ilk açılışta kısa bekleme);
  React Native'de bekleyen tıklama hem native'de hem JS'te tutulur (native'e `stopClickEvents` eklenince JS kopyası
  kalkar).
- Native OneSignal uyumlu sınıflar (Kotlin/Swift `OneSignal` cephesi), Huawei, Web, Flutter, JWT kimlik doğrulaması.
