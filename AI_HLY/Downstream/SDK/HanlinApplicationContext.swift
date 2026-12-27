import CryptoKit
import Foundation
import HanlinChatCore
import HanlinHostContracts
import HanlinLocalization
import Observation
import SwiftData
import UIKit

/// Owns the original schema, persistence and bootstrap for the embedded UI.
/// Keep one context alive for all views using the same model container.
@MainActor
public final class HanlinApplicationContext {
    public let configuration: HanlinApplicationConfiguration
    public let modelContainer: ModelContainer
    let dataManager: AppDataManager
    let applicationLifecycle = HanlinApplicationLifecycleState()
    let providerState: HanlinProviderState
    private(set) var hostedConversations: [UUID: HanlinHostedConversation] = [:]

    /// Present the original ChatView with authority issued by an embedding
    /// editor. The application catalog remains shared. Authority never follows
    /// "the current editor" or a route opened by another scene.
    ///
    /// A saved chat is recognised by its conversation ID and the session's
    /// namespace. The open document, selection and source revision may differ
    /// from last time: they never come from the saved row, only from this
    /// `session`, `validate` and `services`, which the host checks every time.
    ///
    /// `initialDraft` waits in the composer for the reader to send. It is never
    /// sent by itself and never replaces a draft that is already there; see
    /// `HanlinHostedConversation.initialDraftPlacement`.
    ///
    /// `initialQuotation` waits there too, beside whatever the reader has typed.
    /// Only another quotation that is still unsent is kept instead of it.
    public func openHostedConversation(session: HanlinHostSession,
        store: (any HanlinConversationStore)? = nil,
        initialDraft: String? = nil,
        initialQuotation: HanlinQuotation? = nil,
        messageAction: HanlinHostedMessageAction? = nil,
        validate: @escaping @MainActor () throws -> Void,
        services: @escaping HanlinApplicationHostServicesFactory) throws -> HanlinHostedConversation {
        try validate()
        let id = session.conversationID
        let digest = HanlinHostedConversation.ownerDigest(session.context.namespace)
        guard hostedConversations[id] == nil else { throw HanlinHostError.duplicateInvocation }
        dataManager.preloadDataIfNeeded()
        let context = modelContainer.mainContext
        let existing = try context.fetch(FetchDescriptor<ChatRecords>(predicate: #Predicate { $0.id == id }))
        guard existing.count <= 1 else { throw HanlinApplicationError.duplicateConversation(id) }
        try validate()
        let originalRow: ChatRecords
        if let record = existing.first {
            originalRow = record
            // Never adopt another host's row merely because its UUID matches.
            guard record.hostedScopeDigest == digest else { throw HanlinHostError.staleContext }
            // Not identity: the model's history lives in one place. Opening it
            // from the other would show the messages while the model sees none.
            guard record.hostedHistoryIsExternal == (store != nil) else { throw HanlinHostError.storeConflict }
            if let bytes = record.agentSDKRecordData {
                guard store == nil else { throw HanlinHostError.staleContext }
                let history = try JSONDecoder().decode(HanlinConversationRecord.self, from: bytes)
                try history.validate()
                guard history.namespace == session.context.namespace, history.conversationID == id else {
                    throw HanlinHostError.staleContext
                }
            }
        } else {
            do {
                originalRow = try HanlinConversationCreation.create(in: context, conversationID: id,
                    hostedScopeDigest: digest, hostedHistoryIsExternal: store != nil)
            } catch HanlinApplicationError.noChatModelReady {
                // An empty catalog must still admit the original composer and
                // picker. Provider readiness is checked again by the real send.
                let row = ChatRecords(id: id, name: HanlinConversationCreation.defaultTitle,
                    type: "chat", lastEdited: Date(), useModel: -1)
                originalRow = row
                row.hostedScopeDigest = digest
                row.hostedHistoryIsExternal = store != nil
                context.insert(row)
                do { try context.save() }
                catch { context.delete(row); throw error }
            }
        }
        try validate()
        guard hostedConversations[id] == nil else { throw HanlinHostError.duplicateInvocation }
        let quotationPlacement = try placeQuotation(initialQuotation, in: id)
        let mount = HanlinHostedConversation(application: self, session: session, originalRow: originalRow, store: store,
            initialDraft: initialDraft, initialQuotationPlacement: quotationPlacement, messageAction: messageAction, validate: validate, services: services)
        hostedConversations[id] = mount
        return mount
    }

    private func placeQuotation(_ quotation: HanlinQuotation?, in id: UUID) throws
        -> HanlinHostedConversation.InitialDraftPlacement {
        guard let quotation else { return .noDraft }
        let row = try record(id)
        if let unsent = row.quotationDraft { return unsent == quotation ? .placed : .keptExistingDraft }
        row.quotationDraft = quotation
        do { try modelContainer.mainContext.save() }
        catch { row.quotationDraft = nil; throw error }
        return .placed
    }

    fileprivate func retire(_ mount: HanlinHostedConversation) {
        let id = mount.session.conversationID
        guard hostedConversations[id] === mount else { return }
        hostedConversations.removeValue(forKey: id)
    }

    /// Supply a container when the host owns persistence. Include
    /// `HanlinApplicationContext.schema` in that container's schema; no separate
    /// conversation database or duplicate writer is created.
    public init(configuration: HanlinApplicationConfiguration,
                modelContainer: ModelContainer? = nil) throws {
        _ = try configuration.namespace(conversationID: UUID(), temporary: false)
        _ = try configuration.namespace(conversationID: UUID(), temporary: true)
        let container = try modelContainer ?? configuration.makeModelContainer()
        let requiredEntities = Set(Self.schema.entities.map(\.name))
        guard requiredEntities.isSubset(of: Set(container.schema.entities.map(\.name))) else {
            throw HanlinApplicationError.incompatibleModelContainer
        }
        try HanlinApplicationProcessRuntime.shared.install(configuration.runtime, modelContainer: container,
            systemIntegrations: configuration.systemIntegrations)
        self.configuration = configuration
        self.modelContainer = container
        self.dataManager = AppDataManager(modelContainer: container)
        self.providerState = HanlinProviderState(configuration: configuration, container: container)
        try HanlinApplicationContextRegistry.register(self)
        // Opt-in simulator fixtures must finish their original reset/seed
        // before this context can be mounted by a scene or embedded SDK view.
        if AgentRuntimeUIAcceptanceProvider.isEnabled {
            dataManager.preloadDataIfNeeded()
        }
        if let externalAccounts = providerState.externalAccounts {
            // The accounts attach to the built-in provider rows, so those come first.
            dataManager.preloadDataIfNeeded()
            externalAccounts.start()
        }
    }

    /// The unchanged original SwiftData model types remain in module AI_Hanlin.
    /// Hosts may merge this schema's entities with their own persistent models.
    public static var schema: Schema { AppDataManager.schema }
    public static var modelTypes: [any PersistentModel.Type] { AppDataManager.modelTypes }

    /// Creates an empty conversation using the shared localized title and
    /// the original model readiness/selection policy.
    @discardableResult
    public func createConversation(title: String? = nil, modelID: UUID? = nil) throws -> UUID {
        dataManager.preloadDataIfNeeded()
        let record = try HanlinConversationCreation.create(in: modelContainer.mainContext, title: title, modelID: modelID)
        guard let id = record.id else { throw HanlinApplicationError.invalidConversation }
        return id
    }

    /// Host-only workflows keep the original agent/model selection and presentation while
    /// deferring provider availability until an actual model/agent step is admitted.
    @discardableResult
    public func createAgentConversation(profileID: UUID, title: String? = nil,
                                        requiresProvider: Bool = true) throws -> UUID {
        dataManager.preloadDataIfNeeded()
        let record = try HanlinConversationCreation.create(in: modelContainer.mainContext,
            title: title, modelID: profileID, requiresProvider: requiresProvider)
        guard let id = record.id else { throw HanlinApplicationError.invalidConversation }
        return id
    }

    public func conversation(_ id: UUID) throws -> HanlinConversationSummary {
        HanlinConversationSummary(try record(id))
    }

    public func conversations() throws -> [HanlinConversationSummary] {
        let records = try modelContainer.mainContext.fetch(FetchDescriptor<ChatRecords>(
            sortBy: [SortDescriptor(\ChatRecords.lastEdited, order: .reverse)]))
        return records.compactMap { record in
            guard record.hostedScopeDigest == nil else { return nil }
            guard record.id != nil else { return nil }
            return HanlinConversationSummary(record)
        }
    }

    func record(_ id: UUID) throws -> ChatRecords {
        let identifier: UUID? = id
        var descriptor = FetchDescriptor<ChatRecords>(predicate: #Predicate { $0.id == identifier })
        descriptor.fetchLimit = 2
        let records = try modelContainer.mainContext.fetch(descriptor)
        guard let record = records.first else { throw HanlinApplicationError.conversationNotFound(id) }
        guard records.count == 1 else { throw HanlinApplicationError.duplicateConversation(id) }
        return record
    }
}

public struct HanlinConversationSummary: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let title: String
    public let lastEdited: Date
    public let isPinned: Bool

    @MainActor
    init(_ record: ChatRecords) {
        // Callers exclude legacy rows without an identifier before constructing
        // a public route; never invent an identifier for an existing row.
        precondition(record.id != nil)
        id = record.id!
        title = record.name ?? ""
        lastEdited = record.lastEdited
        isPinned = record.isPinned
    }
}

/// One creation implementation serves both the original workspace and the
/// public context. New conversations contain only messages the user actually sends.
@MainActor
enum HanlinConversationCreation {
    static var defaultTitle: String { String(localized: "New chat", bundle: HanlinLocalization.bundle) }

    static func create(in context: ModelContext, title: String? = nil, modelID: UUID? = nil,
                       requiresProvider: Bool = true, conversationID: UUID = UUID(),
                       hostedScopeDigest: Data? = nil,
                       hostedHistoryIsExternal: Bool = false) throws -> ChatRecords {
        let models = try context.fetch(FetchDescriptor<AllModels>(
            sortBy: [SortDescriptor(\AllModels.position, order: .forward)]))
        let providers = try context.fetch(FetchDescriptor<APIKeys>())
        let selectedIndex: Int?
        var unavailableModelID: UUID?
        let lastUsed = requiresProvider && modelID == nil
            ? HanlinLastUsedModel.current(for: context.container)?.resolve() ?? .neverUsed : .neverUsed
        if case .unavailable(let id) = lastUsed {
            // The chat opens without a model and says why, instead of using another account.
            // The identifier must be saved: a chat without one falls back to the first model.
            selectedIndex = nil
            unavailableModelID = id
        } else if case .model(let id) = lastUsed {
            selectedIndex = HanlinDefaultChatPolicy.creationModelIndex(in: models, providers: providers, selectedModelID: id)
            if selectedIndex == nil { unavailableModelID = id }
        } else if requiresProvider {
            guard let index = HanlinDefaultChatPolicy.creationModelIndex(
                in: models, providers: providers, selectedModelID: modelID) else { throw HanlinApplicationError.noChatModelReady }
            selectedIndex = index
        } else {
            let indices = models.indices.filter { models[$0].id == modelID && models[$0].identity == "agent" && !models[$0].isHidden }
            guard indices.count == 1, let index = indices.first,
                  try models[index].agentProfileSnapshot() != nil else { throw HanlinApplicationError.noChatModelReady }
            selectedIndex = index
        }
        let suppliedTitle = title?.trimmingCharacters(in: .whitespacesAndNewlines)
        let hasCustomTitle = !(suppliedTitle?.isEmpty ?? true)
        let record = ChatRecords(id: conversationID, name: hasCustomTitle ? suppliedTitle : defaultTitle,
            type: "chat", lastEdited: Date(), useModel: selectedIndex)
        record.selectedModelID = selectedIndex.map { models[$0].id } ?? unavailableModelID
        record.hostedScopeDigest = hostedScopeDigest
        record.hostedHistoryIsExternal = hostedHistoryIsExternal
        record.metadataWasManuallyEdited = hasCustomTitle
        try HanlinAgentPresentation.applyToNewConversation(record,
            profile: selectedIndex.flatMap { try models[$0].agentProfileSnapshot() }, context: context)
        context.insert(record)
        do { try context.save() }
        catch {
            // Remove only this new insertion; unrelated host edits are not rolled back.
            context.delete(record)
            throw error
        }
        if modelID != nil, let selectedIndex {
            HanlinLastUsedModel.current(for: context.container)?.record(models[selectedIndex])
        }
        return record
    }

    /// The model a new chat shows before its first message, by the same rule. -1 is none.
    static func initialModelIndex(models: [AllModels], providers: [APIKeys], container: ModelContainer) -> Int? {
        switch HanlinLastUsedModel.current(for: container)?.resolve() ?? .neverUsed {
        case .unavailable: -1
        case .model(let id):
            HanlinDefaultChatPolicy.creationModelIndex(in: models, providers: providers, selectedModelID: id) ?? -1
        case .neverUsed: HanlinDefaultChatPolicy.creationModelIndex(in: models, providers: providers)
        }
    }
}

/// The native editor supplies the destination and receipt correlation only.
/// Message selection, immutable source bytes and execution belong to ChatView.
@MainActor
public struct HanlinHostedMessageAction {
    let title: String
    let alias: String
    let available: (UUID) -> Bool
    let request: (HanlinHostInteractionOrigin, String) async throws -> HanlinHostInteractionRequest
    let started: (HanlinHostInteractionRequest, UUID) throws -> Void
    let finished: (HanlinHostInteractionRequest) -> Void

    public init(title: String, alias: String, available: @escaping (UUID) -> Bool,
                request: @escaping (HanlinHostInteractionOrigin, String) async throws -> HanlinHostInteractionRequest,
                started: @escaping (HanlinHostInteractionRequest, UUID) throws -> Void,
                finished: @escaping (HanlinHostInteractionRequest) -> Void) {
        self.title = title
        self.alias = alias
        self.available = available
        self.request = request
        self.started = started
        self.finished = finished
    }
}

/// The original UI owns admission, model selection and streaming. This lease
/// provides the host only the exact route, activity and cancellation boundary.
@Observable @MainActor
public final class HanlinHostedConversation {
    /// Names the host that owns a row; the row's own ID names the chat. The open
    /// document is left out on purpose: with it, a saved chat was refused as soon
    /// as the reader moved to another book. Access is a live check, never this value.
    static func ownerDigest(_ namespace: HanlinConversationNamespace) -> Data {
        var hash = SHA256()
        for field in ["owner.v2", namespace.app, namespace.account, namespace.workspace, namespace.space] {
            // The length keeps the field borders, so ("ab", "c") is not ("a", "bc").
            withUnsafeBytes(of: UInt64(field.utf8.count).littleEndian) { hash.update(bufferPointer: $0) }
            hash.update(data: Data(field.utf8))
        }
        return Data(hash.finalize())
    }

    public enum InitialDraftPlacement: Sendable {
        /// The host supplied no draft.
        case noDraft
        /// The composer has not appeared yet.
        case waiting
        /// The draft is in the composer, for the reader to edit and send.
        case placed
        /// The reader had already written something here, and that was kept.
        /// The host may offer its text in a new conversation instead.
        case keptExistingDraft
    }

    public let application: HanlinApplicationContext
    public let session: HanlinHostSession
    let store: (any HanlinConversationStore)?
    let messageAction: HanlinHostedMessageAction?
    let services: HanlinApplicationHostServicesFactory
    private let check: @MainActor () throws -> Void
    private(set) var revoked = false
    private weak var owner: HanlinAppAgentSessionOwner?
    private var drain: Task<Void, Error>?
    public var isActive: Bool { !revoked && owner?.hasHostedActivity == true }
    /// False after `revoke()`, or after this chat was deleted from its history.
    public var isOpen: Bool { !revoked }
    public private(set) var initialDraftPlacement: InitialDraftPlacement
    /// The same for `initialQuotation`, known as soon as the chat is open.
    public let initialQuotationPlacement: InitialDraftPlacement
    // Keep the picker results in memory for this mount only. The row stores no media draft.
    @MainActor @Observable final class DraftMedia {
        var images: [UIImage] = []
        var photoLoadFailed = false
        var documents: [URL] = []
    }
    let draftMedia = DraftMedia()

    private let originalRow: ChatRecords
    private var initialDraft: String?
    private var composerHasOpened = false
    @ObservationIgnored private var currentDraft: HanlinComposerDraft?

    /// The incoming screen may appear before dismissal or the delayed save.
    /// Copy the live draft so late editor callbacks only affect the old screen.
    func claimDraft(_ incoming: HanlinComposerDraft) {
        guard !revoked else { return }
        if let currentDraft, currentDraft !== incoming {
            incoming.text = currentDraft.text
            incoming.capabilityAttachments = currentDraft.capabilitySnapshot
        }
        currentDraft = incoming
        originalRow.hostedDraftOwnerID = incoming.snapshot.ownerID
    }

    func ownsDraft(_ draft: HanlinComposerDraft) -> Bool { currentDraft === draft }

    fileprivate init(application: HanlinApplicationContext, session: HanlinHostSession, originalRow: ChatRecords,
        store: (any HanlinConversationStore)?, initialDraft: String?, initialQuotationPlacement: InitialDraftPlacement,
        messageAction: HanlinHostedMessageAction?,
        validate: @escaping @MainActor () throws -> Void,
        services: @escaping HanlinApplicationHostServicesFactory) {
        self.application = application
        self.session = session
        self.originalRow = originalRow
        self.store = store
        let draft = initialDraft.flatMap {
            $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0
        }
        self.initialDraft = draft
        self.initialDraftPlacement = draft == nil ? .noDraft : .waiting
        self.initialQuotationPlacement = initialQuotationPlacement
        self.messageAction = messageAction
        self.check = validate
        self.services = services
    }

    func validate() throws {
        guard !revoked else { throw HanlinHostError.staleContext }
        try check()
        guard !revoked, application.hostedConversations[session.conversationID] === self else {
            throw HanlinHostError.staleContext
        }
    }

    /// The text the composer starts with. Consumed once, so a draft the reader
    /// deleted does not return when the same screen appears again.
    func openComposer(savedDraft: String, hasAttachments: Bool) -> String {
        composerHasOpened = true
        guard !revoked, let draft = initialDraft else { return savedDraft }
        initialDraft = nil
        guard savedDraft.isEmpty, !hasAttachments else {
            initialDraftPlacement = .keptExistingDraft
            return savedDraft
        }
        initialDraftPlacement = .placed
        return draft
    }

    /// A closing screen saves its draft late, after a sheet animation. Once this
    /// chat is open again on another screen, that save would erase the new draft.
    /// Even on one mount the two screens have distinct composer objects.
    func acceptsDraft(from screen: HanlinHostedConversation?, draft: HanlinComposerDraft? = nil) -> Bool {
        guard let screen, screen.originalRow === originalRow, screen.currentDraft === draft,
              screen === self || !composerHasOpened else { return false }
        return originalRow.hostedDraftOwnerID == draft?.snapshot.ownerID
    }

    func attach(_ candidate: HanlinAppAgentSessionOwner, sceneID: UUID) throws {
        try validate()
        // SwiftUI may build the same screen twice, for example in a sheet, and the first one's
        // owner can outlive it. Refusing the second left a chat that could not send at all.
        // An owner that is still answering keeps the chat.
        guard session.context.sceneID == sceneID,
              owner == nil || owner === candidate || owner?.holdsHostedChat == false else {
            throw HanlinHostError.staleContext
        }
        owner = candidate
    }

    public func revoke() {
        guard !revoked else { return }
        revoked = true
        HanlinConversationRunLease.revoke(container: application.modelContainer, conversationID: session.conversationID)
        drain = Task { @MainActor [self, owner] in
            defer { self.application.retire(self) }
            do { try await owner?.invalidateAndDrain() }
            catch {
                try? saveClosingDraft()
                throw error
            }
            try saveClosingDraft()
        }
    }

    // The next session can read this row before the outgoing screen's onDisappear.
    private func saveClosingDraft() throws {
        guard let draft = currentDraft, acceptsDraft(from: self, draft: draft) else { return }
        let context = application.modelContainer.mainContext
        try HanlinConversationMutation.requireOriginal(originalRow, in: context)
        guard originalRow.id == session.conversationID, originalRow.input != draft.text else { return }
        originalRow.input = draft.text
        try context.save()
    }

    public func revokeAndDrain() async throws {
        revoke()
        try await drain?.value
    }
}
