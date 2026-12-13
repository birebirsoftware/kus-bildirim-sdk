# Lisans kararı: üçüncü taraf kod

Tarih: 2026-12-11. Bu bir hukuki görüş değildir; şüpheli bir durumda kod yazılmadan önce sorulur.

## Başka push servislerinin SDK'ları

Bazı push servislerinin SDK'ları, kodun yalnızca o servisle birlikte kullanılabileceğini söyleyen değiştirilmiş
lisanslarla yayımlanır. Kuş Bildirim böyle bir servisin yerine geçebildiği için:

**Yasak:** bu tür SDK'lardan kod kopyalamak, uyarlamak, başka dile çevirmek ya da "ona bakarak satır satır yeniden
yazmak". Kaynak dosyalar, tip tanım dosyaları (`.d.ts`) içindeki yorumlar ve belgeler, örnek uygulamalar, test dosyaları,
service worker dosyaları, Gradle/Podspec betikleri ve Expo/Flutter eklentileri dahildir. Bu SDK'lar bağımlılık olarak da
eklenmez.

**Serbest:**

- Herkese açık belgeler ve gözlemlenen davranış: ne yaptığını okuyup aynı davranışı kendi kodumuzla yazmak.
- Uyumluluk için gereken genel API yüzü: metot, sınıf, tip, alan ve olay adları ile imzalar. Tip tanımları bizim
  tarafımızdan, belgelere göre yazılır.
- Push verisinin biçimi belgeden veya gerçek bir bildirimin gözleminden öğrenilebilir, ama Kuş kendi anahtarlarını
  (`kus_*`) kullanır.

**Uygulama kodu bizim yazdığımız olmalıdır.** Yazarken başka bir SDK'nın kaynak kodu açık tutulmaz.

## Üçüncü taraf kod

MIT, Apache-2.0, BSD gibi izin veren lisanslı projeler (expo-notifications, Firebase SDK'ları, notifee, AndroidX vb.)
kullanılabilir ve gerekiyorsa uyarlanabilir:

- Bağımlılık olarak eklenen her paket `THIRD_PARTY_NOTICES.md`'ye adı, sürümü ve lisansıyla yazılır.
- Kaynaktan kod uyarlanırsa dosyanın başına kaynak ve lisans notu eklenir; Apache-2.0'de NOTICE dosyası varsa korunur.
- GPL/LGPL/AGPL lisanslı kod ve "yalnızca şu hizmetle kullanılabilir" maddesi taşıyan herhangi bir lisans kullanılmaz.
- Huawei HMS Push Kit istemci kütüphanesi ve Firebase Messaging, kendi lisanslarıyla bağımlılık olarak eklenir; kaynakları
  kopyalanmaz.

## Taşınan kod

`kus-bildirim` reposundaki React Native SDK'sı (`sdks/react-native`, commit `3ae5b09`) birebirsoft tarafından yazıldı ve
`react-native/` altına taşındı. Uyumluluk katmanı yalnızca genel API adlarını ve olay biçimlerini taşır; yorumları ve
uygulaması bize aittir. Dosyaların git geçmişi taşınmadı: eski commit mesajları sunucunun iç ayrıntılarını içeriyor ve
bu repo herkese açık.

## Bu reponun lisansı

Apache License 2.0 (`LICENSE`, `NOTICE`). Gerekçe: müşterilerin hukuk ekipleri için alışılmış ve izin veren bir lisans;
MIT'ten farklı olarak açık patent izni ve ticari marka hakkı vermeyen bir madde içeriyor. Android ve Firebase
ekosistemindeki kütüphanelerin çoğu da bu lisansla dağıtılıyor. "Yalnızca bizim hizmetle kullanılabilir" maddesi
eklenmedi: SDK'lar yalnızca Kuş sunucusuyla konuştuğu için böyle bir madde koruma sağlamaz, müşterinin hukuk incelemesini
zorlaştırır.

## Şüpheli durumda

Bir parçanın serbest mi yasak mı olduğu belli değilse (örneğin bir davranışı yalnızca başka bir SDK'nın kaynağını
okuyarak anlayabiliyorsak) o parça yazılmadan önce sorulur.
