// swift-tools-version:6.0
import PackageDescription

// Everything the app does, as a package, so it can be tested with `swift test`. The
// Xcode project's app target holds only the @main App.
let package = Package(
    name: "AppCore",
    platforms: [.macOS(.v15), .iOS(.v18)],
    products: [
        .library(name: "AppCore", targets: ["AppCore"]),
    ],
    dependencies: [
        // The protocol and the shared UI pieces. The kit brings the generated protocol
        // code from the Buf Schema Registry, which
        // .swiftpm/configuration/registries.json tells SwiftPM how to find.
        .package(url: "https://github.com/nklein/tributaries-swift-kit.git", exact: "0.5.20261217"),
        // The components the app serves.
        .package(url: "https://github.com/nklein/tributaries-newton.git", exact: "0.5.20261217"),
        .package(url: "https://github.com/nklein/tributaries-metronome-av.git", exact: "0.5.20261217"),
        .package(url: "https://github.com/nklein/tributaries-ess.git", exact: "0.5.20261217"),
        .package(url: "https://github.com/nklein/tributaries-swift-base.git", exact: "0.5.20261217"),
        .package(url: "https://github.com/apple/swift-log.git", from: "1.6.0"),
    ],
    targets: [
        .target(
            name: "AppCore",
            dependencies: [
                .product(name: "TributariesKit", package: "tributaries-swift-kit"),
                .product(name: "TributariesUI", package: "tributaries-swift-kit"),
                .product(name: "NewtonComponent", package: "tributaries-newton"),
                .product(name: "MetronomeComponent", package: "tributaries-metronome-av"),
                .product(name: "EssComponent", package: "tributaries-ess"),
                .product(name: "SwiftBaseComponents", package: "tributaries-swift-base"),
                .product(name: "Logging", package: "swift-log"),
            ]
        ),
        .testTarget(
            name: "AppCoreTests",
            dependencies: [
                "AppCore",
                .product(name: "TributariesKit", package: "tributaries-swift-kit"),
                .product(name: "TributariesUI", package: "tributaries-swift-kit"),
            ]
        ),
    ]
)
