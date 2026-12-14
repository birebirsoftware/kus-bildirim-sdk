require "json"

package = JSON.parse(File.read(File.join(__dir__, "package.json")))

# Live Activity widget eklentisi için Kuş türleri (KusLiveActivityAttributes, DefaultLiveActivityAttributes). Podfile'da:
#   target 'SiparisWidget' do
#     pod 'KusLiveActivities', :path => '../node_modules/@birebirsoft/kus-react-native'
#   end
# Widget'taki kod `import KusLiveActivities` ile türleri kullanır.
Pod::Spec.new do |s|
  s.name = "KusLiveActivities"
  s.module_name = "KusLiveActivities"
  s.version = package["version"]
  s.summary = "Kuş Bildirim Live Activity türleri, widget eklentisi için"
  s.license = package["license"]
  s.homepage = "https://github.com/birebirsoftware/kus-bildirim-sdk"
  s.authors = "birebirsoft"
  s.platforms = { :ios => "15.1" }
  s.source = { :git => "https://github.com/birebirsoftware/kus-bildirim-sdk.git", :tag => "v#{s.version}" }
  s.source_files = "ios/KusLiveActivities/*.swift"
  s.swift_version = "5.9"
  # iOS 16.1 altı cihazda uygulama açılabilsin diye zayıf bağlanır
  s.weak_frameworks = "ActivityKit"
end
