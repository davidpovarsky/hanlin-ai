// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "HanlinNodeBridge",
    platforms: [.iOS("27.0"), .macOS(.v26)],
    products: [
        .library(
            name: "HanlinNodeBridge",
            type: .dynamic,
            targets: ["HanlinNodeBridge"]
        )
    ],
    dependencies: [
        .package(name: "HanlinNodeMobileBinary", path: "../../../../../Vendor/NodeMobile")
    ],
    targets: [
        .target(
            name: "HanlinNodeBridge",
            dependencies: [.product(name: "NodeMobile", package: "HanlinNodeMobileBinary")],
            path: ".",
            exclude: ["NodeRuntimeBridge.swift", "Package.swift"],
            publicHeadersPath: ".",
            linkerSettings: [.linkedFramework("Foundation")]
        )
    ],
    swiftLanguageModes: [.v6],
    cLanguageStandard: .gnu11,
    cxxLanguageStandard: .gnucxx20
)
