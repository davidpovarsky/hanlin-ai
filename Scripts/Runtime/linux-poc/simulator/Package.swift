// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "HanlinLinuxSimulatorPOC",
    platforms: [.iOS("27.0")],
    dependencies: [
        .package(url: "https://github.com/swipt-automation/SwiptermKit.git",
                 revision: "3ddefa0506f162e45c7191497f959726c9530334")
    ],
    targets: [
        .testTarget(
            name: "SwiptermSimulatorTests",
            dependencies: [
                .product(name: "SwiptermKit", package: "SwiptermKit"),
                .product(name: "SwiptermKernel", package: "SwiptermKit")
            ],
            exclude: ["Resources/README.md"],
            resources: [.copy("Resources/alpine-minirootfs-3.25.0-aarch64.tar.gz")]
        )
    ]
)
