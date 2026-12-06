import Foundation
import SwiftUI
import HanlinHostContracts
import HanlinPlatformContracts

/// A UI-owned, nonserializable capability. Result JSON contains comparison metadata
/// only; the displayed original row and its canonical receipts supply the owner.
struct NativeUIRetainedFileAccess: Sendable {
    enum Identity: Hashable, Sendable {
        case original(owner: ObjectIdentifier, context: ObjectIdentifier, conversationID: UUID,
                      rowIDs: Set<UUID>, uiRunID: UUID?, temporary: Bool, namespace: HanlinConversationNamespace)
        case workspace(ObjectIdentifier, artifactReference: String?)
    }
    let identity: Identity

    struct WorkspaceReceipt: Hashable, Sendable {
        let resultID: UUID
        let runID: UUID
        let sessionID: HanlinAppSessionID
        let workspace: HanlinAgentWorkspaceIdentity
    }
    struct RefreshSignal: Hashable, Sendable {
        let resultID: UUID?
        let sessionID: UUID?
        let boundRunIDs: Set<UUID>
        let isCurrentRequest: Bool
    }

    struct ResultSelection: Sendable {
        let resultID: UUID
        let callID: String?
        var requiresExactResultIdentity = false
    }

    private enum Authority: Sendable {
        case original(context: @MainActor @Sendable (ResultSelection?) throws -> HanlinHostCallContext,
                      workspace: @MainActor @Sendable (ResultSelection?) throws -> HanlinAgentWorkspaceAccess,
                      receipt: @MainActor @Sendable (ResultSelection?) throws -> WorkspaceReceipt,
                      refresh: @MainActor @Sendable () -> RefreshSignal)
        case workspace(HanlinAgentWorkspaceAccess, artifactReference: String?)
    }
    private let authority: Authority
    private var selection: ResultSelection?

    init(identity: Identity,
                 context: @escaping @MainActor @Sendable (ResultSelection?) throws -> HanlinHostCallContext,
                 workspace: @escaping @MainActor @Sendable (ResultSelection?) throws -> HanlinAgentWorkspaceAccess,
                 receipt: @escaping @MainActor @Sendable (ResultSelection?) throws -> WorkspaceReceipt,
                 refresh: @escaping @MainActor @Sendable () -> RefreshSignal) {
        self.identity = identity
        authority = .original(context: context, workspace: workspace, receipt: receipt, refresh: refresh)
    }

    private init(workspace: HanlinAgentWorkspaceAccess, artifactReference: String?) {
        identity = .workspace(ObjectIdentifier(workspace), artifactReference: artifactReference)
        authority = .workspace(workspace, artifactReference: artifactReference)
    }

    /// Reuses the original preview/share renderer with an SDK-issued capability.
    /// The index reference narrows a selected active artifact; it never grants ownership.
    @MainActor
    static func workspace(_ handle: HanlinAgentWorkspaceAccess, artifactReference: String? = nil) -> Self {
        .init(workspace: handle, artifactReference: artifactReference)
    }

    func selecting(resultID: UUID, callID: String?, sourceResultID: UUID? = nil) -> Self {
        var copy = self
        copy.selection = .init(resultID: sourceResultID ?? resultID, callID: callID,
            requiresExactResultIdentity: sourceResultID != nil)
        return copy
    }

    @MainActor
    func resolve(_ reference: NativeUIFileReference) async throws -> URL {
        switch authority {
        case .original(let context, _, _, _):
            let original = try context(selection)
            let url = try await NativeUIRetainedFileResolver.resolve(reference, context: original)
            try Task.checkCancellation()
            let current = try context(selection)
            guard let expected = original.agentWorkspace, let actual = current.agentWorkspace,
                  expected == actual else { throw HanlinHostError.staleContext }
            return url
        case .workspace(let handle, let artifactReference):
            try Self.requireActiveArtifact(handle, reference: artifactReference, file: reference)
            let url = try await handle.resolvePreview(reference)
            try Task.checkCancellation()
            try Self.requireActiveArtifact(handle, reference: artifactReference, file: reference)
            return url
        }
    }

    /// Issues only from an actual canonical host receipt selected inside the
    /// original displayed row. Neither payload.ownerID nor current agent selection
    /// is an input. Each operation on the sealed SDK handle revalidates authority.
    @MainActor
    func agentWorkspaceAccess() throws -> HanlinAgentWorkspaceAccess {
        switch authority {
        case .original(_, let workspace, _, _): return try workspace(selection)
        case .workspace(let handle, _): return handle
        }
    }

    /// Only observed owner state is read by SwiftUI. Canonical receipt lookup and
    /// SDK handle issuance stay in the mounted lifecycle task, outside body.
    @MainActor
    var refreshSignal: RefreshSignal? {
        if case .original(_, _, _, let refresh) = authority { return refresh() }
        return nil
    }

    @MainActor
    func workspaceReceipt() throws -> WorkspaceReceipt? {
        switch authority {
        case .original(_, _, let receipt, _): return try receipt(selection)
        case .workspace: return nil // Identity already names this fixed SDK handle.
        }
    }

    @MainActor
    private static func requireActiveArtifact(_ handle: HanlinAgentWorkspaceAccess, reference: String?,
                                              file: NativeUIFileReference) throws {
        guard let reference else { return } // A completed export may have no index receipt.
        guard let artifact = try handle.artifact(reference: reference), artifact.removedAt == nil,
              artifact.source.file == file else { throw HanlinHostError.staleContext }
    }


}

private struct NativeUIRetainedFileAccessKey: EnvironmentKey {
    static let defaultValue: NativeUIRetainedFileAccess? = nil
}

extension EnvironmentValues {
    var nativeUIRetainedFileAccess: NativeUIRetainedFileAccess? {
        get { self[NativeUIRetainedFileAccessKey.self] }
        set { self[NativeUIRetainedFileAccessKey.self] = newValue }
    }
}

struct NativeUIFileHistoryScope: Hashable {
    let conversationID: UUID
    let temporary: Bool
}
