import AISDKProvider
import Foundation
import HanlinAgentCore
import HanlinChatCore
import HanlinHostContracts
import HanlinPersistenceAdapters
import HanlinPlatformContracts
import HanlinSDKTestFixtures
import Testing

private actor DelegationModelSource {
    private(set) var requests: [[String]] = []
    private var streams: [AsyncThrowingStream<LanguageModelV3StreamPart, Error>.Continuation] = []
    private var waiters: [(Int, CheckedContinuation<Void, Never>)] = []
    let held: Bool
    init(held: Bool = false) { self.held = held }
    func open(_ options: LanguageModelV3CallOptions) -> LanguageModelV3StreamResult {
        requests.append((options.tools ?? []).compactMap {
            guard case .function(let function) = $0 else { return nil }
            return function.name
        })
        let pair = AsyncThrowingStream<LanguageModelV3StreamPart, Error>.makeStream()
        streams.append(pair.continuation)
        let ready = waiters.filter { requests.count >= $0.0 }
        waiters.removeAll { requests.count >= $0.0 }
        for (_, waiter) in ready { waiter.resume() }
        if !held { finish(pair.continuation) }
        return .init(stream: pair.stream)
    }
    func waitForRequests(_ count: Int) async {
        if requests.count >= count { return }
        await withCheckedContinuation { waiters.append((count, $0)) }
    }
    func release() { for stream in streams { finish(stream) }; streams.removeAll() }
    private func finish(_ stream: AsyncThrowingStream<LanguageModelV3StreamPart, Error>.Continuation) {
        stream.yield(.textStart(id: "answer", providerMetadata: nil))
        stream.yield(.textDelta(id: "answer", delta: "Independent result", providerMetadata: nil))
        stream.yield(.textEnd(id: "answer", providerMetadata: nil))
        stream.yield(.finish(finishReason: .init(unified: .stop), usage: .init(), providerMetadata: nil))
        stream.finish()
    }
}
private struct DelegationScriptModel: LanguageModelV3 {
    let provider = "fixture"
    let modelId = "delegation"
    let source: DelegationModelSource
    func doGenerate(options: LanguageModelV3CallOptions) async throws -> LanguageModelV3GenerateResult {
        throw HanlinHostError.unsupportedProviderCapability
    }
    func doStream(options: LanguageModelV3CallOptions) async throws -> LanguageModelV3StreamResult {
        await source.open(options)
    }
}

@Suite struct HanlinAgentDelegationTests {
    @MainActor private func identity() throws -> HanlinHostSession {
        let namespace = try HanlinConversationNamespace(app: "delegation-test", account: "a", workspace: "w", space: "s")
        return .init(conversationID: UUID(), context: .init(namespace: namespace, sceneID: UUID(), generation: UUID()))
    }
    private func profile(_ name: String = "Child") -> HanlinAgentProfile {
        .init(name: name, model: .init(provider: "fixture", modelID: "delegation"))
    }
    @MainActor private func session(parent: HanlinHostSession, source: DelegationModelSource,
                                   store: HanlinInMemoryConversationStore) -> HanlinAgentSession {
        let identity = HanlinHostSession(conversationID: UUID(),
            context: .init(namespace: parent.context.namespace, sceneID: parent.context.sceneID, generation: UUID()))
        let config = HanlinChatModelConfiguration(modelID: "fixture", endpoint: URL(filePath: "/fixture"), apiKey: "")
        let engine = HanlinAISDKAgentEngine(configuration: config, model: .v3(DelegationScriptModel(source: source)))
        return .init(identity: identity, host: SyntheticFixtureHost(context: identity.context), engine: engine, store: store)
    }

    @Test(.timeLimit(.minutes(1))) @MainActor
    func directDefinitionsReachTheFirstActualProviderRequest() async throws {
        let parent = try identity(), source = DelegationModelSource(), store = HanlinInMemoryConversationStore()
        let session = session(parent: parent, source: source, store: store)
        var profile = profile()
        profile.tools = [
            .init(attachment: .init(reference: .init(kind: .tool, sourceID: "fixture.host",
                capabilityID: "fixture_read"), title: "Fixture read"), exposure: .direct),
            .init(attachment: .init(reference: .init(kind: .tool, sourceID: "fixture.host",
                capabilityID: "fixture_create"), title: "Fixture create"), exposure: .disabled)
        ]
        let stream = try await session.stream(messages: [.init(role: .user, text: "Read")],
            modelReference: profile.model, agentProfile: profile)
        for try await _ in stream {}
        #expect(await source.requests.first == ["fixture_read"])
        let record = try #require(await store.load(session.identity.conversationID, namespace: parent.context.namespace))
        #expect(record.agentProfileSnapshots?.values.first == profile)
    }

