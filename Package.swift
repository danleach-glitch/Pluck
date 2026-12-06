// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "Pluck",
    platforms: [.macOS(.v15)],
    targets: [
        .target(name: "PluckCore"),
        .executableTarget(
            name: "Pluck",
            dependencies: ["PluckCore"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(name: "PluckCoreTests", dependencies: ["PluckCore"]),
    ]
)
