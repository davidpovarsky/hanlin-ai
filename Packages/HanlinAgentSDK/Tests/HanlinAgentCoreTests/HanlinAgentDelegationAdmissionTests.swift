import AISDKProvider
import Foundation
import HanlinAgentCore
import HanlinChatCore
import HanlinHostContracts
import HanlinPersistenceAdapters
import HanlinPlatformContracts
import HanlinSDKTestFixtures
import Testing

/// A controlled provider records actual overlapping SDK calls. It does not grant
/// host operations or stand in for external-provider / Apple-device acceptance.
private actor AdmissionModelSource {
    enum Behavior: Sendable { case immediate, delayed, holdFirst }
    private let behavior: Behavior
    private var active = Set<Int>()
    private var streams: [Int: AsyncThrowingStream<LanguageModelV3StreamPart, Error>.Continuation] = [:]
    private var waiters: [(Int, CheckedContinuation<Void, Never>)] = []
    private(set) var requestCount = 0
    private(set) var peakRequests = 0

    init(_ behavior: Behavior) { self.behavior = behavior }

    func open() async throws -> LanguageModelV3StreamResult {
        requestCount += 1
        let id = requestCount
        active.insert(id)
        peakRequests = max(peakRequests, active.count)
        let ready = waiters.filter { requestCount >= $0.0 }
        waiters.removeAll { requestCount >= $0.0 }
        for (_, waiter) in ready { waiter.resume() }

        if behavior == .delayed {
            do { try await Task.sleep(for: .milliseconds(100)) }
            catch { active.remove(id); throw error }
        }
        let pair = AsyncThrowingStream<LanguageModelV3StreamPart, Error>.makeStream()
        if behavior == .holdFirst && id == 1 {
            streams[id] = pair.continuation
            pair.continuation.onTermination = { [weak self] _ in
                Task { await self?.forget(id) }
            }
        } else {
            active.remove(id)
            finish(pair.continuation)
        }
        return .init(stream: pair.stream)
    }

    func waitForRequests(_ count: Int) async {
        if requestCount >= count { return }
        await withCheckedContinuation { waiters.append((count, $0)) }
    }

    func release() {
        let held = streams
        streams.removeAll()
        for (id, stream) in held {
            active.remove(id)
            finish(stream)
        }
    }

    private func forget(_ id: Int) {
        active.remove(id)
        streams.removeValue(forKey: id)
    }

    private func finish(_ stream: AsyncThrowingStream<LanguageModelV3StreamPart, Error>.Continuation) {
        stream.yield(.textStart(id: "answer", providerMetadata: nil))
        stream.yield(.textDelta(id: "answer", delta: "Completed by the fixture provider.", providerMetadata: nil))
        stream.yield(.textEnd(id: "answer", providerMetadata: nil))
        stream.yield(.finish(finishReason: .init(unified: .stop), usage: .init(), providerMetadata: nil))
        stream.finish()
    }
}

private struct AdmissionScriptModel: LanguageModelV3 {
    let provider = "fixture"
    let modelId = "admission"
    let source: AdmissionModelSource
    func doGenerate(options: LanguageModelV3CallOptions) async throws -> LanguageModelV3GenerateResult {
        throw HanlinHostError.unsupportedProviderCapability
    }
    func doStream(options: LanguageModelV3CallOptions) async throws -> LanguageModelV3StreamResult {
        try await source.open()
    }
}

@Suite struct HanlinAgentDelegationAdmissionTests {
    @MainActor private func identity() throws -> HanlinHostSession {
        let namespace = try HanlinConversationNamespace(app: "admission-test", account: "a", workspace: "w", space: "s")
        return .init(conversationID: UUID(), context: .init(namespace: namespace, sceneID: UUID(), generation: UUID()))
    }

    private func profile(_ name: String = "Child") -> HanlinAgentProfile {
        .init(name: name, model: .init(provider: "fixture", modelID: "admission"))
    }

    @MainActor private func session(parent: HanlinHostSession, source: AdmissionModelSource,
                                   store: HanlinInMemoryConversationStore) -> HanlinAgentSession {
        let identity = HanlinHostSession(conversationID: UUID(),
            context: .init(namespace: parent.context.namespace, sceneID: parent.context.sceneID, generation: UUID()))
        let configuration = HanlinChatModelConfiguration(modelID: "admission", endpoint: URL(filePath: "/fixture"), apiKey: "")
        let engine = HanlinAISDKAgentEngine(configuration: configuration, model: .v3(AdmissionScriptModel(source: source)))
        return .init(identity: identity, host: SyntheticFixtureHost(context: identity.context), engine: engine, store: store)
    }

