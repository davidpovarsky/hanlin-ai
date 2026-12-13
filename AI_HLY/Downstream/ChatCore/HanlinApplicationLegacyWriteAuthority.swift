import Foundation
import HanlinHostContracts
import HanlinPersistenceAdapters
import SwiftData

/// Opt-in participation of the original SwiftData writer in the original PR29
/// cutover fence. This object neither authenticates an account nor opens a store.
/// Its composing host supplies the verified store/access pair and must keep the
/// complete original writer surface closed until every writer participates.
@MainActor
public final class HanlinApplicationLegacyWriteAuthority {
    fileprivate struct Key: Hashable {
        let context: ObjectIdentifier
        let conversationID: UUID
    }

    fileprivate final class Binding {
        weak var context: ModelContext?
        weak var conversation: ChatRecords?
        let persistentID: PersistentIdentifier
        let key: Key
        let namespace: HanlinConversationNamespace
        let store: HanlinSQLiteConversationStore
        let access: HanlinSharedConversationAccess
        let requireCurrentSource: @MainActor () throws -> Void
        var permit: HanlinLegacyWritePermit?

        init(context: ModelContext, conversation: ChatRecords,
             namespace: HanlinConversationNamespace, store: HanlinSQLiteConversationStore,
             access: HanlinSharedConversationAccess, key: Key,
             requireCurrentSource: @escaping @MainActor () throws -> Void) {
            self.context = context; self.conversation = conversation
            self.persistentID = conversation.persistentModelID; self.key = key
            self.namespace = namespace; self.store = store; self.access = access
            self.requireCurrentSource = requireCurrentSource
        }
    }

    /// A store or suspended metadata job captures this once. A later admission
    /// for the same UUID cannot lend a fresh permit to the previous incarnation.
    @MainActor
    struct MutationScope {
        fileprivate let authority: HanlinApplicationLegacyWriteAuthority?
        fileprivate let binding: Binding?

        func perform<Result>(on conversation: ChatRecords, in context: ModelContext,
                             _ mutation: (_ save: () throws -> Void) throws -> Result) throws -> Result {
            let configured = HanlinApplicationContextRegistry.configuration(for: context.container).legacyWriteAuthority
            guard let authority else {
                guard configured == nil else { throw HanlinHostError.staleContext }
                return try mutation { try context.save() }
            }
            // An explicit original-store binding may not replace a configured
            // production authority. Isolated stores do not install a runtime.
            guard configured == nil || configured === authority else { throw HanlinHostError.staleContext }
            guard let binding else { throw HanlinHostError.staleContext }
            return try authority.perform(binding, on: conversation, in: context, mutation)
        }
    }

    private var bindings: [Key: Binding] = [:]
    private var issuedAccesses: [ObjectIdentifier: HanlinSharedConversationAccess] = [:]
    private var writing = false
    private var deferredRevocations: [HanlinSharedConversationAccess] = []
    public private(set) var isInvalidated = false

    /// Configuring an empty authority closes managed writes until explicit
    /// admission succeeds. A missing or failed admission never restores a local
    /// writer as a fallback.
    public init() {}

    /// Call after the host verifies the original account/workspace ownership and
    /// stops/drains any previous owner. The namespace must already match the
    /// original source: this API cannot relabel legacy history into another account.
    /// Disable autosave before exposing a managed context. Other ModelContexts
    /// need their own explicit admission and the same complete writer discipline.
    /// The returned original permit is used with PR29 prepare/import/finish APIs.
    @discardableResult
    public func admitLegacyWrite(for conversationID: UUID, sceneID: UUID,
                                 in application: HanlinApplicationContext,
                                 store: HanlinSQLiteConversationStore,
                                 access: HanlinSharedConversationAccess,
                                 modelContext: ModelContext? = nil) async throws -> HanlinLegacyWritePermit {
        let context = modelContext ?? application.modelContainer.mainContext
        return try await admitLegacyWrite(for: conversationID, sceneID: sceneID,
            configuration: application.configuration, modelContext: context, store: store, access: access) {
                [weak application, weak context, weak self] in
                guard let application, let context, let self,
                      application.configuration.legacyWriteAuthority === self,
                      application.modelContainer === context.container,
                      HanlinApplicationContextRegistry.context(for: context.container) === application else {
                    throw HanlinHostError.staleContext
                }
            }
    }

