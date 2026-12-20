// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "WidowGlow",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .library(name: "WidowGlowCore", targets: ["WidowGlowCore"]),
        .executable(name: "WidowGlowApp", targets: ["WidowGlowApp"]),
        .executable(name: "widowglow-cli", targets: ["widowglow-cli"])
    ],
    targets: [
        .target(
            name: "WidowGlowCore",
            linkerSettings: [
                .linkedFramework("IOKit"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("AppKit"),
                .linkedFramework("ApplicationServices")
            ]
        ),
        .executableTarget(
            name: "WidowGlowApp",
            dependencies: ["WidowGlowCore"],
            linkerSettings: [
                .linkedFramework("SwiftUI"),
                .linkedFramework("AppKit")
            ]
        ),
        .executableTarget(
            name: "widowglow-cli",
            dependencies: ["WidowGlowCore"]
        ),
        .testTarget(
            name: "WidowGlowCoreTests",
            dependencies: ["WidowGlowCore"]
        )
    ]
)
