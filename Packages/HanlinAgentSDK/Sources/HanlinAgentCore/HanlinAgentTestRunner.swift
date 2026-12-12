import CryptoKit
import Foundation
import HanlinChatCore
import HanlinHostContracts
import HanlinPlatformContracts

public struct HanlinAgentTestRunRequest: Sendable {
    public let batchID: UUID
    public let observationID: UUID
    public let testCase: HanlinAgentTestCase
    public let variant: HanlinAgentTestVariant
    public let iteration: Int
    /// The factory must use this exact, fresh identity in the approved test namespace.
    public let session: HanlinHostSession
}

/// Transfer exclusive use of an original Session for one test. The host still owns all
/// permission, attachment, provider and persistence decisions. No permissive Host is supplied.
public struct HanlinAgentTestPreparedSession: Sendable {
    public let session: HanlinAgentSession
    public let store: any HanlinConversationStore
    public let configuredModel: HanlinModelReference
    public let configurationID: String
    public let evidence: HanlinAgentTestExecutionEvidence
    public let fixtureMessages: [HanlinAISDKMessage]
    /// Original Host row correlation, when the application owns a presentation row.
    public let presentationReference: String?
    /// The original host's resolver for the explicitly saved fallback. No resolver is synthesized.
    public let fallbackResolver: HanlinAgentFallbackResolver?
    public let receiveEvent: @MainActor @Sendable (HanlinAgentEvent) throws -> Void
    /// Optional original artifact-registry inspection, after the original writer drains.
    /// A revoked scope must remain revoked. This callback does not acquire new authority.
    public let inspectArtifacts: @MainActor @Sendable (UUID) async throws -> [HanlinAgentTestArtifactObservation]
    /// Release the admitted original owner only after its writer and receipt inspection drain.
    /// Never called for a mismatched or otherwise unadmitted Session.
    public let finish: @MainActor @Sendable () async -> Void
    public let finishAndDrain: @MainActor @Sendable () async throws -> Void

    public init(session: HanlinAgentSession, store: any HanlinConversationStore,
                configuredModel: HanlinModelReference, configurationID: String,
                evidence: HanlinAgentTestExecutionEvidence,
                fixtureMessages: [HanlinAISDKMessage] = [],
                presentationReference: String? = nil,
                fallbackResolver: HanlinAgentFallbackResolver? = nil,
                receiveEvent: @escaping @MainActor @Sendable (HanlinAgentEvent) throws -> Void = { _ in },
                finish: @escaping @MainActor @Sendable () async -> Void = {},
                inspectArtifacts: @escaping @MainActor @Sendable (UUID) async throws -> [HanlinAgentTestArtifactObservation] = { _ in [] }) {
        self.init(session: session, store: store, configuredModel: configuredModel,
            configurationID: configurationID, evidence: evidence, fixtureMessages: fixtureMessages,
            presentationReference: presentationReference, fallbackResolver: fallbackResolver,
            receiveEvent: receiveEvent,
            finishAndDrain: finish, inspectArtifacts: inspectArtifacts)
    }

    public init(session: HanlinAgentSession, store: any HanlinConversationStore,
                configuredModel: HanlinModelReference, configurationID: String,
                evidence: HanlinAgentTestExecutionEvidence,
                fixtureMessages: [HanlinAISDKMessage] = [],
                presentationReference: String? = nil,
                fallbackResolver: HanlinAgentFallbackResolver? = nil,
                receiveEvent: @escaping @MainActor @Sendable (HanlinAgentEvent) throws -> Void = { _ in },
                finishAndDrain: @escaping @MainActor @Sendable () async throws -> Void,
                inspectArtifacts: @escaping @MainActor @Sendable (UUID) async throws -> [HanlinAgentTestArtifactObservation] = { _ in [] }) {
        self.session = session; self.store = store; self.configuredModel = configuredModel
        self.configurationID = configurationID; self.evidence = evidence
        self.fixtureMessages = fixtureMessages; self.inspectArtifacts = inspectArtifacts
        self.presentationReference = presentationReference; self.receiveEvent = receiveEvent
        self.fallbackResolver = fallbackResolver
        self.finishAndDrain = finishAndDrain
        self.finish = { _ = try? await finishAndDrain() }
    }
}

public enum HanlinAgentTestProgress: Sendable {
    case started(HanlinAgentTestRunRequest)
    case completed(HanlinAgentTestObservation)
}

