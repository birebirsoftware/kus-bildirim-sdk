require "json"

package = JSON.parse(File.read(File.join(__dir__, "package.json")))

# Notification Service Extension hedefi için Kuş iOS SDK'sı (görsel ve arka planda "görüntülendi" olayı). Podfile'da:
#   target 'NotificationService' do
#     pod 'KusBildirimExtension', :path => '../node_modules/@birebirsoft/kus-react-native'
#   end
# Eklentideki kod `import KusBildirim` ile `KusNotificationServiceExtension`'dan türer.
Pod::Spec.new do |s|
  s.name = "KusBildirimExtension"
  s.module_name = "KusBildirim"
  s.version = package["version"]
  s.summary = "Kuş Bildirim iOS SDK'sı, Notification Service Extension için"
  s.license = package["license"]
  s.homepage = "https://github.com/birebirsoftware/kus-bildirim-sdk"
  s.authors = "birebirsoft"
  s.platforms = { :ios => "15.1" }
  s.source = { :git => "https://github.com/birebirsoftware/kus-bildirim-sdk.git", :tag => "v#{s.version}" }
  # SDK kaynakları Live Activity türlerini de kullandığı için ikisi birlikte derlenir
  s.source_files = "ios/KusBildirim/*.swift", "ios/KusLiveActivities/*.swift"
  s.swift_version = "5.9"
  s.frameworks = "UserNotifications"
  s.weak_frameworks = "ActivityKit"
end
