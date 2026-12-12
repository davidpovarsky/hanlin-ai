import Foundation
import HanlinHostContracts
import Observation
import SwiftData

/// An explicit terminal boundary for one ORIGINAL displayed conversation.
/// This handle creates no conversation, Session, renderer, or persistence store.
/// Keep it across transient sheets/full-screen presentations; invalidate it only
/// when the embedding source actually retires, then await invalidateAndDrain().
@MainActor @Observable
public final class HanlinConversationLifetime {
    public let context: HanlinApplicationContext
    public let conversationID: UUID
    public let executionSceneID: UUID
    public private(set) var isInvalidated = false
    public private(set) var isBound = false

    typealias TerminalDrain = @MainActor () async throws -> Void

    @MainActor
    private struct Binding {
        let owner: HanlinAppAgentSessionOwner
        let sourceID: UUID
        let validate: @MainActor () throws -> Void
        let retire: @MainActor () -> TerminalDrain
    }

    @MainActor
    private final class Execution {
        weak var lifetime: HanlinConversationLifetime?
        var isExecuting = true
        init(_ lifetime: HanlinConversationLifetime) { self.lifetime = lifetime }
    }

    @TaskLocal private static var executions: [Execution] = []
    @ObservationIgnored private let record: ChatRecords
    @ObservationIgnored private let validateEmbeddingSource: @MainActor () throws -> Void
    @ObservationIgnored private var binding: Binding?
    @ObservationIgnored private var terminalDrain: TerminalDrain?
    @ObservationIgnored private var retirement: Task<Void, any Error>?
    @ObservationIgnored private var originalTasks: [UUID: Task<Void, Never>] = [:]
    @ObservationIgnored private var draftEntries: [UUID: Int] = [:]
    @ObservationIgnored private var draftWaiters: [CheckedContinuation<Void, Never>] = []
    @ObservationIgnored private var trackingFailure: (any Error)?

    public init(context: HanlinApplicationContext, conversationID: UUID,
                executionSceneID: UUID,
                validateSource: @escaping @MainActor () throws -> Void) throws {
        try validateSource()
        let record = try context.record(conversationID)
        guard record.modelContext === context.modelContainer.mainContext else {
            throw HanlinHostError.staleContext
        }
        self.context = context
        self.conversationID = conversationID
        self.executionSceneID = executionSceneID
        self.record = record
        self.validateEmbeddingSource = validateSource
        try validateIdentity()
    }

    /// Validates the configured source before the original view has appeared.
    /// This does not attest that a displayed owner has mounted.
    public func validateSource() throws {
        guard !isInvalidated else { throw HanlinHostError.staleContext }
        try validateEmbeddingSource()
        try validateIdentity()
        guard !isInvalidated else { throw HanlinHostError.staleContext }
    }

    /// Use for operations that require the actual original displayed owner.
    public func validateMountedSource() throws {
        try validateSource()
        guard let binding else { throw HanlinHostError.staleContext }
        try binding.validate()
        guard !isInvalidated, self.binding?.owner === binding.owner,
              self.binding?.sourceID == binding.sourceID else {
            throw HanlinHostError.staleContext
        }
    }

    /// Terminal closure closes UI admission; it does not waive the embedding
    /// source's original authority at the final captured-writer commit.
    func validateOriginalSourceForFinalWrite() throws {
        guard isInvalidated else { throw HanlinHostError.staleContext }
        try validateEmbeddingSource()
        try validateIdentity()
    }

    private func validateIdentity() throws {
        guard HanlinApplicationContextRegistry.context(for: context.modelContainer) === context,
              record.modelContext === context.modelContainer.mainContext,
              !record.isDeleted, record.id == conversationID,
              try context.record(conversationID) === record else {
            throw HanlinHostError.staleContext
        }
    }

    /// Called only by the original ChatView with its actual @State owner.
    /// A new view owner cannot adopt an old handle, even with the same UUIDs.
    func bind(owner: HanlinAppAgentSessionOwner, sourceID: UUID,
              record: ChatRecords, modelContext: ModelContext, sceneID: UUID,
              validate: @escaping @MainActor () throws -> Void,
              retire: @escaping @MainActor () -> TerminalDrain) throws {
        try validateSource()
        guard record === self.record, modelContext === context.modelContainer.mainContext,
              sceneID == executionSceneID else { throw HanlinHostError.staleContext }
        try validate()
        if let binding {
            guard binding.owner === owner, binding.sourceID == sourceID else {
                throw HanlinHostError.staleContext
            }
            return
        }
        guard !isBound, !isInvalidated else { throw HanlinHostError.staleContext }
        binding = Binding(owner: owner, sourceID: sourceID, validate: validate, retire: retire)
        isBound = true
    }

