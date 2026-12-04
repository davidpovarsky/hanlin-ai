import AISDKProvider
import Foundation
import HanlinChatCore
import HanlinHostContracts
import HanlinPersistenceAdapters
import HanlinPlatformContracts
import HanlinSDKTestFixtures
import Testing
@testable import HanlinAgentCore

/// These fixtures exercise the original Runner, Session, provider and store path.
/// They do not represent a live provider or promote fixture evidence to live evidence.
private actor RunnerFallbackProviderProbe {
    private(set) var prompts: [String] = []
    private(set) var drains = 0
    func entered(_ options: LanguageModelV3CallOptions) { prompts.append(String(describing: options.prompt)) }
    func drained() { drains += 1 }
}

private struct RunnerFallbackModel: LanguageModelV3 {
    let provider = "runner-fallback-fixture"
    let modelId: String
    let failsAcquisition: Bool
    let probe: RunnerFallbackProviderProbe

    func doGenerate(options: LanguageModelV3CallOptions) async throws -> LanguageModelV3GenerateResult {
        throw HanlinHostError.unsupportedProviderCapability
    }
    func doStream(options: LanguageModelV3CallOptions) async throws -> LanguageModelV3StreamResult {
        await probe.entered(options)
        if failsAcquisition { throw URLError(.timedOut) }
        return .init(stream: AsyncThrowingStream { continuation in
            continuation.yield(.textStart(id: "answer", providerMetadata: nil))
            continuation.yield(.textDelta(id: "answer", delta: "Original fallback answer", providerMetadata: nil))
            continuation.yield(.textEnd(id: "answer", providerMetadata: nil))
            continuation.yield(.finish(finishReason: .init(unified: .stop), usage: .init(), providerMetadata: nil))
            continuation.finish()
        })
    }
}

private actor RunnerFallbackReadStore: HanlinConversationStore {
    let original = HanlinInMemoryConversationStore()
    let checkRead: @MainActor @Sendable () throws -> Void
    init(checkRead: @escaping @MainActor @Sendable () throws -> Void) { self.checkRead = checkRead }
    func load(_ id: UUID, namespace: HanlinConversationNamespace) async throws -> HanlinConversationRecord? {
        try await checkRead()
        return try await original.load(id, namespace: namespace)
    }
    func save(_ record: HanlinConversationRecord, replacing revision: UInt64?) async throws {
        try await original.save(record, replacing: revision)
    }
    func delete(_ id: UUID, namespace: HanlinConversationNamespace, replacing revision: UInt64) async throws {
        try await original.delete(id, namespace: namespace, replacing: revision)
    }
}

@MainActor private final class RunnerFallbackHarness {
    let primary = RunnerFallbackProviderProbe(), fallback = RunnerFallbackProviderProbe()
    var sessions: [HanlinAgentSession] = []
    var resolverRequests: [HanlinAgentFallbackRequest] = []
    var observedAttempts: [HanlinModelAttemptEvent] = []
    var finishes = 0
    var useThrowingCleanup = false
    var suppliesResolver = true
    var failObserver = false
    var failReconciliation = false
    var completed = false
    lazy var store = RunnerFallbackReadStore { [weak self] in
        if self?.failReconciliation == true && self?.completed == true { throw HanlinHostError.invalidRecord }
    }

    func prepare(_ request: HanlinAgentTestRunRequest) async throws -> HanlinAgentTestPreparedSession {
        let configuration = HanlinChatModelConfiguration(modelID: "primary", company: "fixture",
            endpoint: URL(filePath: "/fixture"), apiKey: "")
        let engine = HanlinAISDKAgentEngine(configuration: configuration,
            model: .v3(RunnerFallbackModel(modelId: "primary", failsAcquisition: true, probe: primary)),
            providerDrain: { await self.primary.drained() })
        let session = HanlinAgentSession(identity: request.session,
            host: SyntheticFixtureHost(context: request.session.context), engine: engine, store: store)
        session.onRunCompletion = { _ in self.completed = true }
        sessions.append(session)
        let evidence = HanlinAgentTestExecutionEvidence(kind: .fixture,
            sourceRevision: "original-runner-fallback-tests",
            environmentDescription: "Original Session with injected provider acquisition and original store")
        let resolver: HanlinAgentFallbackResolver? = suppliesResolver ? { @MainActor @Sendable resolution in
            self.resolverRequests.append(resolution)
            #expect(resolution.session == request.session && resolution.profile == request.variant.profile)
            #expect(resolution.model == request.variant.profile.runtime.fallbackModel)
            #expect(await self.primary.drains == 1)
            let candidate = HanlinAISDKModelCandidate(configuration: .init(modelID: "fallback", company: "fixture",
                endpoint: URL(filePath: "/fixture"), apiKey: ""),
                model: .v3(RunnerFallbackModel(modelId: "fallback", failsAcquisition: false, probe: self.fallback)),
                providerDrain: { await self.fallback.drained() })
            return .init(model: resolution.model, candidate: candidate)
        } : nil
        let receive: @MainActor @Sendable (HanlinAgentEvent) throws -> Void = { event in
            if case .modelAttempt(let attempt) = event.event {
                self.observedAttempts.append(attempt)
                if self.failObserver && attempt.selection == .fallback && attempt.phase == .admitted {
                    throw HanlinHostError.resultMismatch
                }
            }
        }
        let fixtures: [HanlinAISDKMessage] = [.init(role: .user, text: "Exact fixture message שלום")]
        if useThrowingCleanup {
            return .init(session: session, store: store, configuredModel: request.variant.profile.model,
                configurationID: request.variant.configurationID, evidence: evidence,
                fixtureMessages: fixtures, presentationReference: "original-row", fallbackResolver: resolver,
                receiveEvent: receive, finishAndDrain: { self.finishes += 1 })
        }
        return .init(session: session, store: store, configuredModel: request.variant.profile.model,
            configurationID: request.variant.configurationID, evidence: evidence,
            fixtureMessages: fixtures, presentationReference: "original-row", fallbackResolver: resolver,
            receiveEvent: receive, finish: { self.finishes += 1 })
    }
}

