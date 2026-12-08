import AppIntents
import Foundation
import HanlinPlatformContracts
import UniformTypeIdentifiers

/// A Share request backed by the original, verified generation artifact store.
/// Its public filename and JSON wire contract match the existing in-memory file.
public enum HanlinSharedMiniAppRequestFile {
    public nonisolated static func make(
        _ request: HanlinSharedMiniAppRequest,
        store: HanlinScriptExtensionStore,
        now: Date = .now,
        limits: HanlinValueLimits = .canonical
    ) throws -> IntentFile {
        try Task.checkCancellation()
        _ = try request.validatedPresentation(in: store, now: now, limits: limits)
        let bytes = try request.encoded(limits: limits)
        let resources = try store.materializeResources(
            [HanlinSharedMiniAppRequest.filename: bytes],
            identity: request.command.invocation.identity)
        guard let url = resources[HanlinSharedMiniAppRequest.filename] else {
            throw HanlinScriptExtensionStoreError.artifactMissing
        }
        try Task.checkCancellation()
        var file = IntentFile(fileURL: url,
                              filename: HanlinSharedMiniAppRequest.filename,
                              type: .json)
        // The immutable artifact belongs to the original generation store, not
        // to one IntentFile's lifetime. No queue entry or receipt is created.
        file.removedOnCompletion = false
        return file
    }
}
