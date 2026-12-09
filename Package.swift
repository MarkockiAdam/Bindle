// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "Bindle",
    platforms: [.macOS(.v15)],
    targets: [
        .executableTarget(name: "Bindle", path: "Sources/One"),
        .testTarget(name: "BindleTests", dependencies: ["Bindle"], path: "Tests"),
    ],
    swiftLanguageModes: [.v5]
)
