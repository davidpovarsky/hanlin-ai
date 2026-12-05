// swift-tools-version: 6.0
import PackageDescription
let package = Package(name: "OriginalStudioNativeValues", platforms: [.macOS(.v14)],
  products: [.library(name: "HanlinMiniApps", targets: ["HanlinMiniApps"])],
  targets: [.target(name: "HanlinMiniApps"),
            .testTarget(name: "HanlinMiniAppsTests", dependencies: ["HanlinMiniApps"])])
