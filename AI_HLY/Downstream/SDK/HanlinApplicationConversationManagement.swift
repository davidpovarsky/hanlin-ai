import Foundation
import HanlinHostContracts
import SwiftData

public extension HanlinApplicationContext {
    /// Uses the original title edit and its optional information-row announcement.
    /// Empty titles throw; no new conversation or identifier is created.
    @discardableResult
    func renameConversation(_ conversationID: UUID, title: String,
                            announceChange: Bool = true) throws -> HanlinConversationSummary {
        let original = try record(conversationID)
        try HanlinConversationMutation.rename(original, title: title, announceChange: announceChange,
            in: modelContainer.mainContext)
        return HanlinConversationSummary(original)
    }

    @discardableResult
    func setConversationPinned(_ conversationID: UUID, isPinned: Bool) throws -> HanlinConversationSummary {
        let original = try record(conversationID)
        try HanlinConversationMutation.setPinned(original, isPinned: isPinned, in: modelContainer.mainContext)
        return HanlinConversationSummary(original)
    }

    /// Revokes original preparation, live turns, inline tools and consent before
    /// deleting the exact row and its original cascading messages. A failed save
    /// is returned to the host and rolls back this mutation.
    func deleteConversation(_ conversationID: UUID) throws {
        try HanlinConversationMutation.delete(record(conversationID), in: modelContainer.mainContext)
    }

    /// Preserves the original conversation title, draft, canvas and saved excerpts.
    /// The existing original-store transaction clears visible/canonical history
    /// together and keeps its empty revision barrier against delayed old writes.
    /// This is logical history deletion, not account or physical-backup erasure.
    @discardableResult
    func clearConversationHistory(_ conversationID: UUID) throws -> HanlinConversationMessageSnapshot {
        let replacement = try HanlinConversationMutation.clearHistory(record(conversationID),
            in: modelContainer.mainContext)
        return HanlinConversationMessageSnapshot(replacement)
    }
}

/// The saved chats of one host. `namespace` is the one its sessions carry; a chat
/// that belongs to another host, or to the application, is reported as not found.
public extension HanlinApplicationContext {
    /// Newest first, without chats that were opened but never written in.
    func hostedConversationSummaries(in namespace: HanlinConversationNamespace) throws -> [HanlinConversationSummary] {
        let owner: Data? = HanlinHostedConversation.ownerDigest(namespace)
        return try modelContainer.mainContext.fetch(FetchDescriptor<ChatRecords>(
            predicate: #Predicate { $0.hostedScopeDigest == owner },
            sortBy: [SortDescriptor(\ChatRecords.lastEdited, order: .reverse)]))
            .filter(\.isListedInHostedHistory).map(HanlinConversationSummary.init)
    }

    @discardableResult
    func renameHostedConversation(_ conversationID: UUID, in namespace: HanlinConversationNamespace,
                                  title: String) throws -> HanlinConversationSummary {
        try requireHostedConversation(conversationID, in: namespace)
        return try renameConversation(conversationID, title: title, announceChange: false)
    }

    /// Closes the chat if it is open, then deletes it for good. A host that keeps
    /// the history in its own store deletes its record there itself.
    func deleteHostedConversation(_ conversationID: UUID, in namespace: HanlinConversationNamespace) async throws {
        try requireHostedConversation(conversationID, in: namespace)
        if let mount = hostedConversations[conversationID] {
            // A failed last write of a chat being deleted must not keep it alive.
            try? await mount.revokeAndDrain()
        }
        try requireHostedConversation(conversationID, in: namespace)
        try deleteConversation(conversationID)
    }

    private func requireHostedConversation(_ conversationID: UUID, in namespace: HanlinConversationNamespace) throws {
        guard try record(conversationID).hostedScopeDigest == HanlinHostedConversation.ownerDigest(namespace) else {
            throw HanlinApplicationError.conversationNotFound(conversationID)
        }
    }
}

extension ChatRecords {
    /// Opening a hosted chat saves its row at once; an untouched one is not history.
    var isListedInHostedHistory: Bool {
        id != nil && (!(messages ?? []).isEmpty || !(input ?? "").isEmpty)
    }
}
