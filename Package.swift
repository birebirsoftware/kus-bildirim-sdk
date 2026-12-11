// swift-tools-version: 5.9
// Swift Package Manager paketi repo kökünde olmak zorunda; kaynaklar ios/ altında.
import PackageDescription

let package = Package(
    name: "KusBildirim",
    platforms: [.iOS(.v13)],
    products: [
        .library(name: "KusBildirim", targets: ["KusBildirim"]),
    ],
    targets: [
        .target(name: "KusBildirim", path: "ios/Sources/KusBildirim"),
        .testTarget(name: "KusBildirimTests", dependencies: ["KusBildirim"], path: "ios/Tests/KusBildirimTests"),
    ]
)
