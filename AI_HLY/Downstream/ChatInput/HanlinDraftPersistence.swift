import Combine
import SwiftData
import SwiftUI
import HanlinChatUI
import HanlinPresentationKit
import HanlinHostContracts
import HanlinPlatformContracts

/// Internal observation of the original SwiftUI task, with no default observer.
/// The captured activation identifies one entry/completion pair; it grants no write authority.
enum HanlinDraftPersistenceTaskEvent: Equatable, Sendable {
    case entered(activationID: UUID)
    case finished(activationID: UUID)
}

private struct HanlinDraftPersistenceTaskObserverKey: EnvironmentKey {
    static let defaultValue: (@MainActor @Sendable (HanlinDraftPersistenceTaskEvent) -> Void)? = nil
}

extension EnvironmentValues {
    var hanlinDraftPersistenceTaskObserver: (@MainActor @Sendable (HanlinDraftPersistenceTaskEvent) -> Void)? {
        get { self[HanlinDraftPersistenceTaskObserverKey.self] }
        set { self[HanlinDraftPersistenceTaskObserverKey.self] = newValue }
    }
}

/// This small view is the only observer that persists draft keystrokes. Keeping
/// its dependency below ChatView prevents each edit rebuilding the transcript,
/// publishing a new compact endpoint and invalidating the history query.
@MainActor
struct HanlinDraftPersistence: View {
    let draft: HanlinComposerDraft
    let record: ChatRecords
    let temporary: Bool
    let writer: CapturedWriter?
    let activationID: UUID
    let origin: ChatTurnStateOperations.MutationOrigin
    let sceneAdmitted: Bool
    let onFailure: @MainActor (UUID, any Error) -> Void
    @Environment(\.modelContext) private var context
    @Environment(\.hanlinDraftPersistenceTaskObserver) private var taskObserver

