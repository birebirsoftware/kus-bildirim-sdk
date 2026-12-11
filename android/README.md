# Kuş Bildirim Android SDK'sı

Kotlin kütüphanesi: `com.birebirsoft.kus:kus-android` (henüz yayımlanmadı). minSdk 23, FCM.

React Native uygulamaları bu paketi ayrıca kurmaz: `@birebirsoft/kus-react-native` aynı kaynakları içerir.

## Kurulum

1. Firebase'deki `google-services.json` `app/` altına konur ve Google Services Gradle eklentisi eklenir (Firebase belgesindeki adımlar).
2. Bağımlılık: `implementation("com.birebirsoft.kus:kus-android:<sürüm>")`.
3. `Application.onCreate`:

   ```kotlin
   Kus.initialize(this, KusConfig(appId = "…", publicKey = "kus_pub_…", apiUrl = "https://push.ornek.com"))
   ```

   Adres ve anahtar manifest'te durabilir; o zaman `Kus.initialize(this, "APP_ID")` yeterlidir:

   ```xml
   <meta-data android:name="com.birebirsoft.kus.apiUrl" android:value="https://push.ornek.com" />
   <meta-data android:name="com.birebirsoft.kus.publicKey" android:value="kus_pub_…" />
   ```

SDK kendi `FirebaseMessagingService`'ini, bildirim tıklama etkinliğini ve izin etkinliğini manifest'e ekler. Uygulamanın kendi `FirebaseMessagingService`'i varsa (başka bir push sağlayıcısı için) Kuş'unki devre dışı kalır. O zaman mesaj ve token Kuş'a iletilir:

```kotlin
override fun onMessageReceived(message: RemoteMessage) {
    if (Kus.handleMessage(this, message)) return // Kuş'un mesajı değilse false döner
    // uygulamanın kendi mesajları
}

override fun onNewToken(token: String) = Kus.handleNewToken(this, token)
```

## Kullanım

```kotlin
Kus.requestPermission(fallbackToSettings = true) { granted -> }
Kus.login("musteri-123")
Kus.addTags(mapOf("seviye" to "gold"))
Kus.addClickListener { event -> /* event.notification.data, event.url */ }
Kus.addForegroundListener { event -> if (event.notification.data["sessiz"] == "1") event.preventDefault() }
```

Tüm çağrılar herhangi bir iş parçacığından yapılabilir; ağ ve disk işi SDK'nın kendi iş parçacığındadır, dinleyiciler ana iş parçacığında çağrılır.

## Bildirim görünümü

- **Küçük ikon:** FCM'in `com.google.firebase.messaging.default_notification_icon` meta-data'sı, yoksa `ic_stat_kus_default` (OneSignal'den gelen uygulamada `ic_stat_onesignal_default`) adlı drawable, yoksa uygulama ikonu. Renk: `com.google.firebase.messaging.default_notification_color`.
- **Kanal:** gönderimde verilen kanal, yoksa FCM'in `default_notification_channel_id` meta-data'sı, yoksa SDK'nın oluşturduğu varsayılan kanal (yüksek önem).
- **Adresler:** bildirimin `url`'si tıklanınca açılır. `com.birebirsoft.kus.suppressLaunchURLs` meta-data'sı `true` ise açılmaz; adres tıklama olayında yine gelir.

Uygulama kapalıyken Kuş'un `notification` alanlı FCM mesajını Android kendisi gösterir. Bildirimi SDK yalnızca uygulama açıkken veya mesaj yalnızca veri taşıyorsa gösterir. Kapatılma olayı ve büyük görsel de yalnızca bu durumda çalışır.
