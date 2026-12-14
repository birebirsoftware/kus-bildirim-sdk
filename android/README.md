# Kuş Bildirim Android SDK'sı

Kotlin kütüphanesi: `com.birebirsoft.kus:kus-android`, Maven Central'da sürüm `0.1.1`'den itibaren. minSdk 23, FCM.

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

- **Küçük ikon:** FCM'in `com.google.firebase.messaging.default_notification_icon` meta-data'sı, yoksa `ic_stat_kus_default` adlı drawable, yoksa uygulama ikonu. Renk: `com.google.firebase.messaging.default_notification_color`.
- **Kanal:** gönderimde verilen kanal, yoksa FCM'in `default_notification_channel_id` meta-data'sı, yoksa SDK'nın oluşturduğu varsayılan kanal (yüksek önem).
- **Adresler:** bildirimin `url`'si tıklanınca açılır. `com.birebirsoft.kus.suppressLaunchURLs` meta-data'sı `true` ise açılmaz; adres tıklama olayında yine gelir.

- **Gönderimdeki görünüm alanları:** `small_icon`, `large_icon` (drawable adı veya https adresi), `android_accent_color`, `android_led_color`, `android_group`, `android_sound` (res/raw'daki dosya; `nil` sessiz) ve en fazla 3 buton (`buttons`). Butona tıklanınca tıklama olayında `actionId` butonun id'sidir.

SDK 0.1.1'den itibaren cihaz kayıtta `sdk` alanını gönderir; sunucu bu cihazlara bildirimi yalnızca veri mesajı olarak yollar ve bildirimi uygulama kapalıyken de SDK gösterir. Böylece görüntülenme ve kapatılma olayları, görsel, butonlar ve görünüm alanları her durumda çalışır. Gönderimdeki `data` türleri korunarak gelir (metin olmayan değerler JSON metni olarak). Eski sürümle kaydolan cihazda bildirimi uygulama kapalıyken Android kendisi gösterir.

## Bildirim kancası

Bildirim kancası 0.1.1'den sonraki sürümle gelir; 0.1.1 paketinde yok.

Uygulama her Kuş bildirimini gösterilmeden önce görmek isterse (OneSignal'deki `INotificationServiceExtension` gibi) bir sınıf yazar. Kanca uygulama açıkken de kapalıyken de çalışır. Kapalı uygulamada çalışması için cihazın SDK 0.1.1 ya da sonrasıyla kaydolmuş olması gerekir, çünkü sunucu bu cihazlara veri mesajı gönderir.

```kotlin
class BildirimKancasi : KusNotificationServiceExtension {
    override fun onNotificationReceived(event: KusNotificationReceivedEvent) {
        val veri = event.notification.data // event.context ile Context alınır
        // event.preventDefault() çağrılırsa SDK bildirimi göstermez
    }
}
```

```xml
<application>
  <meta-data android:name="com.birebirsoft.kus.NotificationServiceExtension" android:value="com.ornek.BildirimKancasi" />
</application>
```

Sınıfın parametresiz kurucusu olmalı. Kanca FCM servisinin iş parçacığında çağrılır, uzun iş yapmamalı. Hata fırlatırsa bildirim yine gösterilir.

### Canlı güncellenen bildirim (Live Update)

Android'de Live Activity yoktur. Aynı işi, uygulamanın kendi çizdiği ve her push'ta yerine yenisini koyduğu bir bildirim görür. OneSignal'in Android "Live Update" kalıbı da budur ve Kuş'ta aynen çalışır:

- Sunucu her güncellemede aynı `collapseKey` ile (OneSignal API'sinde `collapse_id`) normal bir push gönderir. Verisinde `live_notification` nesnesi olur: `key`, `event` (`start`, `update`, `end`), `event_attributes`, `event_updates`.
- Kanca bu alanı görünce `preventDefault()` çağırır ve bildirimi kendisi çizer. `key`'den türetilen sabit bir bildirim id'siyle gösterilen bildirim her güncellemede yerinde değişir, `end` geldiğinde kaldırılır.
- `data` değerleri metin olarak gelir. `live_notification` nesnesi JSON metnidir, `JSONObject(veri["live_notification"])` ile okunur.

Android 16 QPR1'den itibaren ilerleme çubuklu bildirim `Notification.ProgressStyle` ile çizilebilir ve sistem onu öne çıkarılmış (promoted) bildirim olarak gösterebilir. Bunun için manifest'te `android.permission.POST_PROMOTED_NOTIFICATIONS` izni gerekir. Daha eski sürümlerde aynı bildirim normal bir bildirim olarak çizilir.