/// Sequential by design: each explicitly requested matrix iteration gets a fresh Session.
/// Applications can use independent runners for parallel, separately scoped test work.
@MainActor
public final class HanlinAgentTestRunner {
    public typealias SessionFactory = @MainActor @Sendable (HanlinAgentTestRunRequest) async throws -> HanlinAgentTestPreparedSession
    public var onProgress: (@MainActor @Sendable (HanlinAgentTestProgress) -> Void)?
    public private(set) var isRunning = false
    private var cancellationRequested = false
    private var activeBatchID: UUID?
    private var haltCode: String?
    private var activeSession: HanlinAgentSession?
    private var preparation: Task<HanlinAgentTestPreparedSession, Error>?

    public init() {}

    /// Cancels the current preparation/provider and prevents every unstarted matrix row.
    /// Entered effects remain joined by run(); cancellation never fabricates rollback.
    public func cancel() async {
        guard isRunning else { return }
        cancellationRequested = true
        preparation?.cancel()
        await activeSession?.invalidate()
    }

    private func cancel(batchID: UUID) async {
        guard activeBatchID == batchID else { return }
        await cancel()
    }

    public func run(suite: HanlinAgentTestSuite, variants: [HanlinAgentTestVariant],
                    namespace: HanlinConversationNamespace, repetitions: Int = 1,
                    localeIdentifier: String = "en",
                    factory: @escaping SessionFactory) async throws -> HanlinAgentTestReport {
        guard !isRunning else { throw HanlinAgentTestingError.duplicateRun }
        try suite.validate()
        guard repetitions > 0, !variants.isEmpty,
              Set(variants.map(\.id)).count == variants.count,
              variants.allSatisfy({ !$0.id.isEmpty && !$0.configurationID.isEmpty }) else {
            throw HanlinAgentTestingError.invalidDefinition
        }
        for variant in variants { try variant.profile.validate() }
        // Preflight every definition before creating a Session or entering a Host.
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let fingerprints = try Dictionary(uniqueKeysWithValues: suite.cases.map {
            ($0.id, Self.digest(try encoder.encode($0)))
        })
        isRunning = true; cancellationRequested = false; haltCode = nil
        defer { isRunning = false; activeSession = nil; preparation = nil; activeBatchID = nil }
        var report = HanlinAgentTestReport(id: UUID(), suiteID: suite.id,
            suiteRevision: suite.revision, startedAt: .now, completedAt: nil, observations: [])
        let batchID = report.id
        activeBatchID = batchID
        var requests: [HanlinAgentTestRunRequest] = []
        for variant in variants {
            for testCase in suite.cases {
                for iteration in 1...repetitions {
                    let identity = HanlinHostSession(conversationID: UUID(),
                        context: .init(namespace: namespace, sceneID: UUID(), generation: UUID(),
                                       localeIdentifier: localeIdentifier))
                    let request = HanlinAgentTestRunRequest(batchID: report.id, observationID: UUID(),
                        testCase: testCase, variant: variant, iteration: iteration, session: identity)
                    requests.append(request)
                    report.observations.append(.init(id: request.observationID, testCase: testCase,
                        fingerprint: fingerprints[testCase.id]!, variant: variant,
                        iteration: iteration, session: identity))
                }
            }
        }
        return await withTaskCancellationHandler {
            for index in requests.indices {
                if haltCode != nil || cancellationRequested || Task.isCancelled {
                    report.observations[index].failureCode = haltCode ?? HanlinHostError.cancelled.rawValue
                    continue
                }
                onProgress?(.started(requests[index]))
                report.observations[index] = await execute(requests[index],
                    observation: report.observations[index], factory: factory)
                onProgress?(.completed(report.observations[index]))
            }
            report.completedAt = .now
            return report
        } onCancel: {
            Task { @MainActor in await self.cancel(batchID: batchID) }
        }
    }

