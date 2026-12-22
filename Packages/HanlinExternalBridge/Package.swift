// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "HanlinExternalBridge",
    defaultLocalization: "en",
    platforms: [.iOS("27.0"), .macOS(.v26)],
    products: [
        .library(name: "HanlinExternalBridge", targets: ["HanlinExternalBridge"]),
        .library(name: "HanlinExternalBridgeUI", targets: ["HanlinExternalBridgeUI"])
    ],
    dependencies: [
        .package(path: "../HanlinAgentSDK"),
        .package(path: "../HanlinPlatform")
    ],
    targets: [
        .target(name: "HanlinExternalBridge", dependencies: [
            .product(name: "HanlinHostContracts", package: "HanlinAgentSDK"),
            .product(name: "HanlinAgentCore", package: "HanlinAgentSDK"),
            .product(name: "HanlinPlatformContracts", package: "HanlinPlatform")
        ]),
        .target(name: "HanlinExternalBridgeUI", dependencies: [
            "HanlinExternalBridge", .product(name: "HanlinPlatformContracts", package: "HanlinPlatform")
        ], resources: [.process("Resources")]),
        .testTarget(name: "HanlinExternalBridgeTests", dependencies: ["HanlinExternalBridge", "HanlinExternalBridgeUI"]),
        .testTarget(name: "HanlinExternalBridgeUITests", dependencies: [
            "HanlinExternalBridgeUI", .product(name: "HanlinPlatformContracts", package: "HanlinPlatform")
        ])
    ],
    swiftLanguageModes: [.v6]
)
