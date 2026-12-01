import AISDKProvider
import Foundation
import HanlinAgentCore
import HanlinChatCore
import HanlinHostContracts
import HanlinPersistenceAdapters
import HanlinSDKTestFixtures
import Testing

private actor HostPreparationGate {
    var entered = false
    var released = false
    var waiter: CheckedContinuation<Void, Never>?
    var observer: CheckedContinuation<Void, Never>?
    func hold() async {
        entered = true; observer?.resume(); observer = nil
        if !released { await withCheckedContinuation { waiter = $0 } }
    }
    func waitUntilEntered() async { if !entered { await withCheckedContinuation { observer = $0 } } }
    func release() { released = true; waiter?.resume(); waiter = nil }
}

private actor HostPreparationProviderLog {
    var prompts: [String] = []
    func append(_ value: String) { prompts.append(value) }
}

private struct HostPreparationModel: LanguageModelV3 {
    let provider = "fixture"
    let modelId = "host-preparation"
    let log: HostPreparationProviderLog
    func doGenerate(options: LanguageModelV3CallOptions) async throws -> LanguageModelV3GenerateResult {
        throw HanlinHostError.unsupportedProviderCapability
    }
    func doStream(options: LanguageModelV3CallOptions) async throws -> LanguageModelV3StreamResult {
        await log.append(String(describing: options.prompt))
        return .init(stream: AsyncThrowingStream { continuation in
            continuation.yield(.textStart(id: "answer", providerMetadata: nil))
            continuation.yield(.textDelta(id: "answer", delta: "actual fixture answer", providerMetadata: nil))
            continuation.yield(.textEnd(id: "answer", providerMetadata: nil))
            continuation.yield(.finish(finishReason: .init(unified: .stop), usage: .init(), providerMetadata: nil))
            continuation.finish()
        })
    }
}

@MainActor private final class HostPreparationHarness {
    let store = HanlinInMemoryConversationStore()
    let log = HostPreparationProviderLog()
    var requests: [HanlinAgentTestHostPreparationRequest] = []
    var sessions: [HanlinAgentSession] = []
    var cleanup: [String] = []
    var observedEvents = 0
    var wrongNamespace = false
    var wrongConfiguration = false
    var occupied = false
    var eventFailure = false
    var reuseConversationID: UUID?
    var gate: HostPreparationGate?

    func namespace(_ id: UUID) throws -> HanlinConversationNamespace {
        try .init(app: "host-preparation", account: "fixture", workspace: "original", space: id.uuidString)
    }
    func preparation() -> HanlinAgentTestHostPreparation {
        .init(namespaceForConversation: { try self.namespace($0) }, prepare: { try await self.prepare($0) })
    }
    func prepare(_ request: HanlinAgentTestHostPreparationRequest) async throws -> HanlinAgentTestPreparedSession {
        requests.append(request)
        if let gate { await gate.hold(); try Task.checkCancellation() }
        let conversationID = reuseConversationID ?? UUID()
        let namespace = try self.namespace(wrongNamespace ? UUID() : conversationID)
        let identity = HanlinHostSession(conversationID: conversationID, context: .init(namespace: namespace,
            sceneID: UUID(), generation: UUID(), localeIdentifier: request.localeIdentifier))
        let host = SyntheticFixtureHost(context: identity.context)
        let config = HanlinChatModelConfiguration(modelID: "host-preparation", endpoint: URL(filePath: "/fixture"), apiKey: "")
        let engine = HanlinAISDKAgentEngine(configuration: config, model: .v3(HostPreparationModel(log: log)))
        let session = HanlinAgentSession(identity: identity, host: host, engine: engine, store: store)
        sessions.append(session)
        if occupied {
            try await store.save(.init(namespace: namespace, conversationID: conversationID, revision: 0), replacing: nil)
        }
        return .init(session: session, store: store, configuredModel: request.variant.profile.model,
            configurationID: wrongConfiguration ? "foreign-configuration" : request.variant.configurationID,
            evidence: .init(kind: .fixture, sourceRevision: "host-preparation-tests",
                environmentDescription: "Original Session and fixture provider"),
            presentationReference: "original-row:" + request.observationID.uuidString,
            receiveEvent: { _ in
                self.observedEvents += 1
                if self.eventFailure { throw HanlinHostError.resultMismatch }
            }, finish: {
                #expect(session.isInvalidated && !session.isRunning)
                let record = try? await self.store.load(identity.conversationID, namespace: namespace)
                #expect(record?.agentProfileSnapshots?.values.contains(request.variant.profile) == true)
                self.cleanup.append("finish")
            }, inspectArtifacts: { _ in self.cleanup.append("inspect"); return [] })
    }
}

@Suite @MainActor struct HanlinAgentTestHostPreparationTests {
    private func variant(revision: Int = 1) -> HanlinAgentTestVariant {
        var profile = HanlinAgentProfile(revision: revision, name: "Original snapshot",
            model: .init(provider: "fixture", modelID: "host-preparation"))
        profile.defaultToolExposure = .disabled
        profile.instructions = "Frozen instructions revision \(revision)"
        return .init(id: "revision-\(revision)", profile: profile, configurationID: "original-configuration")
    }
    private func suite(count: Int = 1) -> HanlinAgentTestSuite {
        .init(name: "Host preparation", cases: (0..<count).map { .init(name: "Case \($0)", prompt: "Run original",
            expectations: .init(expectedText: "actual fixture answer", requiredEvents: [.runStarted, .finished])) })
    }

