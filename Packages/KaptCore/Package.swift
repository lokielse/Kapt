// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "KaptCore",
    platforms: [.macOS("26.0")],
    products: [
        .library(name: "KaptCore", targets: ["KaptCore"]),
        .executable(name: "kapt-cli", targets: ["KaptCLI"]),
    ],
    targets: [
        .target(name: "KaptCore"),
        .executableTarget(name: "KaptCLI", dependencies: ["KaptCore"]),
        .testTarget(name: "KaptCoreTests", dependencies: ["KaptCore"]),
    ],
    swiftLanguageModes: [.v6]
)
