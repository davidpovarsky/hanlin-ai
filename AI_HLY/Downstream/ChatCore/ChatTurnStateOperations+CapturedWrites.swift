import Foundation
import HanlinHostContracts
import SwiftData

extension ChatTurnStateOperations {
    /// The original mounted row identity is shared by suspended UI mutations.
    /// It is observed across row/context/router/Scene changes without creating another owner.
    struct MutationOrigin: Equatable {
        let recordObject: ObjectIdentifier
        let contextObject: ObjectIdentifier
        let routeObject: ObjectIdentifier?
        let conversationID: UUID?
        let temporary: Bool
        let sceneID: UUID
        let suppliedSceneID: UUID?

        init(record: ChatRecords, context: ModelContext, temporary: Bool,
             sceneID: UUID, suppliedSceneID: UUID?, route: HanlinActiveComposerSessionBridge? = nil) {
            recordObject = ObjectIdentifier(record)
            contextObject = ObjectIdentifier(context)
            routeObject = route.map { ObjectIdentifier($0) }
            conversationID = record.id
            self.temporary = temporary
            self.sceneID = sceneID
            self.suppliedSceneID = suppliedSceneID
        }
    }

    // Preserve the existing import request and authored fixture names.
    typealias ImportOrigin = MutationOrigin

    struct ImportRequest {
        let id = UUID()
        let record: ChatRecords
        let context: ModelContext
        let origin: ImportOrigin
        let scope: HanlinApplicationLegacyWriteAuthority.MutationScope
        private weak var originalRoute: HanlinActiveComposerSessionBridge?

        init(record: ChatRecords, context: ModelContext, temporary: Bool,
             sceneID: UUID, suppliedSceneID: UUID?,
             route: HanlinActiveComposerSessionBridge? = nil,
             scope: HanlinApplicationLegacyWriteAuthority.MutationScope) {
            self.record = record
            self.context = context
            self.originalRoute = route
            origin = .init(record: record, context: context, temporary: temporary,
                sceneID: sceneID, suppliedSceneID: suppliedSceneID, route: route)
            self.scope = scope
        }

        @MainActor
        func isCurrent(activeID: UUID?, currentOrigin: ImportOrigin?, sceneAdmitted: Bool,
                       expectedActiveSessionID: UUID? = nil) -> Bool {
            guard sceneAdmitted, activeID == id, currentOrigin == origin else { return false }
            if let routeObject = origin.routeObject {
                guard let originalRoute, ObjectIdentifier(originalRoute) == routeObject,
                      expectedActiveSessionID == (origin.conversationID ?? origin.sceneID),
                      originalRoute.expectedActiveSessionID == (origin.conversationID ?? origin.sceneID)
                else { return false }
            }
            return true
        }

        @MainActor
        func requireCurrent(activeID: UUID?, currentOrigin: ImportOrigin?, sceneAdmitted: Bool,
                            expectedActiveSessionID: UUID? = nil) throws {
            guard isCurrent(activeID: activeID, currentOrigin: currentOrigin, sceneAdmitted: sceneAdmitted,
                            expectedActiveSessionID: expectedActiveSessionID)
            else { throw HanlinHostError.staleContext }
            try HanlinConversationMutation.requireOriginal(record, in: context, temporary: origin.temporary)
            if !(origin.temporary && record.modelContext == nil) {
                try scope.perform(on: record, in: context) { _ in }
            }
        }
    }


    /// Import into the same original row only after its captured writer admits
    /// the mutation. The visible list is published after the original save.
    @discardableResult
    static func appendImportedMessages(
        _ imported: [ChatMessages],
        chatTemps: inout [ChatMessages],
        record: ChatRecords,
        context: ModelContext,
        temporary: Bool,
        scope: HanlinApplicationLegacyWriteAuthority.MutationScope
    ) throws -> Bool {
        guard !imported.isEmpty else { return false }
        try HanlinConversationMutation.requireOriginal(record, in: context, temporary: temporary)
        let importedIDs = Set(imported.map(\.id))
        let visibleIDs = Set(chatTemps.map(\.id))
        guard importedIDs.count == imported.count, importedIDs.isDisjoint(with: visibleIDs),
              Set(imported.map { ObjectIdentifier($0) }).count == imported.count,
              imported.allSatisfy({ !$0.isDeleted && $0.modelContext == nil && $0.record == nil })
        else { throw HanlinHostError.staleContext }

        func updatePreview() {
            guard let last = imported.last else { return }
            record.infoDescription = String(last.text?.prefix(90) ?? "")
            record.lastEdited = last.timestamp
        }
        if temporary && record.modelContext == nil {
            let originalMessages = record.messages ?? []
            for row in imported { row.record = record }
            // Explicitly keep the detached inverse exactly once.
            record.messages = originalMessages + imported
            updatePreview()
        } else {
            try scope.perform(on: record, in: context) { save in
                for row in imported {
                    row.record = record
                    context.insert(row)
                }
                updatePreview()
                try save()
            }
        }
        // Admission/save failure leaves this array unchanged. Never roll back
        // other pending edits or claim an import completed before durable save.
        chatTemps.append(contentsOf: imported)
        return true
    }


