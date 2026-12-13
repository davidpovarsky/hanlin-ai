// swift-tools-version: 6.2
import PackageDescription

#if os(macOS)
// Xcode must link a buildable C module when it creates dynamic product variants.
// The module map and header still expose the platform's original SQLite library.
let cSQLiteTarget: Target = .target(
    name: "CSQLite",
    sources: ["shim.c"],
    publicHeadersPath: ".",
    linkerSettings: [.linkedLibrary("sqlite3")]
)
#else
// Preserve the original pkg-config integration on Linux and other build hosts.
let cSQLiteTarget: Target = .systemLibrary(name: "CSQLite", pkgConfig: "sqlite3")
#endif

let package = Package(
    name: "HanlinAgentSDK",
    platforms: [.iOS("27.0"), .macOS(.v26)],
    products: [
        .library(name: "HanlinHostContracts", targets: ["HanlinHostContracts"]),
        .library(name: "HanlinAgentCore", targets: ["HanlinAgentCore"]),
        .library(name: "HanlinPersistenceAdapters", targets: ["HanlinPersistenceAdapters"]),
        .executable(name: "HanlinFixtureHost", targets: ["HanlinFixtureHost"]),
        .executable(name: "HanlinSharedStoreProcessProof", targets: ["HanlinSharedStoreProcessProof"])
    ],
    dependencies: [
        .package(path: "../HanlinPlatform"),
        .package(url: "https://github.com/davidpovarsky/swift-ai-sdk.git", revision: "abf0921c6e89e6521cc2b510ff11016b45a0ef08")
    ],
    targets: [
        // Original pinned Swift-JSON sources, with a unique schema module in the A2UI app graph.
        // See Vendor/Swift-JSON/PROVENANCE.json for byte identity and the resource-name adaptation.
        .target(name: "JSON", path: "Vendor/Swift-JSON/Sources/JSON"),
        .target(name: "JSONRegexRuntime", dependencies: ["JSON"], path: "Vendor/Swift-JSON/Sources/JSONRegexRuntime"),
        .target(name: "HanlinExactJSONSchema", dependencies: ["JSON", "JSONRegexRuntime"],
                path: "Vendor/Swift-JSON/Sources/JSONSchema", resources: [.copy("Resources/Draft2020-12")]),
        .target(name: "HanlinHostContracts", dependencies: [.product(name: "HanlinPlatformContracts", package: "HanlinPlatform")]),
        .target(name: "HanlinAgentCore", dependencies: [
            "HanlinHostContracts",
            .product(name: "HanlinChatCore", package: "HanlinPlatform"),
            .product(name: "AISDKProvider", package: "swift-ai-sdk"),
            .product(name: "SwiftAISDK", package: "swift-ai-sdk"),
            "JSON",
            "HanlinExactJSONSchema"
        ]),
        cSQLiteTarget,
        .target(name: "HanlinPersistenceAdapters", dependencies: ["HanlinHostContracts", "CSQLite"]),
        .target(name: "HanlinSDKTestFixtures", dependencies: ["HanlinHostContracts"], path: "Tests/Fixtures"),
        .executableTarget(name: "HanlinFixtureHost", dependencies: ["HanlinAgentCore", "HanlinPersistenceAdapters", "HanlinSDKTestFixtures"], path: "Examples/FixtureHost"),
        .executableTarget(name: "HanlinSDKPortableProof", dependencies: ["HanlinAgentCore", "HanlinPersistenceAdapters", "HanlinSDKTestFixtures"], path: "Tests/PortableProof"),
        .executableTarget(name: "HanlinSharedStoreProcessProof", dependencies: ["HanlinHostContracts", "HanlinPersistenceAdapters", .product(name: "HanlinPlatformContracts", package: "HanlinPlatform")], path: "Tests/SharedStoreProcessProof"),
        .testTarget(name: "HanlinHostContractsTests", dependencies: ["HanlinHostContracts"]),
        .testTarget(name: "HanlinHostConcurrencyTests", dependencies: ["HanlinHostContracts", .product(name: "HanlinPlatformContracts", package: "HanlinPlatform")],
                    swiftSettings: [.enableUpcomingFeature("NonisolatedNonsendingByDefault")]),
        .testTarget(name: "HanlinAgentCoreTests", dependencies: ["HanlinAgentCore", "HanlinPersistenceAdapters", "HanlinSDKTestFixtures", .product(name: "AISDKProvider", package: "swift-ai-sdk")]),
        .testTarget(name: "HanlinPersistenceAdaptersTests", dependencies: ["HanlinPersistenceAdapters", "HanlinHostContracts", "CSQLite", .product(name: "HanlinPlatformContracts", package: "HanlinPlatform")])
    ],
    swiftLanguageModes: [.v6]
)
