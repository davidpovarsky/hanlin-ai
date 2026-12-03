// swift-tools-version: 6.2

import PackageDescription

let packageRoot = Context.packageDirectory

let package = Package(
    name: "HanlinExpoNativeCore",
    platforms: [.iOS("27.0")],
    products: [
        .library(
            name: "HanlinExpoNativeCore",
            type: .dynamic,
            targets: ["HanlinExpoNativeAPICore", "HanlinExpoWorklets"]
        )
    ],
    dependencies: [
        .package(name: "HanlinExpoLibffi", path: "../Artifacts")
    ],
    targets: [
        .target(
            name: "HanlinExpoWorklets",
            dependencies: [],
            path: "HanlinExpoWorklets",
            publicHeadersPath: "include",
            cxxSettings: [
                .unsafeFlags([
                    "-std=gnu++20",
                    "-fobjc-arc",
                    "-DFOLLY_NO_CONFIG",
                    "-DFOLLY_MOBILE=1",
                    "-DFOLLY_USE_LIBCPP=1",
                    "-DREACT_NATIVE_PRODUCTION=1",
                    "-DRN_DEBUG_STRING_CONVERTIBLE=0",
                    "-DWORKLETS_VERSION=0.13.0",
                    "-Wno-quoted-include-in-framework-header",
                    "-Wno-non-modular-include-in-framework-module",
                    "-I\(packageRoot)/HanlinExpoWorklets/include",
                    "-I\(packageRoot)/HanlinExpoWorklets/Common/cpp",
                    "-I\(packageRoot)/HanlinExpoWorklets/apple",
                    "-I\(packageRoot)/HanlinExpoWorklets/generated",
                    "-I\(packageRoot)/HanlinExpoWorklets/generated/rnworklets",
                    "-F\(packageRoot)/../../HanlinExpoRuntime/Artifacts/ModularFrameworks",
                    "-I\(packageRoot)/../../HanlinExpoRuntime/Artifacts/ReactModularHeaders",
                    "-I\(packageRoot)/../../HanlinExpoRuntime/Artifacts/ModularFrameworks/react.framework/Headers",
                    "-I\(packageRoot)/../../HanlinExpoRuntime/Artifacts/ModularFrameworks/react.framework/Headers/react",
                    "-I\(packageRoot)/../../HanlinExpoRuntime/Artifacts/ReactNativeDependencies.xcframework/Headers"
                ])
            ],
            linkerSettings: [
                .linkedFramework("UIKit"),
                .linkedFramework("Foundation"),
                .linkedFramework("QuartzCore"),
                .unsafeFlags([
                    "-F\(packageRoot)/../../HanlinExpoRuntime/Artifacts/ModularFrameworks",
                    "-Xlinker", "-undefined",
                    "-Xlinker", "dynamic_lookup"
                ])
            ]
        ),
        .target(
            name: "HanlinExpoNativeAPICore",
            dependencies: [
                "HanlinExpoWorklets",
                .product(name: "HanlinExpoLibffi", package: "HanlinExpoLibffi")
            ],
            path: "HanlinExpoNativeAPICore",
            exclude: [
                "nativescript/native-api/ffi/objc/shared",
                "nativescript/native-api/ffi/objc/hermes/NativeApiJsiGsd.mm"
            ],
            publicHeadersPath: "include",
            cxxSettings: [
                .unsafeFlags([
                    "-std=gnu++20",
                    "-fno-objc-arc",
                    "-DFOLLY_NO_CONFIG",
                    "-DFOLLY_MOBILE=1",
                    "-DFOLLY_USE_LIBCPP=1",
                    "-DFOLLY_CFG_NO_COROUTINES=1",
                    "-DTARGET_ENGINE_HERMES=1",
                    "-I\(packageRoot)/../../HanlinExpoRuntime/Artifacts/ExpoModulesCore.xcframework/ios-arm64/ExpoModulesCore.framework/Headers",
                    "-DNS_GSD_BACKEND_HERMES=1",
                    "-DNATIVESCRIPT_REACT_NATIVE=1",
                    "-DREACT_NATIVE_PRODUCTION=1",
                    "-DRN_DEBUG_STRING_CONVERTIBLE=0",
                    "-Wno-quoted-include-in-framework-header",
                    "-Wno-non-modular-include-in-framework-module",
                    "-I\(packageRoot)/HanlinExpoNativeAPICore/include",
                    "-I\(packageRoot)/HanlinExpoNativeAPICore/bridge",
                    "-I\(packageRoot)/HanlinExpoNativeAPICore/nativescript",
                    "-I\(packageRoot)/HanlinExpoNativeAPICore/nativescript/ios",
                    "-I\(packageRoot)/HanlinExpoNativeAPICore/nativescript/native-api",
                    "-I\(packageRoot)/HanlinExpoNativeAPICore/nativescript/native-api/ffi/objc/hermes",
                    "-I\(packageRoot)/HanlinExpoNativeAPICore/nativescript/native-api/ffi/objc/shared",
                    "-I\(packageRoot)/HanlinExpoNativeAPICore/nativescript/native-api/ffi/objc/shared/bridge",
                    "-I\(packageRoot)/HanlinExpoNativeAPICore/nativescript/native-api/metadata/include",
                    "-I\(packageRoot)/HanlinExpoNativeAPICore/nativescript/ios/vendor/libffi/include",
                    "-I\(packageRoot)/HanlinExpoNativeAPICore/generated",
                    "-I\(packageRoot)/HanlinExpoNativeAPICore/generated/NativeScriptNativeApiSpec",
                    "-I\(packageRoot)/HanlinExpoWorklets/include",
                    "-I\(packageRoot)/HanlinExpoWorklets/Common/cpp",
                    "-I\(packageRoot)/HanlinExpoWorklets/apple",
                    "-I\(packageRoot)/HanlinExpoWorklets/generated",
                    "-I\(packageRoot)/HanlinExpoWorklets/generated/rnworklets",
                    "-F\(packageRoot)/../../HanlinExpoRuntime/Artifacts/ModularFrameworks",
                    "-I\(packageRoot)/../../HanlinExpoRuntime/Artifacts/ReactModularHeaders",
                    "-I\(packageRoot)/../../HanlinExpoRuntime/Artifacts/ModularFrameworks/react.framework/Headers",
                    "-I\(packageRoot)/../../HanlinExpoRuntime/Artifacts/ModularFrameworks/react.framework/Headers/react",
                    "-I\(packageRoot)/../../HanlinExpoRuntime/Artifacts/ReactNativeDependencies.xcframework/Headers"
                ])
            ],
            linkerSettings: [
                .linkedFramework("UIKit"),
                .linkedFramework("Foundation"),
                .linkedFramework("QuartzCore"),
                .unsafeFlags([
                    "-F\(packageRoot)/../../HanlinExpoRuntime/Artifacts/ModularFrameworks",
                    "-Xlinker", "-undefined",
                    "-Xlinker", "dynamic_lookup"
                ])
            ]
        )
    ],
    swiftLanguageModes: [.v6],
    cLanguageStandard: .gnu11,
    cxxLanguageStandard: .gnucxx20
)
