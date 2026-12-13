import Foundation
import HanlinChatCore
import HanlinHostContracts
import HanlinPlatformContracts

public struct HanlinAgentEvent: Sendable {
    public let session: HanlinHostSession
    public let interactionOrigin: HanlinHostInteractionOrigin?
    public let runID: UUID
    public let step: Int
    public let sequence: UInt64
    public let event: HanlinAISDKStreamEvent
}

public struct HanlinAgentRunCompletion: Sendable {
    public enum Outcome: Sendable { case completed, cancelled, failed(HanlinHostError) }
    public let session: HanlinHostSession
    public let runID: UUID
    public let outcome: Outcome
}

public struct HanlinAgentRunCancellation: Sendable {
    public let session: HanlinHostSession
    public let runID: UUID
    /// An uncertain or missing host outcome still requires original-host reconciliation.
    public let requiresReconciliation: Bool
}

public struct HanlinAgentToolApproval: Sendable {
    public let session: HanlinHostSession
    public let runID: UUID
    public let step: Int
    public let request: HanlinAISDKToolApprovalRequest
    public let deadline: Date
}


public struct HanlinAgentHostOperationResult: Sendable {
    public let session: HanlinHostSession
    public let runID: UUID
    public let output: HanlinAISDKToolExecutionOutput
    public let receipt: HanlinHostExecutionResult
}
public struct HanlinAgentHostOperationFailure: Error, LocalizedError, Sendable {
    public let session: HanlinHostSession
    public let runID: UUID
    public let message: String
    public let effectState: HanlinHostEffectState
    public let receipt: HanlinHostExecutionResult?
    public var errorDescription: String? { message }
}

/// A DI/persistence facade over the original Host and optional HanlinAISDKAgentEngine.
/// A host-only consumer uses the same dispatcher/CAS without a model. No app singleton, SwiftData or renderer.
@MainActor
public final class HanlinAgentSession {
    public let identity: HanlinHostSession
    /// The actual producer reserves this run synchronously before any await.
    /// Consumers use it to fence late completion, without inventing a chat row.
    public var onRunStarted: (@MainActor @Sendable (HanlinHostSession, UUID) -> Void)?
    public var onHostProgress: (@MainActor @Sendable (HanlinHostProgressEvent) -> Void)?
    public var onHostResult: (@MainActor @Sendable (HanlinHostResultEvent) -> Void)?
    public var onRunCompletion: (@MainActor @Sendable (HanlinAgentRunCompletion) -> Void)?
    public var onProviderToolApproval: (@MainActor @Sendable (HanlinAgentToolApproval) async -> Bool)?
    public var onSessionInvalidated: (@MainActor @Sendable (HanlinHostSession) -> Void)?
    private let host: any HanlinHostIntegration
    private var engine: HanlinAISDKAgentEngine?
    private let store: any HanlinConversationStore
    private let capabilities: (any HanlinHostCapabilitySource)?
    private let interactions: (any HanlinHostInteractionSource)?
    private let diagnostics: (any HanlinDiagnosticsSink)?
    private let defaultFallbackResolver: HanlinAgentFallbackResolver?
    private let attachmentStore: (any HanlinAttachmentStore)?
    public let dispatcher: HanlinHostDispatcher
    public var isRunning: Bool { activeRun != nil || cancellationTask != nil || !toolExecutions.isEmpty }
    /// Actual synchronous revocation state, including cancellation while host IO drains.
    public var isInvalidated: Bool { invalidated }
    private var activeRun: UUID?
    private var activeRunControl: HanlinAISDKRunControl?
    private var transcriptRun: UUID?
    private var cancelledRuns = Set<UUID>()
    private var cancellationTask: (run: UUID, task: Task<HanlinAgentRunCancellation, Error>)?
    private var runWaiters: [UUID: [CheckedContinuation<Void, Never>]] = [:]
    // Observation may terminate while this exact producer still owns native work.
    // Preparation has no installed observation and keeps its original visible ID.
    public var currentRunID: UUID? {
        activeRun == terminatedObservationRun ? nil : activeRun
    }
    private var terminatedObservationRun: UUID?
    private var reportedRunCompletions = Set<UUID>()
    private var profileSnapshots: [UUID: HanlinAgentProfile] = [:]
    private var runLineage: [UUID: HanlinAgentRunLineage] = [:]
    private var modelAttempts: [UUID: [HanlinModelAttemptEvent]] = [:]
    private var runModels: [UUID: HanlinModelReference] = [:]
    private var resolvedFallbacks: [UUID: HanlinAgentResolvedFallback] = [:]
    private var hostOperationAdmissions: [UUID: @MainActor @Sendable () throws -> Void] = [:]
    private var record: HanlinConversationRecord?
    private var entries: [HanlinTranscriptEntry] = []
    private var sequence: UInt64 = 0
    private var step = 0
    private var preparationError: HanlinHostError?
    private var invalidated = false
    private var producerTask: Task<Void, Never>?
    @MainActor private final class RunDeadline {
        var expired = false
    }
    // The stream consumer can finish before a cancelled, already-entered Host call.
    // Retain each real execution through its original metadata CAS, not only its consumer.
    private var toolExecutions: [UUID: Task<HanlinAISDKToolExecutionOutput, Error>] = [:]
    private var toolExecutionRuns: [UUID: UUID] = [:]
    private var persistenceTail: Task<Void, Error>?
    private var associatedInvocations: [HanlinToolInvocationID: String] = [:]
    private var currentCatalog: HanlinHostCatalog?
    private var activeAgentScope: HanlinAgentToolScope?
    private var interactionOrigins = Set<HanlinHostInteractionOrigin>()
    private var observedInteractionOrigins = Set<HanlinHostInteractionOrigin>()
    private var interactionRequests = Set<UUID>()
    private var completedLiveRuns = Set<UUID>()
    // The original ordered transcript is the authority. These values own only
    // current admission tasks and transient bytes retained by this live run.
    private struct InterventionAdmission {
        let request: HanlinAgentInterventionRequest
        let payload: Data
        let task: Task<HanlinAgentInterventionEvent, Error>
    }
    private struct PreparedIntervention {
        let request: HanlinAgentInterventionRequest
        let message: HanlinAISDKMessage
        let attachmentBytes: [Data]
    }
    private var interventionAdmissions: [UUID: InterventionAdmission] = [:]
    private var preparedInterventions: [UUID: PreparedIntervention] = [:]
    private var interventionRuns = Set<UUID>()
    private var closingInterventions: [UUID: HanlinInterventionReason] = [:]
    @TaskLocal private static var attachmentReadExecutions: [AttachmentReadExecution] = []
    @MainActor private final class AttachmentReadExecution {
        let owner: ObjectIdentifier
        let run: UUID
        var isActive = true
        init(owner: ObjectIdentifier, run: UUID) { self.owner = owner; self.run = run }
    }

    public init(identity: HanlinHostSession, host: any HanlinHostIntegration, engine: HanlinAISDKAgentEngine? = nil,
                store: any HanlinConversationStore, capabilities: (any HanlinHostCapabilitySource)? = nil,
                interactions: (any HanlinHostInteractionSource)? = nil,
                diagnostics: (any HanlinDiagnosticsSink)? = nil,
                fallbackResolver: HanlinAgentFallbackResolver? = nil,
                attachmentStore: (any HanlinAttachmentStore)? = nil) {
        self.identity = identity; self.host = host; self.engine = engine; self.store = store
        self.capabilities = capabilities; self.diagnostics = diagnostics
        self.defaultFallbackResolver = fallbackResolver
        self.attachmentStore = attachmentStore
        // Hosts can pass their original interaction interface explicitly, just
        // like step capabilities. Keep inference for existing SDK clients.
        self.interactions = interactions ?? (host as? any HanlinHostInteractionSource)
        self.dispatcher = HanlinHostDispatcher(host: host)
    }

    /// Selects the original shared engine for a later turn without replacing this
    /// Session, dispatcher, store, interaction origins or native host authority.
    /// The previous producer and cancellation owner must already have drained.
    /// The next original stream still obtains fresh host/context admission.
    public func selectModelEngineForNextRun(_ replacement: HanlinAISDKAgentEngine) throws {
        try Task.checkCancellation()
        guard !invalidated else { throw HanlinHostError.staleContext }
        guard !isRunning, producerTask == nil, toolExecutions.isEmpty else {
            throw HanlinHostError.duplicateInvocation
        }
        engine = replacement
    }

    /// Admit a user instruction to this exact live producer. The returned event
    /// is durable queue admission, never a claim that a provider or tool acted.
    /// A cancelled caller does not withdraw an already submitted UUID; read its
    /// original receipt or stop the actual run instead of minting a replay ID.
    public func submitIntervention(_ request: HanlinAgentInterventionRequest) async throws -> HanlinAgentInterventionEvent {
        try Task.checkCancellation()
        try request.validate()
        guard !invalidated, request.scope.session == identity else { throw HanlinHostError.staleContext }
        let run = request.scope.runID
        let payload = try request.canonicalPayloadData()
        if let admission = interventionAdmissions[request.id] {
            guard admission.payload == payload else { throw HanlinHostError.idempotencyConflict }
            return try await admission.task.value
        }
        if let original = entries.compactMap({ entry -> HanlinAgentInterventionEvent? in
            guard case .agentIntervention(let event) = entry.payload, event.request.id == request.id else { return nil }
            return event
        }).last {
            guard try original.request.canonicalPayloadData() == payload else { throw HanlinHostError.idempotencyConflict }
        }
        if let prior = latestIntervention(request.id, run: run) {
            guard try prior.request.canonicalPayloadData() == payload else { throw HanlinHostError.idempotencyConflict }
            if transcriptRun == run { try await persistenceTail?.value }
            // An exact retry may read its original receipt after normal EOF or
            // while a newer run is active. It never admits into that newer run.
            let saved = try await interventionEvents(runID: run)
            guard let receipt = saved.last(where: { $0.request.id == request.id }),
                  try receipt.request.canonicalPayloadData() == payload else { throw HanlinHostError.unresolvedWrite }
            return receipt
        }
        try requireInterventionRun(run)
        let profile = profileSnapshots[run]
        let task = Task { @MainActor in
            defer { self.interventionAdmissions.removeValue(forKey: request.id) }
            return try await self.acceptIntervention(request, profile: profile)
        }
        interventionAdmissions[request.id] = .init(request: request, payload: payload, task: task)
        return try await task.value
    }