    /// Uses fresh original conversations allocated by an application. Unlike the fixed-
    /// namespace factory above, identity and namespace are verified after host preparation.
    public func run(suite: HanlinAgentTestSuite, variants: [HanlinAgentTestVariant],
                    hostPreparation: HanlinAgentTestHostPreparation, repetitions: Int = 1,
                    localeIdentifier: String = "en") async throws -> HanlinAgentTestReport {
        guard !isRunning else { throw HanlinAgentTestingError.duplicateRun }
        try suite.validate()
        guard repetitions > 0, !variants.isEmpty,
              Set(variants.map(\.id)).count == variants.count,
              variants.allSatisfy({ !$0.id.isEmpty && !$0.configurationID.isEmpty }) else {
            throw HanlinAgentTestingError.invalidDefinition
        }
        for variant in variants { try variant.profile.validate() }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let fingerprints = try Dictionary(uniqueKeysWithValues: suite.cases.map {
            ($0.id, Self.digest(try encoder.encode($0)))
        })
        isRunning = true; cancellationRequested = false; haltCode = nil
        defer { isRunning = false; activeSession = nil; preparation = nil; activeBatchID = nil }
        var report = HanlinAgentTestReport(id: UUID(), suiteID: suite.id,
            suiteRevision: suite.revision, startedAt: .now, completedAt: nil, observations: [])
        let batchID = report.id
        activeBatchID = batchID
        var requests: [HanlinAgentTestHostPreparationRequest] = []
        for variant in variants {
            for testCase in suite.cases {
                for iteration in 1...repetitions {
                    requests.append(.init(batchID: batchID, observationID: UUID(), testCase: testCase,
                        variant: variant, iteration: iteration, localeIdentifier: localeIdentifier))
                }
            }
        }
        var usedConversationIDs = Set<UUID>()
        var unprepared: [HanlinAgentTestUnpreparedObservation] = []
        return await withTaskCancellationHandler {
            for row in requests {
                var pending = HanlinAgentTestUnpreparedObservation(request: row,
                    fingerprint: fingerprints[row.testCase.id]!)
                if haltCode != nil || cancellationRequested || Task.isCancelled {
                    pending.failureCode = haltCode ?? HanlinHostError.cancelled.rawValue
                    unprepared.append(pending)
                    continue
                }
                pending.startedAt = .now
                let clock = ContinuousClock()
                let started = clock.now
                do {
                    let task = Task { @MainActor in try await hostPreparation.prepare(row) }
                    preparation = task
                    let prepared = try await task.value
                    preparation = nil
                    let identity = prepared.session.identity
                    guard identity.context.namespace == (try hostPreparation.namespaceForConversation(identity.conversationID)),
                          usedConversationIDs.insert(identity.conversationID).inserted else {
                        throw HanlinAgentTestingError.sessionMismatch
                    }
                    let request = HanlinAgentTestRunRequest(batchID: row.batchID,
                        observationID: row.observationID, testCase: row.testCase, variant: row.variant,
                        iteration: row.iteration, session: identity)
                    try await validatePrepared(prepared, for: request)
                    var observation = HanlinAgentTestObservation(id: row.observationID,
                        testCase: row.testCase, fingerprint: pending.caseFingerprint, variant: row.variant,
                        iteration: row.iteration, session: identity)
                    observation.startedAt = pending.startedAt
                    onProgress?(.started(request))
                    let completed = await executePrepared(prepared, request: request,
                        observation: observation, started: started)
                    report.observations.append(completed)
                    onProgress?(.completed(completed))
                } catch {
                    preparation = nil
                    pending.status = cancellationRequested || Task.isCancelled || error is CancellationError ||
                        (error as? HanlinHostError) == .cancelled ? .cancelled : .blocked
                    pending.failureCode = Self.safeCode(error, fallback: .preparationFailed)
                    pending.elapsedSeconds = Self.seconds(started.duration(to: clock.now))
                    unprepared.append(pending)
                }
            }
            report.unpreparedObservations = unprepared.isEmpty ? nil : unprepared
            report.completedAt = .now
            return report
        } onCancel: {
            Task { @MainActor in await self.cancel(batchID: batchID) }
        }
    }

