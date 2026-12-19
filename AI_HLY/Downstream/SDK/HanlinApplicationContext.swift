import Foundation
import HanlinChatCore
import HanlinHostContracts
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
    private var temporaryConversations: [UUID: HanlinTemporaryConversationOwner] = [:]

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
        try HanlinApplicationContextRegistry.register(self)
        HanlinApplicationCredentialRegistry.shared.register(container, credentials: configuration.credentials)
        // Opt-in simulator fixtures must finish their original reset/seed
        // before this context can be mounted by a scene or embedded SDK view.
        if AgentRuntimeUIAcceptanceProvider.isEnabled {
            dataManager.preloadDataIfNeeded()
        }
    }

    /// The unchanged original SwiftData model types remain in module AI_Hanlin.
    /// Hosts may merge this schema's entities with their own persistent models.
    public static var schema: Schema { AppDataManager.schema }
    public static var modelTypes: [any PersistentModel.Type] { AppDataManager.modelTypes }

    /// Maximum stored byte count for opaque host navigation metadata.
    public static let maximumConversationSourceAssociationBytes = 65_536

    /// Creates an empty conversation using the shared localized title and
    /// the original model readiness/selection policy.
    @discardableResult
    public func createConversation(title: String? = nil, modelID: UUID? = nil) throws -> UUID {
        try createConversation(title: title, modelID: modelID, sourceAssociation: nil)
    }

    /// Saves the association on the newly generated original conversation in
    /// the same save. The bytes are local navigation metadata, not a principal,
    /// document identity, permission, or grant to execute a host operation.
    /// Omit this overload to preserve the original nil association.
    @discardableResult
    public func createConversation(title: String? = nil, modelID: UUID? = nil,
                                   sourceAssociation: Data?) throws -> UUID {
        // Reject oversized input before preload can insert or save anything.
        try HanlinConversationSourceAssociation.validate(sourceAssociation)
        dataManager.preloadDataIfNeeded()
        let record = try HanlinConversationCreation.create(in: modelContainer.mainContext,
            title: title, modelID: modelID, sourceAssociation: sourceAssociation)
        guard let id = record.id else { throw HanlinApplicationError.invalidConversation }
        return id
    }

    /// Returns the exact host bytes on the original durable conversation.
    /// Nil and an empty Data value remain distinct.
    public func conversationSourceAssociation(_ id: UUID) throws -> Data? {
        try HanlinConversationSourceAssociation.read(record(id), in: modelContainer.mainContext)
    }

    /// Replaces the bytes only when they exactly match the expected value.
    /// A mismatch throws storeConflict. An identical replacement does not save,
    /// but still validates the original managed write authority.
    ///
    /// This synchronous MainActor comparison covers this context's current row;
    /// it is not a database CAS across independently stale contexts or processes.
    /// A successful unmanaged save retains the original context-wide save
    /// semantics, including any other pending host edits.
    public func replaceConversationSourceAssociation(_ id: UUID, with replacement: Data?,
                                                     expected: Data?) throws {
        try HanlinConversationSourceAssociation.replace(record(id), with: replacement,
            expected: expected, in: modelContainer.mainContext)
    }

    /// Creates a conversation that has never belonged to SwiftData. Keep this
    /// context alive for follow-up turns and explicitly close the conversation
    /// when its owner finishes; a missing temporary ID is never recreated.
    @discardableResult
    public func createTemporaryConversation(title: String? = nil, modelID: UUID? = nil) throws -> UUID {
        dataManager.preloadDataIfNeeded()
        let record = try HanlinConversationCreation.makeDetached(
            in: modelContainer.mainContext, title: title, modelID: modelID)
        let owner = try HanlinTemporaryConversationOwner(application: self, record: record)
        guard temporaryConversations[owner.conversationID] == nil else { throw HanlinHostError.invalidRecord }
        temporaryConversations[owner.conversationID] = owner
        try owner.requireCurrent()
        return owner.conversationID
    }

    public func temporaryConversation(_ id: UUID) throws -> HanlinConversationSummary {
        HanlinConversationSummary(try temporaryConversationOwner(id).record)
    }

    public func temporaryConversationController(_ id: UUID) throws -> HanlinConversationController {
        let owner = try temporaryConversationOwner(id)
        return try HanlinConversationControllerRegistry.controller(
            application: self, conversationID: id, temporaryOwner: owner)
    }

    /// Reads the same original model selection without inserting the temporary
    /// record or treating another detached object as an owned conversation.
    public func selectedModel(forTemporaryConversation id: UUID) throws -> HanlinApplicationModel? {
        let owner = try temporaryConversationOwner(id)
        return try HanlinApplicationModelAccess(context: modelContainer.mainContext)
            .selectedModel(for: owner.record, temporary: true).map(HanlinApplicationModel.init)
    }

    /// Revokes the existing run synchronously, then joins the same original
    /// session and queued presentation writers before releasing its rows.
    /// This removes the owned logical history; already returned value snapshots
    /// and references retained by a caller are not secure memory erasure.
    public func closeTemporaryConversation(_ id: UUID) async throws {
        guard let owner = temporaryConversations[id] else {
            throw HanlinApplicationError.conversationNotFound(id)
        }
        try await owner.close()
        guard temporaryConversations[id] === owner else { throw HanlinHostError.staleContext }
        temporaryConversations.removeValue(forKey: id)
    }

    func temporaryConversationOwner(_ id: UUID) throws -> HanlinTemporaryConversationOwner {
        guard let owner = temporaryConversations[id] else {
            throw HanlinApplicationError.conversationNotFound(id)
        }
        try owner.requireCurrent()
        return owner
    }

    fileprivate func ownsTemporaryConversation(_ owner: HanlinTemporaryConversationOwner) -> Bool {
        temporaryConversations[owner.conversationID] === owner
    }

    fileprivate func messageBelongsToAnotherTemporaryOwner(_ message: ChatMessages,
                                                           excluding owner: HanlinTemporaryConversationOwner) -> Bool {
        temporaryConversations.values.contains { $0 !== owner && $0.hasBoundIdentity(message) }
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
                       requiresProvider: Bool = true, sourceAssociation: Data? = nil) throws -> ChatRecords {
        try HanlinConversationSourceAssociation.validate(sourceAssociation)
        let record = try makeDetached(in: context, title: title, modelID: modelID,
                                      requiresProvider: requiresProvider)
        record.hostSourceAssociationData = sourceAssociation
        context.insert(record)
        do { try context.save() }
        catch {
            // Remove only this new insertion; unrelated host edits are not rolled back.
            context.delete(record)
            throw error
        }
        return record
    }

    /// The one original selection/presentation preparation, before persistence.
    static func makeDetached(in context: ModelContext, title: String? = nil, modelID: UUID? = nil,
                             requiresProvider: Bool = true) throws -> ChatRecords {
        let models = try context.fetch(FetchDescriptor<AllModels>(
            sortBy: [SortDescriptor(\AllModels.position, order: .forward)]))
        let providers = try context.fetch(FetchDescriptor<APIKeys>())
        let selectedIndex: Int
        if requiresProvider {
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
        record.selectedModelID = models[selectedIndex].id
        record.metadataWasManuallyEdited = hasCustomTitle
        try HanlinAgentPresentation.applyToNewConversation(record,
            profile: models[selectedIndex].agentProfileSnapshot(), context: context)
        return record
    }
}

