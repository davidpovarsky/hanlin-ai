// swift-tools-version: 6.2
import PackageDescription
let package = Package(name: "HanlinNotificationOriginalTargetVerification", platforms: [.macOS(.v26)], dependencies: [.package(name: "HanlinPlatform", path: "source/Packages/HanlinPlatform")], targets: [.target(name: "HanlinNotificationExtension", dependencies: [.product(name: "HanlinExtensionContracts", package: "HanlinPlatform"), .product(name: "HanlinScriptExtensions", package: "HanlinPlatform")])], swiftLanguageModes: [.v6])
