import Foundation
import HanlinAgentCore
import HanlinChatCore
import HanlinHostContracts
import HanlinPlatformContracts
import Security
import SwiftData
import Synchronization
import Testing
@testable import AI_Hanlin

/// Uses the real HanlinChatEngine fetch and original SDK provider parser. Only HTTP bytes
/// are fixtures; no test Session/store/Host replaces the application implementation.
private final class ApplicationAgentTestingURLProtocol: URLProtocol, @unchecked Sendable {
    nonisolated static let requests = Mutex<[String: [URLRequest]]>([:])
    static func register(_ host: String) { requests.withLock { $0[host] = [] } }
    static func remove(_ host: String) { requests.withLock { _ = $0.removeValue(forKey: host) } }
    static func snapshot(_ host: String) -> [URLRequest] { requests.withLock { $0[host] ?? [] } }
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        guard let url = request.url, let host = url.host,
              Self.requests.withLock({ state in
                  guard state[host] != nil else { return false }
                  state[host, default: []].append(request); return true
              }) else {
            client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL)); return
        }
        let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1",
            headerFields: ["Content-Type": "text/event-stream"])!
        let body = "data: {\"id\":\"a\",\"choices\":[{\"index\":0,\"delta\":{\"content\":\"Original application answer\"}}]}\n\n"
            + "data: {\"id\":\"b\",\"choices\":[{\"index\":0,\"delta\":{},\"finish_reason\":\"stop\"}]}\n\n"
            + "data: [DONE]\n\n"
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

@MainActor private final class ApplicationAgentTestingFixture {
    let container: ModelContainer
    let credentials: HanlinApplicationCredentials
    let provider: APIKeys
    let model: AllModels
    let unrelated: ChatRecords
    let host: String
    var context: ModelContext { container.mainContext }
    let engine: HanlinChatEngine

