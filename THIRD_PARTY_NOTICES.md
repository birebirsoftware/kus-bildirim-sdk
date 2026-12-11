# Üçüncü taraf yazılımlar

Kural ve gerekçe: [LISANS-KARARI.md](LISANS-KARARI.md). Bu repoda bulunan veya SDK'larla birlikte dağıtılan her üçüncü
taraf parça buraya adı, sürümü ve lisansıyla yazılır. Yalnızca geliştirme sırasında kullanılan araçlar (TypeScript, Bun
tipleri, JUnit, org.json test bağımlılığı) dağıtılmaz ve listelenmez.

## Repoda bulunan

| Parça | Sürüm | Lisans | Yer |
| --- | --- | --- | --- |
| Gradle Wrapper (`gradlew`, `gradlew.bat`, `gradle-wrapper.jar`) | 9.9.2 | Apache-2.0 | `android/` |

## SDK'ların bağımlılıkları (uygulamaya Maven'den kurulur, SDK'yla birlikte kopyalanmaz)

İkisi de 2026-12-11'de onaylandı.

| Paket | Sürüm (en düşük) | Lisans | Kullanan | Neden |
| --- | --- | --- | --- | --- |
| `com.google.firebase:firebase-messaging` | 24.1.2 | Apache-2.0 | `android/`, `react-native/android` | FCM token'ı ve mesajları; Android'de başka yolu yok |
| `androidx.core:core` | 1.13.1 | Apache-2.0 | `android/`, `react-native/android` | `NotificationCompat`, izin denetimi |

iOS SDK'sı yalnızca Apple'ın sistem çatılarını kullanır.

## Kullanıcının uygulamasına kurduğu (peer dependency, SDK'yla dağıtılmaz)

| Paket | Lisans | Kullanan |
| --- | --- | --- |
| `react-native` (0.80+) | MIT | `react-native/` |
| `expo` (yalnızca Expo uygulamasında, config plugin için) | MIT | `react-native/app.plugin.js` |
