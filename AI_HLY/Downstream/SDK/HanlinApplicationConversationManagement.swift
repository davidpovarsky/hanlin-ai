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
        id != nil && (!(messages ?? []).isEmpty || !(input ?? "").isEmpty || quotationDraftData != nil)
    }
}

/// A chat that a host kept in its own format, ready to become a hosted chat.
/// The host reads its files and fills this in; the SDK never sees the files.
public struct HanlinHostedConversationImport: Sendable {
    /// What a tool returned at the time. Shown to the reader only: it is not
    /// sent to the model, and nothing in it can run again.
    public struct ToolResult: Sendable {
        public enum Status: Sendable { case completed, failed, interrupted }
        public var title: String
        public var input: String?
        public var output: String?
        public var status: Status

        public init(title: String, input: String? = nil, output: String? = nil, status: Status = .completed) {
            self.title = title
            self.input = input
            self.output = output
            self.status = status
        }
    }

    public struct Message: Sendable {
        public enum Role: Sendable { case user, assistant }
        public var id: UUID
        public var role: Role
        public var text: String
        public var date: Date
        /// The name of the model that wrote an answer, if the host kept it.
        public var modelName: String?
        public var reasoning: String?
        /// A tapped source goes to `hanlinOpenSource`, as in any chat.
        public var sources: [HanlinTappedSource]
        public var toolResults: [ToolResult]
        /// An answer that was cut off. It is shown as interrupted and never resent.
        public var isUnfinished: Bool

        public init(id: UUID, role: Role, text: String, date: Date, modelName: String? = nil,
                    reasoning: String? = nil, sources: [HanlinTappedSource] = [],
                    toolResults: [ToolResult] = [], isUnfinished: Bool = false) {
            self.id = id
            self.role = role
            self.text = text
            self.date = date
            self.modelName = modelName
            self.reasoning = reasoning
            self.sources = sources
            self.toolResults = toolResults
            self.isUnfinished = isUnfinished
        }
    }

    /// The largest chat that is imported, as counted by `byteCount`. The same
    /// limit applies to a chat's own model history (`HanlinAppConversationStore`).
    public static let maximumByteCount = 4 * 1_048_576

    public var conversationID: UUID
    public var title: String?
    /// When the chat was last changed; it sets the place in the history list.
    public var lastEdited: Date
    /// In reading order. The order is kept even where dates are equal or go back.
    public var messages: [Message]
    /// Text the reader had written and not sent.
    public var draft: String?

    public init(conversationID: UUID, title: String?, lastEdited: Date, messages: [Message], draft: String? = nil) {
        self.conversationID = conversationID
        self.title = title
        self.lastEdited = lastEdited
        self.messages = messages
        self.draft = draft
    }

    /// All text in the chat, with a fixed share for each message and tool result
    /// so that a great many tiny ones count as well.
    public var byteCount: Int {
        func size(_ texts: String?...) -> Int { texts.reduce(0) { $0 + ($1?.utf8.count ?? 0) } }
        return messages.reduce(size(title, draft)) { total, message in
            let sources = message.sources.reduce(0) { $0 + size($1.title, $1.reference, $1.url?.absoluteString) }
            let tools = message.toolResults.reduce(0) { $0 + 256 + size($1.title, $1.input, $1.output) }
            return total + 256 + size(message.text, message.reasoning, message.modelName) + sources + tools
        }
    }
}

public enum HanlinHostedImportOutcome: Sendable {
    case imported
    /// The chat is already here. Nothing was changed, also if it was continued since.
    case alreadyImported
    /// It was imported once and the reader deleted it. It does not come back.
    case deletedByReader
    /// Nothing was imported. The host can still show its own copy, read-only.
    case tooLarge(byteCount: Int, limit: Int)
    /// Nothing was imported. Trying again later is safe.
    case failed(any Error)
}

public extension HanlinApplicationContext {
    /// Brings a host's old chat in as a hosted chat of `namespace`. It then opens
    /// with `openHostedConversation(session:)`, without an external `store`, and
    /// its messages are the model's context like those of any other chat.
    ///
    /// Safe to call again for every chat on each launch. It does not throw, so one
    /// bad chat cannot stop a loop over the others.
    func importHostedConversation(_ chat: HanlinHostedConversationImport,
                                  in namespace: HanlinConversationNamespace) -> HanlinHostedImportOutcome {
        do { return try performImport(chat, owner: HanlinHostedConversation.ownerDigest(namespace)) }
        catch { return .failed(error) }
    }