    /// Read original ordered events only. Historical queued/accepted entries
    /// remain unfinished history after relaunch; this method never resumes them.
    public func interventionEvents(runID: UUID) async throws -> [HanlinAgentInterventionEvent] {
        try Task.checkCancellation()
        guard !invalidated else { throw HanlinHostError.staleContext }
        let current = try await host.context(for: identity)
        try Task.checkCancellation()
        guard !invalidated, current == identity.context else { throw HanlinHostError.staleContext }
        let saved = try await store.load(identity.conversationID, namespace: identity.context.namespace)
        let after = try await host.context(for: identity)
        try Task.checkCancellation()
        guard !invalidated, after == identity.context else { throw HanlinHostError.staleContext }
        try saved?.validate()
        guard saved.map({ $0.namespace == identity.context.namespace && $0.conversationID == identity.conversationID }) ?? true else {
            throw HanlinHostError.resultMismatch
        }
        return try saved?.interventionEvents(runID: runID) ?? []
    }

    private func requireInterventionRun(_ run: UUID, profile: HanlinAgentProfile? = nil,
                                        checkProfile: Bool = false) throws {
        try requireActive(run: run)
        guard interventionRuns.contains(run), closingInterventions[run] == nil,
              transcriptRun == run, runModels[run] != nil, record != nil else {
            throw HanlinHostError.staleContext
        }
        if checkProfile, profileSnapshots[run] != profile { throw HanlinHostError.staleContext }
    }

    private func interventionEvents(in source: [HanlinTranscriptEntry], run: UUID) -> [HanlinAgentInterventionEvent] {
        source.compactMap { entry in
            guard entry.runID == run, case .agentIntervention(let event) = entry.payload else { return nil }
            return event
        }
    }

    private func latestIntervention(_ id: UUID, run: UUID) -> HanlinAgentInterventionEvent? {
        interventionEvents(in: entries, run: run).last { $0.request.id == id }
    }

    private func durableIntervention(_ id: UUID, run: UUID) throws -> HanlinAgentInterventionEvent {
        guard let event = interventionEvents(in: record?.entries ?? [], run: run).last(where: { $0.request.id == id }) else {
            throw HanlinHostError.unresolvedWrite
        }
        return event
    }

    private func appendIntervention(_ request: HanlinAgentInterventionRequest, status: HanlinInterventionStatus,
                                    appliedStep: Int? = nil, reason: HanlinInterventionReason? = nil) throws {
        let prior = interventionEvents(in: entries, run: request.scope.runID).last?.sequence ?? 0
        guard prior < UInt64.max else { throw HanlinHostError.storageLimitExceeded }
        let event = HanlinAgentInterventionEvent(request: request, sequence: prior + 1, status: status,
            appliedStep: appliedStep, reason: reason)
        try event.validateTransition(after: latestIntervention(request.id, run: request.scope.runID))
        try append(.agentIntervention(event), run: request.scope.runID, stepOverride: appliedStep)
    }

    private func persistInterventions(_ run: UUID) async throws {
        guard transcriptRun == run, let model = runModels[run] ?? record?.model else { throw HanlinHostError.staleContext }
        try await persist(model: model)
    }

    private func acceptIntervention(_ request: HanlinAgentInterventionRequest,
                                    profile: HanlinAgentProfile?) async throws -> HanlinAgentInterventionEvent {
        let run = request.scope.runID
        try await requireCurrent(run: run)
        try requireInterventionRun(run, profile: profile, checkProfile: true)
        let prior = interventionEvents(in: entries, run: run).last?.sequence ?? 0
        guard request.expectedSequence == prior else { throw HanlinHostError.storeConflict }
        try appendIntervention(request, status: .queued)
        do {
            try await persistInterventions(run)
            try await requireCurrent(run: run)
            try requireInterventionRun(run, profile: profile, checkProfile: true)
            // Acceptance retains bytes read through the original resource
            // authority. Later step admission rereads that same reference and
            // refuses revoked or changed data rather than substituting new input.
            if !request.attachments.isEmpty, attachmentStore == nil { throw HanlinHostError.unsupportedProviderCapability }
            for reference in request.attachments { try validateInterventionAttachment(reference) }
            let prepared = try await prepareIntervention(request, run: run)
            try requireInterventionRun(run, profile: profile, checkProfile: true)
            preparedInterventions[request.id] = prepared
            try appendIntervention(request, status: .accepted)
            try await persistInterventions(run)
            try await requireCurrent(run: run)
            try requireInterventionRun(run, profile: profile, checkProfile: true)
            return try durableIntervention(request.id, run: run)
        } catch {
            // A failed canonical save poisons the original producer. It may not
            // dispatch another step while a durable admission is uncertain.
            do { try await persistenceTail?.value }
            catch {
                if activeRun == run { preparationError = (error as? HanlinHostError) ?? .invalidRecord; activeRunControl?.cancel() }
                throw error
            }
            if closingInterventions[run] != nil || cancelledRuns.contains(run) || invalidated {
                throw error // The original terminal owner records the exact reason.
            }
            if let last = latestIntervention(request.id, run: run), last.status == .queued {
                let safe = (error as? HanlinHostError) ?? .denied
                try appendIntervention(request, status: .rejected, reason: .rejected(safe))
                try await persistInterventions(run)
                return try durableIntervention(request.id, run: run)
            }
            throw error
        }
    }

    private func validateInterventionAttachment(_ reference: HanlinAttachmentReference) throws {
        guard reference.namespace == identity.context.namespace, reference.byteCount >= 0 else {
            throw HanlinHostError.staleContext
        }
        // This is the existing message transport's actual capability. Arbitrary
        // files are never mislabeled as images, interpreted as URLs or executed.
        guard reference.mediaType.hasPrefix("text/") || reference.mediaType == "application/json"
            || reference.mediaType.hasPrefix("image/") else { throw HanlinHostError.unsupportedProviderCapability }
    }

    private func readInterventionAttachment(_ reference: HanlinAttachmentReference, run: UUID) async throws -> Data {
        guard let attachmentStore else { throw HanlinHostError.unsupportedProviderCapability }
        let execution = AttachmentReadExecution(owner: ObjectIdentifier(self), run: run)
        let ancestry = Self.attachmentReadExecutions + [execution]
        defer { execution.isActive = false }
        // A caller may invoke lifecycle APIs from its original asynchronous
        // attachment authority. Preserve active ancestors across nested Session
        // callbacks, but expire inherited markers when this actual read returns.
        return try await Self.$attachmentReadExecutions.withValue(ancestry) {
            try await attachmentStore.read(reference, session: identity)
        }
    }

    private func isExecutingOwnAttachmentRead(run: UUID? = nil) -> Bool {
        Self.attachmentReadExecutions.contains {
            $0.isActive && $0.owner == ObjectIdentifier(self) && (run == nil || $0.run == run)
        }
    }

    private func prepareIntervention(_ request: HanlinAgentInterventionRequest, run: UUID) async throws -> PreparedIntervention {
        let profile = profileSnapshots[run]
        var parts: [HanlinAISDKMessagePart] = request.instruction.isEmpty ? [] : [.text(request.instruction)]
        var bytes: [Data] = []
        for reference in request.attachments {
            try validateInterventionAttachment(reference)
            let data = try await readInterventionAttachment(reference, run: run)
            try await requireCurrent(run: run)
            try requireInterventionRun(run, profile: profile, checkProfile: true)
            guard data.count == reference.byteCount else { throw HanlinHostError.resultMismatch }
            if reference.mediaType.hasPrefix("image/") { parts.append(.imageData(data, mediaType: reference.mediaType)) }
            else {
                guard let text = String(data: data, encoding: .utf8) else { throw HanlinHostError.invalidArguments }
                parts.append(.text(text))
            }
            bytes.append(data)
        }
        return .init(request: request, message: .init(role: .user, parts: parts), attachmentBytes: bytes)
    }

    private func prepareInterventionInputs(run: UUID) async throws -> [HanlinAISDKStepUserInput] {
        try await persistenceTail?.value
        try await requireCurrent(run: run)
        try requireInterventionRun(run)
        let committed = interventionEvents(in: record?.entries ?? [], run: run)
        var latest: [UUID: HanlinAgentInterventionEvent] = [:]
        for event in committed { latest[event.request.id] = event }
        let pending = latest.values.filter { $0.status == .accepted }.sorted { $0.sequence < $1.sequence }
        var inputs: [HanlinAISDKStepUserInput] = []
        for event in pending {
            do {
                guard let prepared = preparedInterventions[event.request.id],
                      try prepared.request.canonicalPayloadData() == event.request.canonicalPayloadData() else {
                    throw HanlinHostError.invalidRecord
                }
                try await validatePreparedIntervention(prepared, run: run)
                try requireInterventionRun(run)
                guard latestIntervention(event.request.id, run: run)?.status == .accepted else { continue }
                inputs.append(.init(id: event.request.id, messages: [prepared.message]))
            } catch {
                try requireInterventionRun(run)
                let safe = (error as? HanlinHostError) ?? .denied
                try appendIntervention(event.request, status: .rejected, reason: .rejected(safe))
                try await persistInterventions(run)
                try await requireCurrent(run: run)
            }
        }
        return inputs
    }

