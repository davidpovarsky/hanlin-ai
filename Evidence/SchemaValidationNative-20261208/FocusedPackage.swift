// swift-tools-version: 6.2
// Nonshipping focused native gate. Target declarations, resources, names, and Swift mode
// are copied from the original HanlinAgentSDK package at 35ebb1519fa9725f8309d0f1187827710654fd07.
// Unrelated products/dependencies are omitted only from this qualification fixture.
import PackageDescription

let package = Package(
    name: "HanlinAgentSDK",
    platforms: [.iOS("27.0"), .macOS(.v26)],
    products: [
        .library(name: "HanlinSchemaValidation", targets: ["HanlinSchemaValidation"])
    ],
    dependencies: [],
    targets: [
        .target(name: "JSON", path: "Vendor/Swift-JSON/Sources/JSON"),
        .target(name: "JSONRegexRuntime", dependencies: ["JSON"], path: "Vendor/Swift-JSON/Sources/JSONRegexRuntime"),
        .target(name: "HanlinExactJSONSchema", dependencies: ["JSON", "JSONRegexRuntime"],
                path: "Vendor/Swift-JSON/Sources/JSONSchema", resources: [.copy("Resources/Draft2020-12")]),
        .target(name: "HanlinSchemaValidation", dependencies: ["JSON", "HanlinExactJSONSchema"]),
        .testTarget(name: "HanlinSchemaValidationTests", dependencies: ["HanlinSchemaValidation"])
    ],
    swiftLanguageModes: [.v6]
)
