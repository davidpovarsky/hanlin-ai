// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "HanlinNativeScriptRuntime",
    platforms: [.iOS("27.0")],
    products: [
        .library(
            name: "HanlinNativeScriptRuntime",
            targets: ["HanlinNativeScriptRuntime"]
        )
    ],
    dependencies: [
        .package(name: "HanlinPlatform", path: "../HanlinPlatform"),
        .package(name: "HanlinNativeScriptCoreSupport", path: "Sources/HanlinNativeScriptCoreSupport"),
        // Keep the original exact constraint visible to unified SDK generation.
        .package(
            url: "https://github.com/NativeScript/ios-spm.git",
            exact: "9.1.1"
        )
    ],
    targets: [
        .target(
            name: "HanlinNativeScriptRuntime",
            dependencies: [
                .product(name: "HanlinNativeScriptCoreSupport", package: "HanlinNativeScriptCoreSupport"),
                .product(name: "HanlinPlatformContracts", package: "HanlinPlatform")
            ],
            path: "Sources/HanlinNativeScriptRuntime",
            resources: [
                .copy("Resources/NativeScriptSharedRuntime")
            ]
        ),
    ],
    swiftLanguageModes: [.v6]
)
