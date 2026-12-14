// swift-tools-version: 5.9
// Swift Package Manager paketi repo kökünde olmak zorunda; kaynaklar ios/ altında.
import PackageDescription

let package = Package(
    name: "KusBildirim",
    platforms: [.iOS(.v14)],
    products: [
        .library(name: "KusBildirim", targets: ["KusBildirim"]),
        // Widget eklentisi (Live Activity) için: yalnızca türler, eklentide güvenli
        .library(name: "KusLiveActivities", targets: ["KusLiveActivities"]),
    ],
    targets: [
        .target(name: "KusLiveActivities", path: "ios/Sources/KusLiveActivities"),
        .target(name: "KusBildirim", dependencies: ["KusLiveActivities"], path: "ios/Sources/KusBildirim"),
        .testTarget(name: "KusBildirimTests", dependencies: ["KusBildirim", "KusLiveActivities"], path: "ios/Tests/KusBildirimTests"),
        .testTarget(name: "KusLiveActivitiesTests", dependencies: ["KusLiveActivities"], path: "ios/Tests/KusLiveActivitiesTests"),
    ]
)
