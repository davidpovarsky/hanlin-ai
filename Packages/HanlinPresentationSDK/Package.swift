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
        .library(name: "HanlinComponentKit", targets: ["HanlinComponentKit"]),
        .library(name: "HanlinChatUI", targets: ["HanlinChatUI"]),
        .library(name: "HanlinAgentTestingUI", targets: ["HanlinAgentTestingUI"]),
        .library(name: "HanlinChatPresentation", targets: ["HanlinChatPresentation"]),
        .library(name: "HanlinA2UI", targets: ["HanlinA2UI"]),
        .library(name: "HanlinA2UIAgentPresentation", targets: ["HanlinA2UIAgentPresentation"]),
        .library(name: "HanlinMiniAppsUI", targets: ["HanlinMiniAppsUI"])
    ],
    dependencies: [
        .package(path: "../HanlinPlatform"),
        .package(path: "../HanlinAgentSDK"),
        .package(url: "https://github.com/davidpovarsky/hanlin-streaming-markdown",
                 revision: "104aebfa14f30c6e516fff446e39d4e9d5ebd04b"),
        .package(url: "https://github.com/swiftlang/swift-markdown.git", exact: "0.7.3"),
        .package(url: "https://github.com/a2ui-project/a2ui",
                 revision: "3ed9601862ecc78027e20ac80ad8b1b98a5d9079"),
        .package(url: "https://github.com/scinfu/SwiftSoup",
                 revision: "bba848db50462894e7fc0891d018dfecad4ef11e"),
        .package(url: "https://github.com/e-suiss/uim-swift",
                 revision: "c43082ca764fae39e3b4ebae644d93aa23a5070b"),
        .package(url: "https://github.com/phosphor-icons/swift", exact: "2.1.0"),
        .package(url: "https://github.com/spacenation/swiftui-sliders",
                 revision: "0e7b1b664f4ec2de0e2cb530d3601f19dd6dd688"),
        .package(url: "https://github.com/visfitness/reorderable",
                 revision: "b24bb0285de065df1e46bf288eba770202e79482")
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
        .target(name: "HanlinChatPresentation"),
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
        .target(name: "HanlinRichUI", dependencies: [
            "HanlinPresentationKit", "HanlinLocalization",
            .product(name: "Sliders", package: "swiftui-sliders"),
            .product(name: "Reorderable", package: "reorderable",
                     condition: .when(platforms: [.iOS, .macCatalyst]))
        ],
                resources: [.copy("Resources/OpenUI")]),
        .target(name: "HanlinComponentKit", dependencies: [
            "HanlinPresentationKit", "HanlinRichUI",
            .product(name: "EsuissUI", package: "uim-swift",
                     condition: .when(platforms: [.iOS, .macCatalyst]))
        ], resources: [.copy("Resources/ThirdParty")]),
        .target(name: "HanlinChatUI", dependencies: ["HanlinPresentationKit", "HanlinRichUI", "HanlinLocalization",
                .product(name: "HanlinPlatformContracts", package: "HanlinPlatform"),
                .product(name: "SwiftStreamingMarkdown", package: "hanlin-streaming-markdown",
                         condition: .when(platforms: [.iOS, .macCatalyst])),
                .product(name: "Markdown", package: "swift-markdown", condition: .when(platforms: [.iOS, .macCatalyst]))],
                resources: [
                    .copy("CodeFences/Resources/HanlinCodeFenceAssets.json"),
                    .copy("CodeFences/Resources/HanlinCodeFenceRenderer.js"),
                    .copy("CodeFences/Resources/HanlinCodeFenceRenderer.css"),
                    .copy("CodeFences/Resources/HanlinCodeFenceRenderer.js.LEGAL.txt"),
                    .copy("CodeFences/Resources/HanlinCodeFenceThirdPartyLicenses.txt")
                ]),
        .target(name: "HanlinA2UI", dependencies: [
            "HanlinPresentationKit", "HanlinLocalization", "HanlinRichUI", "HanlinChatUI",
            .product(name: "A2UISwiftCore", package: "a2ui"),
            .product(name: "A2UISwiftUI", package: "a2ui"),
            .product(name: "BasicCatalog", package: "a2ui"),
            .product(name: "BasicCatalogSwiftUI", package: "a2ui"),
            .product(name: "SwiftSoup", package: "SwiftSoup")
        ]),
        .target(name: "HanlinA2UIAgentPresentation", dependencies: [
            "HanlinA2UI",
            .product(name: "A2UISwiftCore", package: "a2ui"),
            .product(name: "HanlinAgentCore", package: "HanlinAgentSDK"),
            .product(name: "HanlinHostContracts", package: "HanlinAgentSDK"),
            .product(name: "HanlinPlatformContracts", package: "HanlinPlatform")
        ]),
        .testTarget(name: "HanlinAgentActivityCoreTests",
                    dependencies: ["HanlinAgentActivityCore", "HanlinPresentationKit"]),
        .testTarget(name: "HanlinLocalizationTests", dependencies: ["HanlinLocalization"]),
        .testTarget(name: "HanlinChatUITests", dependencies: ["HanlinChatUI"]),
        .testTarget(name: "HanlinComponentKitTests",
                    dependencies: ["HanlinComponentKit", "HanlinRichUI", "HanlinPresentationKit"]),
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
