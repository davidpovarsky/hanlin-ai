import CryptoKit
import Foundation
import HanlinPlatformContracts
import HanlinScriptCompiler
import HanlinScriptContracts
import HanlinScriptingSDK

extension HanlinScriptingPlatform {
    nonisolated static func stablePackageID(for manifest: HanlinScriptingManifest) throws -> HanlinPackageID {
        if let explicitID = manifest.hanlinAppID {
            return try HanlinPackageID(validating: explicitID)
        }
        if case let .string(explicitID)? = manifest.unknownFields["hanlinAppID"] {
            return try HanlinPackageID(validating: explicitID)
        }
        let digest = SHA256.hash(data: Data(manifest.name.precomposedStringWithCanonicalMapping.utf8))
            .map { String(format: "%02x", $0) }.joined()
        return try HanlinPackageID(validating: "script-\(digest.prefix(24))")
    }

    nonisolated static func compiledPath(for sourcePath: String) throws -> String {
        guard sourcePath.hasPrefix("source/"), !sourcePath.contains(".."), !sourcePath.contains("\\") else {
            throw HanlinScriptingPlatformError.invalidEntrypointPath
        }
        let relative = String(sourcePath.dropFirst("source/".count))
        guard let dot = relative.lastIndex(of: "."), dot > relative.startIndex else {
            throw HanlinScriptingPlatformError.invalidEntrypointPath
        }
        let extensionName = relative[relative.index(after: dot)...].lowercased()
        guard ["ts", "tsx", "js", "jsx"].contains(extensionName) else {
            throw HanlinScriptingPlatformError.invalidEntrypointPath
        }
        return "compiled/\(relative[..<dot]).js"
    }

    nonisolated static func pythonSourceBundle(
        preview: HanlinImportPreview
    ) throws -> HanlinScriptingBundle {
        let metadata = try HanlinScriptingSDK.metadata()
        let optionsHash = SHA256.hash(data: Data("python-source-v1".utf8))
            .map { String(format: "%02x", $0) }.joined()
        let fingerprint = SHA256.hash(data: Data([
            preview.source.contentSHA256,
            "CPython-3.14.6",
            "200ef60eb67be0483ceb638daa9048f84f41a9a952707a5ad4c3198037c7b583",
            metadata.baselineID,
            metadata.baselineDigest,
            optionsHash,
        ].joined(separator: "\n").utf8)).map { String(format: "%02x", $0) }.joined()
        return .init(
            manifest: .init(
                compilerVersion: "CPython-3.14.6",
                compilerIntegrity: "200ef60eb67be0483ceb638daa9048f84f41a9a952707a5ad4c3198037c7b583",
                compilerOptionsHash: optionsHash,
                baselineID: metadata.baselineID,
                baselineDigest: metadata.baselineDigest,
                hanlinABIVersion: HanlinScriptContractSupport.multiRuntime.abiVersion.description,
                packageContentDigest: preview.source.contentSHA256,
                cacheFingerprint: fingerprint,
                files: []
            ),
            modules: [],
            diagnostics: []
        )
    }

    nonisolated static func nativeScriptSourceBundle(
        preview: HanlinImportPreview
    ) throws -> HanlinScriptingBundle {
        let metadata = try HanlinScriptingSDK.metadata()
        let runtimeIdentity = "NativeScript-\(HanlinMiniAppHostVersions.nativeScriptRuntimeVersion)"
        let optionsHash = SHA256.hash(data: Data("nativescript-source-v1".utf8))
            .map { String(format: "%02x", $0) }.joined()
        let fingerprint = SHA256.hash(data: Data([
            preview.source.contentSHA256,
            runtimeIdentity,
            metadata.baselineID,
            metadata.baselineDigest,
            optionsHash,
        ].joined(separator: "\n").utf8)).map { String(format: "%02x", $0) }.joined()
        return .init(
            manifest: .init(
                compilerVersion: "\(runtimeIdentity)-prepared",
                compilerIntegrity: preview.source.contentSHA256,
                compilerOptionsHash: optionsHash,
                baselineID: metadata.baselineID,
                baselineDigest: metadata.baselineDigest,
                hanlinABIVersion: HanlinScriptContractSupport.multiRuntime.abiVersion.description,
                packageContentDigest: preview.source.contentSHA256,
                cacheFingerprint: fingerprint,
                files: []
            ),
            modules: [],
            diagnostics: []
        )
    }

    nonisolated static func preparedSourceBundle(
        preview: HanlinImportPreview,
        compilerVersion: String
    ) throws -> HanlinScriptingBundle {
        let metadata = try HanlinScriptingSDK.metadata()
        let optionsHash = SHA256.hash(data: Data(compilerVersion.utf8))
            .map { String(format: "%02x", $0) }.joined()
        let fingerprint = SHA256.hash(data: Data([
            preview.source.contentSHA256,
            compilerVersion,
            metadata.baselineID,
            metadata.baselineDigest,
            optionsHash,
        ].joined(separator: "\n").utf8)).map { String(format: "%02x", $0) }.joined()
        return .init(
            manifest: .init(
                compilerVersion: compilerVersion,
                compilerIntegrity: preview.source.contentSHA256,
                compilerOptionsHash: optionsHash,
                baselineID: metadata.baselineID,
                baselineDigest: metadata.baselineDigest,
                hanlinABIVersion: HanlinScriptContractSupport.multiRuntime.abiVersion.description,
                packageContentDigest: preview.source.contentSHA256,
                cacheFingerprint: fingerprint,
                files: []
            ),
            modules: [],
            diagnostics: []
        )
    }
}