    private func performImport(_ chat: HanlinHostedConversationImport, owner: Data) throws -> HanlinHostedImportOutcome {
        let context = modelContainer.mainContext, id = chat.conversationID
        let rows = try context.fetch(FetchDescriptor<ChatRecords>(predicate: #Predicate { $0.id == id }))
        guard rows.count <= 1 else { throw HanlinApplicationError.duplicateConversation(id) }
        let existing = rows.first
        // The same UUID under another owner is not this host's chat to fill or judge.
        guard existing == nil || existing?.hostedScopeDigest == owner else { throw HanlinHostError.staleContext }
        let wasImported = try context.fetchCount(FetchDescriptor<HostedImportReceipt>(
            predicate: #Predicate { $0.conversationID == id && $0.ownerDigest == owner })) > 0
        if wasImported { return existing == nil ? .deletedByReader : .alreadyImported }

        // Opening a chat saves an empty row at once. One opened before the import
        // must not block it, but its screen has to close first.
        if let existing, !existing.isListedInHostedHistory, hostedConversations[id] != nil {
            throw HanlinHostError.duplicateInvocation
        }
        let isNew = existing?.isListedInHostedHistory != true
        if isNew {
            guard Set(chat.messages.map(\.id)).count == chat.messages.count,
                  !chat.messages.isEmpty || chat.draft?.isEmpty == false else { throw HanlinHostError.invalidRecord }
            let size = chat.byteCount, limit = HanlinHostedConversationImport.maximumByteCount
            guard size <= limit else { return .tooLarge(byteCount: size, limit: limit) }
        }

        // Unrelated edits are saved first, so that the rollback below undoes only the import.
        if context.hasChanges { try context.save() }
        do {
            if isNew {
                let record = existing ?? ChatRecords(id: id, name: nil, type: "chat")
                if existing == nil { context.insert(record) }
                record.hostedScopeDigest = owner
                chat.fill(record, in: context)
            }
            // In the same save as the chat: without it, a deleted chat would return.
            context.insert(HostedImportReceipt(ownerDigest: owner, conversationID: id))
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
        return isNew ? .imported : .alreadyImported
    }
}

@MainActor
private extension HanlinHostedConversationImport {
    func fill(_ record: ChatRecords, in context: ModelContext) {
        let title = title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        record.name = title.isEmpty ? HanlinConversationCreation.defaultTitle : title
        record.metadataWasManuallyEdited = !title.isEmpty
        record.lastEdited = min(lastEdited, .now)
        record.input = draft ?? ""

        var rows: [(message: ChatMessages, date: Date)] = []
        for message in messages {
            let row = message.row
            // As when a live answer is stopped: an empty one leaves only the notice.
            if !message.isUnfinished || !message.isEmpty { rows.append((row, message.date)) }
            if message.isUnfinished {
                rows.append((ChatMessages(role: "information", text: HanlinConversationStreamProjection.interruptedText,
                    modelName: "system", modelDisplayName: "system"), message.date))
            }
        }
        // The chat sorts by date alone. Equal dates would shuffle messages, and a
        // date in the future would put them after whatever is written next.
        let step = 0.001, now = Date.now
        var previous = Date.distantPast
        for (index, row) in rows.enumerated() {
            let latest = now.addingTimeInterval(-step * Double(rows.count - index))
            previous = max(min(row.date, latest), previous.addingTimeInterval(step))
            row.message.timestamp = previous
            row.message.record = record
            context.insert(row.message)
        }
    }
}

@MainActor
private extension HanlinHostedConversationImport.Message {
    var isEmpty: Bool {
        text.isEmpty && (reasoning ?? "").isEmpty && sources.isEmpty && toolResults.isEmpty
    }

    var row: ChatMessages {
        let row = ChatMessages(id: id, role: role == .user ? "user" : "assistant", text: text,
            reasoning: reasoning ?? "", modelName: modelName, modelDisplayName: modelName, timestamp: date)
        guard role == .assistant else { return row }
        if !sources.isEmpty {
            row.resources = sources.map {
                Resource(icon: "", title: $0.title ?? $0.reference ?? "", link: $0.url?.absoluteString ?? "")
            }
        }
        guard !toolResults.isEmpty || isUnfinished else { return row }
        // A run is never part of a request, so the model does not get the results.
        // `toolContent` would hold only one of them.
        var run = LegacyAgentActivityAdapter.run(for: [row])
            ?? AgentRun(schemaVersion: 1, groupID: row.groupID, startedAt: date, completedAt: date)
        run.status = isUnfinished ? .cancelled : .completed
        let firstStep = run.steps.count
        run.steps += toolResults.enumerated().map { index, tool in
            // The activity list leaves out every kind that is not a tool or a source.
            AgentActivityStep(externalID: "call:imported-\(index)", sequence: firstStep + index,
                kind: .toolCall, title: tool.title, subtitle: tool.title, status: tool.status.activity,
                startedAt: date, completedAt: date, input: tool.input, output: tool.output)
        }
        row.agentRun = run
        return row
    }
}

private extension HanlinHostedConversationImport.ToolResult.Status {
    var activity: AgentActivityStatus {
        switch self {
        case .completed: .completed
        case .failed: .failed
        case .interrupted: .cancelled
        }
    }
}
