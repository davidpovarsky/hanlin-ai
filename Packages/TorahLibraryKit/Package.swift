// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "TorahLibraryKit",
    platforms: [
        .macOS(.v26),
        .iOS("27.0")
    ],
    products: [
        .library(
            name: "TorahLibraryKit",
            targets: ["TorahLibraryKit"]
        )
    ],
    dependencies: [
        // The full Otzaria library stores its lines as zstd frames.
        // The same version is used by Maayanot's own reader.
        .package(url: "https://github.com/facebook/zstd.git", exact: "1.6.0")
    ],
    targets: [
        .target(
            name: "TorahLibraryKit",
            dependencies: [.product(name: "libzstd", package: "zstd")],
            path: "Sources/TorahLibraryKit"
        ),
        .testTarget(
            name: "TorahLibraryKitTests",
            dependencies: ["TorahLibraryKit", .product(name: "libzstd", package: "zstd")],
            path: "Tests/TorahLibraryKitTests"
        )
    ]
)
