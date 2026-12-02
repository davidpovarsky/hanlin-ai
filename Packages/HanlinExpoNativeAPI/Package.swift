// swift-tools-version: 6.2

import PackageDescription

let packageRoot = Context.packageDirectory

let package = Package(
    name: "HanlinExpoNativeAPI",
    platforms: [.iOS("27.0")],
    products: [
        .library(name: "HanlinExpoNativeAPI", targets: ["HanlinExpoNativeAPI"])
    ],
    dependencies: [
        .package(name: "HanlinExpoNativeCore", path: "Sources")
    ],
    targets: [
        .target(
            name: "HanlinExpoNativeAPI",
            dependencies: [.product(name: "HanlinExpoNativeCore", package: "HanlinExpoNativeCore")],
            path: "Sources/HanlinExpoNativeAPI",
            resources: [
                .process("Resources/metadata")
            ],
            linkerSettings: [
                .unsafeFlags([
                    "-F\(packageRoot)/../HanlinExpoRuntime/Artifacts/ModularFrameworks",
                    "-Xlinker", "-undefined",
                    "-Xlinker", "dynamic_lookup"
                ])
            ]
        )
    ],
    swiftLanguageModes: [.v6]
)
