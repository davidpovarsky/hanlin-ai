// swift-tools-version: 6.2
import PackageDescription
let package = Package(
    name: "HanlinLinuxUpstreamPOC",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(url: "https://github.com/swipt-automation/SwiptermKit.git",
                 revision: "3ddefa0506f162e45c7191497f959726c9530334")
    ],
    targets: [
        .executableTarget(name: "HanlinLinuxUpstreamPOC", dependencies: [
            .product(name: "SwiptermKit", package: "SwiptermKit"),
            .product(name: "SwiptermKernel", package: "SwiptermKit")
        ])
    ]
)
