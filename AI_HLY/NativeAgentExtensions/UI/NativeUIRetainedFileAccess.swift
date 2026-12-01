import Foundation
import SwiftData
import SwiftUI
import HanlinHostContracts
import HanlinPlatformContracts

/// A UI-owned, nonserializable capability. Result JSON contains comparison metadata
/// only; the displayed original row and its canonical receipts supply the owner.
struct NativeUIRetainedFileAccess: Sendable {
    struct ResultSelection: Sendable {
        let resultID: UUID
        let callID: String?
    }

    private enum Authority: Sendable {
        case original(@MainActor @Sendable (ResultSelection?) throws -> HanlinHostCallContext)
        case workspace(HanlinAgentWorkspaceAccess, artifactReference: String?)
    }
    private let authority: Authority
    private var selection: ResultSelection?

    private init(context: @escaping @MainActor @Sendable (ResultSelection?) throws -> HanlinHostCallContext) {
        authority = .original(context)
    }

    private init(workspace: HanlinAgentWorkspaceAccess, artifactReference: String?) {
        authority = .workspace(workspace, artifactReference: artifactReference)
    }

    /// Reuses the original preview/share renderer with an SDK-issued capability.
    /// The index reference narrows a selected active artifact; it never grants ownership.
    @MainActor
    static func workspace(_ handle: HanlinAgentWorkspaceAccess, artifactReference: String? = nil) -> Self {
        .init(workspace: handle, artifactReference: artifactReference)
    }

    func selecting(resultID: UUID, callID: String?) -> Self {
        var copy = self
        copy.selection = .init(resultID: resultID, callID: callID)
        return copy
    }

