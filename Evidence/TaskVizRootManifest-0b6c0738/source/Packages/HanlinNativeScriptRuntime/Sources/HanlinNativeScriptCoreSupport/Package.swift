// swift-tools-version: 6.2

import PackageDescription

// Retain the original Objective-C/C++ bridge in its own dynamic image.
// Preserve original exception/unwind behavior while separating this bridge's
// personality users. The affected native TSan link remains the acceptance gate.
let package = Package(
    name: "HanlinNativeScriptCoreSupport",
    platforms: [.iOS("27.0")],
    products: [
        .library(
            name: "HanlinNativeScriptCoreSupport",
            type: .dynamic,
            targets: ["HanlinNativeScriptCoreSupport"]
        )
    ],
    dependencies: [
        .package(url: "https://github.com/NativeScript/ios-spm.git", exact: "9.1.1")
    ],
    targets: [
        .target(
            name: "HanlinNativeScriptCoreSupport",
            dependencies: [
                .product(name: "NativeScript", package: "ios-spm"),
                "TNSWidgets",
                "NSCWinterTC",
            ],
            path: ".",
            publicHeadersPath: "include",
            linkerSettings: [.linkedFramework("UIKit")]
        ),
        // The original preparation and SDK installer still own these locations.
        .binaryTarget(name: "TNSWidgets", path: "../../Artifacts/TNSWidgets.xcframework"),
        .binaryTarget(name: "NSCWinterTC", path: "../../Artifacts/NSCWinterTC.xcframework"),
    ],
    swiftLanguageModes: [.v6],
    cLanguageStandard: .gnu11,
    cxxLanguageStandard: .gnucxx20
)
