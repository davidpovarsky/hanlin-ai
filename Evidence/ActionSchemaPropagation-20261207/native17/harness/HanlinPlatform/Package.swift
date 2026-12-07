// swift-tools-version: 6.2
// Private focused projection of the original HanlinPlatform target graph.
// Original source, test, resources, package identity and Swift mode are retained.
import PackageDescription

let package = Package(
    name: "HanlinPlatform",
    platforms: [.macOS(.v26), .iOS("27.0")],
    products: [
        .library(name: "HanlinPlatformContracts", targets: ["HanlinPlatformContracts"]),
        .library(name: "HanlinMiniAppCore", targets: ["HanlinMiniAppCore"]),
        .library(name: "HanlinScriptContracts", targets: ["HanlinScriptContracts"]),
        .library(name: "HanlinScriptStore", targets: ["HanlinScriptStore"])
    ],
    targets: [
        .target(name: "HanlinPlatformContracts", resources: [.process("Resources")],
            swiftSettings: [.unsafeFlags(["-application-extension"], .when(platforms: [.iOS]))],
            linkerSettings: [.unsafeFlags(["-Xlinker", "-application_extension"], .when(platforms: [.iOS]))]),
        .target(name: "HanlinMiniAppCore", dependencies: ["HanlinPlatformContracts"]),
        .target(name: "HanlinScriptContracts", dependencies: ["HanlinPlatformContracts"],
            resources: [.process("Resources")]),
        .target(name: "HanlinScriptStore",
            dependencies: ["HanlinPlatformContracts", "HanlinScriptContracts", "HanlinMiniAppCore"]),
        .testTarget(name: "HanlinScriptStoreTests", dependencies: ["HanlinScriptStore", "HanlinMiniAppCore"])
    ],
    swiftLanguageModes: [.v6]
)