    private func validatePreparedIntervention(_ prepared: PreparedIntervention, run: UUID) async throws {
        let profile = profileSnapshots[run]
        guard prepared.request.scope.session == identity, prepared.request.scope.runID == run,
              prepared.attachmentBytes.count == prepared.request.attachments.count else { throw HanlinHostError.resultMismatch }
        for (index, reference) in prepared.request.attachments.enumerated() {
            let data = try await readInterventionAttachment(reference, run: run)
            try await requireCurrent(run: run)
            try requireInterventionRun(run, profile: profile, checkProfile: true)
            guard data == prepared.attachmentBytes[index], data.count == reference.byteCount else {
                throw HanlinHostError.resultMismatch
            }
        }
        try requireInterventionRun(run, profile: profile, checkProfile: true)
    }

    private func admitInterventionInputs(run: UUID, step: Int, ids: [UUID]) async throws {
        try await requireCurrent(run: run)
        try requireInterventionRun(run)
        if let preparationError { throw preparationError }
        try await persistenceTail?.value
        try await requireCurrent(run: run)
        guard step >= 0, Set(ids).count == ids.count else { throw HanlinHostError.invalidArguments }
        var newlyAdmitted: [HanlinAgentInterventionRequest] = []
        for id in ids {
            guard let prepared = preparedInterventions[id], let latest = latestIntervention(id, run: run),
                  try latest.request.canonicalPayloadData() == prepared.request.canonicalPayloadData() else {
                throw HanlinHostError.resultMismatch
            }
            switch latest.status {
            case .accepted: newlyAdmitted.append(prepared.request)
            case .applied:
                guard let originalStep = latest.appliedStep, originalStep <= step else { throw HanlinHostError.invalidRecord }
            default: throw HanlinHostError.staleContext
            }
            try await validatePreparedIntervention(prepared, run: run)
        }
        try requireInterventionRun(run)
        for request in newlyAdmitted { try appendIntervention(request, status: .applied, appliedStep: step) }
        if !newlyAdmitted.isEmpty { try await persistInterventions(run) }
        try await requireCurrent(run: run)
        // Applied proves that the original engine admitted the user input at
        // this step. It does not prove provider acquisition, output or effects.
        // Revalidation after CAS also fences revocation while storage suspended.
        for id in ids {
            guard let prepared = preparedInterventions[id] else { throw HanlinHostError.staleContext }
            try await validatePreparedIntervention(prepared, run: run)
        }
        try requireInterventionRun(run)
    }

    private func beginClosingInterventions(_ run: UUID, reason: HanlinInterventionReason) {
        guard interventionRuns.contains(run) else { return }
        if closingInterventions[run] == nil { closingInterventions[run] = reason }
        for admission in interventionAdmissions.values where admission.request.scope.runID == run { admission.task.cancel() }
    }

    private func closeInterventions(_ run: UUID, reason: HanlinInterventionReason) async throws {
        beginClosingInterventions(run, reason: reason)
        guard let reason = closingInterventions[run] else { return }
        var latest: [UUID: HanlinAgentInterventionEvent] = [:]
        for event in interventionEvents(in: entries, run: run) { latest[event.request.id] = event }
        let pending = latest.values.filter { $0.status == .queued || $0.status == .accepted }.sorted { $0.sequence < $1.sequence }
        for event in pending { try appendIntervention(event.request, status: .cancelled, reason: reason) }
        if !pending.isEmpty { try await persistInterventions(run) }
    }

    private func waitForInterventionAdmissions(_ run: UUID) async {
        while true {
            let tasks = interventionAdmissions.values.filter { $0.request.scope.runID == run }.map(\.task)
            guard !tasks.isEmpty else { return }
            for task in tasks { _ = await task.result }
        }
    }

    public func stream(messages: [HanlinAISDKMessage], systemPrompt: String? = nil,
                       modelReference: HanlinModelReference, maxSteps: Int? = nil,
                       structuredResponse: HanlinNativeStructuredResponse? = nil,
                       presentationReference: String? = nil,
                       transport: HanlinAISDKTurnTransport? = nil,
                       agentProfile: HanlinAgentProfile? = nil,
                       lineage: HanlinAgentRunLineage? = nil,
                       fallbackResolver: HanlinAgentFallbackResolver? = nil) async throws -> AsyncThrowingStream<HanlinAgentEvent, Error> {
        try agentProfile?.validate()
        return try await HanlinAgentProfileContext.$current.withValue(agentProfile) {
            try await startStream(messages: messages, systemPrompt: systemPrompt, modelReference: modelReference,
                                  maxSteps: maxSteps ?? agentProfile?.runtime.maxSteps, interactionOrigin: nil, structuredResponse: structuredResponse,
                                  presentationReference: presentationReference, transport: transport, lineage: lineage,
                                  fallbackResolver: fallbackResolver)
        }
    }

