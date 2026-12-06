// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "EasyCopy",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "EasyCopyCore"),
        .executableTarget(
            name: "EasyCopy",
            dependencies: ["EasyCopyCore"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(name: "EasyCopyCoreTests", dependencies: ["EasyCopyCore"]),
    ]
)
