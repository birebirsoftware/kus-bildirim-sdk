# Kuş Bildirim SDK'ları

Kuş Bildirim'in istemci SDK'ları. Kuş Bildirim, bir bildirim
altyapısıdır. SDK'lar cihazın push adresini Kuş'a kaydeder, bildirim izni ister, bildirime tıklanınca uygulamaya haber
verir ve görüntülenme/tıklama sayılarını Kuş'a bildirir.

Hedef: OneSignal kullanan bir uygulama Kuş'a geçerken yalnızca bağımlılığı, import satırını ve `initialize`'ı
değiştirsin; geri kalan kod aynı davranışla çalışsın. Projeye ekleme rehberi: [docs/KURULUM.md](docs/KURULUM.md). Envanter ve yol haritası: [docs/PLAN.md](docs/PLAN.md).

## Durum

Sürüm 0.1.1. iOS (SPM) `v0.1.0` etiketiyle yayında; npm ve Maven Central yayını hesaplar açılınca etiketle yapılır.

| Klasör | Ne | Durum |
| --- | --- | --- |
| `android/` | Android SDK'sı (Kotlin, FCM): [README](android/README.md) | Tamam |
| `ios/` (+ kökte `Package.swift`) | iOS SDK'sı (Swift, APNs, Notification Service Extension): [README](ios/README.md) | Tamam |
| `react-native/` | React Native SDK'sı: native SDK'lar üstünde TurboModule köprüsü, OneSignal v5/v4 katmanı, Expo config plugin: [README](react-native/README.md) | Tamam |
| `protocol/` | Sunucuyla sözleşme | `contract.json` ve testleri |
| Web, Flutter, Huawei (HMS) | — | Planda ([docs/PLAN.md](docs/PLAN.md)) |

Planlanan paket adları: npm `@birebirsoft/kus-react-native`, Maven `com.birebirsoft.kus:kus-android`, Swift Package Manager
`KusBildirim`, pub `kus_bildirim`.

## Sunucuyla sözleşme

SDK'lar sunucunun kodunu import etmez. Sunucunun SDK'lardan beklediği her şey (push verisindeki `kus_*` alanları, olay
türleri, alan sınırları, örnek bir push verisi) tek bir dilden bağımsız dosyada durur: `protocol/contract.json`.

- Native SDK'lar kendi sabitlerini, push verisi okumalarını ve sunucuya gönderdikleri kayıt ve olay gövdelerini bu
  dosyadaki örneklerle karşılaştıran testler taşır (`android/kus/src/test`, `ios/Tests`).
- `protocol/server.test.ts` dosyayı sunucunun tanımlarıyla, `protocol/server-types.ts` gönderilen gövdelerin tiplerini
  sunucununkilerle karşılaştırır. Sunucu reposu private olduğu için bu ikisi yalnızca yerelde, sunucu reposu bu reponun
  yanında (`../kus-bildirim`) dururken çalışır; CI'da atlanır.

## Geliştirme

Gerekenler: Bun 1.4, JDK 17 ve Android SDK, Xcode (Swift 5.9+).

```bash
bun install
```

```bash
bun run typecheck && bun test
```

```bash
bun run check:server
```

```bash
cd android && ./gradlew test lintRelease
```

```bash
swift test
```

React Native köprüsü native kaynakları kopyalayarak paketlenir: `node react-native/scripts/sync-native.mjs` (npm
paketlenirken `prepack` kendisi çalıştırır). Köprüyü denemek için `npm pack` ile oluşan paket bir React Native 0.80+
uygulamasına kurulur.

### Sürüm yayını

Sürüm beş yerde aynı yazılır: `android/gradle.properties` (`kusVersion`), `react-native/package.json` (`version`),
iki `Registration` dosyasındaki `sdk` değeri (`kus-android/X.Y.Z`, `kus-ios/X.Y.Z`) ve git etiketi `vX.Y.Z`; iş akışı
uyuşmazsa durur. Etiket gönderilince [release.yml](.github/workflows/release.yml) Maven Central'a
(`com.birebirsoft.kus:kus-android`) ve npm'e (`@birebirsoft/kus-react-native`) yayımlar; Swift Package Manager
etiketi doğrudan kullanır. npm token'sız, trusted publishing (OIDC) ile yayımlanır; Maven için gereken GitHub
secret'ları iş akışının başında yazılı.

Bağımlılık kuralları sunucu reposuyla aynıdır: sürümler birebir yazılır, 7 günden yeni yayımlanmış sürüm kurulmaz
(`bunfig.toml`), yeni bağımlılık ayrıca onaylanır ve [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)'ye yazılır.

## Lisans

Apache License 2.0: [LICENSE](LICENSE), [NOTICE](NOTICE).

OneSignal'in SDK'larından kod alınmaz; yalnızca belgeleri, davranışı ve uyumluluk için gereken genel API adları
kullanılır. Gerekçe ve kurallar: [LISANS-KARARI.md](LISANS-KARARI.md). OneSignal, OneSignal, Inc.'in ticari markasıdır;
Kuş Bildirim OneSignal'le bağlantılı değildir.
