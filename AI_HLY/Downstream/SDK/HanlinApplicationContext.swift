import Foundation
import HanlinChatCore
import HanlinLocalization
import SwiftData

/// Owns the original schema, persistence and bootstrap for the embedded UI.
/// Keep one context alive for all views using the same model container.
@MainActor
public final class HanlinApplicationContext {
    public let configuration: HanlinApplicationConfiguration
    public let modelContainer: ModelContainer
    let dataManager: AppDataManager
    let applicationLifecycle = HanlinApplicationLifecycleState()
    let lastUsedModel: HanlinLastUsedModel
    let externalAccounts: HanlinExternalAccounts?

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
        let lastUsedModel = configuration.makeLastUsedModel(container: container)
        self.lastUsedModel = lastUsedModel
        self.externalAccounts = configuration.externalCredentials.map {
            HanlinExternalAccounts(source: $0, container: container, lastUsedModel: lastUsedModel)
        }
        try HanlinApplicationContextRegistry.register(self)
        HanlinApplicationCredentialRegistry.shared.register(container, credentials: configuration.credentials,
                                                              external: configuration.externalCredentials)
        // Opt-in simulator fixtures must finish their original reset/seed
        // before this context can be mounted by a scene or embedded SDK view.
        if AgentRuntimeUIAcceptanceProvider.isEnabled {
            dataManager.preloadDataIfNeeded()
        }
        if let externalAccounts {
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
                       requiresProvider: Bool = true) throws -> ChatRecords {
        let models = try context.fetch(FetchDescriptor<AllModels>(
            sortBy: [SortDescriptor(\AllModels.position, order: .forward)]))
        let providers = try context.fetch(FetchDescriptor<APIKeys>())
        let selectedIndex: Int?
        var unavailableModelID: UUID?
        let lastUsed = requiresProvider && modelID == nil
            ? HanlinLastUsedModel.current(for: context.container)?.resolve() ?? .none : .none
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
        let record = ChatRecords(name: hasCustomTitle ? suppliedTitle : defaultTitle,
            type: "chat", lastEdited: Date(), useModel: selectedIndex)
        record.selectedModelID = selectedIndex.map { models[$0].id } ?? unavailableModelID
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
        switch HanlinLastUsedModel.current(for: container)?.resolve() ?? .none {
        case .unavailable: -1
        case .model(let id):
            HanlinDefaultChatPolicy.creationModelIndex(in: models, providers: providers, selectedModelID: id) ?? -1
        case .none: HanlinDefaultChatPolicy.creationModelIndex(in: models, providers: providers)
        }
    }
}
