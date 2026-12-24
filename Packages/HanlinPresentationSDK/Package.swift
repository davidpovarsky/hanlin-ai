// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "HanlinPresentationSDK",
    defaultLocalization: "zh-Hans",
    platforms: [.iOS("27.0"), .macOS(.v26)],
    products: [
        .library(name: "HanlinLocalization", targets: ["HanlinLocalization"]),
        .library(name: "HanlinAgentActivityCore", targets: ["HanlinAgentActivityCore"]),
        .library(name: "HanlinAgentActivityUI", targets: ["HanlinAgentActivityUI"]),
        .library(name: "HanlinPresentationKit", targets: ["HanlinPresentationKit"]),
        .library(name: "HanlinRichUI", targets: ["HanlinRichUI"]),
        .library(name: "HanlinChatUI", targets: ["HanlinChatUI"]),
        .library(name: "HanlinAgentTestingUI", targets: ["HanlinAgentTestingUI"]),
        .library(name: "HanlinChatPresentation", targets: ["HanlinChatPresentation"]),
        .library(name: "HanlinA2UI", targets: ["HanlinA2UI"]),
        .library(name: "HanlinMiniAppsUI", targets: ["HanlinMiniAppsUI"])
    ],
    dependencies: [
        .package(path: "../HanlinPlatform"),
        .package(path: "../HanlinAgentSDK"),
        .package(url: "https://github.com/davidpovarsky/hanlin-streaming-markdown",
                 revision: "3ab0999269666f68b0721a90fe2a7996a359dd8f"),
        .package(url: "https://github.com/a2ui-project/a2ui",
                 revision: "3ed9601862ecc78027e20ac80ad8b1b98a5d9079"),
        .package(url: "https://github.com/scinfu/SwiftSoup",
                 revision: "bba848db50462894e7fc0891d018dfecad4ef11e")
    ],
    targets: [
        .target(name: "HanlinLocalization", resources: [.process("Resources")]),
        .target(name: "HanlinMiniAppsUI", dependencies: [
            "HanlinLocalization",
            .product(name: "HanlinMiniAppCore", package: "HanlinPlatform"),
            .product(name: "HanlinPlatformContracts", package: "HanlinPlatform")
        ]),
        .target(name: "HanlinPresentationKit", dependencies: [
            .product(name: "HanlinPlatformContracts", package: "HanlinPlatform")
        ]),
        .target(name: "HanlinChatPresentation", dependencies: [
            .product(name: "HanlinPlatformContracts", package: "HanlinPlatform")
        ]),
        .target(name: "HanlinAgentActivityCore", dependencies: [
            "HanlinPresentationKit", "HanlinLocalization",
            .product(name: "HanlinPlatformContracts", package: "HanlinPlatform")
        ]),
        .target(name: "HanlinAgentActivityUI", dependencies: [
            "HanlinAgentActivityCore", "HanlinChatUI", "HanlinPresentationKit", "HanlinLocalization"
        ]),
        .target(name: "HanlinAgentTestingUI", dependencies: [
            "HanlinChatUI", "HanlinLocalization",
            .product(name: "HanlinAgentCore", package: "HanlinAgentSDK"),
            .product(name: "HanlinHostContracts", package: "HanlinAgentSDK"),
            .product(name: "HanlinPlatformContracts", package: "HanlinPlatform")
        ]),
        .target(name: "HanlinRichUI", dependencies: ["HanlinPresentationKit", "HanlinLocalization"],
                resources: [.copy("Resources/OpenUI")]),
        .target(name: "HanlinChatUI", dependencies: ["HanlinPresentationKit", "HanlinRichUI", "HanlinLocalization",
                .product(name: "HanlinPlatformContracts", package: "HanlinPlatform"),
                .product(name: "SwiftStreamingMarkdown", package: "hanlin-streaming-markdown",
                         condition: .when(platforms: [.iOS, .macCatalyst]))],
                resources: [
                    .copy("CodeFences/Resources/HanlinCodeFenceAssets.json"),
                    .copy("CodeFences/Resources/HanlinCodeFenceRenderer.js"),
                    .copy("CodeFences/Resources/HanlinCodeFenceRenderer.css"),
                    .copy("CodeFences/Resources/HanlinCodeFenceRenderer.js.LEGAL.txt"),
                    .copy("CodeFences/Resources/HanlinCodeFenceThirdPartyLicenses.txt")
                ]),
        .target(name: "HanlinA2UI", dependencies: [
            "HanlinPresentationKit", "HanlinLocalization",
            .product(name: "A2UISwiftCore", package: "a2ui"),
            .product(name: "A2UISwiftUI", package: "a2ui"),
            .product(name: "BasicCatalog", package: "a2ui"),
            .product(name: "BasicCatalogSwiftUI", package: "a2ui"),
            .product(name: "SwiftSoup", package: "SwiftSoup")
        ]),
        .testTarget(name: "HanlinAgentActivityCoreTests",
                    dependencies: ["HanlinAgentActivityCore", "HanlinPresentationKit"]),
        .testTarget(name: "HanlinLocalizationTests", dependencies: ["HanlinLocalization"]),
        .testTarget(name: "HanlinChatUITests", dependencies: [
            "HanlinChatUI", .product(name: "HanlinPlatformContracts", package: "HanlinPlatform")
        ]),
        .testTarget(name: "HanlinAgentTestingUITests", dependencies: [
            "HanlinAgentTestingUI",
            .product(name: "HanlinAgentCore", package: "HanlinAgentSDK"),
            .product(name: "HanlinHostContracts", package: "HanlinAgentSDK"),
            .product(name: "HanlinPlatformContracts", package: "HanlinPlatform")
        ]),
        .testTarget(name: "HanlinPresentationKitTests", dependencies: ["HanlinPresentationKit"]),
        .testTarget(name: "HanlinChatPresentationTests", dependencies: ["HanlinChatPresentation"])
    ],
    swiftLanguageModes: [.v6]
)
