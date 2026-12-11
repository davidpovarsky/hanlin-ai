// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "SwiptermKit",
    platforms: [.iOS(.v15), .macOS(.v14)],
    products: [
        .library(name: "SwiptermKit", targets: ["SwiptermKit"]),
        .library(name: "SwiptermKernel", targets: ["SwiptermKernel"]),
    ],
    targets: [
        .binaryTarget(
            name: "LibSwipterm",
            url: "https://github.com/swipt-automation/SwiptermKit/releases/download/binary.b5c4478e10b3/LibSwipterm.xcframework.zip",
            checksum: "696058db22d4052f45a321d1fd4cdb937f4539b414ef519f2e9b09d4167a61e8"
        ),
        .binaryTarget(
            name: "LibSwiptermKernel",
            url: "https://github.com/swipt-automation/SwiptermKit/releases/download/binary.b5c4478e10b3/LibSwiptermKernel.xcframework.zip",
            checksum: "b257c5e38fc9f3b4650fcdaede7ef918ab527837d01e2dd4d1153e166cec104b"
        ),
        .target(
            name: "CSwiptermKit",
            dependencies: ["LibSwipterm"],
            path: "VMM/include/CSwiptermKit",
            publicHeadersPath: ".",
            linkerSettings: [
                .linkedLibrary("archive"),
                .linkedLibrary("z"),
            ]
        ),
        .target(
            name: "SwiptermKit",
            dependencies: ["CSwiptermKit", "LibSwipterm"]
        ),
        .target(
            name: "SwiptermKernel",
            dependencies: ["SwiptermKit", "LibSwiptermKernel"]
        ),
    ]
)
