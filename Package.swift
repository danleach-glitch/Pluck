// swift-tools-version:6.1
import PackageDescription

let package = Package(
    name: "Pluck",
    platforms: [.macOS(.v15)],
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
        .executableTarget(
            name: "Pluck",
            dependencies: ["PluckCore", .product(name: "Sparkle", package: "Sparkle", condition: .when(traits: ["Sparkle"]))],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(name: "PluckCoreTests", dependencies: ["PluckCore"]),
    ]
)