    /// Compare the same test definition/configuration/environment across profile versions.
    /// Different fixture definitions or evidence scopes stay explicitly incomparable.
    public static func compare(_ before: HanlinAgentTestObservation,
                               _ after: HanlinAgentTestObservation) -> HanlinAgentTestComparison {
        let reason: String?
        if before.caseID != after.caseID || before.caseFingerprint != after.caseFingerprint {
            reason = "Test case or fixture definition changed."
        } else if before.variant.configurationID != after.variant.configurationID {
            reason = "Configuration identity changed."
        } else if before.evidence == nil || after.evidence == nil ||
                    before.evidence?.kind != after.evidence?.kind ||
                    before.evidence?.environmentDescription != after.evidence?.environmentDescription {
            reason = "Execution evidence scope changed or is missing."
        } else if [.notRun, .blocked].contains(before.status) || [.notRun, .blocked].contains(after.status) {
            reason = "One observation did not execute."
        } else { reason = nil }
        var tokenDelta: Int?
        if reason == nil, let old = before.usage?.totalTokens, let new = after.usage?.totalTokens {
            let (difference, overflow) = new.subtractingReportingOverflow(old)
            if !overflow { tokenDelta = difference }
        }
        return .init(before: before.id, after: after.id, comparable: reason == nil, reason: reason,
            statusBefore: before.status, statusAfter: after.status,
            elapsedDeltaSeconds: reason == nil ? before.elapsedSeconds.flatMap { old in
                after.elapsedSeconds.map { $0 - old }
            } : nil, totalTokenDelta: tokenDelta)
    }

    private func execute(_ request: HanlinAgentTestRunRequest,
                         observation: HanlinAgentTestObservation,
                         factory: @escaping SessionFactory) async -> HanlinAgentTestObservation {
        var result = observation
        result.startedAt = .now
        let clock = ContinuousClock()
        let start = clock.now
        let prepared: HanlinAgentTestPreparedSession
        do {
            let task = Task { @MainActor in try await factory(request) }
            preparation = task
            prepared = try await task.value
            preparation = nil
            try await validatePrepared(prepared, for: request)
        } catch {
            preparation = nil
            result.status = cancellationRequested || Task.isCancelled || error is CancellationError ||
                (error as? HanlinHostError) == .cancelled ? .cancelled : .blocked
            result.failureCode = Self.safeCode(error, fallback: .preparationFailed)
            result.elapsedSeconds = Self.seconds(start.duration(to: clock.now))
            return result
        }
        return await executePrepared(prepared, request: request, observation: result, started: start)
    }

    private func validatePrepared(_ prepared: HanlinAgentTestPreparedSession,
                                  for request: HanlinAgentTestRunRequest) async throws {
        // A mistaken factory must not invalidate, finalize or mutate somebody else's Session.
        guard prepared.session.identity == request.session,
              !prepared.session.isRunning, !prepared.session.isInvalidated else {
            throw HanlinAgentTestingError.sessionMismatch
        }
        guard prepared.configuredModel == request.variant.profile.model,
              prepared.configurationID == request.variant.configurationID,
              !prepared.evidence.sourceRevision.isEmpty,
              !prepared.evidence.environmentDescription.isEmpty,
              prepared.evidence.kind == .fixture || !prepared.evidence.evidenceReferences.isEmpty else {
            throw HanlinAgentTestingError.mismatchedEvidence
        }
        // A cancellation after the factory returns cannot strand its fresh owned Session
        // merely by cancelling this read. Rejoin the same store, then drain without starting.
        let read = Task { @MainActor in
            try await prepared.store.load(request.session.conversationID,
                namespace: request.session.context.namespace)
        }
        guard try await read.value == nil else { throw HanlinAgentTestingError.existingConversation }
        guard !prepared.session.isRunning, !prepared.session.isInvalidated else {
            throw HanlinAgentTestingError.sessionMismatch
        }
    }

