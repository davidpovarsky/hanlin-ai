// swift-tools-version: 6.2
import PackageDescription
let package = Package(name: "HanlinHostNativeUIProof", platforms: [.macOS(.v26), .iOS("27.0")],
 targets: [
  .target(name: "HanlinPlatformContracts", resources: [.process("Resources")]),
  .target(name: "HanlinHostContracts", dependencies: ["HanlinPlatformContracts"]),
  .testTarget(name: "HanlinHostContractsTests", dependencies: ["HanlinHostContracts", "HanlinPlatformContracts"])
 ], swiftLanguageModes: [.v6])
