// swift-tools-version: 6.2
import Foundation
import PackageDescription

let kitDependency: Package.Dependency
let kitIdentity: String
if let local = ProcessInfo.processInfo.environment["TORAH_INSPECTOR_KIT_PATH"], !local.isEmpty {
    kitDependency = .package(path: local)
    kitIdentity = URL(fileURLWithPath: local).lastPathComponent
} else {
    kitDependency = .package(url: "https://github.com/davidpovarsky/TorahInspectorKit.git",
                             revision: "fc4b0aca347e6ad9f9172231b3f06d0fba184fea")
    kitIdentity = "TorahInspectorKit"
}

let package = Package(
    name: "HanlinTorahTools",
    platforms: [.iOS("27.0"), .macOS(.v26)],
    products: [.library(name: "HanlinTorahTools", targets: ["HanlinTorahTools"])],
    dependencies: [
        .package(path: "../HanlinAgentSDK"),
        .package(path: "../HanlinPlatform"),
        kitDependency
    ],
    targets: [
        .target(name: "HanlinTorahTools", dependencies: [
            .product(name: "HanlinAgentCore", package: "HanlinAgentSDK"),
            .product(name: "HanlinHostContracts", package: "HanlinAgentSDK"),
            .product(name: "HanlinPlatformContracts", package: "HanlinPlatform"),
            .product(name: "TorahInspectorCore", package: kitIdentity)
        ]),
        .testTarget(name: "HanlinTorahToolsTests", dependencies: [
            "HanlinTorahTools",
            .product(name: "HanlinAgentCore", package: "HanlinAgentSDK"),
            .product(name: "HanlinHostContracts", package: "HanlinAgentSDK"),
            .product(name: "HanlinPlatformContracts", package: "HanlinPlatform"),
            .product(name: "TorahInspectorCore", package: kitIdentity)
        ])
    ],
    swiftLanguageModes: [.v6]
)