    private func executePrepared(_ prepared: HanlinAgentTestPreparedSession,
                                 request: HanlinAgentTestRunRequest,
                                 observation: HanlinAgentTestObservation,
                                 started start: ContinuousClock.Instant) async -> HanlinAgentTestObservation {
        var result = observation
        let clock = ContinuousClock()
        let state = ObservationState(identity: request.session)
        result.evidence = prepared.evidence
        activeSession = prepared.session
        let session = prepared.session
        let oldResult = session.onHostResult, oldCompletion = session.onRunCompletion
        session.onHostResult = { event in
            state.receive(event)
            oldResult?(event)
        }
        session.onRunCompletion = { event in
            state.complete(event)
            oldCompletion?(event)
        }
        defer {
            session.onHostResult = oldResult
            session.onRunCompletion = oldCompletion
            activeSession = nil
        }
        var executionError: Error?
        do {
            guard !cancellationRequested else { throw HanlinHostError.cancelled }
            try Task.checkCancellation()
            let stream = try await session.stream(
                messages: prepared.fixtureMessages + [.init(role: .user, text: request.testCase.prompt)],
                systemPrompt: request.variant.profile.instructions,
                modelReference: request.variant.profile.model,
                presentationReference: prepared.presentationReference,
                agentProfile: request.variant.profile,
                fallbackResolver: prepared.fallbackResolver)
            for try await event in stream {
                guard !cancellationRequested else { throw HanlinHostError.cancelled }
                try Task.checkCancellation()
                try state.receive(event)
                try prepared.receiveEvent(event)
            }
        } catch { executionError = error }
        // Join the same producer/effect/CAS tasks, even when the caller's Task is cancelled.
        // No replacement Session or model request is created to manufacture missing receipts.
        var drainError: Error?
        do { try await session.invalidateAndDrain() } catch { drainError = error }
        result.runID = state.runID
        result.finalText = state.finalText
        result.eventKinds = state.events
        result.requestedToolNames = state.requestedTools
        result.usage = state.usage
        result.artifacts = state.artifacts
        result.receipts = state.receipts.values.sorted {
            $0.result.invocationID.rawValue < $1.result.invocationID.rawValue
        }
        var persistedTerminal = false
        if let runID = state.runID {
            do {
                // Reconciliation joins an uncancelled cleanup task so caller cancellation
                // cannot suppress an already committed receipt. The same original store
                // still enforces its namespace, revocation and persistence checks.
                let receiptRead = Task { @MainActor in
                    try await prepared.store.load(request.session.conversationID,
                        namespace: request.session.context.namespace)
                }
                guard let saved = try await receiptRead.value else {
                    throw HanlinAgentTestingError.receiptUnavailable
                }
                try saved.validate()
                guard saved.namespace == request.session.context.namespace,
                      saved.conversationID == request.session.conversationID,
                      saved.agentProfileSnapshots?[runID] == request.variant.profile else {
                    throw HanlinAgentTestingError.mismatchedEvidence
                }
                // The producer alone persists admission. A drained save can contain an
                // unconsumed final attempt, but every consumed attempt must match its prefix.
                // Never substitute streamed metadata for the canonical run's durable evidence.
                let savedAttempts = saved.modelAttempts?[runID]
                guard state.modelAttempts.elementsEqual((savedAttempts ?? []).prefix(state.modelAttempts.count)) else {
                    throw HanlinAgentTestingError.mismatchedEvidence
                }
                result.modelAttempts = savedAttempts
                for entry in saved.entries where entry.runID == runID {
                    switch entry.payload {
                    case .toolResult(_, let receipt):
                        guard receipt.context == request.session.context else {
                            throw HanlinAgentTestingError.mismatchedEvidence
                        }
                        state.receipts[receipt.result.invocationID.rawValue] = receipt.metadataReceipt()
                    case .finished: persistedTerminal = true
                    default: break
                    }
                }
                result.receipts = state.receipts.values.sorted {
                    $0.result.invocationID.rawValue < $1.result.invocationID.rawValue
                }
            } catch {
                if drainError == nil { drainError = error }
            }
            if drainError == nil, !cancellationRequested, !Task.isCancelled, executionError == nil {
                do {
                    let inspected = try await prepared.inspectArtifacts(runID)
                    guard inspected.allSatisfy({ $0.runID == runID && !$0.reference.isEmpty &&
                        ($0.byteCount.map { $0 >= 0 } ?? true) &&
                        ($0.sha256.map(HanlinAgentTestExpectations.isSHA256) ?? true) }) else {
                        throw HanlinAgentTestingError.invalidArtifact
                    }
                    result.artifacts.append(contentsOf: inspected)
                } catch { executionError = HanlinAgentTestingError.artifactInspectionFailed }
            }
        }
        // This callback only belongs to the admitted Session and runs even after caller
        // cancellation. It cannot authorize a new run or substitute a different store.
        let cleanup = Task { @MainActor in try await prepared.finishAndDrain() }
        do { try await cleanup.value }
        catch { if drainError == nil { drainError = error } }
        result.elapsedSeconds = Self.seconds(start.duration(to: clock.now))
        if let drainError {
            result.status = .failed
            result.failureCode = Self.safeCode(drainError, fallback: .receiptUnavailable)
            haltCode = result.failureCode // Do not admit more effects with an unresolved original writer.
        } else if cancellationRequested || Task.isCancelled {
            result.status = .cancelled
            result.failureCode = HanlinHostError.cancelled.rawValue
        } else if let executionError {
            // Draining the owned Session can report cancellation after an observer
            // failed. Preserve that original failure; cleanup is not its cause.
            let code = Self.safeCode(executionError, fallback: .executionFailed)
            result.status = code == HanlinHostError.cancelled.rawValue ? .cancelled : .failed
            result.failureCode = code
        } else if state.cancelled {
            result.status = .cancelled
            result.failureCode = HanlinHostError.cancelled.rawValue
        } else if state.invalidArtifact {
            result.status = .failed
            result.failureCode = HanlinAgentTestingError.invalidArtifact.rawValue
        } else if state.correlationFailed || !state.completed || !state.finished || !persistedTerminal {
            result.status = .failed
            result.failureCode = HanlinAgentTestingError.missingTerminalEvidence.rawValue
        } else {
            result.assertions = Self.evaluate(request.testCase.expectations, observation: result)
            result.status = result.assertions.allSatisfy(\.passed)
                ? (result.reviewCriteria.isEmpty ? .passed : .needsReview) : .failed
        }
        return result
    }

