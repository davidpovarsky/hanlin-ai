import Foundation
import HanlinAgentActivityCore
import HanlinHostContracts
import HanlinPlatformContracts
import SwiftData

public extension HanlinApplicationContext {
    func agentWorkspaceRuns(conversationID: UUID) throws -> [HanlinAgentWorkspaceRun] {
        let row = try record(conversationID)
        let namespace = try configuration.namespace(conversationID: conversationID, temporary: false)
        let store = HanlinAppConversationStore(context: modelContainer.mainContext, conversation: row,
            namespace: namespace, conversationID: conversationID, temporary: false)
        guard let root = try store.canonicalHistorySnapshot() else { return [] }
        return try HanlinAgentWorkspaceAccess.runChoices(root: root, children: store.childRecordSnapshots())
    }

    /// Opens the exact original run's workspace, including an independently recorded
    /// child only when its canonical lineage reaches this conversation's actual root.
    /// Calling this method starts no model, Session, tool, or workflow.
    func agentWorkspace(conversationID: UUID, runID: UUID) throws -> HanlinAgentWorkspaceAccess {
        let row = try record(conversationID)
        let context = try originalArtifactContext(conversation: row, conversationID: conversationID, runID: runID)
        let originalSessionID = context.appSessionID
        return try HanlinAgentWorkspaceAccess(context: context) { [weak self, weak row] in
            guard let self, let row,
                  HanlinApplicationContextRegistry.context(for: self.modelContainer) === self,
                  try self.record(conversationID) === row else { throw HanlinHostError.staleContext }
            let actual = try self.originalArtifactContext(conversation: row,
                conversationID: conversationID, runID: runID)
            guard actual.appSessionID == originalSessionID, actual.agentWorkspace == context.agentWorkspace else {
                throw HanlinHostError.staleContext
            }
            return actual
        }
    }

    private func originalArtifactContext(conversation: ChatRecords, conversationID: UUID,
                                         runID: UUID) throws -> HanlinHostCallContext {
        let namespace = try configuration.namespace(conversationID: conversationID, temporary: false)
        let originalStore = HanlinAppConversationStore(context: modelContainer.mainContext, conversation: conversation,
            namespace: namespace, conversationID: conversationID, temporary: false)
        guard let root = try originalStore.canonicalHistorySnapshot() else { throw HanlinHostError.invalidRecord }
        return try HanlinAgentWorkspaceAccess.originalContext(root: root,
            children: originalStore.childRecordSnapshots(), runID: runID, temporary: false)
    }
}

extension HanlinAgentWorkspaceAccess {
    private struct OriginalRun {
        let display: HanlinAgentWorkspaceRun
        let session: HanlinHostSession
    }

    /// Resolves only identities already persisted by the original Session. This pure
    /// projection is shared by the registered SDK context and the original transient owner.
    static func originalContext(root: HanlinConversationRecord, children: [HanlinConversationRecord],
                                runID: UUID, temporary: Bool) throws -> HanlinHostCallContext {
        guard let selected = try originalRuns(root: root, children: children).first(where: { $0.display.id == runID }) else {
            throw HanlinHostError.invalidRecord
        }
        return .forAgent(session: selected.session, profileID: selected.display.profileID, temporary: temporary)
    }

    static func runChoices(root: HanlinConversationRecord, children: [HanlinConversationRecord]) throws -> [HanlinAgentWorkspaceRun] {
        try originalRuns(root: root, children: children).map(\.display)
    }