/// An opaque field on the original conversation, using its original writer
/// admission. There is no secondary mapping store or independent transaction.
@MainActor
enum HanlinConversationSourceAssociation {
    static func validate(_ bytes: Data?) throws {
        guard (bytes?.count ?? 0) <= HanlinApplicationContext.maximumConversationSourceAssociationBytes else {
            throw HanlinHostError.storageLimitExceeded
        }
    }

    static func read(_ record: ChatRecords, in context: ModelContext) throws -> Data? {
        try HanlinConversationMutation.requireOriginal(record, in: context)
        return record.hostSourceAssociationData
    }

    static func replace(_ record: ChatRecords, with replacement: Data?, expected: Data?,
                        in context: ModelContext,
                        scope: HanlinApplicationLegacyWriteAuthority.MutationScope? = nil) throws {
        try validate(replacement)
        try HanlinConversationMutation.requireOriginal(record, in: context)
        let scope = scope ?? HanlinApplicationLegacyWriteAuthority.capture(for: record, in: context)
        try scope.perform(on: record, in: context) { save in
            let previous = record.hostSourceAssociationData
            guard previous == expected else { throw HanlinHostError.storeConflict }
            guard previous != replacement else { return }
            record.hostSourceAssociationData = replacement
            do { try save() }
            catch {
                // Preserve unrelated pending host edits, insertions, and deletions.
                record.hostSourceAssociationData = previous
                throw error
            }
        }
    }
}

/// A lifetime binding over the existing record, session/store and presentations.
/// The original store retains its own transient canonical record across turns;
/// this owner does not introduce another conversation store or writer.
@MainActor
final class HanlinTemporaryConversationOwner {
    private final class MessageBinding {
        weak var message: ChatMessages?
        let id: UUID
        init(_ message: ChatMessages) { self.message = message; id = message.id }
    }

