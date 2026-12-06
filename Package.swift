// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "Pluck",
    platforms: [.macOS(.v15)],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.6.0"),
    ],
    targets: [
        .target(name: "PluckCore"),
        .executableTarget(
            name: "Pluck",
            dependencies: ["PluckCore", .product(name: "Sparkle", package: "Sparkle")],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(name: "PluckCoreTests", dependencies: ["PluckCore"]),
    ]
)