    /// The same admission body is used by the public application wrapper and
    /// isolated original-store fixtures. The live validator is retained across
    /// suspension and every mutation; it is never replaced by a cached Boolean.
    @discardableResult
    func admitLegacyWrite(for conversationID: UUID, sceneID: UUID,
                          configuration: HanlinApplicationConfiguration, modelContext context: ModelContext,
                          store: HanlinSQLiteConversationStore, access: HanlinSharedConversationAccess,
                          requireCurrentSource: @escaping @MainActor () throws -> Void) async throws -> HanlinLegacyWritePermit {
        try Task.checkCancellation()
        try requireCurrentSource()
        guard !isInvalidated, !writing, configuration.legacyWriteAuthority === self, !context.autosaveEnabled,
              store.context == access.context, store.isBound(to: access),
              store.context.sceneID == sceneID else { throw HanlinHostError.staleContext }
        if let configured = HanlinApplicationContextRegistry.configuration(for: context.container).legacyWriteAuthority,
           configured !== self { throw HanlinHostError.staleContext }
        let namespace = try configuration.namespace(conversationID: conversationID, temporary: false)
        guard store.context.namespace == namespace else { throw HanlinHostError.staleContext }
        let id: UUID? = conversationID
        var descriptor = FetchDescriptor<ChatRecords>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 2
        let records = try context.fetch(descriptor)
        guard records.count == 1, let conversation = records.first,
              !conversation.isDeleted, conversation.modelContext === context else { throw HanlinHostError.staleContext }
        let key = Key(context: ObjectIdentifier(context), conversationID: conversationID)
        let binding = Binding(context: context, conversation: conversation,
                              namespace: namespace, store: store, access: access, key: key,
                              requireCurrentSource: requireCurrentSource)
        try requireOriginal(binding, on: conversation, in: context)
        try requirePendingOwnership(binding, on: conversation, in: context)
        // Closing the previous binding before the await also closes suspended old
        // stores/jobs. Even a failed replacement leaves this managed writer closed.
        bindings[key] = binding
        issuedAccesses[ObjectIdentifier(access)] = access
        do {
            let permit = try await store.admitLegacyWrite(for: conversationID, origin: namespace)
            try Task.checkCancellation()
            guard !isInvalidated, bindings[key] === binding else { throw HanlinHostError.staleContext }
            try requireOriginal(binding, on: conversation, in: context)
            try requirePendingOwnership(binding, on: conversation, in: context)
            binding.permit = permit
            return permit
        } catch {
            if bindings[key] === binding { bindings.removeValue(forKey: key) }
            throw error
        }
    }

    /// Invoke before sign-out, account/workspace/scene replacement or unmount.
    /// Reentrant invalidation closes the next save immediately and defers the
    /// mutex-taking revocation until the original synchronous transaction exits.
    public func invalidate() {
        isInvalidated = true
        let leases = Array(issuedAccesses.values)
        issuedAccesses.removeAll()
        bindings.removeAll()
        if writing { deferredRevocations.append(contentsOf: leases) }
        else { leases.forEach { $0.revoke() } }
    }

    static func capture(for conversation: ChatRecords, in context: ModelContext) -> MutationScope {
        let authority = HanlinApplicationContextRegistry.configuration(for: context.container).legacyWriteAuthority
        return authority?.capturedScope(for: conversation, in: context)
            ?? MutationScope(authority: nil, binding: nil)
    }

    func capturedScope(for conversation: ChatRecords, in context: ModelContext) -> MutationScope {
        let binding = conversation.id.flatMap { id in
            bindings[Key(context: ObjectIdentifier(context), conversationID: id)]
        }
        return MutationScope(authority: self, binding: binding)
    }