    private weak var application: HanlinApplicationContext?
    let record: ChatRecords
    let conversationID: UUID
    let context: ModelContext
    let namespace: HanlinConversationNamespace
    let sceneID = UUID()
    let sessionOwner = HanlinAppAgentSessionOwner()
    let runLifecycle = AgentRunLifecycleCoordinator()
    lazy var richPresentation = HanlinAppRichPresentation(temporaryOwner: self)
    #if HANLIN_A2UI_POC
    let nativePresentation = HanlinA2UIAppPresentation()
    #endif
    private var messages: [ObjectIdentifier: MessageBinding] = [:]
    private var messageIDs: [UUID: ObjectIdentifier] = [:]
    private var producerRetirements: [UUID: Task<Void, Never>] = [:]
    private var attachmentDirectories: [URL: OwnedAttachmentDirectory] = [:]
    private var retirement: Task<Void, Error>?
    private(set) var isClosed = false
    private(set) var lastRequestID: UUID?

    init(application: HanlinApplicationContext, record: ChatRecords) throws {
        guard let id = record.id, record.modelContext == nil, !record.isDeleted,
              record.messages?.isEmpty != false else { throw HanlinHostError.invalidRecord }
        self.application = application
        self.record = record
        conversationID = id
        context = application.modelContainer.mainContext
        namespace = try application.configuration.namespace(conversationID: id, temporary: true)
    }

    var appIdentifier: String? { application?.configuration.appIdentifier }

    func requireCurrent(in expectedApplication: HanlinApplicationContext? = nil) throws {
        guard !isClosed else { throw HanlinHostError.staleContext }
        try requireOriginalBinding(in: expectedApplication)
    }

    private func requireOriginalBinding(in expectedApplication: HanlinApplicationContext? = nil) throws {
        guard let application,
              expectedApplication == nil || expectedApplication === application,
              application.ownsTemporaryConversation(self),
              HanlinApplicationContextRegistry.context(for: context.container) === application,
              application.modelContainer.mainContext === context,
              record.id == conversationID, record.modelContext == nil, !record.isDeleted,
              try application.configuration.namespace(conversationID: conversationID, temporary: true) == namespace
        else { throw HanlinHostError.staleContext }
    }

    func hasBoundIdentity(_ message: ChatMessages) -> Bool {
        messages[ObjectIdentifier(message)]?.message === message
    }

    func owns(_ message: ChatMessages) -> Bool {
        guard let binding = messages[ObjectIdentifier(message)] else { return false }
        return binding.message === message && binding.id == message.id
            && messageIDs[message.id] == ObjectIdentifier(message)
            && message.record === record && message.modelContext == nil && !message.isDeleted
    }

    /// Only the original controller/projection admits freshly created rows.
    /// A mutable inverse or reused UUID cannot transfer another owner's row.
    func admit(_ message: ChatMessages) throws {
        try requireCurrent()
        guard message.record === record, message.modelContext == nil, !message.isDeleted,
              let application,
              !application.messageBelongsToAnotherTemporaryOwner(message, excluding: self)
        else { throw HanlinHostError.staleContext }
        let identity = ObjectIdentifier(message)
        if let existing = messages[identity] {
            guard existing.message === message, existing.id == message.id else { throw HanlinHostError.staleContext }
        } else {
            guard messageIDs[message.id] == nil else { throw HanlinHostError.staleContext }
            messages[identity] = MessageBinding(message)
            messageIDs[message.id] = identity
        }
    }

    func replaceProjection(_ rows: [ChatMessages]) throws {
        try requireCurrent()
        let originalRows = rows.filter { $0.record === record }
        guard originalRows.allSatisfy(owns), rows.allSatisfy({
            owns($0) || ($0.role == "information" && $0.record == nil && $0.modelContext == nil)
        }) else { throw HanlinHostError.staleContext }
        record.messages = originalRows
        // Detect relationship auto-insertion instead of accepting a managed
        // object merely because the caller requested a temporary conversation.
        try requireCurrent()
        guard originalRows.allSatisfy(owns) else { throw HanlinHostError.staleContext }
    }

    func performMutation(on conversation: ChatRecords, in modelContext: ModelContext,
                         _ mutation: (_ save: () throws -> Void) throws -> Void) throws {
        try requireCurrent()
        guard conversation === record, modelContext === context else { throw HanlinHostError.staleContext }
        try mutation { try self.requireCurrent() }
        try requireCurrent()
    }