    private func startStream(messages: [HanlinAISDKMessage], systemPrompt: String?, modelReference: HanlinModelReference,
                             maxSteps: Int?, interactionOrigin: HanlinHostInteractionOrigin?,
                             structuredResponse: HanlinNativeStructuredResponse?,
                             presentationReference: String?, transport: HanlinAISDKTurnTransport?,
                             lineage: HanlinAgentRunLineage? = nil,
                             fallbackResolver: HanlinAgentFallbackResolver? = nil) async throws -> AsyncThrowingStream<HanlinAgentEvent, Error> {
        guard let engine else { throw HanlinHostError.unsupportedProviderCapability }
        guard !invalidated else { throw HanlinHostError.staleContext }
        guard !isRunning else { throw HanlinHostError.duplicateInvocation }
        guard host.apiVersion.major == 1 else { throw HanlinHostError.unsupportedVersion }
        guard presentationReference.map({ !$0.isEmpty && $0.utf8.count <= 4096 }) ?? true else { throw HanlinHostError.invalidArguments }
        let profile = HanlinAgentProfileContext.current
        let selectedFallback = profile?.runtime.fallbackModel
        let resolver = fallbackResolver ?? defaultFallbackResolver
        guard selectedFallback == nil || resolver != nil else { throw HanlinHostError.unsupportedProviderCapability }
        // Reserve before ANY store/host await. Concurrent starts cannot share a producer.
        let run = UUID()
        activeRun = run
        runModels[run] = modelReference
        onRunStarted?(identity, run)
        let runControl = HanlinAISDKRunControl()
        activeRunControl = runControl
        let runtime = profile?.runtime
        let deadline = RunDeadline()
        // The profile's budget includes preparation, not only provider streaming.
        // Expiry uses the original revocation and receipt-drain path.
        let timeoutTask: Task<Void, Never>? = runtime?.timeoutSeconds.map { seconds in
            Task { @MainActor [weak self] in
                do {
                    try await Task.sleep(for: .seconds(seconds))
                    try Task.checkCancellation()
                    guard let self, self.activeRun == run, !self.invalidated else { return }
                    deadline.expired = true
                    await self.invalidate()
                } catch { /* Completion cancels only this run's deadline. */ }
            }
        }
        do {
            try await requireCurrent(run: run)
            record = try await store.load(identity.conversationID, namespace: identity.context.namespace)
            try requireActive(run: run)
            if let record {
                try record.validate()
                guard record.workflowRun == nil else { throw HanlinHostError.invalidRecord }
            }
            entries = record?.entries ?? []
            profileSnapshots = record?.agentProfileSnapshots ?? [:]
            runLineage = record?.agentRunLineage ?? [:]
            modelAttempts = record?.modelAttempts ?? [:]
            if let profile = HanlinAgentProfileContext.current { profileSnapshots[run] = profile }
            if let lineage { runLineage[run] = lineage }
            guard entries.last?.sequence != UInt64.max else { throw HanlinHostError.storageLimitExceeded }
            sequence = (entries.last?.sequence).map { $0 + 1 } ?? 0
            transcriptRun = run
            step = 0; preparationError = nil
            persistenceTail = nil
            associatedInvocations = [:]
            // An interrupted dispatch must be reconciled by the original host before another run.
            var pending = Set<String>()
            for entry in entries {
                switch entry.payload {
                case .toolCall(let id, _, _): pending.insert(entry.runID.uuidString + id)
                case .toolResult(let id, let result):
                    if result.effectState != .uncertain { pending.remove(entry.runID.uuidString + id) }
                default: break
                }
            }
            guard pending.isEmpty else { throw HanlinHostError.unresolvedWrite }
            let catalog = try await host.catalog(for: identity.context)
            try await requireCurrent(run: run)
            try catalog.validate()
            guard !invalidated, catalog.context == identity.context, activeRun == run else { throw HanlinHostError.staleContext }
            if let profile = HanlinAgentProfileContext.current {
                if let resolver = capabilities as? any HanlinHostAgentProfileSource {
                    activeAgentScope = try await resolver.prepareAgentProfile(profile, session: identity)
                } else {
                    activeAgentScope = try HanlinAgentToolScope(profile: profile, catalog: catalog)
                }
                try await requireCurrent(run: run)
            } else { activeAgentScope = nil }
            currentCatalog = try scoped(catalog)
            if let presentationReference {
                try append(.presentationReference(version: 1, opaqueReference: presentationReference), run: run)
            }
            try await persist(model: modelReference)
            try requireActive(run: run)
            interventionRuns.insert(run)
            let localTextOnly = await engine.providerDescriptor.kind == .localLLM
            try await requireCurrent(run: run)
            let definitions = localTextOnly ? [] : try makeDefinitions(catalog: currentCatalog ?? catalog, run: run, model: modelReference)
            let providerFallback: HanlinAISDKFallbackResolver?
            let attemptObserver: HanlinAISDKModelAttemptObserver?
            if let target = selectedFallback, let profile, let resolver {
                providerFallback = { [weak self] acquisition in
                    guard let self else { throw HanlinHostError.cancelled }
                    return try await self.resolveFallback(acquisition, run: run, profile: profile,
                        target: target, resolver: resolver, deadline: deadline)
                }
                attemptObserver = { [weak self] event in
                    guard let self else { throw HanlinHostError.cancelled }
                    try await self.recordModelAttempt(event, run: run, primary: modelReference, deadline: deadline)
                }
            } else {
                providerFallback = nil
                attemptObserver = nil
            }
            let source = try await engine.stream(messages: messages, baseSystemPrompt: systemPrompt, tools: definitions,
                maxSteps: maxSteps,
                temperature: runtime?.temperature,
                reasoningEffort: runtime?.reasoningEffort,
                dynamicTools: { [weak self] in
                    guard let self, !self.invalidated, self.activeRun == run else { return [] }
                    do {
                        let refreshed = try await self.host.catalog(for: self.identity.context)
                        try await self.requireCurrent(run: run)
                        try refreshed.validate()
                        guard refreshed.context == self.identity.context else { throw HanlinHostError.staleContext }
                        // Existing core reloads when names change. Same-name descriptor changes must
                        // terminate this run explicitly rather than silently use an obsolete schema.
                        let scoped = try self.scoped(refreshed)
                        if let prior = self.currentCatalog,
                           Set(prior.tools.map(\.route.alias)) == Set(scoped.tools.map(\.route.alias)),
                           prior.revision != scoped.revision { throw HanlinHostError.staleContext }
                        self.currentCatalog = scoped
                        return localTextOnly ? [] : try self.makeDefinitions(catalog: scoped, run: run, model: modelReference)
                    } catch {
                        if self.activeRun == run { self.preparationError = (error as? HanlinHostError) ?? .denied }
                        return []
                    }
                },
                structuredResponse: structuredResponse,
                responseSchema: try runtime?.responseSchema?.canonicalJSONData(),
                requestApproval: { [weak self] request in
                    guard let self else { throw HanlinHostError.cancelled }
                    try await self.requireCurrent(run: run)
                    guard self.currentCatalog?.tools.contains(where: { $0.route.alias == request.toolName }) == true else {
                        return false // Unadvertised provider tools never acquire host authority.
                    }
                    let limits = try HanlinToolInvocationLimits()
                    let review = HanlinAgentToolApproval(session: self.identity, runID: run, step: self.step,
                        request: request, deadline: Date().addingTimeInterval(Double(limits.timeoutMilliseconds) / 1_000))
                    let allowed = await self.onProviderToolApproval?(review) ?? false
                    try Task.checkCancellation()
                    try await self.requireCurrent(run: run)
                    return allowed
                },
                cacheScope: .init(
                    namespace: [identity.context.namespace.app, identity.context.namespace.account,
                                identity.context.namespace.workspace, identity.context.namespace.space],
                    conversationID: identity.conversationID.uuidString,
                    promptVersion: "hanlin-system-v2"
                ),
                transport: transport,
                runControl: runControl,
                fallback: providerFallback,
                onModelAttempt: attemptObserver,
                onStepInputAdmission: { [weak self] index, ids in
                    guard let self else { throw HanlinHostError.cancelled }
                    try await self.admitInterventionInputs(run: run, step: index, ids: ids)
                },
                prepareStep: { [weak self] index in
                    guard let self, !self.invalidated, self.activeRun == run else { return .init(activeToolAliases: []) }
                    self.step = index
                    do {
                        try await self.requireCurrent(run: run)
                        let prepared = try await self.capabilities?.prepareStep(index, session: self.identity)
                        try await self.requireCurrent(run: run)
                        let scopedCatalog = self.currentCatalog ?? catalog
                        let known = Set(scopedCatalog.tools.map(\.route.alias))
                        let direct = scopedCatalog.tools.filter {
                            self.activeAgentScope?.directToolIDs.contains($0.route.logicalToolID) == true
                        }.map(\.route.alias)
                        let defaults = self.activeAgentScope == nil ? scopedCatalog.tools.map(\.route.alias) : direct
                        let aliases = Array(Set((prepared?.activeAliases ?? defaults) + direct)).sorted()
                        guard Set(aliases).isSubset(of: known) else { throw HanlinHostError.unknownTool }
                        let userInputs = try await self.prepareInterventionInputs(run: run)
                        return .init(activeToolAliases: localTextOnly ? [] : aliases, loadedSkillIDs: prepared?.skillIDs ?? [],
                                     loadedSkillInstructions: prepared?.instructions ?? [],
                                     visibleSchemaBytes: try scopedCatalog.tools.filter { !localTextOnly && aliases.contains($0.route.alias) }
                                        .reduce(0) { try $0 + $1.descriptor.inputSchema.canonicalJSONData().count },
                                     userInputs: userInputs)
                    } catch {
                        if self.activeRun == run { self.preparationError = (error as? HanlinHostError) ?? .denied }
                        return .init(activeToolAliases: [])
                    }
                })
            try requireActive(run: run)

            return AsyncThrowingStream { continuation in
                let task = Task { @MainActor in
                    defer { timeoutTask?.cancel() }
                    var eventSequence: UInt64 = 0
                    var streamStep = 0
                    var wasCancelled = false
                    await self.diagnostics?.record(.init(kind: .runStarted, runID: run))
                    do {
                        for try await event in source {
                            try await self.requireCurrent(run: run)
                            if let error = self.preparationError { throw error }
                            switch event {
                            case .stepStarted(let index, _): streamStep = index
                            case .textDelta(let text): try self.append(.text(text), run: run, stepOverride: streamStep)
                            case .reasoningDelta(let text): try self.append(.reasoning(text), run: run, stepOverride: streamStep)
                            case .finished(let reason, _):
                                // Original reconciliation reads the terminal tail.
                                // Close pending inputs before preserving that event.
                                try await self.closeInterventions(run, reason: .runEnded)
                                try self.requireActive(run: run)
                                try self.append(.finished(reason: reason), run: run, stepOverride: streamStep)
                            case .structuredPart(let part):
                                try self.append(.structuredPart(part, context: self.identity.context), run: run, stepOverride: streamStep)
                                // Preserve partial interrupted output in the authoritative conversation path.
                                try await self.persist(model: modelReference)
                                try await self.requireCurrent(run: run)
                                if case .a2uiMessage = part.payload {
                                    self.observedInteractionOrigins.insert(.init(session: self.identity, runID: run,
                                        messageID: part.messageID, partID: part.partID))
                                }
                            case .cancelled:
                                wasCancelled = true
                                try await self.closeInterventions(run, reason: .runCancelled)
                                try self.append(.cancelled, run: run, stepOverride: streamStep)
                            default: break
                            }
                            try self.requireActive(run: run)
                            continuation.yield(.init(session: self.identity, interactionOrigin: interactionOrigin,
                                runID: run, step: streamStep, sequence: eventSequence, event: event))
                            eventSequence += 1
                        }
                        // Cancellation can end AsyncThrowingStream iteration with nil.
                        // Observe it before joining an uncooperative original producer.
                        try self.requireActive(run: run)
                        self.beginClosingInterventions(run, reason: wasCancelled ? .runCancelled : .runEnded)
                        await runControl.waitUntilFinished()
                        await self.waitForToolExecutions(run)
                        _ = await self.dispatcher.drainOriginalWorkers(runID: run, session: self.identity)
                        try self.requireActive(run: run)
                        try await self.closeInterventions(run, reason: wasCancelled ? .runCancelled : .runEnded)
                        await self.waitForInterventionAdmissions(run)
                        try await self.persist(model: modelReference)
                        try self.requireActive(run: run)
                        self.finishRun(run)
                        if wasCancelled {
                            self.revokeInteractions(run: run)
                            if let interactionOrigin { self.revokeInteraction(interactionOrigin) }
                        } else {
                            self.completedLiveRuns.insert(run)
                        }
                        self.reportRunCompletion(run, outcome: wasCancelled ? .cancelled : .completed)
                        await self.diagnostics?.record(.init(kind: .runFinished, runID: run))
                        continuation.finish()
                    } catch {
                        runControl.cancel()
                        let interventionReason: HanlinInterventionReason = self.cancelledRuns.contains(run)
                            || self.invalidated || Task.isCancelled ? .runCancelled : .runFailed
                        self.beginClosingInterventions(run, reason: interventionReason)
                        // Close this stream's admission before any failure-persistence await.
                        if self.activeRun == run { self.terminatedObservationRun = run }
                        self.revokeInteractions(run: run)
                        if let interactionOrigin { self.revokeInteraction(interactionOrigin) }
                        let failure: Error = deadline.expired ? HanlinHostError.deadlineExceeded : error
                        var observationFailure: Error = failure
                        let reportsFailure = !self.cancelledRuns.contains(run)
                        do { try await self.closeInterventions(run, reason: interventionReason) }
                        catch { observationFailure = error }
                        if reportsFailure {
                            let safe = (failure as? HanlinHostError) ?? (Task.isCancelled ? .cancelled : .unsupportedProviderCapability)
                            self.reportRunCompletion(run, outcome: .failed(safe))
                            do { try self.append(.failed(code: safe), run: run); try await self.persist(model: modelReference) }
                            catch { observationFailure = error }
                        }
                        // End delivery without releasing the real producer, native workers,
                        // or their ordered receipt CAS. The same Session cannot be reused yet.
                        continuation.finish(throwing: observationFailure)
                        if reportsFailure {
                            await self.diagnostics?.record(.init(kind: .hostFailure, runID: run))
                        }
                        _ = await self.dispatcher.cancelAndDrain(runID: run, session: self.identity)
                        await runControl.waitUntilFinished()
                        await self.waitForToolExecutions(run)
                        await self.waitForInterventionAdmissions(run)
                        self.finishRun(run)
                    }
                }
                self.producerTask = task
                continuation.onTermination = { termination in
                    if case .cancelled = termination {
                        task.cancel()
                        Task { @MainActor in
                            // A delayed old consumer cannot revoke a newer run, and an
                            // explicit stop is reusable rather than terminal invalidation.
                            guard self.activeRun == run, !self.cancelledRuns.contains(run) else { return }
                            await self.invalidate()
                        }
                    }
                }
            }
        } catch {
            timeoutTask?.cancel()
            runControl.cancel()
            let interventionReason: HanlinInterventionReason = cancelledRuns.contains(run)
                || invalidated || Task.isCancelled ? .runCancelled : .runFailed
            beginClosingInterventions(run, reason: interventionReason)
            _ = await dispatcher.cancelAndDrain(runID: run, session: identity)
            await runControl.waitUntilFinished()
            await waitForToolExecutions(run)
            var terminalError: Error = error
            do { try await closeInterventions(run, reason: interventionReason) }
            catch { terminalError = error }
            await waitForInterventionAdmissions(run)
            finishRun(run)
            if deadline.expired { throw HanlinHostError.deadlineExceeded }
            throw terminalError
        }
    }

