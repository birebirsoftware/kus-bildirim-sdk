# Kuş Bildirim SDK'sını projeye ekleme

Ekip için kısa rehber. Ayrıntılar her platformun kendi README'sinde:
[React Native](../react-native/README.md), [iOS](../ios/README.md), [Android](../android/README.md).

Güncel sürüm: **0.1.1**.

## Başlamadan önce

Kuş panelinden üç bilgi alınır:

| Bilgi | Örnek | Not |
| --- | --- | --- |
| Uygulama id'si (`appId`) | `…` | Paneldeki uygulamanın id'si |
| Genel anahtar (`publicKey`) | `kus_pub_…` | Uygulamaya gömülebilir. `kus_sk_` ile başlayan gizli anahtar **asla** uygulamaya konmaz |
| Kuş adresi (`apiUrl`) | `https://push.ornek.com` | Kuş sunucusunun adresi |

- **Android:** Firebase projesindeki `google-services.json` dosyası gerekir.
- **iOS:** Xcode'da hedefin **Signing & Capabilities** sekmesinde **Push Notifications** ve
  **Background Modes → Remote notifications** açık olmalı.

---

## React Native

React Native 0.80+ (Expo SDK 54+). Android ve iOS için ayrıca paket kurulmaz; ikisi de bu paketin içinde.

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

Sonra `npx expo prebuild`. Expo Go'da çalışmaz, development build gerekir. `mode`: geliştirmede `development`,
mağaza ve TestFlight için `production`.

### Expo olmayan proje

- **Android:** `google-services.json` → `android/app/`, Google Services Gradle eklentisi eklenir.
- **iOS:** Push yetenekleri açılır (yukarıda), sonra `cd ios && pod install`.

### Kod

```ts
import Kus from "@birebirsoft/kus-react-native";

Kus.initialize({ appId: "…", publicKey: "kus_pub_…", apiUrl: "https://push.ornek.com" });
await Kus.requestPermission();          // izin penceresi; verilirse cihaz kaydolur

Kus.login("musteri-123");               // girişte: cihazı kendi kullanıcınıza bağlar
Kus.logout();                           // çıkışta

Kus.addClickListener(({ notification, url }) => {
  // bildirime tıklandı: notification.data, url
});
```

Expo plugin'e `apiUrl` ve `publicKey` verildiyse `Kus.initialize({ appId: "…" })` yeterli.

---

## iOS (native, Swift)

iOS 14+. Swift Package Manager:

1. Xcode → **File → Add Package Dependencies…**
2. Adres: `https://github.com/birebirsoftware/kus-bildirim-sdk`, sürüm kuralı **Up to Next Minor** `0.1.1`,
   ürün `KusBildirim`.
3. Push yetenekleri açılır (yukarıda).
4. `AppDelegate` → `application(_:didFinishLaunchingWithOptions:)`:

```swift
import KusBildirim

Kus.initialize(KusConfig(appId: "…", publicKey: "kus_pub_…", apiUrl: "https://push.ornek.com"))
Kus.requestPermission(fallbackToSettings: true) { granted in }
Kus.login("musteri-123")
```

---

## Android (native, Kotlin)

minSdk 23. Paket Maven Central'da: `com.birebirsoft.kus:kus-android`.

1. `google-services.json` → `app/`, Google Services Gradle eklentisi eklenir (Firebase'in kendi adımları).
2. `app/build.gradle.kts`:

```kotlin
dependencies {
    implementation("com.birebirsoft.kus:kus-android:0.1.1")
}
```

`settings.gradle.kts` içindeki `repositories`'de `mavenCentral()` olmalı (Android Studio projelerinde varsayılan olarak var).

3. `Application.onCreate`:

```kotlin
Kus.initialize(this, KusConfig(appId = "…", publicKey = "kus_pub_…", apiUrl = "https://push.ornek.com"))
```

4. İzin ve kullanıcı (ör. ilk ekranda):

```kotlin
Kus.requestPermission(fallbackToSettings = true) { granted -> }
Kus.login("musteri-123")
```

Projede başka bir push servisi için kendi `FirebaseMessagingService`'i varsa mesajlar Kuş'a iletilmelidir:
[Android README → Kurulum](../android/README.md#kurulum).

---

## İsteğe bağlı (iOS): görsel, butonlar, arka planda "görüntülendi"

Bildirimdeki görsel, butonlar, rozet artışı ve uygulama kapalıyken "görüntülendi" sayımı için iOS uygulamasına bir
**Notification Service Extension** eklenir. Eklenmezse bildirimler yine gelir ve tıklanır.

- React Native: [README → iOS: arka planda görüntülenme ve görsel](../react-native/README.md#ios-arka-planda-görüntülenme-ve-görsel)
- Native iOS: [README → Notification Service Extension](../ios/README.md#notification-service-extension)

## İsteğe bağlı: Live Activity ve canlı güncellenen bildirim

iOS'ta kilit ekranındaki canlı kart (Live Activity) için widget eklentisi ve birkaç satır kod gerekir. Android'de aynı iş, bildirimi uygulamanın kendisi çizerek yapılır. İkisi de 0.1.1'den sonraki sürümle gelir.

- Native iOS ve sunucu tarafı: [iOS README → Live Activity](../ios/README.md#live-activity)
- React Native: [README → iOS: Live Activity](../react-native/README.md#ios-live-activity)
- Android: [README → Bildirim kancası](../android/README.md#bildirim-kancası)

## Çalıştığını nasıl anlarız

1. Uygulama açılır, bildirim izni verilir (cihaz bu anda Kuş'a kaydolur).
2. Panelden test bildirimi gönderilir; telefona gelir, tıklanınca uygulama açılır ve tıklama dinleyicisi çalışır.