    @MainActor
    func resolve(_ reference: NativeUIFileReference) async throws -> URL {
        switch authority {
        case .original(let context):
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

    @MainActor
    private static func requireActiveArtifact(_ handle: HanlinAgentWorkspaceAccess, reference: String?,
                                              file: NativeUIFileReference) throws {
        guard let reference else { return } // A completed export may have no index receipt.
        guard let artifact = try handle.artifact(reference: reference), artifact.removedAt == nil,
              artifact.source.file == file else { throw HanlinHostError.staleContext }
    }

    @MainActor
    static func original(owner: HanlinAppAgentSessionOwner, conversation: ChatRecords,
                         conversationID: UUID, rowIDs: Set<UUID>, uiRunID: UUID?,
                         modelContext: ModelContext, temporary: Bool) -> Self? {
        guard !rowIDs.isEmpty,
              let expectedNamespace = try? HanlinApplicationContextRegistry
                .configuration(for: modelContext.container)
                .namespace(conversationID: conversationID, temporary: temporary) else { return nil }
        return Self { [weak owner, weak conversation] selection in
            guard let owner, let conversation,
                  !rowIDs.isDisjoint(with: Set((conversation.messages ?? []).map(\.id))) else {
                throw HanlinHostError.staleContext
            }
            let currentNamespace = try HanlinApplicationContextRegistry
                .configuration(for: modelContext.container)
                .namespace(conversationID: conversationID, temporary: temporary)
            guard currentNamespace == expectedNamespace,
                  let root = try owner.canonicalPresentationSnapshot(conversation: conversation,
                    conversationID: conversationID, modelContext: modelContext, temporary: temporary),
                  root.namespace == expectedNamespace else { throw HanlinHostError.staleContext }
            let liveRowIDs = rowIDs.intersection(Set((conversation.messages ?? []).map(\.id)))
            let bindings = try HanlinAppAgentSessionOwner.historicalBindings(in: root)
            let children = try owner.canonicalPresentationChildSnapshots(conversation: conversation,
                conversationID: conversationID, modelContext: modelContext, temporary: temporary)
            return try NativeUIFilePresentationBinding.context(root: root, children: children,
                bindings: bindings, rowIDs: liveRowIDs, uiRunID: uiRunID, selection: selection,
                temporary: temporary)
        }
    }
}

/// Selects among already validated original records. No Session, store, permission
/// grant or file owner is reconstructed from NativeUIBlock or its file reference.
enum NativeUIFilePresentationBinding {
    private struct RunIdentity: Hashable {
        let sessionID: UUID
        let runID: UUID
    }

    private struct Candidate {
        let record: HanlinConversationRecord
        let call: HanlinHostCallIdentity
        let resultID: UUID
        var identity: RunIdentity { .init(sessionID: call.session.id, runID: call.runID) }
    }

    @MainActor
    static func context(root: HanlinConversationRecord, children: [HanlinConversationRecord],
                        bindings: [HanlinAppAgentRowBinding], rowIDs: Set<UUID>, uiRunID: UUID?,
                        selection: NativeUIRetainedFileAccess.ResultSelection?,
                        temporary: Bool) throws -> HanlinHostCallContext {
        try root.validate()
        let roots = bindings.filter {
            rowIDs.contains($0.reference.rowID)
                && (uiRunID == nil || $0.reference.uiRunID == uiRunID)
        }
        guard !roots.isEmpty, roots.allSatisfy({
            $0.session.conversationID == root.conversationID && $0.session.context.namespace == root.namespace
        }) else { throw HanlinHostError.staleContext }

        if let selection {
            let records = [root] + children
            var candidates: [Candidate] = []
            for record in records {
                try record.validate()
                guard record.namespace == root.namespace else { throw HanlinHostError.invalidRecord }
                for entry in record.entries {
                    if case .hostResultIdentity(let resultID, let call) = entry.payload {
                        candidates.append(.init(record: record, call: call, resultID: resultID))
                    }
                }
            }
            var admitted = Set(roots.map { RunIdentity(sessionID: $0.session.id, runID: $0.canonicalRunID) })
            // Walk persisted parent links once. Cycles and disconnected records
            // cannot grant access, and no product depth/concurrency limit is added.
            var descendants: [RunIdentity: Set<RunIdentity>] = [:]
            for candidate in candidates {
                guard let lineage = candidate.record.agentRunLineage?[candidate.call.runID],
                      lineage.delegationID == candidate.record.conversationID,
                      candidate.call.session.conversationID == candidate.record.conversationID else { continue }
                let parent = RunIdentity(sessionID: lineage.parentSessionID, runID: lineage.parentRunID)
                descendants[parent, default: []].insert(candidate.identity)
            }
            var pending = Array(admitted)
            while let parent = pending.popLast() {
                for child in descendants[parent] ?? [] where admitted.insert(child).inserted {
                    pending.append(child)
                }
            }
            let exact = candidates.filter {
                admitted.contains($0.identity) && $0.resultID == selection.resultID
                    && (selection.callID == nil || $0.call.providerCallID == selection.callID)
            }
            if !exact.isEmpty {
                return try uniqueContext(exact.map {
                    .forAgent(session: $0.call.session,
                        profileID: $0.record.agentProfileSnapshots?[$0.call.runID]?.id, temporary: temporary)
                })
            }
            // Older native UI projections assigned their own result UUID. A provider call
            // may narrow its original root row, but cannot select a child's workspace.
            if let callID = selection.callID {
                let rootCalls = candidates.filter {
                    $0.record.conversationID == root.conversationID && $0.call.providerCallID == callID
                }
                let matched = rootCalls.filter { candidate in
                    roots.contains { $0.session == candidate.call.session && $0.canonicalRunID == candidate.call.runID }
                }
                if !matched.isEmpty {
                    return try uniqueContext(matched.map {
                        .forAgent(session: $0.call.session,
                            profileID: root.agentProfileSnapshots?[$0.call.runID]?.id, temporary: temporary)
                    })
                }
            }
        }
        return try uniqueContext(roots.map {
            .forAgent(session: $0.session,
                profileID: root.agentProfileSnapshots?[$0.canonicalRunID]?.id, temporary: temporary)
        })
    }

    private static func uniqueContext(_ contexts: [HanlinHostCallContext]) throws -> HanlinHostCallContext {
        guard let first = contexts.first, let workspace = first.agentWorkspace,
              contexts.allSatisfy({ $0.agentWorkspace.map { workspace == $0 } == true }) else {
            throw HanlinHostError.staleContext
        }
        return first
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