    /// Stops exactly the current run without discarding the conversation or the
    /// presentation identity. The shared engine, tool callbacks and original
    /// native host workers all finish before this method returns. A concurrent
    /// caller joins the same stop; no newer run can start during reconciliation.
    public func cancelCurrentRun() async throws -> HanlinAgentRunCancellation? {
        if let cancellationTask {
            guard !isExecutingOwnAttachmentRead(run: cancellationTask.run) else { throw HanlinHostError.unresolvedWrite }
            return try await cancellationTask.task.value
        }
        guard let run = activeRun else { return nil }
        let reentrantRead = isExecutingOwnAttachmentRead(run: run)
        cancelledRuns.insert(run)
        beginClosingInterventions(run, reason: .runCancelled)
        let control = activeRunControl
        control?.cancel()
        producerTask?.cancel()
        for (id, execution) in toolExecutions where toolExecutionRuns[id] == run { execution.cancel() }
        revokeInteractions(run: run)
        let task = Task { @MainActor in
            defer {
                if self.cancellationTask?.run == run { self.cancellationTask = nil }
            }
            let receipts = await self.dispatcher.cancelAndDrain(runID: run, session: self.identity)
            if self.activeRun == run {
                await withCheckedContinuation { self.runWaiters[run, default: []].append($0) }
            }
            await control?.waitUntilFinished()
            await self.waitForToolExecutions(run)
            await self.waitForInterventionAdmissions(run)
            try await self.persistenceTail?.value
            if self.transcriptRun == run, let model = self.record?.model {
                for event in receipts {
                    // Preserve the actual original reservation/result identity. Never
                    // infer a native effect or manufacture a successful cancellation.
                    let existing = self.entries.contains { entry in
                        guard entry.runID == run, case .toolResult(let id, let result) = entry.payload else { return false }
                        return id == event.call.providerCallID && result == event.result.metadataReceipt()
                    }
                    if !existing {
                        try self.append(.hostResultIdentity(resultID: event.resultID, call: event.call),
                                        run: run, stepOverride: event.call.step)
                        try self.append(.toolResult(providerCallID: event.call.providerCallID, result: event.result.metadataReceipt()),
                                        run: run, stepOverride: event.call.step)
                    }
                }
                try self.append(.cancelled, run: run)
                try await self.persist(model: model)
            }
            let outcome = HanlinAgentRunCancellation(session: self.identity, runID: run,
                requiresReconciliation: self.hasUnresolvedInvocations)
            self.reportRunCompletion(run, outcome: .cancelled)
            return outcome
        }
        cancellationTask = (run, task)
        // Revocation and the original cleanup owner are already installed. A
        // callback cannot join the producer that is currently awaiting itself;
        // an independent caller still joins this exact cancellation task.
        guard !reentrantRead else { throw HanlinHostError.unresolvedWrite }
        return try await task.value
    }

    private var hasUnresolvedInvocations: Bool {
        var pending = Set<String>()
        for entry in entries {
            switch entry.payload {
            case .toolCall(let id, _, _): pending.insert(entry.runID.uuidString + id)
            case .toolResult(let id, let result):
                if result.effectState != .uncertain { pending.remove(entry.runID.uuidString + id) }
            default: break
            }
        }
        return !pending.isEmpty
    }

    private func reportRunCompletion(_ run: UUID, outcome: HanlinAgentRunCompletion.Outcome) {
        guard reportedRunCompletions.insert(run).inserted else { return }
        onRunCompletion?(.init(session: identity, runID: run, outcome: outcome))
    }

    private func finishRun(_ run: UUID) {
        guard activeRun == run else { return }
        activeRun = nil
        resolvedFallbacks.removeValue(forKey: run)
        hostOperationAdmissions.removeValue(forKey: run)
        interventionRuns.remove(run)
        closingInterventions.removeValue(forKey: run)
        preparedInterventions = preparedInterventions.filter { $0.value.request.scope.runID != run }
        if terminatedObservationRun == run { terminatedObservationRun = nil }
        producerTask = nil
        activeRunControl = nil
        for waiter in runWaiters.removeValue(forKey: run) ?? [] { waiter.resume() }
    }

    private func waitForToolExecutions(_ run: UUID) async {
        // Keep the current original Task owners through their metadata CAS.
        // The donor's per-run counter is not a replacement for these actual writers.
        while true {
            let tasks = toolExecutions.compactMap { id, task in
                toolExecutionRuns[id] == run ? task : nil
            }
            guard !tasks.isEmpty else { return }
            for task in tasks { _ = await task.result }
        }
    }

    /// Auth/Space/scene invalidation is terminal for this presentation identity.
    public func invalidate() async {
        let firstInvalidation = !invalidated
        invalidated = true
        if let run = activeRun { beginClosingInterventions(run, reason: .runCancelled) }
        interactionOrigins.removeAll()
        observedInteractionOrigins.removeAll()
        completedLiveRuns.removeAll()
        activeRunControl?.cancel()
        producerTask?.cancel()
        for execution in toolExecutions.values { execution.cancel() }
        if firstInvalidation { onSessionInvalidated?(identity) }
        await dispatcher.invalidate(identity)
    }

    /// Retire this owner's actual writer before admitting a replacement Session.
    /// Revocation stays immediate; a completion callback alone is not a persistence barrier.
    public func invalidateAndDrain() async throws {
        let reentrantRead = isExecutingOwnAttachmentRead()
        let producer = producerTask
        let writer = persistenceTail
        let executions = Array(toolExecutions.values)
        let admissions = interventionAdmissions.values.map(\.task)
        await invalidate()
        guard !reentrantRead else { throw HanlinHostError.unresolvedWrite }
        await producer?.value
        // Cancellation requests cleanup; only these actual completions join Host return
        // and the original Session's ordered CAS. Never replay the effect to obtain a receipt.
        for execution in executions { _ = await execution.result }
        for admission in admissions { _ = await admission.result }
        // A reusable Stop may still own its final canonical cancellation write.
        _ = try await cancellationTask?.task.value
        try await writer?.value
        try await persistenceTail?.value
        // A preparation/inline writer, absent receipt or uncertain effect still blocks admission.
        guard !isRunning else { throw HanlinHostError.unresolvedWrite }
        var pending = Set<String>()
        for entry in entries {
            switch entry.payload {
            case .toolCall(let id, _, _): pending.insert(entry.runID.uuidString + id)
            case .toolResult(let id, let result):
                if result.effectState != .uncertain { pending.remove(entry.runID.uuidString + id) }
            default: break
            }
        }
        guard pending.isEmpty else { throw HanlinHostError.unresolvedWrite }
    }

    /// Surface deletion/replacement is explicit host lifecycle, independent of sheet visibility.
    public func revokeInteraction(_ origin: HanlinHostInteractionOrigin) {
        interactionOrigins.remove(origin)
        observedInteractionOrigins.remove(origin)
    }

    /// Called by the trusted presentation adapter AFTER official A2UI admission. Merely receiving
    /// model bytes does not enable actions. The host still owns live action/policy validation.
    public func admitInteraction(_ origin: HanlinHostInteractionOrigin) throws {
        guard !invalidated, origin.session == identity, observedInteractionOrigins.contains(origin) else { throw HanlinHostError.staleContext }
        interactionOrigins.insert(origin)
    }

    /// The trusted host binds a marked inline block to its original live response
    /// row. Unlike restored JSON, only an actually completed run of THIS session
    /// can supply this origin. Admission is provenance, never tool permission.
    public func admitInlinePresentation(_ origin: HanlinHostInteractionOrigin) throws {
        guard !invalidated, origin.session == identity, completedLiveRuns.contains(origin.runID),
              entries.contains(where: { entry in
                  guard entry.runID == origin.runID else { return false }
                  if case .text = entry.payload { return true }
                  if case .structuredPart = entry.payload { return true }
                  return false
              }) else { throw HanlinHostError.staleContext }
        observedInteractionOrigins.insert(origin)
        interactionOrigins.insert(origin)
    }

