import Foundation
import SwiftUI
import SwiftData
import Observation
import HanlinPresentationKit
import HanlinRichUI
import HanlinComponentKit
import HanlinHostContracts
import SwiftStreamingMarkdown

/// Lives in the existing ChatView. SwiftData's original rows remain the sole
/// durable owner; rendering a history row never restores tool authority.
@MainActor @Observable
final class HanlinAppRichPresentation {
    @ObservationIgnored private var stores: [PresentationMessageIdentity: MessageOpenUIStateStore] = [:]
    @ObservationIgnored private var descriptor: HostPresentationDescriptor?
    @ObservationIgnored private var pendingSnapshotSaves: [PresentationMessageIdentity: PendingSnapshotWrite] = [:]
    @ObservationIgnored private var snapshotDrainWaiters: [CheckedContinuation<Void, Never>] = []
    @ObservationIgnored private var writeFailure: (any Error)?
    @ObservationIgnored private var snapshotCallbacksRetired = false
    @ObservationIgnored private let legacyWriteAuthority: HanlinApplicationLegacyWriteAuthority?
    @ObservationIgnored private let temporaryBinding: TemporaryOwnerBinding?

    /// Preserve the original application entry. Isolated original-store hosts
    /// can supply their real authority without installing a process runtime.
    init() { legacyWriteAuthority = nil; temporaryBinding = nil }
    init(legacyWriteAuthority: HanlinApplicationLegacyWriteAuthority) {
        self.legacyWriteAuthority = legacyWriteAuthority
        temporaryBinding = nil
    }
    init(temporaryOwner: HanlinTemporaryConversationOwner) {
        legacyWriteAuthority = nil
        temporaryBinding = TemporaryOwnerBinding(temporaryOwner)
    }

    /// Capture the particular lifetime, not a lookup by conversation UUID.
    /// A missing owner never falls back to the legacy detached-row behavior.
    @MainActor
    private struct TemporaryOwnerBinding {
        weak var owner: HanlinTemporaryConversationOwner?
        let identity: ObjectIdentifier
        let sceneID: UUID

        init(_ owner: HanlinTemporaryConversationOwner) {
            self.owner = owner; identity = ObjectIdentifier(owner); sceneID = owner.sceneID
        }

        var wasExplicitlyClosed: Bool {
            guard let owner, ObjectIdentifier(owner) == identity, owner.sceneID == sceneID else { return false }
            return owner.isClosed
        }

        func requireCurrent(conversation: ChatRecords, conversationID: UUID,
                            context: ModelContext? = nil, message: ChatMessages? = nil) throws
            -> HanlinTemporaryConversationOwner {
            guard let owner, ObjectIdentifier(owner) == identity, owner.sceneID == sceneID,
                  owner.record === conversation, owner.conversationID == conversationID,
                  context == nil || owner.context === context else { throw HanlinHostError.staleContext }
            try owner.requireCurrent()
            if let message, !owner.owns(message) { throw HanlinHostError.staleContext }
            return owner
        }
    }

    @MainActor
    private final class PendingSnapshotWrite {
        weak var message: ChatMessages?
        weak var conversation: ChatRecords?
        weak var store: MessageOpenUIStateStore?
        weak var context: ModelContext?
        let recordID: UUID?
        let conversationPersistentID: PersistentIdentifier
        let messagePersistentID: PersistentIdentifier
        let messageWasInserted: Bool
        let wasDetachedTemporary: Bool
        let temporaryBinding: TemporaryOwnerBinding?
        let scope: HanlinApplicationLegacyWriteAuthority.MutationScope
        var shouldSave: Bool
        var retirementSnapshot: MessagePresentationSnapshot?
        private var completion: Result<Void, any Error>?
        private var completionWaiters: [CheckedContinuation<Void, Never>] = []

        func finish(_ result: Result<Void, any Error>) {
            guard completion == nil else { return }
            completion = result
            let waiters = completionWaiters
            completionWaiters.removeAll()
            for waiter in waiters { waiter.resume() }
        }

        func drain() async throws {
            while completion == nil {
                await withCheckedContinuation { completionWaiters.append($0) }
            }
            try completion?.get()
        }

