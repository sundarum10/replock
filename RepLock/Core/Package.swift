// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "RepLockCore",
    defaultLocalization: "en",
    platforms: [
        .iOS(.v26),
        .macOS(.v26),
    ],
    products: [
        .library(name: "RepLockCore", targets: ["RepLockCore"]),
    ],
    targets: [
        .target(
            name: "RepLockCore",
            swiftSettings: [
                .swiftLanguageMode(.v6),
            ]
        ),
        .testTarget(
            name: "RepLockCoreTests",
            dependencies: ["RepLockCore"],
            swiftSettings: [
                .swiftLanguageMode(.v6),
            ]
        ),
    ]
)
