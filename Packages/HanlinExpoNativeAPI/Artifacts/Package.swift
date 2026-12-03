// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "HanlinExpoLibffi",
    platforms: [.iOS("27.0")],
    products: [
        .library(name: "HanlinExpoLibffi", targets: ["Libffi"])
    ],
    targets: [
        .binaryTarget(name: "Libffi", path: "Libffi.xcframework")
    ]
)