    private static func evaluate(_ expected: HanlinAgentTestExpectations,
                                 observation: HanlinAgentTestObservation) -> [HanlinAgentTestAssertion] {
        var checks: [HanlinAgentTestAssertion] = []
        if let text = expected.expectedText {
            checks.append(.init(name: "text", passed: observation.finalText.utf8.elementsEqual(text.utf8),
                                detail: "Exact final-step response text."))
        }
        if let schema = expected.outputSchemaJSON {
            do {
                try HanlinHostSchemaValidation(schemaJSON: schema)
                    .validate(argumentsJSON: Data(observation.finalText.utf8))
                checks.append(.init(name: "outputSchema", passed: true, detail: "Original response bytes satisfy the declared schema."))
            } catch {
                checks.append(.init(name: "outputSchema", passed: false, detail: "Response is not valid for the declared schema."))
            }
        }
        for id in expected.requiredTools {
            let found = observation.receipts.contains {
                guard $0.result.logicalToolID == id,
                      $0.effectState == .confirmedCommitted || $0.effectState == .confirmedNoEffect else { return false }
                if case .completed = $0.result.outcome { return true }; return false
            }
            checks.append(.init(name: "requiredTool", passed: found, detail: id.providerInstanceID.rawValue + "/" + id.localToolID.rawValue))
        }
        for id in expected.forbiddenTools {
            checks.append(.init(name: "forbiddenTool",
                passed: !observation.receipts.contains { $0.result.logicalToolID == id }, detail: id.providerInstanceID.rawValue + "/" + id.localToolID.rawValue))
        }
        for name in expected.forbiddenRequestedToolNames {
            checks.append(.init(name: "forbiddenToolRequest",
                passed: !observation.requestedToolNames.contains { $0.utf8.elementsEqual(name.utf8) }, detail: name))
        }
        for event in expected.requiredEvents {
            checks.append(.init(name: "requiredEvent", passed: observation.eventKinds.contains(event), detail: event.rawValue))
        }
        for event in expected.forbiddenEvents {
            checks.append(.init(name: "forbiddenEvent", passed: !observation.eventKinds.contains(event), detail: event.rawValue))
        }
        for (index, requirement) in expected.artifacts.enumerated() {
            let matches = observation.artifacts.filter { artifact in
                (requirement.mediaType.map { $0 == artifact.mediaType } ?? true) &&
                (requirement.minimumByteCount.map { minimum in artifact.byteCount.map { $0 >= minimum } ?? false } ?? true) &&
                (requirement.sha256.map { $0 == artifact.sha256 } ?? true)
            }
            // An inspector and the original result may mention the same artifact.
            let count = Set(matches.map { Data($0.reference.utf8) }).count
            checks.append(.init(name: "artifact[\(index)]", passed: count >= requirement.minimumCount,
                detail: "Matched \(count) distinct references; required \(requirement.minimumCount)."))
        }
        return checks
    }

