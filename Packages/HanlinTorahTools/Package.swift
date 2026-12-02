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
                             revision: "968893c1eb902b7a78e227cb6df9aa26980f96f2")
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
