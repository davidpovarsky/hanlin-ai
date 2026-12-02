// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "HanlinNodeMobileBinary",
    platforms: [.iOS("27.0"), .macOS(.v26)],
    products: [
        .library(name: "NodeMobile", targets: ["NodeMobile"])
    ],
    targets: [
        .binaryTarget(name: "NodeMobile", path: "NodeMobile.xcframework")
    ]
)