        init(store: MessageOpenUIStateStore, message: ChatMessages, conversation: ChatRecords,
             context: ModelContext, scope: HanlinApplicationLegacyWriteAuthority.MutationScope,
             temporary: Bool, temporaryBinding: TemporaryOwnerBinding?, save: Bool) {
            self.store = store; self.message = message; self.conversation = conversation
            self.context = context; self.scope = scope; self.shouldSave = save
            recordID = conversation.id
            conversationPersistentID = conversation.persistentModelID
            messagePersistentID = message.persistentModelID
            messageWasInserted = context.insertedModelsArray.contains { $0 === message }
            wasDetachedTemporary = temporary && message.modelContext == nil && conversation.modelContext == nil
            self.temporaryBinding = temporaryBinding
        }
    }

    private func captureWriteScope(for conversation: ChatRecords, in context: ModelContext)
        -> HanlinApplicationLegacyWriteAuthority.MutationScope {
        legacyWriteAuthority?.capturedScope(for: conversation, in: context)
            ?? HanlinApplicationLegacyWriteAuthority.capture(for: conversation, in: context)
    }

    var hasPendingSnapshotWrites: Bool { !pendingSnapshotSaves.isEmpty }

    /// Close callbacks on this same owner and freeze only already-queued values.
    /// A retained renderer may still mutate its store after its callback is removed.
    func retireSnapshotCallbacks() {
        guard !snapshotCallbacksRetired else { return }
        snapshotCallbacksRetired = true
        for queued in pendingSnapshotSaves.values {
            queued.retirementSnapshot = queued.store?.snapshot
        }
        for store in stores.values { store.onChange = nil }
    }

    /// Stop the original producer before awaiting this boundary. It joins the
    /// existing queue, including its actual errors; cancellation does not turn a
    /// queued writer into a successful drain. Initialization still uses
    /// save:false, so the producer must then perform its original guarded final
    /// flush/check before reporting a durable, clean cutover.
    func drainSnapshotWrites() async throws {
        while !pendingSnapshotSaves.isEmpty {
            await withCheckedContinuation { snapshotDrainWaiters.append($0) }
        }
        // Keep the first failure even if a later state or profile succeeds.
        if let writeFailure { throw writeFailure }
    }

    /// Capture only the original writes already queued at this synchronous
    /// request boundary. A reusable controller may admit a successor while the
    /// returned join is awaited; its new writes and failures are not adopted.
    /// This does not retire the presentation, enqueue a write, or refresh a permit.
    func captureSnapshotWritesForDrain() -> @MainActor () async throws -> Void {
        capturedSnapshotWriteJoin(Array(pendingSnapshotSaves.values), priorFailure: writeFailure)
    }

    /// A reusable controller captures this immediately after its original
    /// state(for:) call, before yielding. Exact object identities retain that
    /// request's queued result without adopting a predecessor's sticky failure.
    func captureSnapshotWritesForDrain(for message: ChatMessages, conversation: ChatRecords)
        -> @MainActor () async throws -> Void {
        let originals = pendingSnapshotSaves.values.filter {
            $0.message === message && $0.conversation === conversation
        }
        return capturedSnapshotWriteJoin(originals, priorFailure: nil)
    }

    private func capturedSnapshotWriteJoin(_ originalWrites: [PendingSnapshotWrite],
                                          priorFailure: (any Error)?)
        -> @MainActor () async throws -> Void {
        return {
            var firstFailure = priorFailure
            for queued in originalWrites {
                do { try await queued.drain() }
                catch { firstFailure = firstFailure ?? error }
            }
            if let firstFailure { throw firstFailure }
        }
    }

    private func recordWriteFailure(_ failure: any Error) {
        if writeFailure == nil { writeFailure = failure }
        reportError(failure.localizedDescription)
    }
    @ObservationIgnored private var pendingError: String?
    private(set) var error: String?

    private func appID(for conversation: ChatRecords) throws -> String {
        if let temporaryBinding {
            guard let id = conversation.id,
                  let appID = try temporaryBinding.requireCurrent(conversation: conversation, conversationID: id).appIdentifier
            else { throw HanlinHostError.staleContext }
            return appID
        }
        guard let container = conversation.modelContext?.container else { return "hanlin" }
        return HanlinApplicationContextRegistry.configuration(for: container).appIdentifier
    }

    func profile(for conversation: ChatRecords, conversationID: UUID) throws -> ResolvedPresentationProfile {
        _ = try temporaryBinding?.requireCurrent(conversation: conversation, conversationID: conversationID)
        if descriptor == nil { descriptor = try OpenUICatalogs.host(appID: appID(for: conversation), capabilities: ["original-host-actions"], motion: true, motionV2: true) }
        guard let descriptor else { throw PresentationResolutionError.profileUnavailable }
        let assignment = try conversation.presentationAssignmentData.map { try JSONDecoder().decode(ConversationPresentationAssignment.self, from: $0) }
        return try ProfileResolver.resolve(host: descriptor, conversationID: conversationID, assignment: assignment)
    }