    private static func originalRuns(root: HanlinConversationRecord,
                                     children: [HanlinConversationRecord]) throws -> [OriginalRun] {
        try root.validate()
        let roots = try HanlinAppAgentSessionOwner.historicalBindings(in: root)
        var admitted: [UUID: OriginalRun] = [:]
        var ordered: [OriginalRun] = []
        for binding in roots {
            if let previous = admitted[binding.canonicalRunID] {
                guard previous.session == binding.session else { throw HanlinHostError.invalidRecord }
                continue
            }
            let profile = root.agentProfileSnapshots?[binding.canonicalRunID]
            let run = OriginalRun(display: .init(id: binding.canonicalRunID,
                conversationID: binding.session.conversationID, profileID: profile?.id,
                profileName: profile?.name, rowID: binding.reference.rowID, isDelegated: false),
                session: binding.session)
            admitted[run.display.id] = run; ordered.append(run)
        }

        var identities: [UUID: HanlinHostSession] = [:]
        var records: [UUID: HanlinConversationRecord] = [:]
        for record in children {
            try record.validate()
            guard record.namespace == root.namespace else { throw HanlinHostError.invalidRecord }
            for entry in record.entries {
                guard case .hostResultIdentity(_, let call) = entry.payload else { continue }
                guard call.session.conversationID == record.conversationID,
                      call.session.context.namespace == record.namespace else { throw HanlinHostError.invalidRecord }
                if let old = identities[call.runID], old != call.session { throw HanlinHostError.invalidRecord }
                if let old = records[call.runID], old.conversationID != record.conversationID { throw HanlinHostError.invalidRecord }
                guard admitted[call.runID] == nil else { throw HanlinHostError.invalidRecord }
                identities[call.runID] = call.session; records[call.runID] = record
            }
        }

        var childrenByParent: [UUID: [UUID]] = [:]
        for (runID, record) in records {
            guard let lineage = record.agentRunLineage?[runID],
                  lineage.delegationID == record.conversationID,
                  identities[runID]?.conversationID == record.conversationID else { continue }
            childrenByParent[lineage.parentRunID, default: []].append(runID)
        }
        // Traverse real parents once. Disconnected, cyclic and malformed lineage never
        // becomes a selectable grant, and this walk has no arbitrary depth/agent cap.
        var cursor = 0
        while cursor < ordered.count {
            let parent = ordered[cursor]; cursor += 1
            for childID in (childrenByParent[parent.display.id] ?? []).sorted(by: { $0.uuidString < $1.uuidString }) {
                guard admitted[childID] == nil, let record = records[childID],
                      let session = identities[childID], let lineage = record.agentRunLineage?[childID],
                      lineage.parentSessionID == parent.session.id else { continue }
                let profile = record.agentProfileSnapshots?[childID]
                let run = OriginalRun(display: .init(id: childID, conversationID: session.conversationID,
                    profileID: profile?.id, profileName: profile?.name, rowID: nil, isDelegated: true), session: session)
                admitted[childID] = run; ordered.append(run)
            }
        }
        return ordered
    }
}

extension HanlinAppAgentSessionOwner {
    func agentWorkspaceRuns(conversation: ChatRecords, conversationID: UUID,
                            modelContext: ModelContext, temporary: Bool) throws -> [HanlinAgentWorkspaceRun] {
        guard let root = try canonicalPresentationSnapshot(conversation: conversation,
            conversationID: conversationID, modelContext: modelContext, temporary: temporary) else { return [] }
        return try HanlinAgentWorkspaceAccess.runChoices(root: root,
            children: canonicalPresentationChildSnapshots(conversation: conversation,
                conversationID: conversationID, modelContext: modelContext, temporary: temporary))
    }

    /// Reads this original owner's retained root/child records, including the private
    /// transient root. It starts no Session and never persists a temporary conversation.
    func agentWorkspace(conversation: ChatRecords, conversationID: UUID,
                        modelContext: ModelContext, temporary: Bool, runID: UUID) throws -> HanlinAgentWorkspaceAccess {
        let context = try originalWorkspaceContext(conversation: conversation, conversationID: conversationID,
            modelContext: modelContext, temporary: temporary, runID: runID)
        return try HanlinAgentWorkspaceAccess(context: context) { [weak self, weak conversation] in
            guard let self, let conversation else { throw HanlinHostError.staleContext }
            let current = try self.originalWorkspaceContext(conversation: conversation, conversationID: conversationID,
                modelContext: modelContext, temporary: temporary, runID: runID)
            guard current.appSessionID == context.appSessionID,
                  current.agentWorkspace == context.agentWorkspace else { throw HanlinHostError.staleContext }
            return current
        }
    }

    private func originalWorkspaceContext(conversation: ChatRecords, conversationID: UUID,
                                         modelContext: ModelContext, temporary: Bool,
                                         runID: UUID) throws -> HanlinHostCallContext {
        guard let root = try canonicalPresentationSnapshot(conversation: conversation,
            conversationID: conversationID, modelContext: modelContext, temporary: temporary) else {
            throw HanlinHostError.invalidRecord
        }
        let children = try canonicalPresentationChildSnapshots(conversation: conversation,
            conversationID: conversationID, modelContext: modelContext, temporary: temporary)
        return try HanlinAgentWorkspaceAccess.originalContext(root: root, children: children,
            runID: runID, temporary: temporary)
    }
}
