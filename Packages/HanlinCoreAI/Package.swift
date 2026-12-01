// swift-tools-version: 6.2
import PackageDescription

// This optional runtime requires Apple 27 SDKs. It is deliberately separate
// from the shared HanlinSDK graph, whose macOS 26 products remain unchanged.
let package = Package(
    name: "HanlinCoreAI",
    platforms: [.iOS("27.0"), .macOS("27.0")],
    products: [
        .library(name: "HanlinCoreAI", targets: ["HanlinCoreAI"])
    ],
    dependencies: [
        .package(path: "../HanlinAgentSDK"),
        .package(path: "../HanlinPlatform"),
        .package(url: "https://github.com/apple/coreai-models",
                 revision: "d18e4ac0cd0f98ae086ad6d7294da8e14c7f235f")
    ],
    targets: [
        .target(
            name: "HanlinCoreAI",
            dependencies: [
                .product(name: "HanlinAgentCore", package: "HanlinAgentSDK"),
                .product(name: "HanlinChatCore", package: "HanlinPlatform"),
                .product(name: "CoreAILM", package: "coreai-models")
            ]
        ),
        .testTarget(
            name: "HanlinCoreAITests",
            dependencies: [
                "HanlinCoreAI",
                .product(name: "HanlinAgentCore", package: "HanlinAgentSDK"),
                .product(name: "HanlinChatCore", package: "HanlinPlatform")
            ]
        )
    ],
    swiftLanguageModes: [.v6]
)
