require "json"

package = JSON.parse(File.read(File.join(__dir__, "package.json")))

# Kuş React Native köprüsü (iOS). Kuş iOS SDK'sının kaynakları paketle birlikte derlenir: scripts/sync-native.mjs
# ios/Sources/KusBildirim'i ios/KusBildirim'e kopyalar (npm paketinde hazır gelir). CocoaPods trunk gerekmez.
# Dosya adı paket klasörünün adıyla aynı: React Native otomatik bağlaması klasörde birden çok podspec varken bunu seçer.
Pod::Spec.new do |s|
  s.name = "kus-react-native"
  s.module_name = "KusBildirimReactNative"
  s.version = package["version"]
  s.summary = package["description"]
  s.license = package["license"]
  s.homepage = "https://github.com/birebirsoftware/kus-bildirim-sdk"
  s.authors = "birebirsoft"
  s.platforms = { :ios => "15.1" }
  s.source = { :git => "https://github.com/birebirsoftware/kus-bildirim-sdk.git", :tag => "v#{s.version}" }
  # Live Activity türleri (ios/KusLiveActivities) aynı modülde derlenir; widget hedefi onları KusLiveActivities pod'undan alır
  s.source_files = "ios/Bridge/*.{mm,swift}", "ios/KusBildirim/*.swift", "ios/KusLiveActivities/*.swift"
  s.swift_version = "5.9"
  s.frameworks = "UserNotifications"
  # Live Activity iOS 16.1 ister; daha eski cihazda uygulama açılabilsin diye zayıf bağlanır
  s.weak_frameworks = "ActivityKit"
  install_modules_dependencies(s)
end
