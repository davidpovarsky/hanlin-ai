// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "HanlinLinuxCoexistencePOC",
    platforms: [.iOS("27.0")],
    dependencies: [
        .package(url: "https://github.com/swipt-automation/SwiptermKit.git",
                 revision: "9b6bfa2dd81067757c0c2b771ced948a5cda1ec6"),
        .package(name: "HanlinNodeBridge", path: "Original/AI_HLY/Downstream/RuntimeCore/Node")
    ],
    targets: [
        .testTarget(
            name: "CoexistenceTests",
            dependencies: [
                .product(name: "SwiptermKit", package: "SwiptermKit"),
                .product(name: "SwiptermKernel", package: "SwiptermKit"),
                .product(name: "HanlinNodeBridge", package: "HanlinNodeBridge")
            ],
            resources: [
                .copy("Resources/alpine-minirootfs-3.25.0-aarch64.tar.gz"),
                .copy("Resources/host"),
                .copy("Resources/input-provenance.json")
            ]
        )
    ],
    swiftLanguageModes: [.v6]
)
