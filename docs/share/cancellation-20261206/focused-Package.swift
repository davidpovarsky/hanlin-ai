// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "HanlinShareCancellationFocused",
    platforms: [.macOS(.v26), .iOS("27.0")],
    targets: [
        .target(
            name: "HanlinPlatformContracts",
            resources: [
                .process("Resources")
            ],
            swiftSettings: [.unsafeFlags(["-application-extension"], .when(platforms: [.iOS]))],
            linkerSettings: [.unsafeFlags(["-Xlinker", "-application_extension"], .when(platforms: [.iOS]))]
        ),
        .target(
            name: "HanlinMiniAppCore",
            dependencies: ["HanlinPlatformContracts"]
        ),
        .target(
            name: "HanlinScriptContracts",
            dependencies: ["HanlinPlatformContracts"],
            resources: [.process("Resources")]
        ),
        .target(
            name: "HanlinScriptStore",
            dependencies: [
                "HanlinPlatformContracts",
                "HanlinScriptContracts",
                "HanlinMiniAppCore"
            ]
        ),
        .testTarget(
            name: "HanlinScriptStoreTests",
            dependencies: ["HanlinScriptStore", "HanlinMiniAppCore"]
        )
    ],
    swiftLanguageModes: [.v6]
)