    private func requireOriginal(_ binding: Binding, on conversation: ChatRecords, in context: ModelContext) throws {
        try binding.requireCurrentSource()
        guard !isInvalidated,
              binding.context === context, binding.conversation === conversation,
              conversation.modelContext === context, !conversation.isDeleted,
              conversation.id == binding.key.conversationID,
              conversation.persistentModelID == binding.persistentID, !context.autosaveEnabled
        else { throw HanlinHostError.staleContext }
        _ = try HanlinAppConversationStore.requireOriginalConversation(context: context, conversation: conversation,
            conversationID: binding.key.conversationID, temporary: false)
        // An inserted replacement or a cached row deleted by another context
        // cannot become the original source merely by reusing its public UUID.
        let reader = ModelContext(context.container)
        reader.autosaveEnabled = false
        let id: UUID? = binding.key.conversationID
        var descriptor = FetchDescriptor<ChatRecords>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 2
        let stored = try reader.fetch(descriptor)
        guard stored.count == 1, let original = stored.first, original.persistentModelID == binding.persistentID else {
            throw HanlinHostError.staleContext
        }
        try validateExecutionIdentity(original.agentSDKRecordData, binding: binding)
        try validateExecutionIdentity(conversation.agentSDKRecordData, binding: binding)
    }

    private func validateExecutionIdentity(_ data: Data?, binding: Binding) throws {
        guard let data else { return }
        guard data.count <= 4 * 1_048_576 else { throw HanlinHostError.storageLimitExceeded }
        let record: HanlinConversationRecord
        do { record = try JSONDecoder().decode(HanlinConversationRecord.self, from: data) }
        catch { throw HanlinHostError.invalidRecord }
        try record.validate()
        guard record.conversationID == binding.key.conversationID, record.namespace == binding.namespace else {
            throw HanlinHostError.invalidRecord
        }
    }

    private func requirePendingOwnership(_ binding: Binding, on conversation: ChatRecords,
                                         in context: ModelContext) throws {
        let inserted = Set(context.insertedModelsArray.map { ObjectIdentifier($0) })
        let deleted = Set(context.deletedModelsArray.map { ObjectIdentifier($0) })
        let pending = context.insertedModelsArray + context.changedModelsArray + context.deletedModelsArray
        let reader = ModelContext(context.container)
        reader.autosaveEnabled = false
        var checked = Set<ObjectIdentifier>()
        for model in pending {
            guard checked.insert(ObjectIdentifier(model)).inserted else { continue }
            if let row = model as? ChatRecords, row === conversation,
               row.persistentModelID == binding.persistentID { continue }
            if let message = model as? ChatMessages {
                let id = message.id
                var descriptor = FetchDescriptor<ChatMessages>(predicate: #Predicate { $0.id == id })
                descriptor.fetchLimit = 2
                let originals = try reader.fetch(descriptor)
                if inserted.contains(ObjectIdentifier(message)), originals.isEmpty,
                   message.record === conversation { continue }
                // A mutable inverse is not proof of original ownership. Join an
                // existing row to its committed parent through a fresh reader.
                // Deletion may clear the current inverse, but cannot change this
                // persisted identity check or authorize a foreign reparented row.
                if originals.count == 1, let original = originals.first,
                   original.persistentModelID == message.persistentModelID,
                   original.record?.persistentModelID == binding.persistentID,
                   original.record?.id == binding.key.conversationID,
                   deleted.contains(ObjectIdentifier(message)) || message.record === conversation { continue }
            }
            // ModelContext.save flushes all pending models, including unrelated
            // host entities. Leave those edits untouched for their own writer.
            throw HanlinHostError.unresolvedWrite
        }
    }

    private func perform<Result>(_ binding: Binding, on conversation: ChatRecords, in context: ModelContext,
                                 _ mutation: (_ save: () throws -> Void) throws -> Result) throws -> Result {
        guard !writing, !isInvalidated, bindings[binding.key] === binding,
              let permit = binding.permit else { throw HanlinHostError.staleContext }
        writing = true
        defer {
            writing = false
            let leases = deferredRevocations
            deferredRevocations.removeAll()
            leases.forEach { $0.revoke() }
        }
        return try binding.store.withLegacyWrite(permit) {
            try requireOriginal(binding, on: conversation, in: context)
            try requirePendingOwnership(binding, on: conversation, in: context)
            return try mutation {
                try binding.requireCurrentSource()
                guard !isInvalidated, bindings[binding.key] === binding,
                      !context.autosaveEnabled else { throw HanlinHostError.staleContext }
                try validateExecutionIdentity(conversation.agentSDKRecordData, binding: binding)
                try requirePendingOwnership(binding, on: conversation, in: context)
                try context.save()
            }
        }
    }
}
