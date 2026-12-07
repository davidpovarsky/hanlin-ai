// swift-tools-version: 6.2
import PackageDescription
// Focused native test adapter: original complete source target and unchanged
// target resource declaration; no substitute types or implementation stubs.
let package = Package(
    name: "HanlinShortcutJSONBoundsQualification",
    defaultLocalization: "en",
    platforms: [.macOS(.v26)],
    products: [.library(name: "HanlinPlatformContracts", targets: ["HanlinPlatformContracts"])],
    targets: [
        .target(name: "HanlinPlatformContracts", resources: [.process("Resources")]),
        .testTarget(name: "HanlinPlatformContractsTests",
                    dependencies: ["HanlinPlatformContracts"])
    ],
    swiftLanguageModes: [.v6]
)
