// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "HanlinLinuxSimulatorPOC",
    platforms: [.iOS("27.0")],
    dependencies: [
        .package(url: "https://github.com/swipt-automation/SwiptermKit.git",
                 revision: "12384d711b95fce50da5ec43acba78e3be45c0b6")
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
