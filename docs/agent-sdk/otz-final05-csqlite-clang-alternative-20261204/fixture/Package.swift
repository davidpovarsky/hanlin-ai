// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "HanlinCSQLiteDynamicProof",
    platforms: [.macOS(.v26)],
    products: [
        .library(name: "HanlinCSQLiteDynamicProof", type: .dynamic, targets: ["HanlinCSQLiteDynamicProof"])
    ],
    dependencies: [.package(path: "../source/Packages/HanlinAgentSDK")],
    targets: [
        .target(name: "HanlinCSQLiteDynamicProof", dependencies: [
            .product(name: "HanlinPersistenceAdapters", package: "HanlinAgentSDK")
        ])
    ],
    swiftLanguageModes: [.v6]
)
