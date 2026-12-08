import AppIntents
import Foundation
import HanlinPlatformContracts
import UniformTypeIdentifiers

/// Uses the original verified artifact store so the returned file remains
/// available after App Intents has released its in-memory result.
public enum HanlinSharedMiniAppRequestFile {
    public nonisolated static func make(
        _ request: HanlinSharedMiniAppRequest,
        store: HanlinScriptExtensionStore,
        now: Date = .now,
        limits: HanlinValueLimits = .canonical
    ) throws -> IntentFile {
        try Task.checkCancellation()
        return try make(request, store: store, now: now, limits: limits,
                        storageBudget: .appIntent())
    }

    /// A host may explicitly choose a prepared-request admission budget.
    /// The budget covers this installed package across generations; it is not
    /// a quota for all generic artifacts or a promise of eventual input erasure.
    public nonisolated static func make(
        _ request: HanlinSharedMiniAppRequest,
        store: HanlinScriptExtensionStore,
        now: Date = .now,
        limits: HanlinValueLimits = .canonical,
        storageBudget: HanlinPreparedRequestStorageBudget
    ) throws -> IntentFile {
        try Task.checkCancellation()
        _ = try request.validatedPresentation(in: store, now: now, limits: limits)
        let bytes = try request.encoded(limits: limits)
        let url = try store.materializePreparedRequestArtifact(
            data: bytes, identity: request.command.invocation.identity, budget: storageBudget)
        try Task.checkCancellation()
        var file = IntentFile(fileURL: url, filename: HanlinSharedMiniAppRequest.filename, type: .json)
        file.removedOnCompletion = false
        return file
    }
}