    /// Query/Mutation uses the same catalog, original dispatcher, Host consent,
    /// pending-before-effect journal and ordered persistence as model tools.
    /// No second agent loop or permission broker is introduced.
    public func executePresentationTool(_ request: HanlinHostInteractionRequest,
                                        alias: String, argumentsJSON: String,
                                        protectOutput: (@MainActor @Sendable (HanlinJSONValue) throws -> HanlinJSONValue)? = nil,
                                     presentationReference: String? = nil,
                                        onStarted: (@MainActor @Sendable (HanlinAgentEvent) throws -> Void)? = nil) async throws -> HanlinAISDKToolExecutionOutput {
        guard interactionRequests.insert(request.requestID).inserted else { throw HanlinHostError.duplicateInvocation }
        try await requireInteraction(request.origin)
        guard let model = record?.model else { throw HanlinHostError.staleContext }
        var pending = Set<String>()
        for entry in entries {
            switch entry.payload {
            case .toolCall(let id, _, _): pending.insert(entry.runID.uuidString + id)
            case .toolResult(let id, let result):
                if result.effectState != .uncertain { pending.remove(entry.runID.uuidString + id) }
            default: break
            }
        }
        guard pending.isEmpty else { throw HanlinHostError.unresolvedWrite }
        guard presentationReference.map({ !$0.isEmpty && $0.utf8.count <= 4096 }) ?? true else { throw HanlinHostError.invalidArguments }
        let run = UUID()
        activeRun = run; transcriptRun = run; step = 0; preparationError = nil; persistenceTail = nil
        runModels[run] = model
        onRunStarted?(identity, run)
        defer { finishRun(run) }
        do {
            try await requireCurrent(run: run)
            let catalog = try await host.catalog(for: identity.context)
            try await requireCurrent(run: run)
            try catalog.validate()
            guard catalog.context == identity.context else { throw HanlinHostError.staleContext }
            currentCatalog = catalog
            guard let definition = try makeDefinitions(catalog: catalog, run: run, model: model).first(where: { $0.name == alias }) else {
                throw HanlinHostError.unknownTool
            }
            if let presentationReference { try append(.presentationReference(version: 1, opaqueReference: presentationReference), run: run) }
            try onStarted?(.init(session: identity, interactionOrigin: request.origin, runID: run,
                step: 0, sequence: 0, event: .runStarted))
            // The bridge has normalized JSON. Preserve the original input guard;
            // do not manufacture a provider-original provenance assertion.
            let result = try await definition.execute(argumentsJSON, request.requestID.uuidString)
            _ = await dispatcher.drainOriginalWorkers(runID: run, session: identity)
            try await requireCurrent(run: run)
            finishRun(run)
            onRunCompletion?(.init(session: identity, runID: run, outcome: .completed))
            return result
        } catch {
            _ = await dispatcher.cancelAndDrain(runID: run, session: identity)
            await waitForToolExecutions(run)
            let safe = (error as? HanlinHostError) ?? (Task.isCancelled ? .cancelled : .denied)
            if !cancelledRuns.contains(run) {
                onRunCompletion?(.init(session: identity, runID: run, outcome: .failed(safe)))
                if !invalidated { try append(.failed(code: safe), run: run); try await persist(model: model) }
            }
            throw error
        }
    }

    /// The original Host receipt must already have passed the ordered durable writer.
    /// Called only by the trusted presentation adapter after official tool-Surface admission.
    /// Historical metadata, forged outcomes and another invocation cannot authorize a control.
    public func admitHostResultInteraction(_ event: HanlinHostResultEvent, messageID: UUID) throws -> HanlinHostInteractionOrigin {
        guard !invalidated, !cancelledRuns.contains(event.call.runID), event.call.session == identity,
              event.result.context == identity.context,
              event.result.effectState == .confirmedCommitted || event.result.effectState == .confirmedNoEffect,
              case .completed = event.result.result.outcome,
              record?.entries.contains(where: {
                  if case .hostResultIdentity(let id, let call) = $0.payload { return id == event.resultID && call == event.call }
                  return false
              }) == true,
              record?.entries.contains(where: {
                  if case .toolResult(let callID, let result) = $0.payload {
                      return $0.runID == event.call.runID && callID == event.call.providerCallID && result == event.result.metadataReceipt()
                  }
                  return false
              }) == true else { throw HanlinHostError.staleContext }
        let origin = HanlinHostInteractionOrigin(session: identity, runID: event.call.runID,
            messageID: messageID, partID: event.resultID)
        observedInteractionOrigins.insert(origin)
        interactionOrigins.insert(origin)
        return origin
    }

    /// Successful producer EOF keeps admitted controls live. A user action obtains current host
    /// admission and starts a NEW turn through the same stream/engine, retaining original provenance.
    public func continueInteraction(_ request: HanlinHostInteractionRequest, messages: [HanlinAISDKMessage],
                                    modelReference: HanlinModelReference, maxSteps: Int? = nil,
                                    systemPrompt: String? = nil,
                                    structuredResponse: HanlinNativeStructuredResponse? = nil,
                                    presentationReference: String? = nil,
                                    transport: HanlinAISDKTurnTransport? = nil,
                                    agentProfile: HanlinAgentProfile? = nil,
                                    fallbackResolver: HanlinAgentFallbackResolver? = nil) async throws -> AsyncThrowingStream<HanlinAgentEvent, Error> {
        guard let source = interactions else { throw HanlinHostError.unsupportedProviderCapability }
        guard interactionRequests.insert(request.requestID).inserted else { throw HanlinHostError.duplicateInvocation }
        try await requireInteraction(request.origin)
        guard !request.actionID.isEmpty, request.actionID.utf8.count <= 512,
              try request.arguments.canonicalJSONData().count <= 1_048_576 else { throw HanlinHostError.invalidArguments }
        let prepared = try await source.prepareInteraction(request)
        try await requireInteraction(request.origin)
        guard !prepared.userMessage.isEmpty, prepared.userMessage.utf8.count <= 1_048_576 else { throw HanlinHostError.invalidArguments }
        let profile = agentProfile ?? profileSnapshots[request.origin.runID]
        try profile?.validate()
        return try await HanlinAgentProfileContext.$current.withValue(profile) {
            try await startStream(messages: messages + [.init(role: .user, text: prepared.userMessage)], systemPrompt: systemPrompt,
                modelReference: modelReference, maxSteps: maxSteps ?? profile?.runtime.maxSteps, interactionOrigin: request.origin,
                structuredResponse: structuredResponse, presentationReference: presentationReference, transport: transport,
                fallbackResolver: fallbackResolver)
        }
    }


    /// Reads the original profile-scoped Host catalog without creating a run,
    /// dispatching a tool or granting replay data live authority.
    public func hostCatalog(for profile: HanlinAgentProfile) async throws -> HanlinHostCatalog {
        try profile.validate()
        try Task.checkCancellation()
        guard !invalidated, !isRunning else { throw HanlinHostError.staleContext }
        guard host.apiVersion.major == 1 else { throw HanlinHostError.unsupportedVersion }
        let context = try await host.context(for: identity)
        try Task.checkCancellation()
        guard !invalidated, !isRunning, context == identity.context else { throw HanlinHostError.staleContext }
        let catalog = try await host.catalog(for: identity.context)
        try catalog.validate()
        guard !invalidated, !isRunning, catalog.context == identity.context else { throw HanlinHostError.staleContext }
        let scope: HanlinAgentToolScope
        if let source = capabilities as? any HanlinHostAgentProfileSource {
            scope = try await source.prepareAgentProfile(profile, session: identity)
        } else { scope = try HanlinAgentToolScope(profile: profile, catalog: catalog) }
        let current = try await host.context(for: identity)
        try Task.checkCancellation()
        guard !invalidated, !isRunning, current == identity.context else { throw HanlinHostError.staleContext }
        guard scope.directToolIDs.isSubset(of: Set(catalog.tools.map(\.route.logicalToolID))) else {
            throw HanlinHostError.unknownTool
        }
        return .init(apiVersion: catalog.apiVersion, revision: catalog.revision, context: catalog.context,
            tools: catalog.tools.filter { scope.allowedToolIDs.contains($0.route.logicalToolID) })
    }

