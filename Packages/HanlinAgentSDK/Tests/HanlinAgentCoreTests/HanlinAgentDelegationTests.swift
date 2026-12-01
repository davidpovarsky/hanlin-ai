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
    private(set) var prompts: [[LanguageModelV3Message]] = []
    private var streams: [AsyncThrowingStream<LanguageModelV3StreamPart, Error>.Continuation] = []
    private var waiters: [(Int, CheckedContinuation<Void, Never>)] = []
    let held: Bool
    let answer: String
    init(held: Bool = false, answer: String = "Independent result") { self.held = held; self.answer = answer }
    func open(_ options: LanguageModelV3CallOptions) -> LanguageModelV3StreamResult {
        prompts.append(options.prompt)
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
        stream.yield(.textDelta(id: "answer", delta: answer, providerMetadata: nil))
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

    @Test(.timeLimit(.minutes(1))) @MainActor
    func dependentChildReceivesOnlyItsCompletedDependencyInTheFirstProviderRequest() async throws {
        let parent = try identity(), store = HanlinInMemoryConversationStore()
        var parentProfile = profile("Parent")
        parentProfile.runtime.allowsDynamicChildren = true
        let firstID = UUID(), siblingID = UUID(), dependentID = UUID()
        let firstSource = DelegationModelSource(answer: "FIRST_ACTUAL_RESULT_שלום")
        let siblingSource = DelegationModelSource(answer: "UNRELATED_PRIVATE_BRANCH")
        let dependentSource = DelegationModelSource(answer: "DEPENDENT_RESULT")
        let sources = [firstID: firstSource, siblingID: siblingSource, dependentID: dependentSource]
        var resolvedDependencies: [UUID: [UUID]] = [:]
        let coordinator = HanlinAgentDelegationCoordinator(parent: parent, parentRunID: UUID(),
            parentProfile: parentProfile) { request in
                resolvedDependencies[request.id] = request.dependencyResults.map(\.delegationID)
                guard let source = sources[request.id] else { throw HanlinHostError.invalidRecord }
                return self.session(parent: parent, source: source, store: store)
            }
        let values = try await coordinator.runTeam([
            .init(id: firstID, profile: profile("Researcher"), task: "First independent task"),
            .init(id: siblingID, profile: profile("Separate branch"), task: "Separate independent task"),
            .init(id: dependentID, profile: profile("Reviewer"), task: "Review the actual first result", dependencies: [firstID])
        ])
        #expect(values.allSatisfy { $0.outcome == .completed })
        #expect(resolvedDependencies[firstID] == [] && resolvedDependencies[siblingID] == [])
        #expect(resolvedDependencies[dependentID] == [firstID])
        let prompt = try #require(await dependentSource.prompts.first)
        let texts = prompt.flatMap { message -> [String] in
            guard case .user(let parts, _) = message else { return [] }
            return parts.compactMap { if case .text(let text) = $0 { text.text } else { nil } }
        }
        #expect(texts.count == 2)
        #expect(texts.last == "Review the actual first result")
        let handedOff = try #require(texts.first)
        #expect(!handedOff.contains("UNRELATED_PRIVATE_BRANCH"))
        let jsonStart = try #require(handedOff.firstIndex(of: "{"))
        let actualPayload = try HanlinJSONValue.decodeCanonicalJSON(Data(handedOff[jsonStart...].utf8), limits: .unbounded)
        let first = try #require(values.first(where: { $0.delegationID == firstID }))
        #expect(actualPayload == .object(["dependencyResults": .array([first.receiptPayload])]))
        let realSession = try #require(first.session), realRun = try #require(first.runID)
        let persisted = try #require(await store.load(realSession.conversationID, namespace: parent.context.namespace))
        #expect(persisted.agentProfileSnapshots?[realRun] == first.profile)
        #expect(persisted.entries.contains { if case .text("FIRST_ACTUAL_RESULT_שלום") = $0.payload { true } else { false } })
        #expect(await firstSource.prompts.count == 1)
        #expect(await siblingSource.prompts.count == 1)
        #expect(await dependentSource.prompts.count == 1)
    }

    @Test(.timeLimit(.minutes(1))) @MainActor
    func failedDependencySkipsItsChildAndPreservesAnIndependentResult() async throws {
        let parent = try identity(), store = HanlinInMemoryConversationStore()
        var parentProfile = profile("Parent")
        parentProfile.runtime.allowsDynamicChildren = true
        let failedID = UUID(), skippedID = UUID(), independentID = UUID()
        let source = DelegationModelSource()
        var factoryIDs: [UUID] = []
        let coordinator = HanlinAgentDelegationCoordinator(parent: parent, parentRunID: UUID(),
            parentProfile: parentProfile) { request in
                factoryIDs.append(request.id)
                if request.id == failedID { throw HanlinHostError.unsupportedProviderCapability }
                return self.session(parent: parent, source: source, store: store)
            }
        let values = try await coordinator.runTeam([
            .init(id: failedID, profile: profile("Unavailable"), task: "Fail at admission"),
            .init(id: skippedID, profile: profile("Dependent"), task: "Must not run", dependencies: [failedID]),
            .init(id: independentID, profile: profile("Independent"), task: "Still complete")
        ])
        #expect(values.map(\.outcome) == [.failed, .skipped, .completed])
        #expect(!factoryIDs.contains(skippedID))
        #expect(await source.requests.count == 1)
        #expect(values[1].session == nil && values[1].runID == nil)
        do {
            _ = try await coordinator.run(.init(id: skippedID, profile: profile(), task: "Do not reuse a skipped admission"))
            Issue.record("A skipped delegation ID remains reserved.")
        } catch {
            #expect(error as? HanlinHostError == .duplicateInvocation)
        }
        #expect(await source.requests.count == 1)
    }

    @Test(.timeLimit(.minutes(1))) @MainActor
    func concurrentTeamWithAnAlreadyAdmittedIDRejectsBeforeAnyFreshChildRuns() async throws {
        let parent = try identity(), source = DelegationModelSource(held: true), store = HanlinInMemoryConversationStore()
        var parentProfile = profile("Parent")
        parentProfile.runtime.allowsDynamicChildren = true
        let existing = HanlinAgentDelegationRequest(profile: profile("Existing"), task: "Hold the real model request")
        var factoryIDs: [UUID] = []
        let coordinator = HanlinAgentDelegationCoordinator(parent: parent, parentRunID: UUID(),
            parentProfile: parentProfile) { request in
                factoryIDs.append(request.id)
                return self.session(parent: parent, source: source, store: store)
            }
        let first = Task { @MainActor in try await coordinator.runTeam([existing]) }
        defer { first.cancel(); Task { await source.release() } }
        await source.waitForRequests(1)
        do {
            _ = try await coordinator.runTeam([
                .init(profile: profile("Must not start"), task: "Fresh branch in an invalid graph"), existing
            ])
            Issue.record("A partially duplicated graph must fail before admitting any fresh child.")
        } catch {
            #expect(error as? HanlinHostError == .duplicateInvocation)
        }
        #expect(factoryIDs == [existing.id])
        await source.release()
        let values = try await first.value
        #expect(values.count == 1 && values[0].outcome == .completed)
        #expect(await source.requests.count == 1)
    }

    @Test @MainActor
    func unknownOrDuplicateDependenciesRejectBeforeTheFactory() async throws {
        let parent = try identity()
        var parentProfile = profile("Parent")
        parentProfile.runtime.allowsDynamicChildren = true
        var factoryCount = 0
        let coordinator = HanlinAgentDelegationCoordinator(parent: parent, parentRunID: UUID(),
            parentProfile: parentProfile) { _ in factoryCount += 1; throw HanlinHostError.invalidContext }
        do {
            _ = try await coordinator.run(.init(profile: profile(), task: "Missing receipt", dependencies: [UUID()]))
            Issue.record("Dependency receipts must belong to this actual coordinator.")
        } catch {}
        let dependency = UUID()
        do {
            _ = try await coordinator.runTeam([
                .init(id: dependency, profile: profile("First"), task: "Ready"),
                .init(profile: profile("Duplicate edge"), task: "Invalid", dependencies: [dependency, dependency])
            ])
            Issue.record("Repeated dependency IDs must fail before any factory.")
        } catch {}
        #expect(factoryCount == 0)
    }
}
