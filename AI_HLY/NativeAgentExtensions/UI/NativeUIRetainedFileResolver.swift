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
        case untrustedReference
        case notRegularFile
        case metadataMismatch
        case changedDuringRead
    }

    @concurrent
    nonisolated static func resolve(_ reference: NativeUIFileReference,
                                    context: HanlinHostCallContext) async throws -> URL {
        try validateOwner(reference, context: context)
        try validateChatReference(reference)
        try HanlinFileService.validatePath(reference.virtualPath)
        try validateMetadata(reference)
        try await HanlinHostServicesBroker.shared.requireCapability("files", context: context)
        let url = try await HanlinFileService.physicalURL(for: reference.virtualPath,
            area: .documents, scope: .agent, context: context)
        try verifyBytes(reference, at: url)
        try Task.checkCancellation()
        return url
    }

    /// The reference may only confirm the original UI/Session owner. A missing
    /// workspace never falls back to legacy storage or another scope.
    nonisolated static func validateOwner(_ reference: NativeUIFileReference,
                                          context: HanlinHostCallContext) throws {
        guard context.storageScope == .agent,
              let owner = context.agentWorkspace, let recorded = reference.agentWorkspace,
              owner.isSameWorkspace(as: recorded) else { throw Failure.untrustedReference }
    }

    nonisolated static func validateMetadata(_ reference: NativeUIFileReference) throws {
        guard reference.byteCount >= 0, !reference.fileName.isEmpty,
              !reference.fileName.contains("\0"),
              reference.sha256.count == 64,
              reference.sha256.utf8.allSatisfy({
                  (48...57).contains($0) || (65...70).contains($0) || (97...102).contains($0)
              }) else { throw Failure.invalidMetadata }
    }

    /// This renderer belongs to the original assistant chat. Serialized tool
    /// output is not an authority to select another app/package/shared scope.
    /// Only the original managed tool-output and artifact-export prefixes resolve here.
    /// Other Host consumers must inject their original owner before supporting
    /// their own references; a checksum is integrity metadata, not authority.
    nonisolated static func validateChatReference(_ reference: NativeUIFileReference) throws {
        let parts = reference.virtualPath.split(separator: "/", omittingEmptySubsequences: false)
        guard reference.scope == .agent, reference.area == .documents,
              reference.ownerID == nil,
              parts.count == 3, ["AppleOutputs", "AgentArtifacts"].contains(String(parts[0])),
              UUID(uuidString: String(parts[1])) != nil, !parts[2].isEmpty,
              parts[2] != ".", parts[2] != ".." else {
            throw Failure.untrustedReference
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
