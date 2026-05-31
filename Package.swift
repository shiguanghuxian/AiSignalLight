// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "AiSignalLight",
    defaultLocalization: "en",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "AiSignalLight", targets: ["AiSignalLight"]),
        .executable(name: "aisignalctl", targets: ["aisignalctl"]),
        .library(name: "AiSignalLightAppSupport", targets: ["AiSignalLightAppSupport"]),
        .library(name: "AiSignalLightCore", targets: ["AiSignalLightCore"])
    ],
    targets: [
        .target(name: "AiSignalLightCore"),
        .target(name: "AiSignalLightAppSupport"),
        .executableTarget(
            name: "AiSignalLight",
            dependencies: ["AiSignalLightCore", "AiSignalLightAppSupport"],
            resources: [
                .process("Resources")
            ]
        ),
        .executableTarget(
            name: "aisignalctl",
            dependencies: ["AiSignalLightCore"]
        ),
        .testTarget(
            name: "AiSignalLightCoreTests",
            dependencies: ["AiSignalLightCore"]
        ),
        .testTarget(
            name: "AiSignalLightAppSupportTests",
            dependencies: ["AiSignalLightAppSupport"]
        )
    ]
)