    private static func safeCode(_ error: Error, fallback: HanlinAgentTestingError) -> String {
        if let error = error as? HanlinAgentTestingError { return error.rawValue }
        if let error = error as? HanlinHostError { return error.rawValue }
        if error is CancellationError { return HanlinHostError.cancelled.rawValue }
        if let error = error as? HanlinChatError, case .cancelled = error {
            return HanlinHostError.cancelled.rawValue
        }
        return fallback.rawValue
    }

    private static func seconds(_ duration: Duration) -> Double {
        let value = duration.components
        return Double(value.seconds) + Double(value.attoseconds) / 1e18
    }

    fileprivate static func digest(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}

@MainActor
private final class ObservationState {
    let identity: HanlinHostSession
    var runID: UUID?
    var nextSequence: UInt64 = 0
    var correlationFailed = false
    var invalidArtifact = false
    var finalText = ""
    var events: [HanlinAgentTestEventKind] = []
    var requestedTools: [String] = []
    var receipts: [String: HanlinHostExecutionResult] = [:]
    var artifacts: [HanlinAgentTestArtifactObservation] = []
    var usage: HanlinChatTokenUsage?
    var modelAttempts: [HanlinModelAttemptEvent] = []
    var completed = false
    var cancelled = false
    var finished = false

    init(identity: HanlinHostSession) { self.identity = identity }

    func admit(_ session: HanlinHostSession, run: UUID) -> Bool {
        guard session == identity, runID == nil || runID == run else {
            correlationFailed = true; return false
        }
        runID = run
        return true
    }

    func receive(_ event: HanlinAgentEvent) throws {
        guard admit(event.session, run: event.runID), event.sequence == nextSequence else {
            throw HanlinAgentTestingError.mismatchedEvidence
        }
        nextSequence += 1
        switch event.event {
        case .runStarted: events.append(.runStarted)
        case .modelAttempt(let attempt):
            guard attempt.sequence == UInt64(modelAttempts.count) + 1 else {
                throw HanlinAgentTestingError.mismatchedEvidence
            }
            events.append(.modelAttempt)
            modelAttempts.append(attempt)
        case .stepStarted: events.append(.stepStarted); finalText = ""
        case .textDelta(let text): events.append(.text); finalText += text
        case .structuredPart: events.append(.structuredPart)
        case .source, .textCitations: events.append(.source)
        case .file(let mediaType, let data):
            events.append(.file)
            artifacts.append(.init(runID: event.runID, source: .providerFile,
                reference: "provider-file:\(event.sequence)", mediaType: mediaType,
                byteCount: data.count, sha256: HanlinAgentTestRunner.digest(data)))
        case .toolCall(let call): events.append(.toolCall); requestedTools.append(call.name)
        case .toolResult: events.append(.toolResult)
        case .toolApprovalRequest, .toolApprovalResolved, .toolOutputDenied: events.append(.toolApproval)
        case .stepFinished: events.append(.stepFinished)
        case .finished(_, let usage): events.append(.finished); self.usage = usage; finished = true
        case .cancelled: events.append(.cancelled); cancelled = true
        case .responseFiltered, .structuredResponseStarted, .reasoningDelta, .toolCallArgumentsStarted, .toolCallArgumentsDelta: break
        }
    }

    func receive(_ event: HanlinHostResultEvent) {
        guard admit(event.call.session, run: event.call.runID) else { return }
        receipts[event.result.result.invocationID.rawValue] = event.result.metadataReceipt()
        if case .completed(let content) = event.result.result.outcome {
            for item in content {
                switch item {
                case .attachment(let handle, let mediaType, let byteCount):
                    guard !handle.isEmpty, !mediaType.isEmpty,
                          let count = Int(exactly: byteCount), count >= 0 else {
                        invalidArtifact = true; continue
                    }
                    artifacts.append(.init(runID: event.call.runID, source: .hostAttachment,
                        reference: handle, mediaType: mediaType, byteCount: count))
                case .resourceLink(let uri, _):
                    guard !uri.isEmpty else { invalidArtifact = true; continue }
                    artifacts.append(.init(runID: event.call.runID, source: .hostResource, reference: uri))
                default: break
                }
            }
        }
    }

    func complete(_ event: HanlinAgentRunCompletion) {
        guard admit(event.session, run: event.runID) else { return }
        switch event.outcome {
        case .completed: completed = true
        case .cancelled: cancelled = true
        case .failed(let error): if error == .cancelled { cancelled = true }
        }
    }
}