    /// Executes one declared workflow/SDK host operation through the same definitions,
    /// argument validation, dispatcher, receipts and CAS used by model tool calls.
    /// There is no synthetic model response and no second execution implementation.
    public func executeHostOperation(logicalToolID: HanlinLogicalToolID, arguments: HanlinJSONValue,
                                     invocationID: UUID, profile: HanlinAgentProfile,
                                     lineage: HanlinAgentRunLineage? = nil,
                                     protectOutput: (@MainActor @Sendable (HanlinJSONValue) throws -> HanlinJSONValue)? = nil,
                                     presentationReference: String? = nil,
                                     purpose: HanlinAgentHostOperationPurpose = .explicitAction,
                                     expectedCatalogRevision: HanlinCatalogRevision? = nil,
                                     validateAdmission: (@MainActor @Sendable () throws -> Void)? = nil,
                                     onStarted: (@MainActor @Sendable (HanlinAgentEvent) throws -> Void)? = nil) async throws -> HanlinAgentHostOperationResult {
        try profile.validate()
        guard presentationReference.map({ !$0.isEmpty && $0.utf8.count <= 4096 }) ?? true else { throw HanlinHostError.invalidArguments }
        guard !invalidated, !isRunning else { throw HanlinHostError.staleContext }
        let run = UUID(), providerCallID = "workflow:" + invocationID.uuidString.lowercased()
        activeRun = run
        hostOperationAdmissions[run] = validateAdmission
        runModels[run] = profile.model
        onRunStarted?(identity, run)
        defer { finishRun(run) }
        return try await HanlinAgentProfileContext.$current.withValue(profile) {
            do {
                try await requireCurrent(run: run)
                record = try await store.load(identity.conversationID, namespace: identity.context.namespace)
                try requireActive(run: run)
                if let record { try record.validate(); guard record.workflowRun == nil else { throw HanlinHostError.invalidRecord } }
                entries = record?.entries ?? []
                guard !entries.contains(where: {
                    if case .toolCall(let previousID, _, _) = $0.payload { return previousID == providerCallID }
                    return false
                }) else { throw HanlinHostError.duplicateInvocation }
                profileSnapshots = record?.agentProfileSnapshots ?? [:]; profileSnapshots[run] = profile
                runLineage = record?.agentRunLineage ?? [:]
                modelAttempts = record?.modelAttempts ?? [:]
                if let lineage { runLineage[run] = lineage }
                var pending = Set<String>()
                for entry in entries {
                    switch entry.payload {
                    case .toolCall(let id, _, _): pending.insert(entry.runID.uuidString + id)
                    case .toolResult(let id, let result):
                        if result.effectState != .uncertain { pending.remove(entry.runID.uuidString + id) }
                    default: break
                    }
                }
                guard pending.isEmpty, entries.last?.sequence != UInt64.max else { throw HanlinHostError.unresolvedWrite }
                sequence = entries.last.map { $0.sequence + 1 } ?? 0
                transcriptRun = run
                step = 0; preparationError = nil; persistenceTail = nil; associatedInvocations = [:]
                let catalog = try await host.catalog(for: identity.context)
                try await requireCurrent(run: run); try catalog.validate()
                if let source = capabilities as? any HanlinHostAgentProfileSource {
                    activeAgentScope = try await source.prepareAgentProfile(profile, session: identity)
                } else { activeAgentScope = try HanlinAgentToolScope(profile: profile, catalog: catalog) }
                try await requireCurrent(run: run)
                let allowed = try scoped(catalog)
                currentCatalog = allowed
                guard expectedCatalogRevision.map({ $0 == catalog.revision }) ?? true else { throw HanlinHostError.staleContext }
                guard let tool = allowed.tools.first(where: { $0.route.logicalToolID == logicalToolID }) else { throw HanlinHostError.unknownTool }
                guard purpose != .query || tool.writeGuarantee == .readOnly else { throw HanlinHostError.denied }
                guard let definition = try makeDefinitions(catalog: allowed, run: run, model: profile.model)
                        .first(where: { $0.name == tool.route.alias }) else { throw HanlinHostError.unknownTool }
                if let presentationReference {
                    try append(.presentationReference(version: 1, opaqueReference: presentationReference), run: run)
                }
                try await persist(model: profile.model)
                try await requireCurrent(run: run)
                try onStarted?(.init(session: identity, interactionOrigin: nil, runID: run,
                    step: 0, sequence: sequence, event: .runStarted))
                let data = try arguments.canonicalJSONData()
                let output = try await definition.execute(String(decoding: data, as: UTF8.self), providerCallID)
                _ = await dispatcher.drainOriginalWorkers(runID: run, session: identity)
                try await requireCurrent(run: run)
                guard let receipt = operationReceipt(run: run, providerCallID: providerCallID) else { throw HanlinHostError.invalidRecord }
                guard !output.isError else {
                    throw HanlinAgentHostOperationFailure(session: identity, runID: run, message: output.modelText,
                        effectState: receipt.effectState, receipt: receipt)
                }
                let outputValue = (try? HanlinJSONValue.decodeCanonicalJSON(Data(output.modelText.utf8), limits: .unbounded))
                    ?? .string(output.modelText)
                try append(.workflowHostReceipt(.init(invocationID: invocationID,
                    operationID: logicalToolID.providerInstanceID.rawValue + ":" + logicalToolID.localToolID.rawValue,
                    session: identity, runID: run, output: try protectOutput?(outputValue) ?? outputValue, effectState: receipt.effectState)), run: run)
                try append(.finished(reason: "hostOperation"), run: run)
                try await persist(model: profile.model)
                try await requireCurrent(run: run)
                onRunCompletion?(.init(session: identity, runID: run, outcome: .completed))
                return .init(session: identity, runID: run, output: output, receipt: receipt)
            } catch {
                _ = await dispatcher.cancelAndDrain(runID: run, session: identity)
                await waitForToolExecutions(run)
                let receipt = operationReceipt(run: run, providerCallID: providerCallID)
                let entered = entries.contains {
                    if case .toolCall(let callID, _, _) = $0.payload { return $0.runID == run && callID == providerCallID }
                    return false
                }
                let state = receipt?.effectState ?? (entered ? .uncertain : .notDispatched)
                let safe = (error as? HanlinHostError) ?? (Task.isCancelled ? .cancelled : .denied)
                if !cancelledRuns.contains(run) {
                    onRunCompletion?(.init(session: identity, runID: run, outcome: .failed(safe)))
                }
                throw HanlinAgentHostOperationFailure(session: identity, runID: run, message: error.localizedDescription,
                    effectState: state, receipt: receipt)
            }
        }
    }

    private func operationReceipt(run: UUID, providerCallID: String) -> HanlinHostExecutionResult? {
        entries.reversed().compactMap { entry -> HanlinHostExecutionResult? in
            guard entry.runID == run, case .toolResult(let callID, let result) = entry.payload,
                  callID == providerCallID else { return nil }
            return result
        }.first
    }

    /// Associates one bounded opaque host reference with an ACTUAL pending call before an
    /// external dispatch. Uses this Session's existing ordered CAS writer; no competing store save.
    /// The reference is display/correlation metadata, never permission or executable input.
    public func associateHostInvocation(_ invocation: HanlinHostInvocation, opaqueReference: String) async throws {
        guard invocation.session == identity, !opaqueReference.isEmpty, opaqueReference.utf8.count <= 4096,
              let model = record?.model else { throw HanlinHostError.invalidArguments }
        try await requireCurrent(run: invocation.runID)
        guard await dispatcher.isReserved(invocation) else { throw HanlinHostError.resultMismatch }
        try await requireCurrent(run: invocation.runID)
        guard entries.contains(where: {
            guard $0.runID == invocation.runID, $0.step == invocation.step,
                  case .toolCall(let providerID, let alias, _) = $0.payload else { return false }
            return providerID == invocation.providerCallID && alias == invocation.request.aliasUsed
        }) else { throw HanlinHostError.resultMismatch }
        if let original = associatedInvocations[invocation.request.id] {
            guard original.utf8.elementsEqual(opaqueReference.utf8) else { throw HanlinHostError.resultMismatch }
            try await persistenceTail?.value
        } else {
            associatedInvocations[invocation.request.id] = opaqueReference
            try append(.presentationReference(version: 1, opaqueReference: opaqueReference), run: invocation.runID,
                       stepOverride: invocation.step)
            try await persist(model: model)
        }
        try await requireCurrent(run: invocation.runID)
    }

    private func requireInteraction(_ origin: HanlinHostInteractionOrigin) async throws {
        try Task.checkCancellation()
        guard !invalidated, origin.session == identity, interactionOrigins.contains(origin) else { throw HanlinHostError.staleContext }
        guard !isRunning else { throw HanlinHostError.duplicateInvocation }
        let current = try await host.context(for: identity)
        try Task.checkCancellation()
        guard !invalidated, origin.session == identity, interactionOrigins.contains(origin), current == identity.context else { throw HanlinHostError.staleContext }
        guard !isRunning else { throw HanlinHostError.duplicateInvocation }
    }

    private func revokeInteractions(run: UUID) {
        interactionOrigins = interactionOrigins.filter { $0.runID != run }
        observedInteractionOrigins = observedInteractionOrigins.filter { $0.runID != run }
    }

    private func scoped(_ catalog: HanlinHostCatalog) throws -> HanlinHostCatalog {
        guard let activeAgentScope else { return catalog }
        let available = Set(catalog.tools.map(\.route.logicalToolID))
        guard activeAgentScope.directToolIDs.isSubset(of: available) else { throw HanlinHostError.unknownTool }
        return .init(apiVersion: catalog.apiVersion, revision: catalog.revision, context: catalog.context,
                     tools: catalog.tools.filter { activeAgentScope.allowedToolIDs.contains($0.route.logicalToolID) })
    }

