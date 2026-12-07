import Foundation
import SwiftData
import HanlinHostContracts
import HanlinPlatformContracts

// Original conversation ownership stays in the AI application module.
extension NativeUIRetainedFileAccess {
    @MainActor
    static func original(owner: HanlinAppAgentSessionOwner, conversation: ChatRecords,
                         conversationID: UUID, rowIDs: Set<UUID>, uiRunID: UUID?,
                         modelContext: ModelContext, temporary: Bool) -> Self? {
        guard !rowIDs.isEmpty,
              let expectedNamespace = try? HanlinApplicationContextRegistry
                .configuration(for: modelContext.container)
                .namespace(conversationID: conversationID, temporary: temporary) else { return nil }
        let snapshots: @MainActor @Sendable () throws -> (
            root: HanlinConversationRecord, children: [HanlinConversationRecord],
            bindings: [HanlinAppAgentRowBinding], rowIDs: Set<UUID>
        ) = { [weak owner, weak conversation] in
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
            return (root, children, bindings, liveRowIDs)
        }
        let identity = Identity.original(owner: ObjectIdentifier(owner), context: ObjectIdentifier(modelContext),
            conversationID: conversationID, rowIDs: rowIDs, uiRunID: uiRunID, temporary: temporary,
            namespace: expectedNamespace)
        let workspaceBinding: @MainActor @Sendable (ResultSelection?) throws -> NativeUIFilePresentationBinding.BoundRun = { selection in
            let source = try snapshots()
            return try NativeUIFilePresentationBinding.workspaceRun(root: source.root,
                children: source.children, bindings: source.bindings, rowIDs: source.rowIDs,
                uiRunID: uiRunID, selection: selection, temporary: temporary)
        }
        return Self(identity: identity, context: { selection in
            let source = try snapshots()
            return try NativeUIFilePresentationBinding.context(root: source.root, children: source.children,
                bindings: source.bindings, rowIDs: source.rowIDs, uiRunID: uiRunID,
                selection: selection, temporary: temporary)
        }, workspace: { [weak owner, weak conversation] selection in
            guard let owner, let conversation else { throw HanlinHostError.staleContext }
            let original = try workspaceBinding(selection)
            let handle = try owner.agentWorkspace(conversation: conversation,
                conversationID: conversationID, modelContext: modelContext, temporary: temporary,
                runID: original.runID)
            guard handle.identity == original.context.agentWorkspace else { throw HanlinHostError.staleContext }
            return handle
        }, receipt: { selection in
            let original = try workspaceBinding(selection)
            guard let resultID = original.sourceResultID, let workspace = original.context.agentWorkspace else {
                throw HanlinHostError.staleContext
            }
            return .init(resultID: resultID, runID: original.runID,
                sessionID: original.context.appSessionID, workspace: workspace)
        }, refresh: { [weak owner] in
            .init(resultID: owner?.lastCommittedHostResultID, sessionID: owner?.session?.identity.id,
                  boundRunIDs: Set(owner?.bindings.map(\.canonicalRunID) ?? []),
                  isCurrentRequest: uiRunID.map { owner?.isCurrentRequest($0) == true } ?? false)
        })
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

    struct BoundRun {
        let context: HanlinHostCallContext
        let runID: UUID
        let sourceResultID: UUID?
    }

    @MainActor
    static func context(root: HanlinConversationRecord, children: [HanlinConversationRecord],
                        bindings: [HanlinAppAgentRowBinding], rowIDs: Set<UUID>, uiRunID: UUID?,
                        selection: NativeUIRetainedFileAccess.ResultSelection?,
                        temporary: Bool) throws -> HanlinHostCallContext {
        let values = try resolve(root: root, children: children, bindings: bindings, rowIDs: rowIDs,
            uiRunID: uiRunID, selection: selection, temporary: temporary, requireReceipt: false)
        return try uniqueContext(values.map(\.context))
    }

    @MainActor
    static func workspaceRun(root: HanlinConversationRecord, children: [HanlinConversationRecord],
                             bindings: [HanlinAppAgentRowBinding], rowIDs: Set<UUID>, uiRunID: UUID?,
                             selection: NativeUIRetainedFileAccess.ResultSelection?, temporary: Bool) throws -> BoundRun {
        let values = try resolve(root: root, children: children, bindings: bindings, rowIDs: rowIDs,
            uiRunID: uiRunID, selection: selection, temporary: temporary, requireReceipt: true)
        let context = try uniqueContext(values.map(\.context))
        guard let first = values.first, let resultID = first.sourceResultID,
              values.allSatisfy({ $0.runID == first.runID && $0.context.appSessionID == first.context.appSessionID
                  && $0.sourceResultID == resultID }) else {
            throw HanlinHostError.staleContext
        }
        return .init(context: context, runID: first.runID, sourceResultID: resultID)
    }

    @MainActor
    private static func resolve(root: HanlinConversationRecord, children: [HanlinConversationRecord],
                        bindings: [HanlinAppAgentRowBinding], rowIDs: Set<UUID>, uiRunID: UUID?,
                        selection: NativeUIRetainedFileAccess.ResultSelection?,
                        temporary: Bool, requireReceipt: Bool) throws -> [BoundRun] {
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
                return exact.map {
                    .init(context: .forAgent(session: $0.call.session,
                        profileID: $0.record.agentProfileSnapshots?[$0.call.runID]?.id, temporary: temporary),
                        runID: $0.call.runID, sourceResultID: $0.resultID)
                }
            }
            // A new, explicitly carried canonical identity must match exactly;
            // a mismatch never downgrades to the compatibility call-ID path.
            guard !selection.requiresExactResultIdentity else { throw HanlinHostError.staleContext }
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
                    return matched.map {
                        .init(context: .forAgent(session: $0.call.session,
                            profileID: root.agentProfileSnapshots?[$0.call.runID]?.id, temporary: temporary),
                            runID: $0.call.runID, sourceResultID: $0.resultID)
                    }
                }
            }
        }
        // File previews preserve their existing narrow row policy. Workspace
        // reads and mutations need an actual selected host receipt and one run;
        // an unknown result ID cannot borrow the root row's workspace.
        guard !requireReceipt else { throw HanlinHostError.staleContext }
        return roots.map {
            .init(context: .forAgent(session: $0.session,
                profileID: root.agentProfileSnapshots?[$0.canonicalRunID]?.id, temporary: temporary),
                runID: $0.canonicalRunID, sourceResultID: nil)
        }
    }

    private static func uniqueContext(_ contexts: [HanlinHostCallContext]) throws -> HanlinHostCallContext {
        guard let first = contexts.first, let workspace = first.agentWorkspace,
              contexts.allSatisfy({ $0.agentWorkspace.map { workspace == $0 } == true }) else {
            throw HanlinHostError.staleContext
        }
        return first
    }
}