    func admits(owner: HanlinAppAgentSessionOwner, sourceID: UUID) -> Bool {
        guard !isInvalidated, isBound, let binding else { return false }
        return binding.owner === owner && binding.sourceID == sourceID
    }

    /// Closes new callbacks synchronously. Cancellation alone is not a drain.
    public func invalidate() {
        guard !isInvalidated else { return }
        isInvalidated = true
        // Capture the original writers before the view's existing cancellation
        // path clears its current APIManager/projection references.
        if let binding { terminalDrain = binding.retire() }
        for task in originalTasks.values { task.cancel() }
    }

    /// Joins the same retained original work and preserves its real failures.
    /// A reentrant producer/Home caller must leave the join to an external caller.
    public func invalidateAndDrain() async throws {
        invalidate()
        guard !Self.executions.contains(where: { $0.lifetime === self && $0.isExecuting }) else {
            throw HanlinHostError.unresolvedWrite
        }
        try binding?.owner.requireExternalPreparationDrain()
        if let retirement {
            try await retirement.value
            if let trackingFailure { throw trackingFailure }
            return
        }
        // SwiftUI may enter an inert draft observer before onAppear binds an owner.
        // Even that path joins observed work and preserves any real tracking failure.
        let terminalDrain = terminalDrain
        let task = Task { @MainActor in
            defer { self.binding = nil; self.terminalDrain = nil }
            var failure: (any Error)?
            do { try await terminalDrain?() } catch { failure = error }
            do { try await self.drainOriginalTasks() } catch { failure = failure ?? error }
            do { try await self.drainDraftTasks() } catch { failure = failure ?? error }
            if let failure { throw failure }
        }
        retirement = task
        try await task.value
        if let trackingFailure { throw trackingFailure }
    }

    // These are references to tasks the original ChatView already creates.
    // No producer or replacement task queue is started by this collection.
    func retainOriginalTask(_ task: Task<Void, Never>, id: UUID,
                            owner: HanlinAppAgentSessionOwner, sourceID: UUID) throws {
        guard !isInvalidated, let binding, binding.owner === owner,
              binding.sourceID == sourceID, originalTasks[id] == nil else {
            task.cancel()
            rememberWriteFailure(HanlinHostError.staleContext)
            throw HanlinHostError.staleContext
        }
        originalTasks[id] = task
    }

    func rememberWriteFailure(_ error: any Error) {
        trackingFailure = trackingFailure ?? error
    }

    func originalTaskFinished(_ id: UUID) {
        guard originalTasks.removeValue(forKey: id) != nil else {
            trackingFailure = trackingFailure ?? HanlinHostError.unresolvedWrite
            return
        }
    }

    /// Wraps the existing task's operation, without constructing another task.
    static func withOriginalExecution(lifetime: HanlinConversationLifetime?,
                                      operation: @MainActor () async -> Void) async {
        guard let lifetime else { await operation(); return }
        let execution = Execution(lifetime)
        defer { execution.isExecuting = false }
        await $executions.withValue(executions + [execution], operation: operation)
    }

    func drainOriginalTasks() async throws {
        while !originalTasks.isEmpty {
            let tasks = Array(originalTasks.values)
            for task in tasks { await task.value }
        }
        if let trackingFailure { throw trackingFailure }
    }

    /// One activation can have overlapping successive SwiftUI .task revisions.
    /// Count real entry/completion pairs; pause() is never a completion receipt.
    func observeDraftTask(_ event: HanlinDraftPersistenceTaskEvent) {
        switch event {
        case .entered(let activationID):
            draftEntries[activationID, default: 0] += 1
        case .finished(let activationID):
            guard let count = draftEntries[activationID], count > 0 else {
                trackingFailure = trackingFailure ?? HanlinHostError.unresolvedWrite
                return
            }
            if count == 1 { draftEntries.removeValue(forKey: activationID) }
            else { draftEntries[activationID] = count - 1 }
            if draftEntries.isEmpty {
                let waiters = draftWaiters
                draftWaiters.removeAll()
                for waiter in waiters { waiter.resume() }
            }
        }
    }

    func drainDraftTasks() async throws {
        while !draftEntries.isEmpty {
            await withCheckedContinuation { draftWaiters.append($0) }
        }
        if let trackingFailure { throw trackingFailure }
    }
}
