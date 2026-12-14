// swift-tools-version: 6.2
import PackageDescription
let package = Package(
    name: "HanlinLinuxUpstreamPOC",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(url: "https://github.com/swipt-automation/SwiptermKit.git",
                 revision: "9b6bfa2dd81067757c0c2b771ced948a5cda1ec6")
    ],
    targets: [
        .executableTarget(name: "HanlinLinuxUpstreamPOC", dependencies: [
            .product(name: "SwiptermKit", package: "SwiptermKit"),
            .product(name: "SwiptermKernel", package: "SwiptermKit")
        ])
    ]
)
