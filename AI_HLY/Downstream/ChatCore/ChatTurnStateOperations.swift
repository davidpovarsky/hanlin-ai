import Foundation
import HanlinHostContracts
import SwiftData

@MainActor
enum ChatTurnStateOperations {

    @discardableResult
    static func upsertSearchMessage(
        existing: ChatMessages?,
        text: String,
        searchEngine: String?,
        assistantMessage: ChatMessages,
        record: ChatRecords,
        in chatTemps: inout [ChatMessages]
    ) -> ChatMessages {
        if let existing {
            existing.text = text
            if let searchEngine, !searchEngine.isEmpty {
                existing.searchEngine = searchEngine
            }
            if !chatTemps.contains(where: { $0.id == existing.id }) {
                if let assistantIndex = chatTemps.firstIndex(where: { $0.id == assistantMessage.id }) {
                    chatTemps.insert(existing, at: assistantIndex)
                } else {
                    chatTemps.append(existing)
                }
            }
            return existing
        }

        let searchMsg = ChatMessages(
            role: "search",
            text: text,
            searchEngine: searchEngine,
            modelName: "system",
            modelDisplayName: "system",
            timestamp: Date(),
            record: record
        )
        if let assistantIndex = chatTemps.firstIndex(where: { $0.id == assistantMessage.id }) {
            chatTemps.insert(searchMsg, at: assistantIndex)
        } else {
            chatTemps.append(searchMsg)
        }
        return searchMsg
    }

    /// The original display-only operation remains available to local callers.
    /// Persisted UI retries use the throwing original-writer overload below.
    @discardableResult
    static func cleanupTurnForRetry(
        targetMessage: ChatMessages,
        chatTemps: inout [ChatMessages]
    ) -> Bool {
        guard let range = retryRange(targetMessage: targetMessage, messages: chatTemps) else { return false }
        chatTemps.removeSubrange(range)
        return true
    }

    /// Complete the original synchronous save before publishing removal or
    /// starting a new request. No queued deletion can race the following turn.
    @MainActor
    @discardableResult
    static func cleanupTurnForRetry(
        targetMessage: ChatMessages,
        chatTemps: inout [ChatMessages],
        record: ChatRecords,
        context: ModelContext,
        temporary: Bool,
        scope: HanlinApplicationLegacyWriteAuthority.MutationScope
    ) throws -> Bool {
        guard let range = retryRange(targetMessage: targetMessage, messages: chatTemps) else { return false }
        guard let current = chatTemps.last(where: { $0.id == targetMessage.id }),
              current === targetMessage else { throw HanlinHostError.staleContext }
        try HanlinConversationMutation.requireOriginal(record, in: context, temporary: temporary)
        let removed = Array(chatTemps[range])
        guard removed.allSatisfy({ row in
            guard !row.isDeleted else { return false }
            if row.modelContext === context { return row.record === record }
            // An original detached error/display row has no persistent write.
            return row.modelContext == nil && (row.record == nil || row.record === record)
        }) else { throw HanlinHostError.staleContext }

        if temporary && record.modelContext == nil {
            guard removed.allSatisfy({ $0.modelContext == nil }) else { throw HanlinHostError.staleContext }
            let removedObjects = Set(removed.map { ObjectIdentifier($0) })
            record.messages = (record.messages ?? []).filter { !removedObjects.contains(ObjectIdentifier($0)) }
        } else {
            try scope.perform(on: record, in: context) { save in
                try deleteStoredMessages(removed, from: record, in: context, save: save)
            }
        }
        // A failed admission/save leaves the caller's array intact and prevents
        // retry admission. Other pending edits are never broadly rolled back.
        chatTemps.removeSubrange(range)
        return true
    }

    /// Delete only the original rows captured by this visible message action.
    /// A successful original-writer save precedes any visible list removal.
    @discardableResult
    static func deleteMessages(
        targetMessage: ChatMessages,
        originalGroup: [ChatMessages],
        chatTemps: inout [ChatMessages],
        record: ChatRecords,
        context: ModelContext,
        temporary: Bool,
        scope: HanlinApplicationLegacyWriteAuthority.MutationScope
    ) throws -> Bool {
        guard !originalGroup.isEmpty else { return false }
        let removedObjects = Set(originalGroup.map { ObjectIdentifier($0) })
        let visibleByID = Dictionary(grouping: chatTemps, by: \.id)
        guard removedObjects.count == originalGroup.count,
              originalGroup.contains(where: { $0 === targetMessage }),
              originalGroup.allSatisfy({ row in
                  guard let visible = visibleByID[row.id], visible.count == 1 else { return false }
                  return visible.first === row
              }) else { throw HanlinHostError.staleContext }
        if targetMessage.role == "assistant" {
            guard originalGroup.allSatisfy({
                $0.role == "assistant" && $0.groupID == targetMessage.groupID
            }) else { throw HanlinHostError.staleContext }
        } else {
            guard originalGroup.count == 1 else { throw HanlinHostError.staleContext }
        }
        try HanlinConversationMutation.requireOriginal(record, in: context, temporary: temporary)
        guard originalGroup.allSatisfy({ row in
            guard !row.isDeleted else { return false }
            if row.modelContext === context { return row.record === record }
            return row.modelContext == nil && (row.record == nil || row.record === record)
        }) else { throw HanlinHostError.staleContext }

        if temporary && record.modelContext == nil {
            guard originalGroup.allSatisfy({ $0.modelContext == nil }) else { throw HanlinHostError.staleContext }
            record.messages = (record.messages ?? []).filter { !removedObjects.contains(ObjectIdentifier($0)) }
        } else {
            try scope.perform(on: record, in: context) { save in
                try deleteStoredMessages(originalGroup, from: record, in: context, save: save)
            }
        }
        // Failed admission/save preserves the displayed list. Do not roll back
        // unrelated edits, or report a successful delete before durable save.
        chatTemps.removeAll { removedObjects.contains(ObjectIdentifier($0)) }
        return true
    }

    private static func deleteStoredMessages(
        _ rows: [ChatMessages], from record: ChatRecords, in context: ModelContext,
        save: () throws -> Void
    ) throws {
        // Match clearOriginalHistory's checkpoint inside the captured write scope.
        // Detached display rows do not own a persisted quote source.
        let stored = rows.filter { $0.modelContext === context }
        guard !stored.isEmpty else { return try save() }
        if context.hasChanges { try save() }
        do {
            try HanlinDraftPersistence.removeStoredQuotes(from: record, messageIDs: Set(stored.map(\.id)))
            for row in stored { context.delete(row) }
            try save()
        } catch {
            context.rollback()
            throw error
        }
    }

    private static func retryRange(targetMessage: ChatMessages, messages: [ChatMessages]) -> Range<Int>? {
        guard targetMessage.forkDisplayOnly != true,
              let tempIndex = messages.lastIndex(where: { $0.id == targetMessage.id }),
              messages[tempIndex].forkDisplayOnly != true else { return nil }
        var groupStart = tempIndex
        while groupStart > 0 {
            guard let previous = messages[safe: groupStart - 1] else { break }
            if previous.role != "user" { groupStart -= 1 }
            else { break }
        }
        return groupStart..<messages.count
    }

}