    private struct SaveKey: Equatable {
        let writerID: UUID?
        let activationID: UUID
        let origin: ChatTurnStateOperations.MutationOrigin
        let draftObject: ObjectIdentifier
        let revision: UUID
        let temporary: Bool
        let sceneAdmitted: Bool
        let attachments: [HanlinCapabilityAttachment]
        // String equality is canonically equivalent; encoded bytes retain exact edits.
        let capabilityBytes: Data?
    }

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .accessibilityHidden(true)
            .task(id: SaveKey(writerID: writer?.id, activationID: activationID, origin: origin,
                              draftObject: ObjectIdentifier(draft), revision: draft.snapshot.revision,
                              temporary: temporary, sceneAdmitted: sceneAdmitted,
                              attachments: draft.capabilitySnapshot,
                              capabilityBytes: try? Self.capabilityData(for: draft.capabilitySnapshot, quotes: draft.quoteSnapshot))) {
                // Capture the original recipient so teardown never retargets an older task.
                let observe = taskObserver
                defer { observe?(.finished(activationID: activationID)) }
                observe?(.entered(activationID: activationID))
                guard !Task.isCancelled, !temporary, let writer else { return }
                do {
                    guard let pending = try writer.begin(draft: draft, record: record, context: context,
                        origin: origin, sceneAdmitted: sceneAdmitted, temporary: temporary) else { return }
                    defer { writer.finish(pending) }
                    try await Task.sleep(for: .milliseconds(500))
                    try Task.checkCancellation()
                    _ = try writer.save(pending, draft: draft, record: record, context: context,
                        origin: origin, sceneAdmitted: sceneAdmitted, temporary: temporary)
                } catch is CancellationError {
                    // SwiftUI cancels obsolete delays; it never flushes an obsolete snapshot.
                } catch {
                    guard !Task.isCancelled,
                          writer.acceptsCallbacks(draft: draft, record: record, context: context,
                              origin: origin, sceneAdmitted: sceneAdmitted) else { return }
                    onFailure(writer.id, error)
                }
            }
    }

    /// The original observer and synchronous departure share one immutable
    /// capture. SwiftUI still owns the task; this is not another task queue/store.
    @MainActor
    final class CapturedWriter {
        /// Only the staged receipt can advance the terminal byte comparison,
        /// and only from the exact state captured before cancellation.
        @MainActor
        final class Retirement {
            private let ownerID: UUID
            private let revision: UUID
            private var bytes: Result<Data?, Error>

            init(_ draft: HanlinComposerDraft) {
                ownerID = draft.snapshot.ownerID
                revision = draft.snapshot.revision
                bytes = Result { try HanlinDraftPersistence.capabilityData(
                    for: draft.capabilitySnapshot, quotes: draft.quoteSnapshot) }
            }

            func matches(_ draft: HanlinComposerDraft) throws -> Bool {
                guard draft.snapshot.ownerID == ownerID, draft.snapshot.revision == revision else { return false }
                return try HanlinDraftPersistence.capabilityData(
                    for: draft.capabilitySnapshot, quotes: draft.quoteSnapshot) == bytes.get()
            }

            fileprivate func acknowledge(_ ids: Set<UUID>, in draft: HanlinComposerDraft) {
                guard (try? matches(draft)) == true else { return }
                bytes = Result { try HanlinDraftPersistence.capabilityData(for: draft.capabilitySnapshot,
                    quotes: draft.quoteSnapshot.filter { !ids.contains($0.id) }) }
            }
        }

        func captureRetirement(_ draft: HanlinComposerDraft) -> Retirement {
            let capture = Retirement(draft)
            guard draft === originalDraft, let record = originalRecord,
                  let context = originalContext, record.modelContext === context else { return capture }
            quoteSend?.observeRetirement(capture, of: draft, record: record)
            bridge?.observeQuoteRetirement(capture, of: draft, record: record, excluding: quoteSend)
            return capture
        }

        /// One receipt for the exact user row staged under the turn's original
        /// authority. It observes commits only and never performs a save.
        @MainActor
        final class QuoteSend {
            private struct Owner {
                weak var draft: HanlinComposerDraft?
                weak var retirement: Retirement?
            }
            private var owners: [UUID: Owner] = [:]
            private weak var user: ChatMessages?
            private weak var record: ChatRecords?
            private weak var context: ModelContext?
            private weak var bridge: HanlinActiveComposerSessionBridge?
            private let userID: UUID
            private let conversationID: UUID
            let quoteIDs: Set<UUID>
            private var observer: AnyCancellable?

            init(user: ChatMessages, record: ChatRecords, context: ModelContext,
                 conversationID: UUID, draft: HanlinComposerDraft, bridge: HanlinActiveComposerSessionBridge?) {
                self.user = user
                self.record = record
                self.context = context
                self.bridge = bridge
                self.userID = user.id
                self.conversationID = conversationID
                quoteIDs = Set(user.replyQuotes.map(\.id))
                owners[draft.snapshot.ownerID] = Owner(draft: draft)
                observer = NotificationCenter.default.publisher(for: ModelContext.didSave, object: context)
                    .sink { [weak self] notification in
                        // All writes to this exact main context run on MainActor.
                        let key = ModelContext.NotificationKey.insertedIdentifiers
                        let value = notification.userInfo?[key.rawValue] ?? notification.userInfo?[key]
                        let inserted = (value as? Set<PersistentIdentifier>)
                            ?? Set((value as? [PersistentIdentifier]) ?? [])
                        MainActor.assumeIsolated { self?.didSave(inserted) }
                    }
            }

            func observeRetirement(_ capture: Retirement, of draft: HanlinComposerDraft, record: ChatRecords) {
                let id = draft.snapshot.ownerID
                guard owners[id]?.draft === draft, follows(record),
                      draft.quoteSnapshot.contains(where: { quoteIDs.contains($0.id) }) else { return }
                owners[id]?.retirement = capture
            }

            func owns(_ ownerID: UUID) -> Bool { owners[ownerID] != nil }

            private func follows(_ row: ChatRecords) -> Bool {
                guard observer != nil, let context, let user, record === row,
                      !row.isDeleted, row.modelContext === context, row.id == conversationID,
                      !user.isDeleted, user.modelContext === context, user.record === row,
                      user.id == userID, user.role == "user" else { return false }
                return true
            }

            func inherit(from ownerID: UUID, into draft: HanlinComposerDraft, record: ChatRecords) {
                guard owns(ownerID), follows(record) else { return }
                owners[draft.snapshot.ownerID] = Owner(draft: draft)
            }

            func pendingIDs(for draft: HanlinComposerDraft, record: ChatRecords) -> Set<UUID> {
                guard owns(draft.snapshot.ownerID), follows(record), let context, let user,
                      context.insertedModelsArray.contains(where: { $0 === user }) else { return [] }
                return quoteIDs
            }

            private func didSave(_ inserted: Set<PersistentIdentifier>) {
                guard let record, let user, follows(record) else {
                    observer = nil
                    bridge?.forgetQuoteSend(self)
                    return
                }
                guard inserted.contains(user.persistentModelID),
                      Set(user.replyQuotes.map(\.id)) == quoteIDs else { return }
                observer = nil
                bridge?.acknowledgeQuotes(self, record: record, conversationID: conversationID)
                for (id, owner) in owners {
                    guard let draft = owner.draft, draft.snapshot.ownerID == id else { continue }
                    owner.retirement?.acknowledge(quoteIDs, in: draft)
                    for quote in draft.quoteSnapshot where quoteIDs.contains(quote.id) {
                        draft.removeQuote(id: quote.id)
                    }
                }
            }
        }

        private weak var bridge: HanlinActiveComposerSessionBridge?
        private var quoteSend: QuoteSend?

        func stageQuotes(user: ChatMessages, record: ChatRecords, context: ModelContext) throws {
            guard mounted, !isRetired, let draft = originalDraft, let id = record.id,
                  matches(draft: draft, record: record, context: context, origin: origin),
                  !user.replyQuotes.isEmpty,
                  user.replyQuotes == HanlinDraftPersistence.liveQuotes(draft.quoteSnapshot, in: record)
            else { throw HanlinHostError.staleContext }
            guard unsent(user.replyQuotes, draft: draft, record: record).count == user.replyQuotes.count
            else { throw HanlinHostError.unresolvedWrite }
            let receipt = QuoteSend(user: user, record: record, context: context,
                conversationID: id, draft: draft, bridge: bridge)
            invalidatePending()
            quoteSend = receipt
            bridge?.trackQuoteSend(receipt)
        }

        private func unsent(_ quotes: [HanlinMessageQuote], draft: HanlinComposerDraft,
                            record: ChatRecords) -> [HanlinMessageQuote] {
            guard !quotes.isEmpty else { return [] }
            let staged = quoteSend?.pendingIDs(for: draft, record: record) ?? []
            let inherited = bridge?.pendingQuoteIDs(for: draft, record: record) ?? []
            return quotes.filter { !staged.contains($0.id) && !inherited.contains($0.id) }
        }

        struct Pending {
            fileprivate let id = UUID()
            fileprivate let writerID: UUID
            fileprivate let revision: UUID
            fileprivate let text: String
            fileprivate let attachments: [HanlinCapabilityAttachment]
            fileprivate let quotes: [HanlinMessageQuote]
            fileprivate let capabilityBytes: Data?
            fileprivate let temporary: Bool
        }

        let id = UUID()
        let origin: ChatTurnStateOperations.MutationOrigin
        private weak var originalDraft: HanlinComposerDraft?
        private weak var originalRecord: ChatRecords?
        private weak var originalContext: ModelContext?
        private let scope: HanlinApplicationLegacyWriteAuthority.MutationScope
        private struct DelayedWrite {
            let pending: Pending
            var isFlushing = false
        }

        private var delayedWrite: DelayedWrite?
        private var mounted = false
        private(set) var isRetired = false
        private(set) var failure: (any Error)?
        var hasPendingWrite: Bool { pendingForSave != nil }

        private var pendingForSave: Pending? {
            guard let delayedWrite, !delayedWrite.isFlushing else { return nil }
            return delayedWrite.pending
        }

        init(draft: HanlinComposerDraft, record: ChatRecords, context: ModelContext,
             origin: ChatTurnStateOperations.MutationOrigin,
             scope: HanlinApplicationLegacyWriteAuthority.MutationScope,
             bridge: HanlinActiveComposerSessionBridge? = nil) {
            self.bridge = bridge
            originalDraft = draft; originalRecord = record; originalContext = context
            self.origin = origin; self.scope = scope
        }

        func matches(draft: HanlinComposerDraft, record: ChatRecords, context: ModelContext,
                     origin: ChatTurnStateOperations.MutationOrigin) -> Bool {
            originalDraft === draft && originalRecord === record && originalContext === context
                && self.origin == origin && record.id == origin.conversationID
        }

        func resume(draft: HanlinComposerDraft, record: ChatRecords, context: ModelContext,
                    origin: ChatTurnStateOperations.MutationOrigin, sceneAdmitted: Bool) throws {
            try requireBinding(draft: draft, record: record, context: context,
                               origin: origin, sceneAdmitted: sceneAdmitted)
            mounted = true
        }

        func pause() { mounted = false; invalidatePending() }
        func invalidatePending() { delayedWrite = nil }

        func retire() {
            isRetired = true
            pause()
            if failure == nil { failure = HanlinHostError.staleContext }
        }

        func acceptsCallbacks(draft: HanlinComposerDraft, record: ChatRecords, context: ModelContext,
                              origin: ChatTurnStateOperations.MutationOrigin, sceneAdmitted: Bool) -> Bool {
            mounted && !isRetired && sceneAdmitted
                && matches(draft: draft, record: record, context: context, origin: origin)
        }

        func begin(draft: HanlinComposerDraft, record: ChatRecords, context: ModelContext,
                   origin: ChatTurnStateOperations.MutationOrigin, sceneAdmitted: Bool,
                   temporary: Bool) throws -> Pending? {
            guard !temporary, acceptsCallbacks(draft: draft, record: record, context: context,
                origin: origin, sceneAdmitted: sceneAdmitted) else { return nil }
            do {
                try HanlinConversationMutation.requireOriginal(record, in: context, temporary: temporary)
                try scope.perform(on: record, in: context) { _ in }
                let snapshot = draft.snapshot
                let attachments = draft.capabilitySnapshot
                let pending = Pending(writerID: id, revision: snapshot.revision, text: snapshot.text,
                    attachments: attachments, quotes: draft.quoteSnapshot,
                    capabilityBytes: try HanlinDraftPersistence.capabilityData(for: attachments, quotes: draft.quoteSnapshot),
                    temporary: temporary)
                delayedWrite = .init(pending: pending)
                return pending
            } catch { throw remember(error) }
        }

        @discardableResult
        func save(_ pending: Pending, draft: HanlinComposerDraft, record: ChatRecords, context: ModelContext,
                  origin: ChatTurnStateOperations.MutationOrigin, sceneAdmitted: Bool,
                  temporary: Bool) throws -> Bool {
            // A finished/paused/superseded callback has no model access or error ownership.
            guard pending.writerID == id, pendingForSave?.id == pending.id,
                  acceptsCallbacks(draft: draft, record: record, context: context,
                      origin: origin, sceneAdmitted: sceneAdmitted) else { return false }
            do {
                try requireBinding(draft: draft, record: record, context: context,
                                   origin: origin, sceneAdmitted: sceneAdmitted)
                guard try matchesSnapshot(pending, draft: draft, temporary: temporary) else { return false }
                let remaining = unsent(pending.quotes, draft: draft, record: record)
                var validated = false
                let changed = try HanlinDraftPersistence.persistOriginalDraft(
                    text: pending.text, attachments: pending.attachments,
                    quotes: remaining,
                    record: record, in: context, scope: scope, temporary: temporary) {
                        guard self.pendingForSave?.id == pending.id,
                              remaining == self.unsent(pending.quotes, draft: draft, record: record),
                              self.acceptsCallbacks(draft: draft, record: record, context: context,
                                  origin: origin, sceneAdmitted: sceneAdmitted) else { return false }
                        validated = try self.matchesSnapshot(pending, draft: draft, temporary: temporary)
                        return validated
                    }
                guard validated else { return false }
                // Only an actual guarded successful save/no-op recovers an earlier failure.
                failure = nil
                return changed
            } catch { throw remember(error) }
        }

        func finish(_ pending: Pending) {
            if pending.writerID == id, delayedWrite?.pending.id == pending.id { delayedWrite = nil }
        }

        /// Suspend the delayed snapshot while saving the latest original draft.
        /// An unrelated pending write can block this attempt without invalidating
        /// the still-matching delayed save. A route cannot change its binding.
        @discardableResult
        func flushLatest(draft: HanlinComposerDraft, record: ChatRecords, context: ModelContext,
                         origin: ChatTurnStateOperations.MutationOrigin, sceneAdmitted: Bool,
                         temporary: Bool, preview: String? = nil,
                         commitPendingConversationChanges: Bool = false) throws -> Bool {
            let pending = pendingForSave
            delayedWrite = pending.map { DelayedWrite(pending: $0, isFlushing: true) }
            defer {
                if let pending, delayedWrite?.isFlushing == true, delayedWrite?.pending.id == pending.id {
                    delayedWrite = nil
                }
            }
            do {
                try requireBinding(draft: draft, record: record, context: context,
                                   origin: origin, sceneAdmitted: sceneAdmitted)
                let snapshot = draft.snapshot
                let attachments = draft.capabilitySnapshot
                let quotes = draft.quoteSnapshot
                let remaining = unsent(quotes, draft: draft, record: record)
                let bytes = try HanlinDraftPersistence.capabilityData(for: attachments, quotes: quotes)
                let changed = try HanlinDraftPersistence.persistOriginalDraft(
                    text: snapshot.text, attachments: attachments,
                    quotes: remaining,
                    record: record, in: context, scope: scope, temporary: temporary, preview: preview) {
                        try self.requireBinding(draft: draft, record: record, context: context,
                            origin: origin, sceneAdmitted: sceneAdmitted)
                        guard draft.snapshot.revision == snapshot.revision,
                              remaining == self.unsent(quotes, draft: draft, record: record),
                              try HanlinDraftPersistence.capabilityData(for: draft.capabilitySnapshot,
                                  quotes: draft.quoteSnapshot) == bytes else { throw HanlinHostError.staleContext }
                        return true
                    }
                // An initialized rich MESSAGE can be dirty while the draft/RECORD
                // is byte-identical. Terminal callers join the original queue,
                // then commit through this SAME captured writer authority.
                if commitPendingConversationChanges, record.modelContext != nil {
                    try scope.perform(on: record, in: context) { save in try save() }
                }
                failure = nil
                return changed
            } catch {
                if error as? HanlinHostError == .unresolvedWrite,
                   let pending, delayedWrite?.isFlushing == true, delayedWrite?.pending.id == pending.id,
                   acceptsCallbacks(draft: draft, record: record, context: context,
                       origin: origin, sceneAdmitted: sceneAdmitted),
                   (try? matchesSnapshot(pending, draft: draft, temporary: temporary)) == true {
                    delayedWrite = .init(pending: pending)
                }
                throw remember(error)
            }
        }

        private func matchesSnapshot(_ pending: Pending, draft: HanlinComposerDraft, temporary: Bool) throws -> Bool {
            guard !temporary, temporary == pending.temporary,
                  draft.snapshot.revision == pending.revision else { return false }
            return try HanlinDraftPersistence.capabilityData(for: draft.capabilitySnapshot, quotes: draft.quoteSnapshot) == pending.capabilityBytes
        }

        private func requireBinding(draft: HanlinComposerDraft, record: ChatRecords, context: ModelContext,
                                    origin: ChatTurnStateOperations.MutationOrigin, sceneAdmitted: Bool) throws {
            guard !isRetired, sceneAdmitted,
                  matches(draft: draft, record: record, context: context, origin: origin) else {
                retire()
                throw HanlinHostError.staleContext
            }
        }

        private func remember(_ error: any Error) -> any Error {
            if failure == nil { failure = error }
            return failure ?? error
        }
    }

    // Retain the original array format unless a quote requires the versioned payload.
    private struct StoredAttachments: Codable {
        let version: Int
        let capabilities: [HanlinCapabilityAttachment]
        let quotes: [HanlinMessageQuote]
    }

    static func savedAttachments(for record: ChatRecords) -> (capabilities: [HanlinCapabilityAttachment], quotes: [HanlinMessageQuote]) {
        guard !record.isDeleted, let data = record.capabilityDraftData else { return ([], []) }
        let decoder = JSONDecoder()
        if let legacy = try? decoder.decode([HanlinCapabilityAttachment].self, from: data) {
            return (legacy, [])
        }
        guard let stored = try? decoder.decode(StoredAttachments.self, from: data),
              stored.version == 1, let id = record.id, !stored.quotes.isEmpty,
              stored.quotes.allSatisfy({ $0.conversationID == id }) else { return ([], []) }
        return (stored.capabilities, liveQuotes(stored.quotes, in: record))
    }

    static func liveQuotes(_ quotes: [HanlinMessageQuote], in record: ChatRecords) -> [HanlinMessageQuote] {
        guard !quotes.isEmpty, !record.isDeleted, let id = record.id else { return [] }
        let sources = Set((record.messages ?? []).compactMap { row -> UUID? in
            guard !row.isDeleted, row.role == "assistant", row.record === record,
                  row.modelContext === record.modelContext else { return nil }
            return row.id
        })
        return quotes.filter { quote in
            quote.conversationID == id && sources.contains(quote.messageID) && HanlinMessageQuote(id: quote.id,
                conversationID: id, messageID: quote.messageID, text: quote.text,
                sourceBlockID: quote.sourceBlockID, sourcePartID: quote.sourcePartID,
                renderedText: quote.renderedText, range: quote.range) != nil
        }
    }

    /// Called only inside the original store's deletion scope, before its save.
    /// A nil set means clear history. Never write the mounted composer's snapshot here.
    static func removeStoredQuotes(from record: ChatRecords, messageIDs: Set<UUID>? = nil) throws {
        guard let data = record.capabilityDraftData,
              let stored = try? JSONDecoder().decode(StoredAttachments.self, from: data),
              stored.version == 1 else { return }
        let remaining = stored.quotes.filter {
            $0.conversationID == record.id && messageIDs?.contains($0.messageID) == false
        }
        guard remaining.count != stored.quotes.count else { return }
        record.capabilityDraftData = try capabilityData(for: stored.capabilities, quotes: remaining)
    }

    /// Replayed capabilities are indistinguishable from user edits here. Keep
    /// unknown bytes until an explicit store clear or admitted send removes them.
    static func preservingUnknownAttachments(_ existing: Data?, replacingWith encoded: Data?) -> Data? {
        guard let existing else { return encoded }
        let decoder = JSONDecoder()
        if (try? decoder.decode([HanlinCapabilityAttachment].self, from: existing)) != nil { return encoded }
        guard let stored = try? decoder.decode(StoredAttachments.self, from: existing),
              stored.version == 1 else { return existing }
        return encoded
    }

    // The terminal displayed owner compares this SAME canonical byte contract
    // before asking the captured writer to commit its final snapshot.
    static func capabilityData(for attachments: [HanlinCapabilityAttachment],
                               quotes: [HanlinMessageQuote] = []) throws -> Data? {
        guard !attachments.isEmpty || !quotes.isEmpty else { return nil }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        if !quotes.isEmpty {
            return try encoder.encode(StoredAttachments(version: 1, capabilities: attachments, quotes: quotes))
        }
        return try encoder.encode(attachments)
    }

    /// The original debounced observer and its synchronous save share one
    /// captured authority. Preserve exact UTF8 edits and encoded capabilities.
    @discardableResult
    static func persistOriginalDraft(
        text: String,
        attachments: [HanlinCapabilityAttachment],
        quotes: [HanlinMessageQuote] = [],
        record: ChatRecords,
        in context: ModelContext,
        scope: HanlinApplicationLegacyWriteAuthority.MutationScope,
        temporary: Bool = false,
        preview: String? = nil,
        stillCurrent: () throws -> Bool = { true }
    ) throws -> Bool {
        try HanlinConversationMutation.requireOriginal(record, in: context, temporary: temporary)
        func updateIfNeeded() throws -> Bool {
            let encoded = try capabilityData(for: attachments,
                quotes: temporary ? [] : liveQuotes(quotes, in: record))
            let data = preservingUnknownAttachments(record.capabilityDraftData, replacingWith: encoded)
            let sameText = record.input.map { $0.utf8.elementsEqual(text.utf8) } == true
            let samePreview = preview.map { value in
                record.infoDescription.map { $0.utf8.elementsEqual(value.utf8) } == true
            } ?? true
            // Matching in-memory values are not proof of a prior successful save.
            // Retry this original row's pending changes through the same authority.
            let originalObject = ObjectIdentifier(record)
            let originalHasPendingChanges = (context.changedModelsArray + context.insertedModelsArray)
                .contains { ObjectIdentifier($0) == originalObject }
            let needsUpdate = !sameText || record.capabilityDraftData != data || !samePreview
                || originalHasPendingChanges
            guard needsUpdate else { return false }
            record.input = text
            record.capabilityDraftData = data
            if let preview { record.infoDescription = preview }
            return true
        }
        if temporary && record.modelContext == nil { return try updateIfNeeded() }
        // Authority validation can synchronously re-enter the composer. Read
        // live sources and opaque bytes only after that validation returns.
        return try scope.perform(on: record, in: context) { save in
            guard try stillCurrent(), try updateIfNeeded() else { return false }
            try save()
            return true
        }
    }
}