    @MainActor private func waitForRegistration(_ id: UUID, in coordinator: HanlinAgentDelegationCoordinator) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        while !coordinator.runningDelegationIDs.contains(id) {
            try Task.checkCancellation()
            guard ContinuousClock.now < deadline else {
                Issue.record("The original coordinator did not register the requested invocation.")
                throw CancellationError()
            }
            await Task.yield()
        }
    }

    @Test(.timeLimit(.minutes(1)), arguments: [1, 2]) @MainActor
    func concurrentCallsShareTheConfiguredChildLimit(limit: Int) async throws {
        let parent = try identity(), source = AdmissionModelSource(.delayed), store = HanlinInMemoryConversationStore()
        var owner = profile("Parent")
        owner.runtime.allowsDynamicChildren = true
        owner.runtime.maxConcurrentChildren = limit
        let coordinator = HanlinAgentDelegationCoordinator(parent: parent, parentRunID: UUID(), parentProfile: owner) { _ in
            self.session(parent: parent, source: source, store: store)
        }
        let direct = (0..<6).map { HanlinAgentDelegationRequest(profile: profile("Direct \($0)"), task: "Return a result.") }
        let teams = (0..<2).map { team in
            (0..<3).map { HanlinAgentDelegationRequest(profile: profile("Team \(team), member \($0)"), task: "Return a result.") }
        }
        let values = try await withThrowingTaskGroup(of: [HanlinAgentDelegationResult].self) { group in
            for request in direct {
                group.addTask { [coordinator, request] in [try await coordinator.run(request)] }
            }
            for requests in teams {
                group.addTask { [coordinator, requests] in try await coordinator.runTeam(requests) }
            }
            var values: [HanlinAgentDelegationResult] = []
            for try await value in group { values += value }
            return values
        }
        #expect(values.count == 12 && values.allSatisfy { $0.outcome == .completed })
        #expect(Set(values.compactMap { $0.session?.id }).count == 12)
        #expect(await source.requestCount == 12)
        #expect(await source.peakRequests <= limit)
        #expect(coordinator.runningDelegationIDs.isEmpty)
    }

    @Test(.timeLimit(.minutes(1)), arguments: [false, true]) @MainActor
    func cancellingAWaitingChildDoesNotStartItOrStrandCapacity(cancelThroughCoordinator: Bool) async throws {
        let parent = try identity(), source = AdmissionModelSource(.holdFirst), store = HanlinInMemoryConversationStore()
        var owner = profile("Parent")
        owner.runtime.allowsDynamicChildren = true
        owner.runtime.maxConcurrentChildren = 1
        let coordinator = HanlinAgentDelegationCoordinator(parent: parent, parentRunID: UUID(), parentProfile: owner) { _ in
            self.session(parent: parent, source: source, store: store)
        }
        let firstRequest = HanlinAgentDelegationRequest(profile: profile("First"), task: "Hold the provider.")
        let first = Task { @MainActor in try await coordinator.run(firstRequest) }
        defer { first.cancel(); Task { await source.release() } }
        await source.waitForRequests(1)
        let cancelledRequest = HanlinAgentDelegationRequest(profile: profile("Cancelled"), task: "Must not reach the provider.")
        let waiting = Task { @MainActor in try await coordinator.run(cancelledRequest) }
        defer { waiting.cancel() }
        try await waitForRegistration(cancelledRequest.id, in: coordinator)
        if cancelThroughCoordinator { await coordinator.cancel(cancelledRequest.id) }
        else { waiting.cancel() }
        let cancelled = try await waiting.value
        #expect(cancelled.outcome == .cancelled)
        #expect(cancelled.session == nil && cancelled.runID == nil)
        #expect(await source.requestCount == 1)
        await source.release()
        #expect(try await first.value.outcome == .completed)
        let next = try await coordinator.run(.init(profile: profile("Next"), task: "Use the released capacity."))
        #expect(next.outcome == .completed)
        #expect(await source.requestCount == 2)
        #expect(coordinator.runningDelegationIDs.isEmpty)
    }

    @Test(.timeLimit(.minutes(1))) @MainActor
    func cancelAllPreservesCompletedReceiptsAndClosesPendingAdmission() async throws {
        let parent = try identity(), held = AdmissionModelSource(.holdFirst), completed = AdmissionModelSource(.immediate)
        let store = HanlinInMemoryConversationStore()
        var owner = profile("Parent")
        owner.runtime.allowsDynamicChildren = true
        owner.runtime.maxConcurrentChildren = 1
        let previousRequest = HanlinAgentDelegationRequest(profile: profile("Already complete"), task: "Finish first.")
        let coordinator = HanlinAgentDelegationCoordinator(parent: parent, parentRunID: UUID(), parentProfile: owner) { request in
            self.session(parent: parent, source: request.id == previousRequest.id ? completed : held, store: store)
        }
        let previous = try await coordinator.run(previousRequest)
        #expect(previous.outcome == .completed)
        let firstID = try #require(UUID(uuidString: "00000000-0000-0000-0000-000000000001"))
        let secondID = try #require(UUID(uuidString: "00000000-0000-0000-0000-000000000002"))
        let team = Task { @MainActor in
            try await coordinator.runTeam([
                .init(id: firstID, profile: profile("Running"), task: "Hold the provider."),
                .init(id: secondID, profile: profile("Pending"), task: "Must not start after cancellation.")
            ])
        }
        defer { team.cancel(); Task { await held.release() } }
        await held.waitForRequests(1)
        let waitingRequest = HanlinAgentDelegationRequest(profile: profile("Other caller"), task: "Wait for capacity.")
        let waiting = Task { @MainActor in try await coordinator.run(waitingRequest) }
        defer { waiting.cancel() }
        try await waitForRegistration(waitingRequest.id, in: coordinator)
        await coordinator.cancelAll()
        let values = try await team.value
        let cancelled = try await waiting.value
        #expect(values.map(\.outcome) == [.cancelled, .cancelled])
        #expect(cancelled.outcome == .cancelled && cancelled.session == nil)
        #expect(await held.requestCount == 1)
        #expect(coordinator.results[previousRequest.id]?.outcome == .completed)
        #expect(coordinator.results[secondID]?.outcome == .cancelled)
        #expect(coordinator.runningDelegationIDs.isEmpty)
        do {
            _ = try await coordinator.run(.init(profile: profile("Late"), task: "Cannot reopen the same parent run."))
            Issue.record("A cancelled coordinator must not admit more provider work.")
        } catch {
            #expect(error is CancellationError)
        }
        #expect(await held.requestCount == 1)
    }

    @Test(.timeLimit(.minutes(1))) @MainActor
    func cancellingAnUnstartedTeamMemberPreservesIndependentSiblings() async throws {
        let parent = try identity(), source = AdmissionModelSource(.holdFirst), store = HanlinInMemoryConversationStore()
        var owner = profile("Parent")
        owner.runtime.allowsDynamicChildren = true
        owner.runtime.maxConcurrentChildren = 1
        let coordinator = HanlinAgentDelegationCoordinator(parent: parent, parentRunID: UUID(), parentProfile: owner) { _ in
            self.session(parent: parent, source: source, store: store)
        }
        let firstID = try #require(UUID(uuidString: "00000000-0000-0000-0000-000000000011"))
        let cancelledID = try #require(UUID(uuidString: "00000000-0000-0000-0000-000000000012"))
        let siblingID = try #require(UUID(uuidString: "00000000-0000-0000-0000-000000000013"))
        let running = Task { @MainActor in
            try await coordinator.runTeam([
                .init(id: firstID, profile: profile("First"), task: "Hold the provider."),
                .init(id: cancelledID, profile: profile("Cancel before start"), task: "Must not start."),
                .init(id: siblingID, profile: profile("Sibling"), task: "Still complete.")
            ])
        }
        defer { running.cancel(); Task { await source.release() } }
        await source.waitForRequests(1)
        await coordinator.cancel(cancelledID)
        await source.release()
        let values = try await running.value
        #expect(values.map(\.outcome) == [.completed, .cancelled, .completed])
        #expect(values[1].session == nil && values[1].runID == nil)
        #expect(await source.requestCount == 2)
        #expect(coordinator.results[cancelledID]?.outcome == .cancelled)
        #expect(coordinator.runningDelegationIDs.isEmpty)
    }
}
