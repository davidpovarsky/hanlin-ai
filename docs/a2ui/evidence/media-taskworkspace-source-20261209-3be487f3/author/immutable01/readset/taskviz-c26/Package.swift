// swift-tools-version: 6.1
import PackageDescription

let package = Package(
    name: "TaskVisualizationKit",
    defaultLocalization: "en",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "TaskVisualizationKit", targets: ["TaskVisualizationKit"])],
    dependencies: [
        .package(url: "https://github.com/davidpovarsky/SwiftFlow.git", revision: "b8d018fbe8a7e154bbdc4aaab0dbacfae97ec280"),
        .package(url: "https://github.com/NerdSnipe-Inc/AdvancedKanban.git", revision: "17c093670ca6198c9b86ed22cf9c7b0d5f527df9"),
        .package(url: "https://github.com/ianleon/ForceGraph.git", revision: "55354c76d179a3ebbe58199544442d5f5f10765c")
    ],
    targets: [
        .target(name: "TaskVisualizationKit", dependencies: [
            .product(name: "SwiftFlow", package: "SwiftFlow"),
            .product(name: "AdvancedKanban", package: "AdvancedKanban"),
            .product(name: "ForceGraph", package: "ForceGraph")
        ], resources: [.process("Resources")]),
        .testTarget(name: "TaskVisualizationKitTests", dependencies: ["TaskVisualizationKit"])
    ]
)