    /// Called synchronously by the original controller's admitted begin path.
    /// A replacement controller shares this ceiling over late host cleanup.
    func recordRequest(_ id: UUID) { lastRequestID = id }

    /// The original input copier writes only into this newly created directory.
    /// The owner retains its filesystem identity, not just a caller-supplied URL.
    func reserveAttachmentDirectory() throws -> URL {
        try requireCurrent()
        let manager = FileManager.default
        let url = manager.temporaryDirectory.appendingPathComponent(
            "HanlinConversation-" + sceneID.uuidString + "-" + UUID().uuidString, isDirectory: true)
        try manager.createDirectory(at: url, withIntermediateDirectories: false)
        do {
            let owned = try OwnedAttachmentDirectory(url: url)
            try requireCurrent()
            attachmentDirectories[url] = owned
            return url
        } catch {
            try? manager.removeItem(at: url)
            throw error
        }
    }

    func discardUnadmittedAttachmentDirectory(_ url: URL) throws {
        try requireCurrent()
        guard let owned = attachmentDirectories[url] else { throw HanlinHostError.staleContext }
        try owned.removeIfOriginal()
        attachmentDirectories.removeValue(forKey: url)
    }

    func ownsAttachment(_ url: URL) throws -> Bool {
        try requireCurrent()
        guard url.isFileURL else { return false }
        let path = url.resolvingSymlinksInPath().standardizedFileURL.path
        for owned in attachmentDirectories.values {
            try owned.requireOriginal()
            // Compare physical paths only after checking the original directory
            // identity. External aliases may name its file; an inside symlink
            // pointing outside still cannot authorize an unrelated file.
            let root = owned.url.resolvingSymlinksInPath().standardizedFileURL.path
            if path.hasPrefix(root + "/") { return true }
        }
        return false
    }

    /// Keep the reservation alive through the Inbox actor's last write,
    /// even when dismissal revokes the source during a verified copy.
    func preparePrivateDraft(batchID: UUID, availableFileSlots: Int) async throws -> HanlinSharedDraft {
        let directory = try reserveAttachmentDirectory()
        let copy = Task {
            try await ChavrusaShareInbox.shared.prepareDraft(batchID: batchID,
                availableFileSlots: availableFileSlots, privateDirectory: directory)
        }
        trackRetirement(Task { _ = await copy.result })
        do {
            let prepared = try await withTaskCancellationHandler {
                try await copy.value
            } onCancel: { copy.cancel() }
            try Task.checkCancellation()
            try requireCurrent()
            guard try prepared.files.allSatisfy({ try ownsAttachment($0) }) else {
                throw HanlinHostError.staleContext
            }
            return prepared
        } catch {
            if !isClosed { try discardUnadmittedAttachmentDirectory(directory) }
            throw error
        }
    }

    /// Picker and paste sources are borrowed. Never remove or move them.
    func stageDocuments(_ sources: [URL]) throws -> [URL] {
        guard !sources.isEmpty else { return [] }
        let directory = try reserveAttachmentDirectory()
        do {
            return try sources.map { source in
                try Task.checkCancellation()
                guard source.isFileURL else { throw HanlinHostError.invalidArguments }
                let access = source.startAccessingSecurityScopedResource()
                defer { if access { source.stopAccessingSecurityScopedResource() } }
                return try Self.copyDocument(source, into: directory)
            }
        } catch {
            try discardUnadmittedAttachmentDirectory(directory)
            throw error
        }
    }

    func stagePaste(_ data: Data, extension suffix: String) throws -> URL {
        guard !suffix.isEmpty, suffix.allSatisfy({ $0.isLetter || $0.isNumber }) else {
            throw HanlinHostError.invalidArguments
        }
        let directory = try reserveAttachmentDirectory()
        do {
            let destination = directory.appendingPathComponent(UUID().uuidString).appendingPathExtension(suffix)
            try data.write(to: destination, options: .withoutOverwriting)
            return destination
        } catch {
            try discardUnadmittedAttachmentDirectory(directory)
            throw error
        }
    }

    private static func copyDocument(_ source: URL, into directory: URL) throws -> URL {
        let manager = FileManager.default
        let attributes = try manager.attributesOfItem(atPath: source.path)
        guard attributes[.type] as? FileAttributeType == .typeRegular else { throw HanlinHostError.invalidArguments }
        let folder = directory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try manager.createDirectory(at: folder, withIntermediateDirectories: false)
        let destination = folder.appendingPathComponent(source.lastPathComponent)
        try manager.copyItem(at: source, to: destination)
        let copied = try manager.attributesOfItem(atPath: destination.path)
        guard copied[.type] as? FileAttributeType == .typeRegular else { throw HanlinHostError.invalidArguments }
        return destination
    }