    func select(_ profileID: String, conversation: ChatRecords, conversationID: UUID, context: ModelContext, temporary: Bool) {
        select(PresentationReference(profileID), conversation: conversation, conversationID: conversationID,
               context: context, temporary: temporary)
    }

    /// Keep the host-selected version when pinning a conversation presentation.
    func select(_ profile: PresentationReference, conversation: ChatRecords, conversationID: UUID,
                context: ModelContext, temporary: Bool) {
        guard !snapshotCallbacksRetired else { return }
        let scope = captureWriteScope(for: conversation, in: context)
        do {
            if temporaryBinding != nil && !temporary { throw HanlinHostError.staleContext }
            let owner = try temporaryBinding?.requireCurrent(conversation: conversation,
                conversationID: conversationID, context: context)
            let assignment = ConversationPresentationAssignment(conversationID: conversationID, profile: profile)
            if descriptor == nil { descriptor = try OpenUICatalogs.host(appID: appID(for: conversation), capabilities: ["original-host-actions"], motion: true, motionV2: true) }
            if let descriptor { _ = try ProfileResolver.resolve(host: descriptor, conversationID: conversationID, assignment: assignment) }
            let bytes = try JSONEncoder().encode(assignment)
            guard !conversation.isDeleted,
                  conversation.id == conversationID || (temporary && conversation.id == nil),
                  conversation.modelContext === context || (temporary && conversation.modelContext == nil)
            else { throw HanlinHostError.staleContext }
            if let owner {
                try owner.performMutation(on: conversation, in: context) { _ in
                    conversation.presentationAssignmentData = bytes
                }
            } else if temporary && conversation.modelContext == nil {
                // Only a detached object is an in-memory-only presentation.
                conversation.presentationAssignmentData = bytes
            } else {
                try HanlinConversationMutation.requireOriginal(conversation, in: context)
                try scope.perform(on: conversation, in: context) { save in
                    conversation.presentationAssignmentData = bytes
                    // A bound temporary row is still a managed mutation, even
                    // though the original temporary path never explicitly saves.
                    if !temporary { try save() }
                }
            }
            pendingError = nil
            if error != nil { error = nil }
        } catch { recordWriteFailure(error) }
    }

    func state(for message: ChatMessages, conversation: ChatRecords, conversationID: UUID,
               context: ModelContext, temporary: Bool) -> MessageOpenUIStateStore? {
        guard !snapshotCallbacksRetired else { return nil }
        do {
            if temporaryBinding != nil && !temporary { throw HanlinHostError.staleContext }
            _ = try temporaryBinding?.requireCurrent(conversation: conversation,
                conversationID: conversationID, context: context, message: message)
            let identity = PresentationMessageIdentity(appID: try appID(for: conversation), conversationID: conversationID, messageID: message.id)
            if let cached = stores[identity] { return cached }
            let snapshot: MessagePresentationSnapshot
            if let bytes = message.presentationSnapshotData {
                let saved = try JSONDecoder().decode(MessagePresentationSnapshot.self, from: bytes)
                guard saved.identity == identity else { throw PresentationResolutionError.conversationMismatch }
                snapshot = saved
            } else {
                snapshot = .init(identity: identity, profile: try profile(for: conversation, conversationID: conversationID))
            }
            let store = MessageOpenUIStateStore(snapshot: snapshot)
            store.onChange = { [weak self, weak message, weak conversation, weak store, weak context] snapshot in
                guard let self, let message, let conversation, let store, let context,
                      message.id == snapshot.identity.messageID else { return }
                self.scheduleSnapshot(store, message: message, conversation: conversation,
                    context: context, temporary: temporary, save: !temporary)
            }
            stores[identity] = store
            if message.presentationSnapshotData == nil {
                scheduleSnapshot(store, message: message, conversation: conversation,
                    context: context, temporary: temporary, save: false)
            }
            return store
        } catch { reportError(error.localizedDescription); return nil }
    }

