// swift-tools-version:6.1
import PackageDescription

let package = Package(
    name: "Pluck",
    platforms: [.macOS(.v15), .iOS(.v17)],
    products: [
        // Shared with the iOS app (iOS/project.yml).
        .library(name: "PluckCore", targets: ["PluckCore"]),
        .library(name: "PluckSync", targets: ["PluckSync"]),
    ],
    // The Mac App Store build turns off the default trait: no Sparkle, because the
    // App Store does the updating. Build it with --disable-default-traits.
    traits: [
        .trait(name: "Sparkle", description: "Update checks with Sparkle (direct downloads and Homebrew)"),
        .default(enabledTraits: ["Sparkle"]),
    ],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.6.0"),
    ],
    targets: [
        .target(name: "PluckCore"),
        // iCloud sync (CloudKit), used by the Mac and iOS apps.
        .target(name: "PluckSync", dependencies: ["PluckCore"], swiftSettings: [.swiftLanguageMode(.v5)]),
        .executableTarget(
            name: "Pluck",
            dependencies: ["PluckCore", "PluckSync", .product(name: "Sparkle", package: "Sparkle", condition: .when(traits: ["Sparkle"]))],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(name: "PluckCoreTests", dependencies: ["PluckCore"]),
    ]
)
