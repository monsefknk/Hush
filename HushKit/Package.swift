// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "HushKit",
    platforms: [.macOS(.v14)],
    products: [.library(name: "HushKit", targets: ["HushKit"])],
    targets: [
        .target(name: "HushKit"),
        .testTarget(name: "HushKitTests", dependencies: ["HushKit"]),
    ]
)
