// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MacPulse",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "MacPulseCore", targets: ["MacPulseCore"]),
        .executable(name: "MacPulse", targets: ["MacPulseApp"])
    ],
    targets: [
        .target(
            name: "MacPulseCore",
            linkerSettings: [
                .linkedFramework("IOKit"),
                .linkedFramework("AppKit")
            ]
        ),
        .executableTarget(
            name: "MacPulseApp",
            dependencies: ["MacPulseCore"]
        ),
        .testTarget(
            name: "MacPulseCoreTests",
            dependencies: ["MacPulseCore"]
        )
    ]
)