    /// `state(for:)` is also used by the original bubble's body. Cache creation
    /// is unobserved; SwiftData writes and error publication wait for the next
    /// main-queue turn so they cannot mutate an in-progress SwiftUI update.
    private func scheduleSnapshot(_ store: MessageOpenUIStateStore, message: ChatMessages,
                                  conversation: ChatRecords, context: ModelContext,
                                  temporary: Bool, save: Bool) {
        guard !snapshotCallbacksRetired else { return }
        let identity = store.identity
        // Revocation may synchronously deliver the original producer's last
        // presentation event. It cannot enqueue another ephemeral write.
        if temporaryBinding?.wasExplicitlyClosed == true { return }
        do {
            if temporaryBinding != nil && !temporary { throw HanlinHostError.staleContext }
            _ = try temporaryBinding?.requireCurrent(conversation: conversation,
                conversationID: identity.conversationID, context: context, message: message)
        } catch { recordWriteFailure(error); return }
        if let queued = pendingSnapshotSaves[identity] {
            guard queued.message === message, queued.conversation === conversation,
                  queued.store === store, queued.context === context,
                  queued.temporaryBinding?.identity == temporaryBinding?.identity
            else { recordWriteFailure(HanlinHostError.staleContext); return }
            // Coalescing never refreshes the original queued writer's permit.
            queued.shouldSave = queued.shouldSave || save
            return
        }
        let queued = PendingSnapshotWrite(store: store, message: message, conversation: conversation,
            context: context, scope: captureWriteScope(for: conversation, in: context),
            temporary: temporary, temporaryBinding: temporaryBinding, save: save)
        pendingSnapshotSaves[identity] = queued
        DispatchQueue.main.async { [weak self, queued] in
            guard let self else {
                queued.finish(.failure(HanlinHostError.staleContext))
                return
            }
            var result: Result<Void, any Error> = .success(())
            defer {
                if self.pendingSnapshotSaves[identity] === queued {
                    self.pendingSnapshotSaves.removeValue(forKey: identity)
                }
                if self.pendingSnapshotSaves.isEmpty {
                    let waiters = self.snapshotDrainWaiters
                    self.snapshotDrainWaiters.removeAll()
                    waiters.forEach { $0.resume() }
                }
                queued.finish(result)
            }
            do {
                // Explicit close cancels this exact queued ephemeral writer.
                // Join its removal without claiming that it saved a snapshot.
                // Check this even for initialization and byte-identical data.
                if queued.temporaryBinding?.wasExplicitlyClosed == true { return }
                guard self.pendingSnapshotSaves[identity] === queued,
                      let message = queued.message, let conversation = queued.conversation,
                      let store = queued.store, let context = queued.context,
                      self.stores[identity] === store, store.identity == identity,
                      message.id == identity.messageID, !message.isDeleted, !conversation.isDeleted,
                      conversation.id == queued.recordID,
                      conversation.persistentModelID == queued.conversationPersistentID,
                      queued.recordID == identity.conversationID || (temporary && queued.recordID == nil),
                      message.record === conversation
                else { throw HanlinHostError.staleContext }
                let temporaryOwner = try queued.temporaryBinding?.requireCurrent(conversation: conversation,
                    conversationID: identity.conversationID, context: context, message: message)

                if queued.wasDetachedTemporary {
                    // Neither a later attachment nor a same-ID replacement
                    // may upgrade this originally detached writer's authority.
                    guard temporary, message.modelContext == nil, conversation.modelContext == nil,
                          message.persistentModelID == queued.messagePersistentID
                    else { throw HanlinHostError.staleContext }
                } else {
                    guard message.modelContext === context, conversation.modelContext === context
                    else { throw HanlinHostError.staleContext }
                    try self.requireOriginalMessage(queued, message: message, conversation: conversation, context: context)
                }

                // While live, initialization must retain newer admitted edits.
                // At terminal closure only the value frozen on this existing
                // queued writer is eligible; never fall back to a late mutation.
                let snapshot: MessagePresentationSnapshot
                if self.snapshotCallbacksRetired {
                    guard let original = queued.retirementSnapshot,
                          original.identity == identity else { throw HanlinHostError.staleContext }
                    snapshot = original
                } else {
                    snapshot = store.snapshot
                }
                let encoder = JSONEncoder()
                encoder.outputFormatting = [.sortedKeys]
                let bytes = try encoder.encode(snapshot)
                if let temporaryOwner {
                    try temporaryOwner.performMutation(on: conversation, in: context) { _ in
                        if message.presentationSnapshotData != bytes { message.presentationSnapshotData = bytes }
                    }
                } else if queued.wasDetachedTemporary {
                    if message.presentationSnapshotData != bytes { message.presentationSnapshotData = bytes }
                } else {
                    // Even a byte no-op must validate the captured writer before
                    // the producer may report a successful managed drain.
                    try queued.scope.perform(on: conversation, in: context) { save in
                        let changed = message.presentationSnapshotData != bytes
                        let messageIsPending = context.insertedModelsArray.contains { $0 === message }
                            || context.changedModelsArray.contains { $0 === message }
                        guard changed || (queued.shouldSave && !temporary && messageIsPending) else { return }
                        if changed { message.presentationSnapshotData = bytes }
                        if queued.shouldSave && !temporary { try save() }
                    }
                }
            } catch {
                result = .failure(error)
                self.recordWriteFailure(error)
            }
        }
    }

