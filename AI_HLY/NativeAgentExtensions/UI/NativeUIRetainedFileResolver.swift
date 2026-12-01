import CryptoKit
import Foundation
import HanlinPlatformContracts
import HanlinMiniAppCore
import HanlinLocalization

/// Resolves the existing Host-owned reference only after an explicit UI action.
/// The original file service owns scope/path/symlink policy; this layer verifies
/// that the retained bytes are still the exact artifact reported in the result.
enum NativeUIRetainedFileResolver {
    enum Failure: Error, Equatable {
        case invalidMetadata
        case missingOwner
        case unexpectedOwner
        case notRegularFile
        case metadataMismatch
        case changedDuringRead
    }

    nonisolated static func resolve(_ reference: NativeUIFileReference) async throws -> URL {
        try HanlinFileService.validatePath(reference.virtualPath)
        try validateMetadata(reference)
        let scope = try storageScope(reference)
        let context = HanlinHostCallContext(
            subject: .provider(try HanlinProviderInstanceID(validating: "hanlin-result-file")),
            origin: .nativeModule,
            appID: reference.scope == .app ? try HanlinAppID(validating: reference.ownerID ?? "") : nil,
            installedPackageID: reference.scope == .package ? try HanlinInstalledPackageID(validating: reference.ownerID ?? "") : nil,
            appSessionID: try HanlinAppSessionID(validating: UUID().uuidString.lowercased()),
            runtimeSessionID: try HanlinRuntimeSessionID(validating: UUID().uuidString.lowercased()),
            effectiveCapabilities: ["files"],
            storageScope: scope,
            runtimeWorkspaceIdentifier: "result-file-" + UUID().uuidString.lowercased(),
            userGesturePresent: true,
            canPresentUI: true
        )
        try await HanlinHostServicesBroker.shared.requireCapability("files", context: context)
        let area: HanlinMiniAppDataArea = switch reference.area {
        case .data: .data
        case .documents: .documents
        case .state: .state
        case .cache: .cache
        }
        let url = try await HanlinFileService.physicalURL(for: reference.virtualPath,
            area: area, scope: scope, context: context)
        try verifyBytes(reference, at: url)
        try Task.checkCancellation()
        return url
    }

    nonisolated static func validateMetadata(_ reference: NativeUIFileReference) throws {
        guard reference.byteCount >= 0, !reference.fileName.isEmpty,
              !reference.fileName.contains("\0"),
              reference.sha256.count == 64,
              reference.sha256.utf8.allSatisfy({
                  (48...57).contains($0) || (65...70).contains($0) || (97...102).contains($0)
              }) else { throw Failure.invalidMetadata }
    }

    nonisolated static func storageScope(_ reference: NativeUIFileReference) throws -> HanlinHostStorageScope {
        switch reference.scope {
        case .app:
            guard let owner = reference.ownerID, !owner.isEmpty else { throw Failure.missingOwner }
            return .app(try HanlinAppID(validating: owner))
        case .package:
            guard let owner = reference.ownerID, !owner.isEmpty else { throw Failure.missingOwner }
            return .package(try HanlinInstalledPackageID(validating: owner))
        case .agent, .system, .shared:
            guard reference.ownerID == nil else { throw Failure.unexpectedOwner }
            switch reference.scope {
            case .agent: return .agent
            case .system: return .system
            default: return .shared
            }
        }
    }

    nonisolated static func verifyBytes(_ reference: NativeUIFileReference, at url: URL) throws {
        try validateMetadata(reference)
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey, .contentModificationDateKey]
        let before = try url.resourceValues(forKeys: keys)
        guard before.isRegularFile == true, before.isSymbolicLink != true else { throw Failure.notRegularFile }
        guard before.fileSize == reference.byteCount else { throw Failure.metadataMismatch }
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hash = SHA256()
        var count = 0
        while let chunk = try handle.read(upToCount: 1_048_576), !chunk.isEmpty {
            try Task.checkCancellation()
            hash.update(data: chunk)
            let (next, overflow) = count.addingReportingOverflow(chunk.count)
            guard !overflow else { throw Failure.metadataMismatch }
            count = next
        }
        let digest = hash.finalize().map { String(format: "%02x", $0) }.joined()
        guard count == reference.byteCount, digest == reference.sha256.lowercased() else {
            throw Failure.metadataMismatch
        }
        var refreshed = url
        refreshed.removeAllCachedResourceValues()
        let after = try refreshed.resourceValues(forKeys: keys)
        guard after.isRegularFile == true, after.isSymbolicLink != true,
              after.fileSize == before.fileSize,
              after.contentModificationDate == before.contentModificationDate else {
            throw Failure.changedDuringRead
        }
    }
}

enum NativeResultText {
    static func value(_ key: String) -> String {
        String(localized: String.LocalizationValue(key), table: "NativeResults", bundle: HanlinLocalization.bundle)
    }
}
