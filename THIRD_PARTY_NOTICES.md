# Üçüncü taraf yazılımlar

Kural ve gerekçe: [LISANS-KARARI.md](LISANS-KARARI.md). Bu repoda bulunan veya SDK'larla birlikte dağıtılan her üçüncü
taraf parça buraya adı, sürümü ve lisansıyla yazılır. Yalnızca geliştirme sırasında kullanılan araçlar (TypeScript, Bun
tipleri, JUnit, org.json test bağımlılığı) dağıtılmaz ve listelenmez.

## Repoda bulunan

| Parça | Sürüm | Lisans | Yer |
| --- | --- | --- | --- |
| Gradle Wrapper (`gradlew`, `gradlew.bat`, `gradle-wrapper.jar`) | 9.9.2 | Apache-2.0 | `android/` |

## Kullanıcının uygulamasına kurduğu (peer dependency, SDK'yla dağıtılmaz)

| Paket | Lisans | Kullanan |
| --- | --- | --- |
| `expo-notifications` | MIT | `react-native/` (native köprüye geçişte kalkacak) |
| `expo-application` | MIT | `react-native/` (native köprüye geçişte kalkacak) |
| `react-native` | MIT | `react-native/` |
