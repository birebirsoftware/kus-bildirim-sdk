# Kuş Bildirim SDK'ları

Kuş Bildirim'in istemci SDK'ları. Kuş Bildirim, birebirsoft'un kurumsal müşterileri için işlettiği push bildirim
hizmetidir. SDK'lar cihazın push adresini Kuş'a kaydeder, bildirim izni ister, bildirime tıklanınca uygulamaya haber
verir ve görüntülenme/tıklama sayılarını Kuş'a bildirir.

Hedef: OneSignal kullanan bir uygulama Kuş'a geçerken yalnızca bağımlılığı, import satırını ve `initialize`'ı
değiştirsin; geri kalan kod aynı davranışla çalışsın. Envanter ve yol haritası: [docs/PLAN.md](docs/PLAN.md).

## Durum

Erken aşama, henüz hiçbir paket yayımlanmadı.

| Klasör | Ne | Durum |
| --- | --- | --- |
| `react-native/` | React Native SDK'sı ve OneSignal v5/v4 uyumluluk katmanı | Çalışıyor (`expo-notifications` üzerinde); native köprüye taşınacak |
| `android/` | Android SDK'sı (Kotlin) | İskelet: sunucu sözleşmesi |
| `ios/` (+ kökte `Package.swift`) | iOS SDK'sı (Swift) | İskelet: sunucu sözleşmesi |
| `protocol/` | Sunucuyla sözleşme | `contract.json` ve testleri |
| Web, Flutter | — | Planda |

Planlanan paket adları: npm `@birebirsoft/kus-react-native`, Maven `com.birebirsoft.kus:kus-android`, Swift Package Manager
`KusBildirim`, pub `kus_bildirim`.

## Sunucuyla sözleşme

SDK'lar sunucunun kodunu import etmez. Sunucunun SDK'lardan beklediği her şey (push verisindeki `kus_*` alanları, olay
türleri, alan sınırları, örnek bir push verisi) tek bir dilden bağımsız dosyada durur: `protocol/contract.json`.

- Her SDK kendi sabitlerini bu dosyayla karşılaştıran bir test taşır (`react-native/test`, `android/kus/src/test`,
  `ios/Tests`).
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
cd android && ./gradlew test
```

```bash
swift test
```

Bağımlılık kuralları sunucu reposuyla aynıdır: sürümler birebir yazılır, 7 günden yeni yayımlanmış sürüm kurulmaz
(`bunfig.toml`), yeni bağımlılık ayrıca onaylanır ve [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)'ye yazılır.

## Lisans

Apache License 2.0: [LICENSE](LICENSE), [NOTICE](NOTICE).

OneSignal'in SDK'larından kod alınmaz; yalnızca belgeleri, davranışı ve uyumluluk için gereken genel API adları
kullanılır. Gerekçe ve kurallar: [LISANS-KARARI.md](LISANS-KARARI.md). OneSignal, OneSignal, Inc.'in ticari markasıdır;
Kuş Bildirim OneSignal'le bağlantılı değildir.