@Suite("Original Agent Testing fallback evidence", .timeLimit(.minutes(1)))
@MainActor struct HanlinAgentTestingFallbackTests {
    private func namespace() throws -> HanlinConversationNamespace {
        try .init(app: "runner-fallback", account: "fixture", workspace: UUID().uuidString, space: "isolated")
    }
    private func variant(configuredFallback: Bool = true) -> HanlinAgentTestVariant {
        var profile = HanlinAgentProfile(name: "Configured primary", model: .init(provider: "fixture", modelID: "primary"),
            defaultToolExposure: .disabled, freeAPIAccess: false,
            runtime: .init(fallbackModel: configuredFallback ? .init(provider: "fixture", modelID: "fallback") : nil))
        profile.instructions = "Frozen primary instructions"
        return .init(id: "primary-variant", profile: profile, configurationID: "original-fixture")
    }
    private func suite() -> HanlinAgentTestSuite {
        .init(name: "Original fallback", cases: [.init(name: "Original request", prompt: "Unchanged case prompt",
            expectations: .init(expectedText: "Original fallback answer", requiredEvents: [.modelAttempt, .finished]))])
    }

    @Test(arguments: [false, true])
    func preparedFallbackPreservesPrimaryVariantAndCanonicalRunAttempts(throwingCleanup: Bool) async throws {
        let harness = RunnerFallbackHarness(), selected = variant(), runner = HanlinAgentTestRunner()
        harness.useThrowingCleanup = throwingCleanup
        let report = try await runner.run(suite: suite(), variants: [selected], namespace: namespace(),
            factory: { try await harness.prepare($0) })
        let result = try #require(report.observations.first), run = try #require(result.runID)
        let saved = try #require(await harness.store.original.load(result.session.conversationID,
            namespace: result.session.context.namespace))
        let attempts = try #require(saved.modelAttempts?[run])
        #expect(report.allDeterministicAssertionsPassed && result.status == .passed)
        #expect(result.variant == selected && result.evidence?.kind == .fixture)
        #expect(saved.agentProfileSnapshots?[run] == selected.profile)
        #expect(saved.model == selected.profile.runtime.fallbackModel)
        #expect(result.modelAttempts == attempts && attempts == harness.observedAttempts)
        #expect(attempts.map(\.sequence) == Array(1...UInt64(attempts.count)))
        #expect(attempts.last?.selection == .fallback && attempts.last?.phase == .streamOpened)
        #expect(harness.resolverRequests.map(\.runID) == [run])
        #expect(result.eventKinds.filter { $0 == .runStarted }.count == 1)
        #expect(result.eventKinds.filter { $0 == .modelAttempt }.count == attempts.count)
        #expect(harness.finishes == 1 && harness.sessions.count == 1)
        #expect(harness.sessions[0].isInvalidated && !harness.sessions[0].isRunning)
        let firstPrompts = await harness.primary.prompts, targetPrompts = await harness.fallback.prompts
        #expect(firstPrompts.count == 1 && targetPrompts == firstPrompts)
        #expect(firstPrompts[0].contains("Frozen primary instructions"))
        #expect(firstPrompts[0].contains("Exact fixture message שלום") && firstPrompts[0].contains("Unchanged case prompt"))
        let primaryDrains = await harness.primary.drains, fallbackDrains = await harness.fallback.drains
        #expect(primaryDrains == 1 && fallbackDrains == 1)
        #expect(try JSONDecoder().decode(HanlinAgentTestReport.self, from: JSONEncoder().encode(report)) == report)
    }

    @Test(arguments: [false, true])
    func missingResolverOrUnconfiguredTargetCannotCreateFallbackEvidence(configuredFallback: Bool) async throws {
        let harness = RunnerFallbackHarness()
        harness.suppliesResolver = !configuredFallback
        let report = try await HanlinAgentTestRunner().run(suite: suite(), variants: [variant(configuredFallback: configuredFallback)],
            namespace: namespace(), factory: { try await harness.prepare($0) })
        let result = try #require(report.observations.first)
        #expect(result.status == .failed && !report.allDeterministicAssertionsPassed)
        #expect(harness.resolverRequests.isEmpty && harness.finishes == 1)
        #expect(await harness.fallback.prompts.isEmpty)
        if configuredFallback {
            #expect(result.runID == nil && result.modelAttempts == nil)
            #expect(result.failureCode == HanlinHostError.unsupportedProviderCapability.rawValue)
            #expect(await harness.primary.prompts.isEmpty)
        } else {
            let run = try #require(result.runID)
            let saved = try #require(await harness.store.original.load(result.session.conversationID,
                namespace: result.session.context.namespace))
            // Without a configured fallback, the original Session installs no
            // attempt observer. Preserve that absence instead of inventing evidence.
            #expect(result.modelAttempts == nil && saved.modelAttempts == nil)
            #expect(harness.observedAttempts.isEmpty && !result.eventKinds.contains(.modelAttempt))
            #expect(saved.agentProfileSnapshots?[run] == result.variant.profile)
            #expect(saved.model == result.variant.profile.model)
            #expect(await harness.primary.prompts.count == 1)
        }
    }

    @Test func observerFailureAfterAdmissionRetainsOnlyOriginalDrainedAttempts() async throws {
        let harness = RunnerFallbackHarness(); harness.failObserver = true
        let report = try await HanlinAgentTestRunner().run(suite: suite(), variants: [variant()],
            namespace: namespace(), factory: { try await harness.prepare($0) })
        let result = try #require(report.observations.first), run = try #require(result.runID)
        let saved = try #require(await harness.store.original.load(result.session.conversationID,
            namespace: result.session.context.namespace))
        #expect(result.status == .failed && result.failureCode == HanlinHostError.resultMismatch.rawValue)
        #expect(result.modelAttempts == saved.modelAttempts?[run])
        #expect(result.modelAttempts?.contains { $0.selection == .fallback && $0.phase == .admitted } == true)
        #expect(result.assertions.isEmpty && result.evidence?.kind == .fixture)
        #expect(harness.resolverRequests.count == 1 && harness.sessions.count == 1 && harness.finishes == 1)
        #expect(await harness.primary.prompts.count == 1)
        #expect(await harness.fallback.prompts.count <= 1)
    }

    @Test func unavailableCanonicalReadCannotPromoteStreamedAttemptEvidence() async throws {
        let harness = RunnerFallbackHarness(); harness.failReconciliation = true
        let report = try await HanlinAgentTestRunner().run(suite: suite(), variants: [variant()],
            namespace: namespace(), factory: { try await harness.prepare($0) })
        let result = try #require(report.observations.first), run = try #require(result.runID)
        let actual = try #require(await harness.store.original.load(result.session.conversationID,
            namespace: result.session.context.namespace))
        #expect(result.status == .failed && result.failureCode == HanlinHostError.invalidRecord.rawValue)
        #expect(!harness.observedAttempts.isEmpty && actual.modelAttempts?[run]?.isEmpty == false)
        #expect(result.modelAttempts == nil && result.assertions.isEmpty)
        #expect(result.eventKinds.contains(.modelAttempt) && harness.finishes == 1)
    }

    @Test func historicalObservationDecodesWithoutInventedModelAttempts() throws {
        let test = try #require(suite().cases.first), selected = variant()
        let identity = HanlinHostSession(conversationID: UUID(), context: .init(namespace: try namespace(),
            sceneID: UUID(), generation: UUID()))
        let original = HanlinAgentTestObservation(id: UUID(), testCase: test, fingerprint: "historical-fixture",
            variant: selected, iteration: 1, session: identity)
        var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(original)) as? [String: Any])
        json.removeValue(forKey: "modelAttempts")
        let decoded = try JSONDecoder().decode(HanlinAgentTestObservation.self,
            from: JSONSerialization.data(withJSONObject: json))
        #expect(decoded.modelAttempts == nil && decoded.status == .notRun)
        #expect(decoded.variant == selected && decoded.session == identity && decoded.evidence == nil)
    }
}
