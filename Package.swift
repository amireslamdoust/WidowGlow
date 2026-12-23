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
        .executable(name: "widowglow-cli", targets: ["widowglow-cli"]),
        .executable(name: "widowglow-watchdog", targets: ["widowglow-watchdog"])
    ],
    targets: [
        .target(
            name: "CRazerUSB",
            publicHeadersPath: "include",
            linkerSettings: [
                .linkedFramework("IOKit"),
                .linkedFramework("CoreFoundation")
            ]
        ),
        .target(
            name: "WidowGlowCore",
            dependencies: ["CRazerUSB"],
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
        .executableTarget(
            name: "widowglow-watchdog",
            dependencies: ["WidowGlowCore"]
        ),
        .testTarget(
            name: "WidowGlowCoreTests",
            dependencies: ["WidowGlowCore", "widowglow-cli"]
        )
    ]
)