    private func makeDefinitions(catalog: HanlinHostCatalog, run: UUID, model: HanlinModelReference) throws -> [HanlinAISDKToolDefinition] {
        try catalog.tools.map { tool in
            let execution: HanlinAISDKToolDefinition.ProvenanceExecutor = { [weak self] arguments, providerID, provenance in
                guard let self else { throw HanlinHostError.cancelled }
                try self.requireActive(run: run)
                let invocationStep = self.step
                if let error = self.preparationError { throw error }
                return try await HanlinModelToolInputGuard.withValidatedArguments(arguments, originalInputVerified: provenance == .acceptedOriginal) { _ -> HanlinAISDKToolExecutionOutput in
                    try self.requireActive(run: run)
                    let executionID = UUID()
                    let task = Task<HanlinAISDKToolExecutionOutput, Error> { @MainActor in
                        defer {
                            self.toolExecutions.removeValue(forKey: executionID)
                            self.toolExecutionRuns.removeValue(forKey: executionID)
                        }
                        try self.requireActive(run: run)
                        // Invalid/unsupported input is rejected before pending entry or host effect.
                        // Never persist raw arguments; original input remains transient.
                        try self.append(.toolCall(providerCallID: providerID, alias: tool.route.alias, arguments: .null), run: run)
                        // Durable pending entry BEFORE dispatch; interruption must not silently replay.
                        try await self.persist(model: model)
                        try self.requireActive(run: run)
                        let limits = try HanlinToolInvocationLimits()
                        let hostEvent: HanlinHostResultEvent
                        var revokedDelivery: Error?
                        do {
                            hostEvent = try await self.dispatcher.dispatchEvent(alias: tool.route.alias, argumentsJSON: arguments,
                                providerCallID: providerID, runID: run, step: invocationStep, session: self.identity, catalog: catalog,
                                expectedRevision: tool.writeGuarantee == .atomicRevisionMutation ? self.identity.context.sourceRevision : nil,
                                limits: limits, progress: { event in
                                    await self.deliverProgress(event, run: run, providerCallID: providerID,
                                                               step: invocationStep, logicalToolID: tool.route.logicalToolID)
                                })
                        } catch {
                            guard self.invalidated || self.cancelledRuns.contains(run) || Task.isCancelled,
                                  let retained = try await self.dispatcher.retainedResultEvent(
                                    alias: tool.route.alias, argumentsJSON: arguments, providerCallID: providerID,
                                    runID: run, step: invocationStep, session: self.identity,
                                    logicalToolID: tool.route.logicalToolID, limits: limits) else { throw error }
                            hostEvent = retained
                            revokedDelivery = error
                        }
                        let result = hostEvent.result
                        guard self.toolExecutions[executionID] != nil,
                              hostEvent.call.session == self.identity, hostEvent.call.runID == run,
                              hostEvent.call.step == invocationStep, hostEvent.call.providerCallID == providerID,
                              hostEvent.call.logicalToolID == tool.route.logicalToolID else { throw HanlinHostError.resultMismatch }
                        try self.append(.hostResultIdentity(resultID: hostEvent.resultID, call: hostEvent.call),
                                        run: run, stepOverride: hostEvent.call.step)
                        try self.append(.toolResult(providerCallID: providerID, result: result.metadataReceipt()),
                                        run: run, stepOverride: hostEvent.call.step)
                        try await self.persist(model: model)
                        // A historical receipt resolves only this original writer. It must never
                        // reach live presentation, split callbacks or the replacement model turn.
                        if let revokedDelivery { throw revokedDelivery }
                        try await self.requireCurrent(run: run)
                        self.onHostResult?(hostEvent)
                        if result.effectState == .uncertain { throw HanlinHostError.unresolvedWrite }
                        let encoded = try JSONEncoder().encode(result)
                        guard encoded.count <= 1_048_576 else { throw HanlinHostError.outputLimitExceeded }
                        switch result.result.outcome {
                        case .completed(let content):
                            let text = try content.map { item -> String in
                                switch item {
                                case .text(let text): return text
                                case .structured(let value): return String(decoding: try value.canonicalJSONData(), as: UTF8.self)
                                case .attachment(let handle, let mediaType, let byteCount):
                                    return "Scoped attachment reference: \(handle) (\(mediaType), \(byteCount) bytes)"
                                case .resourceLink(let uri, let title): return "\(title ?? "Host resource"): \(uri)"
                                }
                            }.joined(separator: "\n")
                            return .init(modelText: text, resultReference: result.reconciliationReference)
                        case .failed(let failure):
                            // The host explicitly sanctions this transient model feedback. The
                            // persisted metadataReceipt still redacts it and the business payload.
                            return .init(modelText: failure.userMessage, resultReference: result.reconciliationReference, isError: true)
                        default:
                            return .init(modelText: "The host did not authorize or complete this operation.", resultReference: result.reconciliationReference, isError: true)
                        }
                    }
                    self.toolExecutions[executionID] = task
                    self.toolExecutionRuns[executionID] = run
                    return try await withTaskCancellationHandler {
                        try await task.value
                    } onCancel: {
                        task.cancel()
                    }
                }
            }
            return HanlinAISDKToolDefinition(name: tool.route.alias,
                description: tool.descriptor.summary.preferredValue(forLocale: identity.context.localeIdentifier),
                inputSchemaData: try HanlinHostSchemaValidation.providerSchema(
                    tool.originalInputSchemaJSON ?? tool.descriptor.inputSchema.canonicalJSONData()),
                execute: { arguments, id in try await execution(arguments, id, .normalized) },
                executeWithInputProvenance: execution)
        }
    }

    private func deliverProgress(_ event: HanlinToolProgressEvent, run: UUID, providerCallID: String,
                                 step: Int, logicalToolID: HanlinLogicalToolID) async {
        do { try await requireCurrent(run: run) } catch { return }
        let call = HanlinHostCallIdentity(session: identity, runID: run, step: step,
            providerCallID: providerCallID, invocationID: event.invocationID, logicalToolID: logicalToolID)
        guard let wrapped = try? HanlinHostProgressEvent(call: call, progress: event) else { return }
        onHostProgress?(wrapped)
    }

    private func requireActive(run: UUID) throws {
        try Task.checkCancellation()
        guard !invalidated, activeRun == run, terminatedObservationRun != run,
              !cancelledRuns.contains(run) else { throw HanlinHostError.cancelled }
        try hostOperationAdmissions[run]?()
    }

    /// MainActor invalidation/run replacement may occur while the host returns an old context.
    private func requireCurrent(run: UUID) async throws {
        try requireActive(run: run)
        let context = try await host.context(for: identity)
        try requireActive(run: run)
        guard context == identity.context else { throw HanlinHostError.staleContext }
    }

    private func append(_ payload: HanlinTranscriptPayload, run: UUID, stepOverride: Int? = nil) throws {
        guard sequence < UInt64.max else { throw HanlinHostError.storageLimitExceeded }
        entries.append(.init(runID: run, step: stepOverride ?? step, sequence: sequence, payload: payload))
        sequence += 1
    }

    private func requireFallbackBoundary(run: UUID, deadline: RunDeadline) async throws {
        try await requireCurrent(run: run)
        try await persistenceTail?.value
        try await requireCurrent(run: run)
        guard !deadline.expired else { throw HanlinHostError.deadlineExceeded }
        if let preparationError { throw preparationError }
        // Even a read-only tool is a completed semantic action. A later model
        // must not replay the conversation after any tool entered this run.
        guard !entries.contains(where: { entry in
            guard entry.runID == run else { return false }
            if case .toolCall = entry.payload { return true }
            return false
        }), !hasUnresolvedInvocations else { throw HanlinHostError.unresolvedWrite }
    }

    private func resolveFallback(_ acquisition: HanlinAISDKFallbackRequest, run: UUID,
                                 profile: HanlinAgentProfile, target: HanlinModelReference,
                                 resolver: HanlinAgentFallbackResolver,
                                 deadline: RunDeadline) async throws -> HanlinAISDKModelCandidate {
        try await requireFallbackBoundary(run: run, deadline: deadline)
        guard resolvedFallbacks[run] == nil, profileSnapshots[run] == profile,
              profile.runtime.fallbackModel == target else { throw HanlinHostError.denied }
        let resolved = try await resolver(.init(session: identity, runID: run, profile: profile,
            model: target, acquisition: acquisition))
        try await requireFallbackBoundary(run: run, deadline: deadline)
        guard resolved.model == target, resolved.candidate.baseModelID == target.modelID,
              resolved.candidate.providerIdentifier == target.provider else {
            throw HanlinHostError.resultMismatch
        }
        let catalog = try await host.catalog(for: identity.context)
        try await requireFallbackBoundary(run: run, deadline: deadline)
        try catalog.validate()
        guard catalog.context == identity.context, currentCatalog?.revision == catalog.revision else {
            throw HanlinHostError.staleContext
        }
        try resolved.validateAdmission?()
        resolvedFallbacks[run] = resolved
        return resolved.candidate
    }

    private func recordModelAttempt(_ event: HanlinModelAttemptEvent, run: UUID,
                                    primary: HanlinModelReference, deadline: RunDeadline) async throws {
        try await requireCurrent(run: run)
        try await persistenceTail?.value
        try await requireCurrent(run: run)
        guard !deadline.expired else { throw HanlinHostError.deadlineExceeded }
        if let preparationError { throw preparationError }
        let previous = modelAttempts[run]?.last?.sequence ?? 0
        guard previous < UInt64.max, event.sequence == previous + 1 else { throw HanlinHostError.invalidRecord }
        let target = event.selection == .fallback ? resolvedFallbacks[run] : nil
        guard event.selection != .fallback || target != nil else { throw HanlinHostError.resultMismatch }
        let validatesTarget = event.phase == .admitted || event.phase == .streamOpened
        if validatesTarget { try target?.validateAdmission?() }
        if event.phase == .admitted { runModels[run] = target?.model ?? primary }
        modelAttempts[run, default: []].append(event)
        try await persist(model: runModels[run] ?? primary)
        try await requireCurrent(run: run)
        guard !deadline.expired else { throw HanlinHostError.deadlineExceeded }
        // A durable admitted event proves admission only. Revocation during CAS
        // rejects the pending native/HTTP call and never grants a fallback retry.
        if validatesTarget { try target?.validateAdmission?() }
    }

    private func persist(model: HanlinModelReference) async throws {
        // Tool callbacks can interleave across actor awaits. Serialize CAS writes without losing
        // a later callback's transcript; a failed save poisons this run rather than permitting dispatch.
        let previous = persistenceTail
        let snapshot = entries
        let profiles = profileSnapshots
        let lineage = runLineage
        let attempts = modelAttempts
        let selectedModel = transcriptRun.flatMap { runModels[$0] } ?? model
        let task = Task { @MainActor in
            try await previous?.value
            guard self.record?.revision != UInt64.max else { throw HanlinHostError.storageLimitExceeded }
            let next = HanlinConversationRecord(namespace: self.identity.context.namespace, conversationID: self.identity.conversationID,
                revision: self.record.map { $0.revision + 1 } ?? 0, model: selectedModel, draft: self.record?.draft ?? "", entries: snapshot,
                agentProfileSnapshots: profiles.isEmpty ? nil : profiles,
                agentRunLineage: lineage.isEmpty ? nil : lineage,
                modelAttempts: attempts.isEmpty ? nil : attempts, agentHomeStates: self.record?.agentHomeStates)
            try await self.store.save(next, replacing: self.record?.revision)
            self.record = next
        }
        persistenceTail = task
        try await task.value
    }
}
