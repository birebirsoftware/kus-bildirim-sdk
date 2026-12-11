# Lisans kararı: OneSignal SDK'ları ve üçüncü taraf kod

Tarih: 2026-12-11. Bu bir hukuki görüş değildir; şüpheli bir durumda kod yazılmadan önce sorulur.

## Neden

OneSignal'in Android, iOS, React Native, Flutter ve Web SDK'larının beşi de "Modified MIT License" ile yayımlanıyor.
Lisansa eklenen madde, yazılımın önemli bölümlerinin kopyalarının yalnızca OneSignal'in sağladığı hizmetlerle birlikte
kullanılabileceğini söylüyor. Kuş Bildirim OneSignal'in yerine geçen bir hizmet olduğu için bu SDK'lardan alınan kod,
lisansın izin verdiği kullanımın dışına düşer.

## Kural

**Yasak:** OneSignal SDK'larından kod kopyalamak, uyarlamak, başka dile çevirmek ya da "ona bakarak satır satır yeniden
yazmak". Bu, kaynak dosyalar, tip tanım dosyaları (`.d.ts`) içindeki yorumlar ve belgelemeler, örnek uygulamalar, test
dosyaları, service worker dosyaları (`OneSignalSDKWorker.js`), Gradle/Podspec betikleri ve Expo/Flutter eklentileri için
geçerlidir. OneSignal SDK'sı bu repoya bağımlılık olarak da eklenmez.

**Serbest:**

- OneSignal'in herkese açık belgeleri (documentation.onesignal.com) ve gözlemlenen davranış: ne yaptığını okuyup aynı
  davranışı kendi kodumuzla yazmak.
- Uyumluluk için gereken genel API yüzü: metot, sınıf, tip, alan ve olay adları ile imzalar (`OneSignal.login(externalId)`,
  `Notifications.addEventListener("click", ...)`, `OSNotification.additionalData` gibi). Bunlar müşterinin kodunun
  değişmeden çalışması için gerekir. Tip tanımları bizim tarafımızdan, belgelere göre yazılır; OneSignal'in `.d.ts`
  dosyası kopyalanmaz.
- Push verisinin biçimi (hangi anahtarın nerede durduğu) belgeden veya gerçek bir bildirimin gözleminden öğrenilebilir,
  ama Kuş kendi anahtarlarını (`kus_*`) kullanır.

**Uygulama kodu bizim yazdığımız olmalıdır.** Yazarken OneSignal'in kaynak kodu açık tutulmaz.

## Üçüncü taraf kod

MIT, Apache-2.0, BSD gibi izin veren lisanslı projeler (expo-notifications, Firebase SDK'ları, notifee, AndroidX vb.)
kullanılabilir ve gerekiyorsa uyarlanabilir:

- Bağımlılık olarak eklenen her paket `THIRD_PARTY_NOTICES.md`'ye adı, sürümü ve lisansıyla yazılır.
- Kaynaktan kod uyarlanırsa dosyanın başına kaynak ve lisans notu eklenir; Apache-2.0'de NOTICE dosyası varsa korunur.
- GPL/LGPL/AGPL lisanslı kod ve "yalnızca şu hizmetle kullanılabilir" maddesi taşıyan herhangi bir lisans (OneSignal'inki
  gibi) kullanılmaz.
- Huawei HMS Push Kit istemci kütüphanesi ve Firebase Messaging, kendi lisanslarıyla bağımlılık olarak eklenir; kaynakları
  kopyalanmaz.

## Taşınan kod

`kus-bildirim` reposundaki React Native SDK'sı (`sdks/react-native`, commit `3ae5b09`) birebirsoft tarafından yazıldı ve
`react-native/` altına taşındı. Taşırken uyumluluk katmanı (`src/onesignal.ts`) yeniden gözden geçirildi: yalnızca
OneSignal'in genel API adlarını ve olay biçimlerini taşıyor, yorumları Türkçe ve bize ait, uygulaması kendi yazdığımız
`Kus` nesnesinin üzerinde. Dosyaların git geçmişi taşınmadı: eski commit mesajları sunucunun iç ayrıntılarını içeriyor ve
bu repo herkese açık.

## Bu reponun lisansı

Apache License 2.0 (`LICENSE`, `NOTICE`). Gerekçe: müşterilerin hukuk ekipleri için alışılmış ve izin veren bir lisans;
MIT'ten farklı olarak açık patent izni ve ticari marka hakkı vermeyen bir madde içeriyor. Android ve Firebase
ekosistemindeki kütüphanelerin çoğu da bu lisansla dağıtılıyor. OneSignal'inki gibi "yalnızca bizim hizmetle
kullanılabilir" maddesi eklenmedi: SDK'lar yalnızca Kuş sunucusuyla konuştuğu için böyle bir madde koruma sağlamaz,
müşterinin hukuk incelemesini zorlaştırır.

## Şüpheli durumda

Bir parçanın serbest mi yasak mı olduğu belli değilse (örneğin bir davranışı yalnızca OneSignal kaynağını okuyarak
anlayabiliyorsak) o parça yazılmadan önce sorulur.
