// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "HanlinAppExtensionsSDK",
    platforms: [.iOS("27.0"), .macOS(.v26)],
    products: [
        .library(name: "HanlinShareExtensionUI", targets: ["HanlinShareExtensionUI"]),
        .library(name: "HanlinMiniAppShareUI", targets: ["HanlinMiniAppShareUI"]),
        .library(name: "HanlinNotificationExtension", targets: ["HanlinNotificationExtension"]),
        .library(name: "HanlinTranslationUI", targets: ["HanlinTranslationUI"]),
        .library(name: "HanlinKeyboardUI", targets: ["HanlinKeyboardUI"]),
        .library(name: "HanlinNotificationContentUI", targets: ["HanlinNotificationContentUI"]),
        .library(name: "HanlinCameraCaptureUI", targets: ["HanlinCameraCaptureUI"])
    ],
    dependencies: [
        .package(path: "../HanlinAgentSDK"),
        .package(path: "../HanlinPlatform"),
        .package(path: "../HanlinPresentationSDK"),
        .package(path: "../HanlinExpoRuntime")
    ],
    targets: [
        .testTarget(name: "HanlinNotificationExtensionTests", dependencies: ["HanlinNotificationExtension"]),
        .testTarget(name: "HanlinMiniAppShareUITests", dependencies: [
            "HanlinMiniAppShareUI",
            "HanlinShareExtensionUI",
            .product(name: "HanlinScriptStore", package: "HanlinPlatform"),
            .product(name: "HanlinScriptExtensions", package: "HanlinPlatform"),
            .product(name: "HanlinScriptContracts", package: "HanlinPlatform"),
            .product(name: "HanlinPlatformContracts", package: "HanlinPlatform"),
            .product(name: "HanlinRichUI", package: "HanlinPresentationSDK"),
            .product(name: "HanlinPresentationKit", package: "HanlinPresentationSDK")
        ], exclude: ["SystemFixtures"]),
        .target(name: "HanlinCameraCaptureUI"),
        .target(name: "HanlinShareExtensionUI", dependencies: [
            .product(name: "HanlinExtensionContracts", package: "HanlinPlatform"),
            .product(name: "HanlinScriptStore", package: "HanlinPlatform"),
            .product(name: "HanlinLocalization", package: "HanlinPresentationSDK")
        ]),
        .target(name: "HanlinMiniAppShareUI", dependencies: [
            "HanlinShareExtensionUI",
            "HanlinTranslationUI",
            .product(name: "HanlinExtensionContracts", package: "HanlinPlatform"),
            .product(name: "HanlinScriptStore", package: "HanlinPlatform"),
            .product(name: "HanlinScriptExtensions", package: "HanlinPlatform"),
            .product(name: "HanlinPlatformContracts", package: "HanlinPlatform"),
            .product(name: "HanlinLocalization", package: "HanlinPresentationSDK"),
            .product(name: "HanlinRichUI", package: "HanlinPresentationSDK"),
            .product(name: "HanlinPresentationKit", package: "HanlinPresentationSDK")
        ]),
        .target(name: "HanlinNotificationExtension", dependencies: [
            .product(name: "HanlinExtensionContracts", package: "HanlinPlatform"),
            .product(name: "HanlinScriptExtensions", package: "HanlinPlatform")
        ]),
        .target(name: "HanlinKeyboardUI", dependencies: [
            "HanlinTranslationUI",
            .product(name: "HanlinScriptExtensions", package: "HanlinPlatform"),
            .product(name: "HanlinScriptContracts", package: "HanlinPlatform"),
            .product(name: "HanlinPlatformContracts", package: "HanlinPlatform"),
            .product(name: "HanlinExtensionContracts", package: "HanlinPlatform")
        ]),
        .target(name: "HanlinNotificationContentUI", dependencies: [
            "HanlinTranslationUI",
            .product(name: "HanlinScriptExtensions", package: "HanlinPlatform"),
            .product(name: "HanlinScriptContracts", package: "HanlinPlatform"),
            .product(name: "HanlinPlatformContracts", package: "HanlinPlatform"),
            .product(name: "HanlinExtensionContracts", package: "HanlinPlatform")
        ]),
        .target(name: "HanlinTranslationUI", dependencies: [
            .product(name: "HanlinSchemaValidation", package: "HanlinAgentSDK"),
            .product(name: "HanlinExpoWidgetNative", package: "HanlinExpoRuntime"),
            .product(name: "HanlinScriptContracts", package: "HanlinPlatform"),
            .product(name: "HanlinExtensionContracts", package: "HanlinPlatform"),
            .product(name: "HanlinPlatformContracts", package: "HanlinPlatform"),
            .product(name: "HanlinScriptExtensions", package: "HanlinPlatform"),
            .product(name: "HanlinScriptUI", package: "HanlinPlatform"),
            .product(name: "HanlinChatCore", package: "HanlinPlatform"),
            .product(name: "HanlinChatUI", package: "HanlinPresentationSDK"),
            .product(name: "HanlinPresentationKit", package: "HanlinPresentationSDK"),
            .product(name: "HanlinLocalization", package: "HanlinPresentationSDK")
        ])
    ],
    swiftLanguageModes: [.v6]
)
