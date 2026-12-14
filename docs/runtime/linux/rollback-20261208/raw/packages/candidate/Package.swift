// swift-tools-version: 6.2
import PackageDescription
let package = Package(
    name: "HanlinLinuxUpstreamPOC",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(url: "https://github.com/swipt-automation/SwiptermKit.git",
                 revision: "12384d711b95fce50da5ec43acba78e3be45c0b6")
    ],
    targets: [
        .executableTarget(name: "HanlinLinuxUpstreamPOC", dependencies: [
            .product(name: "SwiptermKit", package: "SwiptermKit"),
            .product(name: "SwiptermKernel", package: "SwiptermKit")
        ])
    ]
)
