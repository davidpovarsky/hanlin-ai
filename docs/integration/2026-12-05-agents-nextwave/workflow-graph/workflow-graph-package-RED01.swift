// swift-tools-version: 6.0
import PackageDescription
let package = Package(name: "WorkflowGraphOriginalContractAcceptance", platforms: [.macOS(.v26)], targets: [
    .target(name: "HanlinPlatformContracts", resources: [.process("Resources")]),
    .target(name: "HanlinHostContracts", dependencies: ["HanlinPlatformContracts"]),
    .target(name: "WorkflowGraphComponent", dependencies: ["HanlinHostContracts"]),
    .testTarget(name: "WorkflowGraphAcceptanceTests", dependencies: ["WorkflowGraphComponent", "HanlinHostContracts", "HanlinPlatformContracts"])
], swiftLanguageModes: [.v6])
