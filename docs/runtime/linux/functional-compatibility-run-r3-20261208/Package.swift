// swift-tools-version: 6.2
import PackageDescription
let package = Package(
    name: "HanlinLinuxUpstreamPOC",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(name: "SwiptermKit", path: "/Users/m1/builds/hanlin-linux-native-0804-ff770f81/upstream-source")
    ],
    targets: [
        .executableTarget(name: "HanlinLinuxUpstreamPOC", dependencies: [
            .product(name: "SwiptermKit", package: "SwiptermKit"),
            .product(name: "SwiptermKernel", package: "SwiptermKit")
        ])
    ]
)
