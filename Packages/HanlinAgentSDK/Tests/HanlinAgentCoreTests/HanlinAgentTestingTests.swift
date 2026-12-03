import AISDKProvider
import CryptoKit
import Foundation
import HanlinAgentCore
import HanlinChatCore
import HanlinHostContracts
import HanlinPersistenceAdapters
import HanlinPlatformContracts
import HanlinSDKTestFixtures
import Testing

private actor TestRunStep {
    private var value = 0
    func next() -> Int { value += 1; return value }
}

private actor TestRunGate {
    private var entered = false
    private var released = false
    private var blocked: CheckedContinuation<Void, Never>?
    private var observer: CheckedContinuation<Void, Never>?
    func hold() async {
        entered = true; observer?.resume(); observer = nil
        if !released { await withCheckedContinuation { blocked = $0 } }
    }
    func waitUntilEntered() async {
        if !entered { await withCheckedContinuation { observer = $0 } }
    }
    func release() { released = true; blocked?.resume(); blocked = nil }
}

private struct AgentTestScriptModel: LanguageModelV3 {
    let provider = "fixture"
    let modelId = "agent-testing-script"
    let step = TestRunStep()
    let answer: String
    let callsTool: Bool

    func doGenerate(options: LanguageModelV3CallOptions) async throws -> LanguageModelV3GenerateResult {
        throw HanlinHostError.unsupportedProviderCapability
    }
    func doStream(options: LanguageModelV3CallOptions) async throws -> LanguageModelV3StreamResult {
        let index = await step.next()
        return .init(stream: AsyncThrowingStream { continuation in
            if callsTool && index == 1 {
                continuation.yield(.toolCall(.init(toolCallId: "test-original-call",
                    toolName: "fixture_create", input: #"{"text":"Agent Testing fixture"}"#)))
                continuation.yield(.finish(finishReason: .init(unified: .toolCalls),
                    usage: .init(), providerMetadata: nil))
            } else {
                continuation.yield(.textStart(id: "answer", providerMetadata: nil))
                continuation.yield(.textDelta(id: "answer", delta: answer, providerMetadata: nil))
                continuation.yield(.textEnd(id: "answer", providerMetadata: nil))
                continuation.yield(.finish(finishReason: .init(unified: .stop),
                    usage: .init(), providerMetadata: nil))
            }
            continuation.finish()
        })
    }
}

enum AgentTestArtifactFault: CaseIterable, Sendable {
    case emptyHandle, emptyResourceURI, emptyMediaType
}

private actor CancellationAwareAgentTestStore: HanlinConversationStore {
    let original = HanlinInMemoryConversationStore()
    func load(_ id: UUID, namespace: HanlinConversationNamespace) async throws -> HanlinConversationRecord? {
        try Task.checkCancellation()
        return try await original.load(id, namespace: namespace)
    }
    func save(_ record: HanlinConversationRecord, replacing revision: UInt64?) async throws {
        try await original.save(record, replacing: revision)
    }
    func delete(_ id: UUID, namespace: HanlinConversationNamespace, replacing revision: UInt64) async throws {
        try await original.delete(id, namespace: namespace, replacing: revision)
    }
}

private actor AgentTestFixtureHost: HanlinHostIntegration {
    nonisolated let apiVersion = HanlinAPIVersion(major: 1, minor: 0)
    let base: SyntheticFixtureHost
    let afterCommit: TestRunGate?
    let artifact: (reference: String, count: Int64)?
    let artifactFault: AgentTestArtifactFault?

    init(base: SyntheticFixtureHost, afterCommit: TestRunGate? = nil,
         artifact: (reference: String, count: Int64)? = nil, artifactFault: AgentTestArtifactFault? = nil) {
        self.base = base; self.afterCommit = afterCommit; self.artifact = artifact; self.artifactFault = artifactFault
    }
    func context(for session: HanlinHostSession) async -> HanlinHostContext { await base.context(for: session) }
    func catalog(for context: HanlinHostContext) async throws -> HanlinHostCatalog { try await base.catalog(for: context) }
    func execute(_ invocation: HanlinHostInvocation,
                 progress: @escaping HanlinHostProgressHandler) async throws -> HanlinHostExecutionResult {
        let original = try await base.execute(invocation, progress: progress)
        // This gate deliberately ignores cancellation after the original fixture effect.
        // The original dispatcher/session must retain its exact committed receipt.
        if let afterCommit { await afterCommit.hold() }
        if let artifactFault {
            let malformed: HanlinToolContent
            switch artifactFault {
            case .emptyHandle: malformed = .attachment(handle: "", mediaType: "application/octet-stream", byteCount: 1)
            case .emptyResourceURI: malformed = .resourceLink(uri: "", title: nil)
            case .emptyMediaType: malformed = .attachment(handle: "fixture:actual", mediaType: "", byteCount: 1)
            }
            return .init(result: .init(invocationID: original.result.invocationID,
                logicalToolID: original.result.logicalToolID, outcome: .completed([malformed]),
                completedAt: original.result.completedAt), effectState: original.effectState, context: original.context)
        }
        guard let artifact, case .completed = original.result.outcome else { return original }
        return .init(result: .init(invocationID: original.result.invocationID,
            logicalToolID: original.result.logicalToolID,
            outcome: .completed([.attachment(handle: artifact.reference,
                mediaType: "application/octet-stream", byteCount: artifact.count)]),
            completedAt: original.result.completedAt), effectState: original.effectState,
            context: original.context, reconciliationReference: original.reconciliationReference)
    }
    func cancel(_ invocation: HanlinToolInvocationID) async { await base.cancel(invocation) }
    func open(_ destination: HanlinHostDestination) async throws -> HanlinHostNavigationResult {
        try await base.open(destination)
    }
}

@MainActor
private final class AgentTestHarness {
    let store: any HanlinConversationStore
    init(store: any HanlinConversationStore = HanlinInMemoryConversationStore()) { self.store = store }
    var requests: [HanlinAgentTestRunRequest] = []
    var sessions: [HanlinAgentSession] = []
    var hosts: [SyntheticFixtureHost] = []
    var answer = #"{"answer":"ok"}"#
    var callsTool = true
    var mode: SyntheticFixtureHost.Mode = .complete
    var preparationGate: TestRunGate?
    var afterCommit: TestRunGate?
    var artifactURL: URL?
    var artifactFault: AgentTestArtifactFault?
    var foreignArtifactRun = false
    var inspectorCalls = 0
    var finishOwner: @MainActor @Sendable () async throws -> Void = {}
    var originalCompletionCallbacks = 0
    var originalHostCallbacks = 0

    func prepare(_ request: HanlinAgentTestRunRequest) async throws -> HanlinAgentTestPreparedSession {
        requests.append(request)
        if let preparationGate { await preparationGate.hold() }
        let base = SyntheticFixtureHost(context: request.session.context)
        hosts.append(base)
        await base.setMode(mode)
        let reference = "fixture-artifact:" + request.observationID.uuidString
        let artifact = try artifactURL.map { (reference, Int64(try Data(contentsOf: $0).count)) }
        let host = AgentTestFixtureHost(base: base, afterCommit: afterCommit, artifact: artifact, artifactFault: artifactFault)
        let configuration = HanlinChatModelConfiguration(modelID: request.variant.profile.model.modelID,
            endpoint: URL(filePath: "/fixture"), apiKey: "", supportsToolUse: callsTool)
        let engine = HanlinAISDKAgentEngine(configuration: configuration,
            model: .v3(AgentTestScriptModel(answer: answer, callsTool: callsTool)))
        let session = HanlinAgentSession(identity: request.session, host: host, engine: engine, store: store)
        session.onRunCompletion = { _ in self.originalCompletionCallbacks += 1 }
        session.onHostResult = { _ in self.originalHostCallbacks += 1 }
        sessions.append(session)
        return .init(session: session, store: store, configuredModel: request.variant.profile.model,
            configurationID: request.variant.configurationID,
            evidence: .init(kind: .fixture, sourceRevision: "agent-testing-native-fixtures",
                environmentDescription: "Original Session + injected scripted provider + SyntheticFixtureHost"),
            finishAndDrain: finishOwner, inspectArtifacts: { runID in
                self.inspectorCalls += 1
                guard let url = self.artifactURL else { return [] }
                let bytes = try Data(contentsOf: url)
                return [.init(runID: self.foreignArtifactRun ? UUID() : runID, source: .hostInspection,
                    reference: reference, mediaType: "application/octet-stream", byteCount: bytes.count,
                    sha256: SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined())]
            })
    }
}

@Suite struct HanlinAgentTestingTests {
    @MainActor private func variant(revision: Int = 1, id: String = "default") -> HanlinAgentTestVariant {
        var profile = HanlinAgentProfile(id: UUID(uuidString: "B71FFBD5-4E2A-4F74-9B4E-B0378D254AC7")!, revision: revision, name: "Testing profile",
            model: .init(provider: "fixture", modelID: "agent-testing-script"))
        profile.defaultToolExposure = .direct
        profile.runtime.maxSteps = 3
        profile.instructions = "Original profile revision \(revision)"
        return .init(id: id, profile: profile, configurationID: "scripted-v1")
    }
    private func namespace() throws -> HanlinConversationNamespace {
        try .init(app: "agent-testing-fixture", account: "synthetic", workspace: UUID().uuidString, space: "isolated")
    }
    private func createID() throws -> HanlinLogicalToolID {
        try SyntheticFixtureHost.tool("fixture_create", risk: .write, guarantee: .independentObjectCreation).route.logicalToolID
    }

    @Test(.timeLimit(.minutes(1))) @MainActor
    func matrixUsesOriginalSessionAndPreservesProfilesReceiptsAndUnknownUsage() async throws {
        let harness = AgentTestHarness(), runner = HanlinAgentTestRunner()
        let testCase = HanlinAgentTestCase(name: "Original tool and answer", prompt: "Run the fixture",
            expectations: .init(outputSchemaJSON: Data(#"{"type":"object","properties":{"answer":{"const":"ok"}},"required":["answer"],"additionalProperties":false}"#.utf8),
                requiredTools: [try createID()], requiredEvents: [.runStarted, .toolCall, .toolResult, .finished]))
        let suite = HanlinAgentTestSuite(name: "Reusable", cases: [testCase])
        let variants = [variant(revision: 1, id: "first"), variant(revision: 2, id: "second")]
        let report = try await runner.run(suite: suite, variants: variants,
            namespace: namespace(), repetitions: 2, factory: { try await harness.prepare($0) })
        #expect(report.observations.count == 4 && report.allDeterministicAssertionsPassed)
        #expect(report.observations.allSatisfy { $0.status == .passed && $0.evidence?.kind == .fixture })
        #expect(Set(harness.sessions.map(\.identity.id)).count == 4)
        #expect(Set(harness.sessions.map(\.identity.conversationID)).count == 4)
        #expect(harness.originalCompletionCallbacks == 4 && harness.originalHostCallbacks == 4)
        for (index, observation) in report.observations.enumerated() {
            #expect(observation.receipts.count == 1)
            #expect(observation.receipts.first?.effectState == .confirmedCommitted)
            #expect(observation.usage?.inputTokens == nil && observation.usage?.totalTokens == nil)
            #expect((observation.elapsedSeconds ?? -1) >= 0)
            #expect(harness.sessions[index].isInvalidated && !harness.sessions[index].isRunning)
            #expect(await harness.hosts[index].nativeWrites == 1)
            let saved = try #require(await harness.store.load(observation.session.conversationID,
                namespace: observation.session.context.namespace))
            let run = try #require(observation.runID)
            #expect(saved.agentProfileSnapshots?[run] == observation.variant.profile)
        }
        let encoded = try JSONEncoder().encode(report)
        #expect(try JSONDecoder().decode(HanlinAgentTestReport.self, from: encoded) == report)
    }

    @Test(.timeLimit(.minutes(1))) @MainActor
    func exactSchemaAndForbiddenToolsFailWhileReviewRemainsExplicit() async throws {
        let harness = AgentTestHarness(), runner = HanlinAgentTestRunner()
        harness.answer = #"{"n":9007199254740992}"#
        let cases: [HanlinAgentTestCase] = [
            .init(name: "Exact integer", prompt: "Run fixture", expectations: .init(
                outputSchemaJSON: Data(#"{"type":"object","properties":{"n":{"const":9007199254740993}},"required":["n"]}"#.utf8))),
            .init(name: "Forbidden", prompt: "Run fixture", expectations: .init(
                forbiddenTools: [try createID()], forbiddenRequestedToolNames: ["fixture_create"])),
            .init(name: "Review", prompt: "Run fixture", expectations: .init(expectedText: harness.answer),
                  reviewCriteria: ["Review the answer's usefulness."])
        ]
        let report = try await runner.run(suite: .init(name: "Assertions", cases: cases),
            variants: [variant()], namespace: namespace(), factory: { try await harness.prepare($0) })
        #expect(report.observations.map(\.status) == [.failed, .failed, .needsReview])
        #expect(report.observations[0].assertions.first?.passed == false)
        #expect(report.observations[1].assertions.allSatisfy { !$0.passed })
        #expect(!report.allDeterministicAssertionsPassed)
        #expect(report.observations[2].reviewCriteria.count == 1)
    }

    @Test @MainActor
    func invalidDefinitionsNeverCreateSessions() async throws {
        let harness = AgentTestHarness(), runner = HanlinAgentTestRunner(), id = try createID()
        let invalid = HanlinAgentTestCase(name: "Conflicting", prompt: "Do not run",
            expectations: .init(requiredTools: [id], forbiddenTools: [id]))
        do {
            _ = try await runner.run(suite: .init(name: "Invalid", cases: [invalid]),
                variants: [variant()], namespace: namespace(), factory: { try await harness.prepare($0) })
            Issue.record("Conflicting expectations entered the factory")
        } catch { #expect(error as? HanlinAgentTestingError == .invalidDefinition) }
        #expect(harness.requests.isEmpty && !runner.isRunning)
    }

    @Test(.timeLimit(.minutes(1)), arguments: [false, true]) @MainActor
    func foreignOrOccupiedIdentityIsRejectedWithoutRetiringItsSession(occupied: Bool) async throws {
        let harness = AgentTestHarness(), runner = HanlinAgentTestRunner()
        var suppliedSession: HanlinAgentSession?
        let report = try await runner.run(suite: .init(name: "Isolation",
            cases: [.init(name: "Identity", prompt: "Run")]), variants: [variant()], namespace: namespace()) { request in
            let prepared: HanlinAgentTestPreparedSession
            if occupied {
                prepared = try await harness.prepare(request)
                try await harness.store.save(.init(namespace: request.session.context.namespace,
                    conversationID: request.session.conversationID, revision: 0), replacing: nil)
            } else {
                let foreign = HanlinHostSession(conversationID: UUID(), context: request.session.context)
                let host = SyntheticFixtureHost(context: foreign.context)
                let session = HanlinAgentSession(identity: foreign, host: host, store: harness.store)
                prepared = .init(session: session, store: harness.store,
                    configuredModel: request.variant.profile.model, configurationID: request.variant.configurationID,
                    evidence: .init(kind: .fixture, sourceRevision: "fixture", environmentDescription: "fixture"))
            }
            suppliedSession = prepared.session
            return prepared
        }
        #expect(report.observations[0].status == .blocked)
        #expect(report.observations[0].failureCode ==
            (occupied ? HanlinAgentTestingError.existingConversation.rawValue : HanlinAgentTestingError.sessionMismatch.rawValue))
        #expect(suppliedSession?.isInvalidated == false)
        #expect(report.observations[0].runID == nil)
    }

    @Test(.timeLimit(.minutes(1)), arguments: [false, true]) @MainActor
    func cancellationAfterEffectWaitsForOriginalReceiptAndStopsEveryUnstartedRow(cancelCallerTask: Bool) async throws {
        let harness = AgentTestHarness(store: CancellationAwareAgentTestStore())
        let runner = HanlinAgentTestRunner(), gate = TestRunGate()
        harness.afterCommit = gate
        let suite = HanlinAgentTestSuite(name: "Cancellation", cases: [.init(name: "Entered write", prompt: "Run")])
        var returned = false
        let task = Task { @MainActor in
            let value = try await runner.run(suite: suite, variants: [variant()],
                namespace: namespace(), repetitions: 3, factory: { try await harness.prepare($0) })
            returned = true
            return value
        }
        defer { task.cancel(); Task { await gate.release() } }
        await gate.waitUntilEntered()
        if cancelCallerTask { task.cancel() } else { await runner.cancel() }
        await Task.yield()
        #expect(!returned)
        #expect(await harness.hosts[0].nativeWrites == 1)
        await gate.release()
        let report = try await task.value
        #expect(report.observations.map(\.status) == [.cancelled, .notRun, .notRun])
        #expect(harness.requests.count == 1 && harness.inspectorCalls == 0)
        #expect(report.observations[0].receipts.count == 1)
        #expect(report.observations[0].receipts.first?.effectState == .confirmedCommitted)
        #expect(!runner.isRunning && !harness.sessions[0].isRunning)
        #expect(await harness.hosts[0].nativeWrites == 1)
    }

    @Test(.timeLimit(.minutes(1))) @MainActor
    func failingOwnerDrainStopsMatrixAfterSuccessfulParentAndPreservesItsReceipt() async throws {
        let harness = AgentTestHarness(), runner = HanlinAgentTestRunner()
        var finishes = 0
        harness.finishOwner = {
            finishes += 1
            throw HanlinHostError.storeConflict
        }
        let report = try await runner.run(suite: .init(name: "Retired owner", cases: [
            .init(name: "One effect", prompt: "Run")]), variants: [variant()], namespace: namespace(),
            repetitions: 2, factory: { try await harness.prepare($0) })
        #expect(report.observations.map(\.status) == [.failed, .notRun])
        #expect(report.observations[0].failureCode == HanlinHostError.storeConflict.rawValue)
        #expect(report.observations[0].receipts.first?.effectState == .confirmedCommitted)
        #expect(finishes == 1 && harness.requests.count == 1)
        #expect(await harness.hosts[0].nativeWrites == 1)
    }

    @Test(.timeLimit(.minutes(1))) @MainActor
    func uncertainWriteStopsMatrixAndNeverRetriesEffect() async throws {
        let harness = AgentTestHarness(), runner = HanlinAgentTestRunner()
        harness.mode = .uncertainAfterDispatch
        let report = try await runner.run(suite: .init(name: "Uncertain", cases: [
            .init(name: "Effect", prompt: "Run")]), variants: [variant()], namespace: namespace(),
            repetitions: 2, factory: { try await harness.prepare($0) })
        #expect(report.observations.map(\.status) == [.failed, .notRun])
        #expect(report.observations[0].failureCode == HanlinHostError.unresolvedWrite.rawValue)
        #expect(report.observations[0].receipts.first?.effectState == .uncertain)
        #expect(harness.requests.count == 1)
        #expect(await harness.hosts[0].nativeWrites == 1)
    }

    @Test(.timeLimit(.minutes(1)), arguments: [false, true]) @MainActor
    func artifactsUseActualFixtureBytesAndRejectMismatchedRun(foreignRun: Bool) async throws {
        let harness = AgentTestHarness(), runner = HanlinAgentTestRunner()
        let bytes = Data("Actual retained fixture bytes".utf8)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("hanlin-agent-testing-\(UUID()).bin")
        try bytes.write(to: url, options: .atomic)
        defer { try? FileManager.default.removeItem(at: url) }
        harness.artifactURL = url; harness.foreignArtifactRun = foreignRun
        let digest = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
        let suite = HanlinAgentTestSuite(name: "Artifacts", cases: [
            .init(name: "Matching", prompt: "Run", expectations: .init(artifacts: [
                .init(mediaType: "application/octet-stream", minimumByteCount: bytes.count, sha256: digest)])),
            .init(name: "Wrong digest", prompt: "Run", expectations: .init(artifacts: [
                .init(sha256: String(repeating: "0", count: 64))]))
        ])
        let report = try await runner.run(suite: suite, variants: [variant()],
            namespace: namespace(), factory: { try await harness.prepare($0) })
        if foreignRun {
            #expect(report.observations.allSatisfy { $0.status == .failed &&
                $0.failureCode == HanlinAgentTestingError.artifactInspectionFailed.rawValue })
        } else {
            #expect(report.observations.map(\.status) == [.passed, .failed])
            #expect(report.observations[0].artifacts.contains { $0.sha256 == digest && $0.byteCount == bytes.count })
        }
        #expect(report.observations.allSatisfy { $0.evidence?.kind == .fixture })
    }

    @Test(.timeLimit(.minutes(1)), arguments: AgentTestArtifactFault.allCases) @MainActor
    func emptyHostArtifactReferencesAndMediaTypesCannotSatisfyAnArtifactCheck(fault: AgentTestArtifactFault) async throws {
        let harness = AgentTestHarness(), runner = HanlinAgentTestRunner()
        harness.artifactFault = fault
        let report = try await runner.run(suite: .init(name: "Malformed evidence", cases: [
            .init(name: "Empty reference", prompt: "Run", expectations: .init(artifacts: [.init()]))]),
            variants: [variant()], namespace: namespace(), factory: { try await harness.prepare($0) })
        #expect(report.observations[0].status == .failed)
        #expect(!report.allDeterministicAssertionsPassed)
        #expect(report.observations[0].artifacts.isEmpty)
    }

    @Test(.timeLimit(.minutes(1))) @MainActor
    func comparisonKeepsChangedFixtureDefinitionsIncomparable() async throws {
        let harness = AgentTestHarness(), runner = HanlinAgentTestRunner()
        harness.callsTool = false
        let testCase = HanlinAgentTestCase(name: "Same prompt", prompt: "Run")
        var suite = HanlinAgentTestSuite(name: "Version comparison", cases: [testCase])
        let before = try await runner.run(suite: suite, variants: [variant(revision: 1)],
            namespace: namespace(), factory: { try await harness.prepare($0) })
        let after = try await runner.run(suite: suite, variants: [variant(revision: 2)],
            namespace: namespace(), factory: { try await harness.prepare($0) })
        let comparison = HanlinAgentTestRunner.compare(before.observations[0], after.observations[0])
        #expect(comparison.comparable && comparison.totalTokenDelta == nil)
        suite.cases[0].fixtureInputs = .object(["different": .bool(true)])
        let changed = try await runner.run(suite: suite, variants: [variant(revision: 2)],
            namespace: namespace(), factory: { try await harness.prepare($0) })
        let incompatible = HanlinAgentTestRunner.compare(before.observations[0], changed.observations[0])
        #expect(!incompatible.comparable && incompatible.elapsedDeltaSeconds == nil)
    }

    @Test(.timeLimit(.minutes(1))) @MainActor
    func cancellationDuringUncooperativePreparationDoesNotAdmitAProvider() async throws {
        let harness = AgentTestHarness(), runner = HanlinAgentTestRunner(), gate = TestRunGate()
        harness.preparationGate = gate
        let task = Task { @MainActor in
            try await runner.run(suite: .init(name: "Preparation", cases: [.init(name: "Held", prompt: "Run")]),
                variants: [variant()], namespace: namespace(), repetitions: 2, factory: { try await harness.prepare($0) })
        }
        defer { task.cancel(); Task { await gate.release() } }
        await gate.waitUntilEntered()
        task.cancel()
        await gate.release()
        let report = try await task.value
        #expect(report.observations.map(\.status) == [.cancelled, .notRun])
        #expect(report.observations[0].eventKinds.isEmpty)
        #expect(harness.requests.count == 1)
        #expect(await harness.hosts[0].executions == 0)
    }
}