    private func requireOriginalMessage(_ queued: PendingSnapshotWrite, message: ChatMessages,
                                        conversation: ChatRecords, context: ModelContext) throws {
        try HanlinConversationMutation.requireOriginal(conversation, in: context)
        if context.insertedModelsArray.contains(where: { $0 === message }) {
            guard queued.messageWasInserted, message.persistentModelID == queued.messagePersistentID
            else { throw HanlinHostError.staleContext }
            return
        }
        // Only the same captured, originally inserted object may acquire its
        // permanent ID. Every committed row still joins its actual saved parent.
        guard queued.messageWasInserted || message.persistentModelID == queued.messagePersistentID
        else { throw HanlinHostError.staleContext }
        let reader = ModelContext(context.container)
        reader.autosaveEnabled = false
        let id = message.id
        var query = FetchDescriptor<ChatMessages>(predicate: #Predicate { $0.id == id })
        query.fetchLimit = 2
        let rows = try reader.fetch(query)
        guard rows.count == 1, let original = rows.first,
              original.persistentModelID == message.persistentModelID,
              original.record?.persistentModelID == queued.conversationPersistentID,
              original.record?.id == queued.recordID
        else { throw HanlinHostError.staleContext }
    }

    private func reportError(_ message: String) {
        guard error != message, pendingError != message else { return }
        pendingError = message
        DispatchQueue.main.async { [weak self] in
            guard let self, self.pendingError == message else { return }
            self.pendingError = nil
            if self.error != message { self.error = message }
        }
    }

    /// Reuses the original app's Markdown leaf override in every live OpenUI
    /// host. This function does not own message state or action dispatch.
    static func rendererConfiguration(
        messageText: String,
        savePersonal: (@MainActor @Sendable (ChatTextQuote) -> Void)? = nil,
        saveKnowledge: (@MainActor @Sendable (String) -> Void)? = nil,
        base: OpenUIRendererConfiguration = .bundled
    ) -> OpenUIRendererConfiguration {
        // The original local-preview policy rejects custom native mappings.
        guard base.policy == .live else { return base }
        let caller = base.nativeComponent
        let configuration = OpenUIRendererConfiguration(
            resourceDirectory: base.resourceDirectory,
            policy: base.policy,
            onPreviewAction: base.onPreviewAction,
            nativeComponent: { element, actions in
                if let view = caller?(element, actions) { return view }
                guard ["TextContent", "MarkDownRenderer", "Paragraph"].contains(element.typeName) else { return nil }
                return AnyView(ChatMarkdownView(text: element.properties["text"]?.string
                    ?? element.properties["textMarkdown"]?.string ?? "", messageText: messageText,
                    savePersonal: savePersonal, saveKnowledge: saveKnowledge))
            }, editorialStyle: base.editorialStyle, bundledPreviewImage: base.bundledPreviewImage)
        return HanlinOpenUIComponentOverride.applying(.suiss, to: configuration)
    }

    func instructions(conversation: ChatRecords, conversationID: UUID) -> String {
        do { return OpenUICatalogs.instructions(for: try profile(for: conversation, conversationID: conversationID)) }
        catch { reportError(error.localizedDescription); return "" }
    }
}

@MainActor struct HanlinRichMessageContext {
    let state: MessageOpenUIStateStore
    let isStreaming: Bool
    let perform: @MainActor (PresentationAction) async throws -> PresentationValue
}

private struct HanlinRichMessageKey: EnvironmentKey {
    static let defaultValue: HanlinRichMessageContext? = nil
}

extension EnvironmentValues {
    var hanlinRichMessageContext: HanlinRichMessageContext? {
        get { self[HanlinRichMessageKey.self] }
        set { self[HanlinRichMessageKey.self] = newValue }
    }
}

/// A message has one native text document even when its ordered stream includes
/// OpenUI or A2UI. Rich controls keep their original SDK owners and action scopes.
@MainActor
struct HanlinInlineMessageDocument: View {
    struct Part {
        enum Content {
            case markdown(text: String, sourcePrefix: String)
            case embedded(@MainActor @Sendable () -> AnyView)
        }
        let id: String
        let content: Content
    }