    /// Admit the original send's first mutations without adding a startup save.
    /// The existing stream projection retains this exact captured scope and owns
    /// the original batched persistence boundary.
    static func stageSendingMessages(
        user: ChatMessages?,
        assistant: ChatMessages,
        chatTemps: inout [ChatMessages],
        record: ChatRecords,
        context: ModelContext,
        temporary: Bool,
        clearCapabilityDraft: Bool,
        quoteWriter: HanlinDraftPersistence.CapturedWriter? = nil,
        scope: HanlinApplicationLegacyWriteAuthority.MutationScope
    ) throws {
        try HanlinConversationMutation.requireOriginal(record, in: context, temporary: temporary)
        let added = [user].compactMap { $0 } + [assistant]
        let addedIDs = Set(added.map(\.id))
        guard assistant.role == "assistant", user == nil || user?.role == "user",
              addedIDs.count == added.count,
              Set(added.map { ObjectIdentifier($0) }).count == added.count,
              addedIDs.isDisjoint(with: Set(chatTemps.map(\.id))),
              added.allSatisfy({ !$0.isDeleted && $0.modelContext == nil && $0.record == nil }),
              chatTemps.allSatisfy({ row in
                  !row.isDeleted && (
                    (row.record === record && (row.modelContext == nil || row.modelContext === context)) ||
                    (row.role == "information" && row.record == nil && row.modelContext == nil))
              })
        else { throw HanlinHostError.staleContext }

        let detachedTemporary = temporary && record.modelContext == nil
        if detachedTemporary {
            guard chatTemps.allSatisfy({ $0.modelContext == nil }) else { throw HanlinHostError.staleContext }
            let originalMessages = record.messages ?? []
            for row in added { row.record = record }
            record.messages = originalMessages + added
            if clearCapabilityDraft { record.capabilityDraftData = nil }
        } else {
            try scope.perform(on: record, in: context) { _ in
                if clearCapabilityDraft, !temporary, let user, user.quoteAttachmentsData != nil {
                    guard let quoteWriter else { throw HanlinHostError.staleContext }
                    try quoteWriter.stageQuotes(user: user, record: record, context: context)
                }
                for row in added {
                    row.record = record
                    context.insert(row)
                }
                if clearCapabilityDraft { record.capabilityDraftData = nil }
            }
        }
        chatTemps.append(contentsOf: added)
    }

    /// Update only the existing inline action's activity row under the writer
    /// captured before its original Owner awaited. A nil run is validation-only.
    static func updateInlineAgentRun(
        _ run: AgentRun?,
        originalRunID: UUID,
        source: ChatMessages,
        activity: ChatMessages,
        chatTemps: [ChatMessages],
        record: ChatRecords,
        context: ModelContext,
        temporary: Bool,
        scope: HanlinApplicationLegacyWriteAuthority.MutationScope,
        commit: Bool
    ) throws {
        try HanlinConversationMutation.requireOriginal(record, in: context, temporary: temporary)
        let sourceRows = chatTemps.filter { $0.id == source.id }
        let activityRows = chatTemps.filter { $0.id == activity.id }
        guard source.role == "assistant", sourceRows.count == 1, sourceRows.first === source,
              activityRows.count == 1, activityRows.first === activity,
              !source.isDeleted, !activity.isDeleted,
              source.groupID == activity.groupID,
              activity.agentRun?.id == originalRunID,
              activity.agentRun?.groupID == source.groupID,
              run == nil || (run?.id == originalRunID && run?.groupID == source.groupID)
        else { throw HanlinHostError.staleContext }
        let detachedTemporary = temporary && record.modelContext == nil
        guard [source, activity].allSatisfy({ row in
            row.record === record &&
                (detachedTemporary ? row.modelContext == nil : row.modelContext === context)
        }) else { throw HanlinHostError.staleContext }
        if detachedTemporary {
            if let run { activity.agentRun = run }
        } else {
            try scope.perform(on: record, in: context) { save in
                if let run { activity.agentRun = run }
                if commit && !temporary { try save() }
            }
        }
    }
}
