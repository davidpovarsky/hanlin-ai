// swift-tools-version: 6.0
import PackageDescription
let package = Package(name: "HanlinMiniAppsVisualComponent", platforms: [.macOS(.v14)], targets: [.target(name: "HanlinMiniAppsVisualComponent"), .testTarget(name: "HanlinMiniAppsVisualComponentTests", dependencies: ["HanlinMiniAppsVisualComponent"])])