    let parts: [Part]
    let messageText: String
    var isStreaming = false
    var savePersonal: (@MainActor @Sendable (ChatTextQuote) -> Void)?
    var saveKnowledge: (@MainActor @Sendable (String) -> Void)?
    @Environment(\.hanlinRichMessageContext) private var context

    var body: some View {
        let document = compose(context: context)
        ChatMarkdownView(text: messageText, isStreaming: isStreaming, messageText: messageText,
            documentParts: document.parts, embeddedBlockRenderer: document.renderer,
            sourceBlockPrefixAliases: document.legacySourcePrefixes,
            savePersonal: savePersonal, saveKnowledge: saveKnowledge)
    }

    struct Composition {
        let parts: [MarkdownDocumentPart]
        let renderer: MarkdownEmbeddedBlockRenderer
        let legacySourcePrefixes: [String: String]
    }

    func compose(context: HanlinRichMessageContext?) -> Composition {
        var output: [MarkdownDocumentPart] = []
        var rich: [String: @MainActor @Sendable () -> AnyView] = [:]
        var legacySourcePrefixes: [String: String] = [:]
        for part in parts {
            switch part.content {
            case .embedded(let render):
                output.append(MarkdownDocumentPart(id: part.id))
                rich[part.id] = render
            case .markdown(let text, let sourcePrefix):
                guard let context, text.contains("```") else {
                    output.append(MarkdownDocumentPart(id: part.id, sourcePrefix: sourcePrefix, markdown: text))
                    continue
                }
                let segments = OpenUIInlineParts.split(text, identity: context.state.identity,
                    catalogs: context.state.profile.profile.catalogIDs, isStreaming: context.isStreaming)
                // The shared splitter also recognizes spaced and unfinished
                // headers. Keep coordinates for text that the previous fast
                // path treated as ordinary Markdown.
                if !text.contains("```openui-lang"),
                   segments.count == 1, segments[0].payload == .markdown(text) {
                    output.append(MarkdownDocumentPart(id: part.id, sourcePrefix: sourcePrefix, markdown: text))
                    continue
                }
                for segment in segments {
                    let id = part.id + "/" + segment.id
                    switch segment.payload {
                    case .markdown(let text):
                        let segmentedPrefix = sourcePrefix + "openui-segment:" + segment.id + ":"
                        if segment.streamOrder == 0 {
                            // Prose already visible before a fence keeps its parser/cache
                            // identity while the header arrives or becomes ordinary code.
                            output.append(MarkdownDocumentPart(id: part.id,
                                sourcePrefix: sourcePrefix, markdown: text))
                            // Older finalized OpenUI messages saved this first paragraph
                            // under the segment namespace. Resolve only that exact alias.
                            legacySourcePrefixes[segmentedPrefix] = sourcePrefix
                        } else {
                            output.append(MarkdownDocumentPart(id: id,
                                sourcePrefix: segmentedPrefix, markdown: text))
                        }
                    case .openUI:
                        let scoped = MessageRichPart(id: id, identity: segment.identity,
                            streamOrder: segment.streamOrder, catalogVersions: segment.catalogVersions,
                            payload: segment.payload, isComplete: segment.isComplete)
                        // An embedded app has no authored prose range. Its
                        // controls remain interactive; copying surrounding text
                        // does not invent a textual value or expose action data.
                        output.append(MarkdownDocumentPart(id: id))
                        rich[id] = { AnyView(openUIBlock(scoped, context: context)) }
                    }
                }
            }
        }
        let renderers = rich
        return Composition(parts: output, renderer: { id in renderers[id]?() },
            legacySourcePrefixes: legacySourcePrefixes)
    }

    private func openUIBlock(_ part: MessageRichPart, context: HanlinRichMessageContext) -> some View {
        OpenUIBlock(part: part, state: context.state,
            configuration: HanlinAppRichPresentation.rendererConfiguration(
                messageText: messageText, savePersonal: savePersonal, saveKnowledge: saveKnowledge,
                base: .init(editorialStyle: true)),
            perform: context.perform)
    }
}