    /// Only explicit return to a regular unsent draft may promote session
    /// copies. Files borrowed from that draft retain their original URLs.
    func returnDocuments(_ documents: [URL], accept: ([URL]) -> Bool) throws -> Bool {
        try requireCurrent()
        let owned = try documents.map { try ownsAttachment($0) }
        guard owned.contains(true) else { return accept(documents) }
        let manager = FileManager.default
        let support = try manager.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                      appropriateFor: nil, create: true)
        let root = support.appendingPathComponent("SharedChatAttachments", isDirectory: true)
        try manager.createDirectory(at: root, withIntermediateDirectories: true,
                                    attributes: [.posixPermissions: 0o700])
        guard try manager.attributesOfItem(atPath: root.path)[.type] as? FileAttributeType == .typeDirectory
        else { throw HanlinHostError.staleContext }
        let directory = root.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try manager.createDirectory(at: directory, withIntermediateDirectories: false,
                                    attributes: [.posixPermissions: 0o700])
        let export = try OwnedAttachmentDirectory(url: directory)
        do {
            let urls = try zip(documents, owned).map { url, isOwned in
                isOwned ? try Self.copyDocument(url, into: directory) : url
            }
            try requireCurrent()
            if accept(urls) { return true }
        } catch {
            try export.removeIfOriginal()
            throw error
        }
        try export.removeIfOriginal()
        return false
    }

    private struct OwnedAttachmentDirectory {
        let url: URL
        let fileNumber: UInt64
        let systemNumber: UInt64

        init(url: URL) throws {
            let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
            guard attributes[.type] as? FileAttributeType == .typeDirectory,
                  let file = attributes[.systemFileNumber] as? NSNumber,
                  let system = attributes[.systemNumber] as? NSNumber else { throw HanlinHostError.staleContext }
            self.url = url.standardizedFileURL
            fileNumber = file.uint64Value
            systemNumber = system.uint64Value
        }

        func requireOriginal() throws {
            let current = try Self(url: url)
            guard current.fileNumber == fileNumber, current.systemNumber == systemNumber else {
                throw HanlinHostError.staleContext
            }
        }

        func removeIfOriginal() throws {
            do { try requireOriginal() }
            catch {
                let value = error as NSError
                if value.domain == NSCocoaErrorDomain,
                   value.code == NSFileNoSuchFileError || value.code == NSFileReadNoSuchFileError { return }
                throw error
            }
            try FileManager.default.removeItem(at: url)
        }
    }

    /// Retain the actual original producer/diagnostics tail when its controller
    /// releases the visible run. Completion removes only this exact task.
    func trackRetirement(_ task: Task<Void, Never>) {
        let id = UUID()
        producerRetirements[id] = task
        Task { @MainActor [weak self] in
            await task.value
            self?.producerRetirements.removeValue(forKey: id)
        }
    }

    func close() async throws {
        if let retirement { try await retirement.value; return }
        try requireCurrent()
        // Close admission before callbacks or any suspension. The original
        // lease revokes this owner and its live children using its existing IDs.
        isClosed = true
        HanlinConversationRunLease.revoke(container: context.container, conversationID: conversationID)
        let task = Task { @MainActor [self] in
            var failure: (any Error)?
            do { try await sessionOwner.invalidateAndDrain() }
            catch { failure = error }
            while !producerRetirements.isEmpty {
                for (id, producer) in Array(producerRetirements) {
                    await producer.value
                    producerRetirements.removeValue(forKey: id)
                }
            }
            do { try await richPresentation.drainSnapshotWrites() }
            catch { if failure == nil { failure = error } }
            if let failure { throw failure }
            try requireOriginalBinding()
            guard (record.messages ?? []).allSatisfy(owns) else { throw HanlinHostError.staleContext }
            // Clear the original transient canonical record, children and
            // secrets through its existing CAS/history barrier before release.
            _ = try sessionOwner.clearHistory(conversation: record, conversationID: conversationID,
                modelContext: context, temporary: true, replacementText: "")
            record.messages = nil
            messages.removeAll()
            messageIDs.removeAll()
            // No original producer, child or rich snapshot writer can still
            // read these exact owned input copies after the joins above.
            for owned in attachmentDirectories.values { try owned.removeIfOriginal() }
            attachmentDirectories.removeAll()
        }
        retirement = task
        try await task.value
    }
}