    init() throws {
        let originalContainer = try ModelContainer(for: HanlinApplicationContext.schema,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let policy = HanlinApplicationCredentials(service: "hanlin.app-agent-testing." + UUID().uuidString)
        let hostname = "app-agent-testing-" + UUID().uuidString.lowercased() + ".invalid"
        HanlinApplicationCredentialRegistry.shared.register(originalContainer, credentials: policy)
        let originalProvider = APIKeys(name: "Original fixture provider", company: "APP_AGENT_TESTING",
            requestURL: "https://" + hostname + "/v1/chat/completions", isHidden: false, autoProbeCapabilities: false)
        let originalModel = AllModels(name: "original-test-model", displayName: "Original fixture model",
            position: 0, company: "APP_AGENT_TESTING", systemProvision: false)
        let originalUnrelated = ChatRecords(name: "Unrelated existing conversation", type: "chat")
        originalContainer.mainContext.insert(originalModel); originalContainer.mainContext.insert(originalUnrelated)
        try HanlinAppProviderCredentials.shared.insert(originalProvider, value: "synthetic-before-preparation", in: originalContainer.mainContext)
        let network = URLSessionConfiguration.ephemeral
        network.protocolClasses = [ApplicationAgentTestingURLProtocol.self]
        container = originalContainer; credentials = policy; provider = originalProvider
        model = originalModel; unrelated = originalUnrelated; host = hostname
        engine = HanlinChatEngine(sessionConfiguration: network)
        ApplicationAgentTestingURLProtocol.register(hostname)
    }
    func removeOwnedCredentials() {
        ApplicationAgentTestingURLProtocol.remove(host)
        SecItemDelete([kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: credentials.service] as CFDictionary)
    }
    func variant(revision: Int = 1) -> HanlinAgentTestVariant {
        var profile = HanlinAgentProfile(revision: revision, name: "Frozen original agent",
            model: .init(provider: "APP_AGENT_TESTING", modelID: "original-test-model"))
        profile.defaultToolExposure = .disabled
        profile.instructions = "Original immutable profile revision \(revision)"
        profile.runtime.temperature = 0.21
        profile.runtime.maxSteps = 2
        return .init(id: "v\(revision)", profile: profile, configurationID: "original-app-provider")
    }
    func suite(count: Int = 1) -> HanlinAgentTestSuite {
        .init(name: "Original app integration", cases: (0..<count).map { .init(name: "Case \($0)",
            prompt: "Use the original owner and provider", expectations: .init(expectedText: "Original application answer")) })
    }
    var evidence: HanlinAgentTestExecutionEvidence {
        .init(kind: .fixture, sourceRevision: "application-agent-testing-fixture",
            environmentDescription: "Original app owner/store/Keychain/provider with URLProtocol HTTP fixture")
    }
    func preparation() throws -> HanlinAgentTestHostPreparation {
        try HanlinApplicationAgentTesting.makeHostPreparation(modelContext: context,
            evidence: evidence, chatEngineFactory: { self.engine })
    }
}

@MainActor private final class ApplicationPreparationCancellation {
    var work: Task<HanlinAgentTestReport, Error>?
    var transportCreations = 0
}

@Suite @MainActor struct HanlinApplicationAgentTestingTests {
    @Test(.timeLimit(.minutes(1)))
    func freshOriginalRowsKeepFrozenProfilesAndResolveCurrentProtectedCredentials() async throws {
        let fixture = try ApplicationAgentTestingFixture()
        defer { fixture.removeOwnedCredentials() }
        let preparation = try fixture.preparation()
        // Rotating AFTER factory construction must affect actual preparation, without
        // persisting credentials in the immutable test variant or replacing its profile.
        try HanlinAppProviderCredentials.shared.save("synthetic-current-preparation", for: fixture.provider,
            expectedStoredValue: fixture.provider.key, in: fixture.context)
        let otherModel = AllModels(name: "other-original-test-model", displayName: "Second original model",
            position: 1, company: "APP_AGENT_TESTING", systemProvision: false)
        fixture.context.insert(otherModel); try fixture.context.save()
        var otherProfile = fixture.variant(revision: 2).profile
        otherProfile.model = .init(provider: "APP_AGENT_TESTING", modelID: "other-original-test-model")
        let variants = [fixture.variant(), HanlinAgentTestVariant(id: "v2", profile: otherProfile,
            configurationID: "original-app-provider")]
        let report = try await HanlinAgentTestRunner().run(suite: fixture.suite(), variants: variants,
            hostPreparation: preparation, repetitions: 2, localeIdentifier: "he")
        #expect(report.allDeterministicAssertionsPassed && report.observations.count == 4)
        #expect(report.unpreparedObservations == nil)
        let requests = ApplicationAgentTestingURLProtocol.snapshot(fixture.host)
        #expect(requests.count == 4)
        #expect(requests.allSatisfy { $0.value(forHTTPHeaderField: "Authorization") == "Bearer synthetic-current-preparation" })
        let rows = try fixture.context.fetch(FetchDescriptor<ChatRecords>())
        #expect(rows.count == 5 && rows.contains { $0 === fixture.unrelated })
        #expect(fixture.unrelated.agentSDKRecordData == nil && (fixture.unrelated.messages ?? []).isEmpty)
        #expect(Set(report.observations.map { $0.session.conversationID }).count == 4)
        for (index, observation) in report.observations.enumerated() {
            let original = try #require(rows.first { $0.id == observation.session.conversationID })
            let record = try JSONDecoder().decode(HanlinConversationRecord.self, from: #require(original.agentSDKRecordData))
            let runID = try #require(observation.runID)
            #expect(record.agentProfileSnapshots?[runID] == observation.variant.profile)
            #expect(record.namespace == observation.session.context.namespace)
            #expect(record.namespace.space == original.id?.uuidString)
            #expect(observation.session.context.localeIdentifier == "he")
            let binding = try #require(HanlinAppAgentSessionOwner.historicalBindings(in: record).first)
            #expect(binding.session == observation.session && binding.canonicalRunID == runID)
            #expect(original.messages?.contains { $0.id == binding.reference.rowID && $0.role == "assistant" } == true)
            let body = try #require(requests[index].httpBody)
            let json = try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
            #expect(json["model"] as? String == observation.variant.profile.model.modelID)
            #expect((json["temperature"] as? NSNumber)?.doubleValue == 0.21)
            #expect(String(decoding: body, as: UTF8.self).contains(observation.variant.profile.instructions))
        }
        let reportJSON = String(decoding: try JSONEncoder().encode(report), as: UTF8.self)
        #expect(!reportJSON.contains("synthetic-current-preparation"))
    }

    @Test(.timeLimit(.minutes(1)), arguments: [false, true])
    func callerCancellationDuringOriginalTransportPreparationCleansOnlyItsAllocation(cancelPreparationImmediately: Bool) async throws {
        let fixture = try ApplicationAgentTestingFixture(), cancellation = ApplicationPreparationCancellation()
        defer { fixture.removeOwnedCredentials() }
        let originalID = fixture.unrelated.id
        let preparation = try HanlinApplicationAgentTesting.makeHostPreparation(modelContext: fixture.context,
            evidence: fixture.evidence, chatEngineFactory: {
                cancellation.transportCreations += 1
                cancellation.work?.cancel()
                // Cover both the caller/transfer race and cancellation already observed
                // by the exact preparation Task, as runner.cancel() delivers it.
                if cancelPreparationImmediately { withUnsafeCurrentTask { $0?.cancel() } }
                return fixture.engine
            })
        let runner = HanlinAgentTestRunner()
        let work = Task { try await runner.run(suite: fixture.suite(count: 2), variants: [fixture.variant()],
            hostPreparation: preparation) }
        cancellation.work = work
        let report = try await work.value
        cancellation.work = nil
        #expect(cancellation.transportCreations == 1 && ApplicationAgentTestingURLProtocol.snapshot(fixture.host).isEmpty)
        #expect(report.observations.allSatisfy { $0.status == .cancelled && $0.runID == nil })
        #expect((report.unpreparedObservations?.count ?? 0) + report.observations.count == 2)
        #expect(report.unpreparedObservations?.last?.status == .notRun)
        if cancelPreparationImmediately {
            #expect(report.observations.isEmpty && report.unpreparedObservations?.map(\.status) == [.cancelled, .notRun])
        }
        let rows = try fixture.context.fetch(FetchDescriptor<ChatRecords>())
        #expect(rows.count == 1 + report.observations.count)
        #expect(rows.contains { $0 === fixture.unrelated && $0.id == originalID })
        #expect(rows.allSatisfy { $0.agentSDKRecordData == nil } && !runner.isRunning)
        // The same original factory can create the next independent run after cleanup.
        let next = try await runner.run(suite: fixture.suite(), variants: [fixture.variant()],
            hostPreparation: fixture.preparation())
        #expect(next.allDeterministicAssertionsPassed)
    }

    @Test func missingCurrentCredentialBlocksWithoutReusingAnExistingConversation() async throws {
        let fixture = try ApplicationAgentTestingFixture()
        defer { fixture.removeOwnedCredentials() }
        let preparation = try fixture.preparation()
        try HanlinAppProviderCredentials.shared.save("", for: fixture.provider,
            expectedStoredValue: fixture.provider.key, in: fixture.context)
        let report = try await HanlinAgentTestRunner().run(suite: fixture.suite(), variants: [fixture.variant()], hostPreparation: preparation)
        #expect(report.observations.isEmpty && report.unpreparedObservations?.first?.status == .blocked)
        #expect(ApplicationAgentTestingURLProtocol.snapshot(fixture.host).isEmpty)
        let rows = try fixture.context.fetch(FetchDescriptor<ChatRecords>())
        #expect(rows.count == 1 && rows[0] === fixture.unrelated)
    }

    @Test func unsupportedSelectionsAndUnimportedFixturesAreExplicitPreparationFailures() async throws {
        let fixture = try ApplicationAgentTestingFixture()
        defer { fixture.removeOwnedCredentials() }
        var selected = fixture.variant().profile
        selected.tools = [.init(attachment: .init(reference: .init(kind: .tool,
            sourceID: "fixture-source", capabilityID: "unavailable-tool"), title: "Unavailable"), exposure: .deferred)]
        let report = try await HanlinAgentTestRunner().run(suite: fixture.suite(),
            variants: [.init(id: "selected", profile: selected, configurationID: "original-app-provider")],
            hostPreparation: fixture.preparation())
        #expect(report.observations.isEmpty && report.unpreparedObservations?.first?.status == .blocked)
        var suite = fixture.suite()
        suite.cases[0].fixtureInputs = .object(["unimportedPath": .string("/not-an-authorized-attachment")])
        let attachments = try await HanlinAgentTestRunner().run(suite: suite, variants: [fixture.variant()], hostPreparation: fixture.preparation())
        #expect(attachments.unpreparedObservations?.first?.failureCode == HanlinAgentTestingError.invalidDefinition.rawValue)
        #expect(ApplicationAgentTestingURLProtocol.snapshot(fixture.host).isEmpty)
        #expect(try fixture.context.fetchCount(FetchDescriptor<ChatRecords>()) == 1)
    }
}