    @Test(.timeLimit(.minutes(1)))
    func hostIssuedIdentitiesPreserveSnapshotsRowsAndCleanupOrder() async throws {
        let host = HostPreparationHarness()
        let report = try await HanlinAgentTestRunner().run(suite: suite(), variants: [variant(), variant(revision: 2)],
            hostPreparation: host.preparation(), repetitions: 2, localeIdentifier: "he")
        #expect(report.allDeterministicAssertionsPassed && report.unpreparedObservations == nil)
        #expect(report.observations.count == 4 && host.sessions.count == 4)
        #expect(Set(report.observations.map { $0.session.conversationID }).count == 4)
        #expect(host.cleanup == Array(repeating: ["inspect", "finish"], count: 4).flatMap { $0 })
        #expect(host.observedEvents > 0)
        let prompts = await host.log.prompts
        #expect(prompts.count == 4)
        for (index, observation) in report.observations.enumerated() {
            #expect(observation.session == host.sessions[index].identity)
            #expect(observation.session.context.localeIdentifier == "he")
            #expect(observation.session.context.namespace.space == observation.session.conversationID.uuidString)
            #expect(prompts[index].contains(observation.variant.profile.instructions))
            let record = try #require(await host.store.load(observation.session.conversationID,
                namespace: observation.session.context.namespace))
            #expect(record.agentProfileSnapshots?[try #require(observation.runID)] == observation.variant.profile)
            #expect(record.entries.contains { entry in
                if case .presentationReference(1, let value) = entry.payload {
                    return value == "original-row:" + observation.id.uuidString
                }
                return false
            })
        }
    }

    @Test(arguments: ["namespace", "configuration", "occupied"])
    func unadmittedSessionsAreNeverInvalidatedOrFinalized(fault: String) async throws {
        let host = HostPreparationHarness()
        host.wrongNamespace = fault == "namespace"
        host.wrongConfiguration = fault == "configuration"
        host.occupied = fault == "occupied"
        let report = try await HanlinAgentTestRunner().run(suite: suite(), variants: [variant()], hostPreparation: host.preparation())
        #expect(report.observations.isEmpty && !report.allDeterministicAssertionsPassed)
        let pending = try #require(report.unpreparedObservations?.first)
        #expect(pending.status == .blocked && pending.batchID == report.id)
        #expect(pending.id == host.requests.first?.observationID && pending.caseID == host.requests.first?.testCase.id)
        #expect(host.sessions.count == 1 && !host.sessions[0].isInvalidated && !host.sessions[0].isRunning)
        #expect(host.cleanup.isEmpty && host.observedEvents == 0)
        #expect(await host.log.prompts.isEmpty)
    }

    @Test(.timeLimit(.minutes(1)))
    func cancellationDuringPreparationReportsNoInventedSession() async throws {
        let host = HostPreparationHarness(), runner = HanlinAgentTestRunner(), gate = HostPreparationGate()
        host.gate = gate
        let work = Task { try await runner.run(suite: suite(count: 2), variants: [variant()], hostPreparation: host.preparation()) }
        await gate.waitUntilEntered()
        await runner.cancel()
        await gate.release()
        let report = try await work.value
        #expect(report.observations.isEmpty && host.sessions.isEmpty)
        #expect(report.unpreparedObservations?.map(\.status) == [.cancelled, .notRun])
        #expect(host.requests.count == 1 && !runner.isRunning && !report.allDeterministicAssertionsPassed)
        #expect(try JSONDecoder().decode(HanlinAgentTestReport.self, from: JSONEncoder().encode(report)) == report)
    }

    @Test func repeatedConversationCannotBeAdmittedForAnotherMatrixRow() async throws {
        let host = HostPreparationHarness()
        host.reuseConversationID = UUID()
        let report = try await HanlinAgentTestRunner().run(suite: suite(count: 2), variants: [variant()], hostPreparation: host.preparation())
        #expect(report.observations.count == 1 && report.observations[0].status == .passed)
        #expect(report.unpreparedObservations?.first?.failureCode == HanlinAgentTestingError.sessionMismatch.rawValue)
        #expect(host.sessions.count == 2 && host.sessions[0].isInvalidated && !host.sessions[1].isInvalidated)
        #expect(host.cleanup == ["inspect", "finish"] && !report.allDeterministicAssertionsPassed)
    }

    @Test func observerFailureStillDrainsAndFinalizesTheOwnedSession() async throws {
        let host = HostPreparationHarness()
        host.eventFailure = true
        let report = try await HanlinAgentTestRunner().run(suite: suite(), variants: [variant()], hostPreparation: host.preparation())
        #expect(report.observations.first?.status == .failed)
        #expect(report.observations.first?.failureCode == HanlinHostError.resultMismatch.rawValue)
        #expect(host.cleanup == ["finish"] && host.sessions[0].isInvalidated && !host.sessions[0].isRunning)
    }

    @Test func reportsWithoutTheAdditiveFieldRemainDecodable() async throws {
        let host = HostPreparationHarness()
        let report = try await HanlinAgentTestRunner().run(suite: suite(), variants: [variant()], hostPreparation: host.preparation())
        let encoded = try JSONEncoder().encode(report)
        var json = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        json.removeValue(forKey: "unpreparedObservations")
        let decoded = try JSONDecoder().decode(HanlinAgentTestReport.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(decoded == report && decoded.allDeterministicAssertionsPassed)
    }
}
