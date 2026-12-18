// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "HanlinTextStudioMiniApp",
    defaultLocalization: "en",
    platforms: [.iOS("27.0"), .macOS(.v26)],
    products: [
        .library(name: "HanlinTextStudioMiniApp", targets: ["HanlinTextStudioMiniApp"])
    ],
    dependencies: [
        .package(path: "../HanlinPlatform")
    ],
    targets: [
        .target(
            name: "HanlinTextStudioMiniApp",
            dependencies: [
                .product(name: "HanlinPlatformContracts", package: "HanlinPlatform"),
                .product(name: "HanlinMiniAppCore", package: "HanlinPlatform")
            ],
            resources: [.process("Resources")]
        ),
        .testTarget(
            name: "HanlinTextStudioMiniAppTests",
            dependencies: ["HanlinTextStudioMiniApp"]
        )
    ],
    swiftLanguageModes: [.v6]
)
