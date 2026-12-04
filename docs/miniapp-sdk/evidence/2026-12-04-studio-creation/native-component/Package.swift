// swift-tools-version: 6.0
import PackageDescription
let package = Package(name: "HanlinCreationContractAcceptance", platforms: [.macOS(.v13)], products: [.library(name: "HanlinProductSplit", targets: ["HanlinProductSplit"])], targets: [.target(name: "HanlinProductSplit"), .testTarget(name: "RegisteredIntegrationTests", dependencies: ["HanlinProductSplit"])])
