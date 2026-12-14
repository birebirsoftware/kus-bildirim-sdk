// Kuş'un native SDK kaynaklarını React Native paketine kopyalar: köprü onları uygulamayla birlikte derler (Maven ve
// CocoaPods yayını gerekmez). npm paketlenirken (prepack) çalışır; repodan geliştirirken native kod değişince elle çalıştırılır.
import { copyFileSync, cpSync, rmSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const copies = [
  [join(root, "../android/kus/src/main"), join(root, "android/kus-core")],
  [join(root, "../ios/Sources/KusBildirim"), join(root, "ios/KusBildirim")],
  [join(root, "../ios/Sources/KusLiveActivities"), join(root, "ios/KusLiveActivities")],
];

for (const [from, to] of copies) {
  rmSync(to, { recursive: true, force: true });
  cpSync(from, to, { recursive: true });
}
// npm paketi lisans dosyalarını kendi kökünde taşır
for (const file of ["LICENSE", "NOTICE"]) copyFileSync(join(root, "..", file), join(root, file));
console.log("Kuş native kaynakları kopyalandı");