    @Test(.timeLimit(.minutes(1))) @MainActor
    func independentChildrenReachProvidersConcurrentlyAndPersistTheirOwnLineage() async throws {
        let parent = try identity(), source = DelegationModelSource(held: true), store = HanlinInMemoryConversationStore()
        var parentProfile = profile("Parent")
        parentProfile.runtime.allowsDynamicChildren = true
        let first = profile("First"), second = profile("Second"), runID = UUID()
        let coordinator = HanlinAgentDelegationCoordinator(parent: parent, parentRunID: runID,
            parentProfile: parentProfile) { _ in self.session(parent: parent, source: source, store: store) }
        let requests = [HanlinAgentDelegationRequest(profile: first, task: "A"),
                        HanlinAgentDelegationRequest(profile: second, task: "B")]
        let pending = Task { @MainActor in try await coordinator.runTeam(requests) }
        defer { pending.cancel(); Task { await source.release() } }
        await source.waitForRequests(2)
        #expect(coordinator.runningDelegationIDs.count == 2)
        await source.release()
        let values = try await pending.value
        #expect(values.count == 2 && values.allSatisfy { $0.outcome == .completed })
        #expect(Set(values.compactMap { $0.session?.id }).count == 2)
        #expect(Set(values.compactMap { $0.session?.conversationID }).count == 2)
        for value in values {
            let child = try #require(value.session), childRun = try #require(value.runID)
            let record = try #require(await store.load(child.conversationID, namespace: parent.context.namespace))
            #expect(record.agentProfileSnapshots?[childRun] == value.profile)
            #expect(record.agentRunLineage?[childRun]?.parentRunID == runID)
            #expect(record.agentRunLineage?[childRun]?.parentSessionID == parent.id)
        }
        #expect(await store.load(parent.conversationID, namespace: parent.context.namespace) == nil)
    }

    @Test @MainActor
    func dependencyCyclesRejectTheEntireTeamBeforeStartingAnyFactory() async throws {
        let parent = try identity(), firstID = UUID(), secondID = UUID()
        var parentProfile = profile("Parent")
        parentProfile.runtime.allowsDynamicChildren = true
        var calls = 0
        let coordinator = HanlinAgentDelegationCoordinator(parent: parent, parentRunID: UUID(),
            parentProfile: parentProfile) { _ in calls += 1; throw HanlinHostError.invalidContext }
        do {
            _ = try await coordinator.runTeam([
                .init(profile: profile("Independent"), task: "Ready"),
                .init(id: firstID, profile: profile("First"), task: "A", dependencies: [secondID]),
                .init(id: secondID, profile: profile("Second"), task: "B", dependencies: [firstID])
            ])
            Issue.record("A cyclic team must not execute its independent nodes.")
        } catch {}
        #expect(calls == 0)
    }

    @Test(.timeLimit(.minutes(1))) @MainActor
    func configuredDeadlineCancelsASilentChild() async throws {
        let parent = try identity(), source = DelegationModelSource(held: true), store = HanlinInMemoryConversationStore()
        var parentProfile = profile("Parent"), child = profile()
        parentProfile.runtime.allowsDynamicChildren = true
        child.runtime.timeoutSeconds = 0.05
        let coordinator = HanlinAgentDelegationCoordinator(parent: parent, parentRunID: UUID(),
            parentProfile: parentProfile) { _ in self.session(parent: parent, source: source, store: store) }
        defer { Task { await source.release() } }
        let value = try await coordinator.run(.init(profile: child, task: "Wait silently"))
        #expect(value.outcome == .failed)
        #expect(value.error == HanlinHostError.deadlineExceeded.localizedDescription)
        #expect(coordinator.runningDelegationIDs.isEmpty)
    }

    @Test(.timeLimit(.minutes(1))) @MainActor
    func cancellingTheParentTaskInvalidatesItsActualChild() async throws {
        let parent = try identity(), source = DelegationModelSource(held: true), store = HanlinInMemoryConversationStore()
        var parentProfile = profile("Parent")
        parentProfile.runtime.allowsDynamicChildren = true
        let coordinator = HanlinAgentDelegationCoordinator(parent: parent, parentRunID: UUID(),
            parentProfile: parentProfile) { _ in self.session(parent: parent, source: source, store: store) }
        let request = HanlinAgentDelegationRequest(profile: profile(), task: "Wait silently")
        let pending = Task { @MainActor in try await coordinator.run(request) }
        defer { pending.cancel(); Task { await source.release() } }
        await source.waitForRequests(1)
        pending.cancel()
        let value = try await pending.value
        #expect(value.outcome == .cancelled)
        #expect(coordinator.runningDelegationIDs.isEmpty)
    }
}
