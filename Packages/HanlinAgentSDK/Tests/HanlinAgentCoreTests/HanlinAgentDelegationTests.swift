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
    private(set) var modelIDs: [String] = []
    private var streams: [AsyncThrowingStream<LanguageModelV3StreamPart, Error>.Continuation] = []
    private var waiters: [(Int, CheckedContinuation<Void, Never>)] = []
    let held: Bool
    let answer: String
    init(held: Bool = false, answer: String = "Independent result") { self.held = held; self.answer = answer }
    func open(_ options: LanguageModelV3CallOptions, modelID: String) -> LanguageModelV3StreamResult {
        prompts.append(options.prompt); modelIDs.append(modelID)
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
    let modelId: String
    let source: DelegationModelSource
    init(source: DelegationModelSource, modelID: String = "delegation") { self.source = source; self.modelId = modelID }
    func doGenerate(options: LanguageModelV3CallOptions) async throws -> LanguageModelV3GenerateResult {
        throw HanlinHostError.unsupportedProviderCapability
    }
    func doStream(options: LanguageModelV3CallOptions) async throws -> LanguageModelV3StreamResult {
        await source.open(options, modelID: modelId)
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
                                   store: HanlinInMemoryConversationStore, modelID: String = "delegation") -> HanlinAgentSession {
        let identity = HanlinHostSession(conversationID: UUID(),
            context: .init(namespace: parent.context.namespace, sceneID: parent.context.sceneID, generation: UUID()))
        let config = HanlinChatModelConfiguration(modelID: modelID, endpoint: URL(filePath: "/fixture"), apiKey: "")
        let engine = HanlinAISDKAgentEngine(configuration: config, model: .v3(DelegationScriptModel(source: source, modelID: modelID)))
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
        let childSession = session(parent: parent, source: source, store: store)
        var invalidations = 0
        childSession.onSessionInvalidated = { _ in invalidations += 1 }
        let coordinator = HanlinAgentDelegationCoordinator(parent: parent, parentRunID: UUID(),
            parentProfile: parentProfile) { _ in childSession }
        let request = HanlinAgentDelegationRequest(profile: profile(), task: "Wait silently")
        let pending = Task { @MainActor in try await coordinator.run(request) }
        defer { pending.cancel(); Task { await source.release() } }
        await source.waitForRequests(1)
        pending.cancel()
        let value = try await pending.value
        #expect(value.outcome == .cancelled)
        #expect(value.session == childSession.identity && value.runID != nil)
        #expect(childSession.isInvalidated && invalidations == 1)
        #expect(coordinator.runningDelegationIDs.isEmpty)
    }

    @Test(.timeLimit(.minutes(1)), arguments: ["parent", "same-conversation", "foreign-namespace", "busy-same-namespace"]) @MainActor
    func rejectedFactorySessionPreservesItsActualRunningOwner(kind: String) async throws {
        let parent = try identity(), source = DelegationModelSource(held: true), store = HanlinInMemoryConversationStore()
        var parentProfile = profile("Parent")
        parentProfile.runtime.allowsDynamicChildren = true
        let returnedIdentity: HanlinHostSession
        switch kind {
        case "parent":
            returnedIdentity = parent
        case "same-conversation":
            returnedIdentity = .init(conversationID: parent.conversationID, context: parent.context)
        case "foreign-namespace":
            let foreign = try HanlinConversationNamespace(app: "other-delegation", account: "a", workspace: "w", space: "s")
            returnedIdentity = .init(conversationID: UUID(),
                context: .init(namespace: foreign, sceneID: parent.context.sceneID, generation: UUID()))
        default:
            returnedIdentity = .init(conversationID: UUID(),
                context: .init(namespace: parent.context.namespace, sceneID: parent.context.sceneID, generation: UUID()))
        }
        let config = HanlinChatModelConfiguration(modelID: "delegation", endpoint: URL(filePath: "/fixture"), apiKey: "")
        let engine = HanlinAISDKAgentEngine(configuration: config, model: .v3(DelegationScriptModel(source: source)))
        let original = HanlinAgentSession(identity: returnedIdentity,
            host: SyntheticFixtureHost(context: returnedIdentity.context), engine: engine, store: store)
        var invalidations = 0
        original.onSessionInvalidated = { _ in invalidations += 1 }
        let stream = try await original.stream(messages: [.init(role: .user, text: "Keep the original owner's work running.")],
            modelReference: parentProfile.model)
        let observation = Task { @MainActor in
            var finished = false
            for try await event in stream {
                if case .finished = event.event { finished = true }
            }
            return finished
        }
        defer { observation.cancel(); Task { await source.release() } }
        await source.waitForRequests(1)
        let originalRun = try #require(original.currentRunID)
        let coordinator = HanlinAgentDelegationCoordinator(parent: parent, parentRunID: UUID(),
            parentProfile: parentProfile) { _ in original }
        let request = HanlinAgentDelegationRequest(profile: profile("Rejected"), task: "Must not borrow another session.")
        let rejected = try await coordinator.run(request)
        #expect(rejected.outcome == .failed)
        #expect(rejected.error == HanlinHostError.invalidContext.localizedDescription)
        #expect(rejected.session == nil && rejected.runID == nil)
        #expect(coordinator.results[request.id]?.outcome == .failed)
        #expect(coordinator.runningDelegationIDs.isEmpty)
        #expect(!original.isInvalidated && original.isRunning)
        #expect(original.currentRunID == originalRun && invalidations == 0)
        #expect(await source.requests.count == 1)
        await source.release()
        #expect(try await observation.value)
        #expect(!original.isInvalidated && invalidations == 0)
        let record = try #require(await store.load(returnedIdentity.conversationID, namespace: returnedIdentity.context.namespace))
        #expect(record.entries.contains { entry in
            guard entry.runID == originalRun, case .finished = entry.payload else { return false }
            return true
        })
    }

    @Test(.timeLimit(.minutes(1))) @MainActor
    func reusedFactorySessionCannotCancelItsSiblingOrClaimItsCompletedIdentity() async throws {
        let parent = try identity(), source = DelegationModelSource(held: true), store = HanlinInMemoryConversationStore()
        var parentProfile = profile("Parent")
        parentProfile.runtime.allowsDynamicChildren = true
        let shared = session(parent: parent, source: source, store: store)
        var invalidations = 0
        shared.onSessionInvalidated = { _ in invalidations += 1 }
        let coordinator = HanlinAgentDelegationCoordinator(parent: parent, parentRunID: UUID(),
            parentProfile: parentProfile) { _ in shared }
        let firstRequest = HanlinAgentDelegationRequest(profile: profile("Admitted sibling"), task: "Keep running.")
        let first = Task { @MainActor in try await coordinator.run(firstRequest) }
        defer { first.cancel(); Task { await source.release() } }
        await source.waitForRequests(1)
        let originalRun = try #require(shared.currentRunID)
        let overlapping = try await coordinator.run(.init(profile: profile("Overlapping reuse"), task: "Must be rejected."))
        #expect(overlapping.outcome == .failed && overlapping.session == nil && overlapping.runID == nil)
        #expect(overlapping.error == HanlinHostError.invalidContext.localizedDescription)
        #expect(shared.isRunning && !shared.isInvalidated && shared.currentRunID == originalRun)
        #expect(invalidations == 0 && coordinator.runningDelegationIDs == [firstRequest.id])
        await source.release()
        let completed = try await first.value
        #expect(completed.outcome == .completed && completed.session == shared.identity && completed.runID == originalRun)
        let reused = try await coordinator.run(.init(profile: profile("Completed reuse"), task: "Needs a fresh session."))
        #expect(reused.outcome == .failed && reused.session == nil && reused.runID == nil)
        #expect(reused.error == HanlinHostError.invalidContext.localizedDescription)
        #expect(!shared.isInvalidated && invalidations == 0)
        #expect(await source.requests.count == 1)
        #expect(coordinator.results[firstRequest.id]?.outcome == .completed)
        #expect(coordinator.results.count == 3 && coordinator.runningDelegationIDs.isEmpty)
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

    @Test(.timeLimit(.minutes(1))) @MainActor
    func savedTeamUsesOriginalParallelSessionsThenRoutesToItsDependentReviewer() async throws {
        let parent = try identity(), store = HanlinInMemoryConversationStore()
        var owner = profile("Team owner"), first = profile("Research A")
        var second = profile("Weather specialist"), reviewer = profile("Reviewer")
        first.model = .init(provider: "fixture", modelID: "research-model")
        second.model = .init(provider: "fixture", modelID: "weather-model")
        reviewer.model = .init(provider: "fixture", modelID: "review-model")
        let firstMember = HanlinAgentTeamMember(title: "Research", roles: ["specialist"],
            task: .template("Research ${/inputs/topic}"), agent: .init(agentID: first.id))
        let rule = HanlinAgentRoutingRule(title: "Weather input",
            condition: .equals(.reference("/inputs/topic"), .literal(.string("weather"))), agentID: second.id)
        let secondMember = HanlinAgentTeamMember(title: "Domain research", roles: ["specialist", "analyst"],
            task: .template("Inspect ${/inputs/topic}"), routing: .init(mode: .automatic,
                candidates: [.init(agentID: first.id), .init(agentID: second.id)], rules: [rule],
                requiredModelFeatures: [.text]))
        let reviewMember = HanlinAgentTeamMember(title: "Review and merge", roles: ["reviewer"],
            task: .literal(.string("Review both actual research results")),
            agent: .init(agentID: reviewer.id), dependencies: [firstMember.id, secondMember.id],
            outputSchema: .object(["type": .string("object"),
                "properties": .object(["decision": .object(["type": .string("string")])]),
                "required": .array([.string("decision")]), "additionalProperties": .bool(false)]))
        let team = HanlinAgentTeamDefinition(title: "Research team", goal: "Review the requested topic",
            members: [firstMember, secondMember, reviewMember], outputMemberIDs: [reviewMember.id])
        owner.teams = [team]
        let invocation = try HanlinAgentTeamInvocation(definition: team, parentProfile: owner,
            availableProfiles: [first, second, reviewer], inputs: .object(["topic": .string("weather")]),
            availability: { _ in .init(modelFeatures: [.text], declaredCapabilities: []) })
        let sourceA = DelegationModelSource(held: true, answer: "ACTUAL_RESEARCH_A")
        let sourceB = DelegationModelSource(held: true, answer: "ACTUAL_RESEARCH_B")
        let sourceReview = DelegationModelSource(answer: #"{"decision":"approved"}"#)
        let sources = [first.id: sourceA, second.id: sourceB, reviewer.id: sourceReview]
        let coordinator = HanlinAgentDelegationCoordinator(parent: parent, parentRunID: UUID(), parentProfile: owner) { request in
            guard let source = sources[request.profile.id] else { throw HanlinHostError.invalidRecord }
            return self.session(parent: parent, source: source, store: store, modelID: request.profile.model.modelID)
        }
        let running = Task { @MainActor in try await coordinator.runTeam(invocation.requests) }
        defer { running.cancel(); Task { await sourceA.release(); await sourceB.release() } }
        await sourceA.waitForRequests(1); await sourceB.waitForRequests(1)
        #expect(coordinator.runningDelegationIDs.count == 2)
        #expect(await sourceReview.requests.isEmpty)
        await sourceA.release(); await sourceB.release()
        let values = try await running.value
        #expect(values.count == 3 && values.allSatisfy { $0.outcome == .completed })
        #expect(Set(values.compactMap { $0.session?.id }).count == 3)
        #expect(await sourceA.modelIDs == ["research-model"])
        #expect(await sourceB.modelIDs == ["weather-model"])
        #expect(await sourceReview.modelIDs == ["review-model"])
        let reviewPrompt = try #require(await sourceReview.prompts.first)
        let reviewText = reviewPrompt.flatMap { message -> [String] in
            guard case .user(let parts, _) = message else { return [] }
            return parts.compactMap { if case .text(let value) = $0 { value.text } else { nil } }
        }.joined(separator: "\n")
        #expect(reviewText.contains("ACTUAL_RESEARCH_A") && reviewText.contains("ACTUAL_RESEARCH_B"))
        #expect(invocation.routingDecisions[1].agentID == second.id)
        #expect(invocation.routingDecisions[1].matchedRuleID == rule.id)
        #expect(!invocation.routingDecisions[1].fallbackUsed)
        let reviewed = try #require(values.first(where: { $0.profile.id == reviewer.id }))
        guard case .object(let receipt) = invocation.receiptPayload(results: values) else { Issue.record("Missing team receipt"); return }
        #expect(receipt["outputs"] == .array([reviewed.receiptPayload]))
        guard case .array(let receipts)? = receipt["results"] else { Issue.record("Missing child receipts"); return }
        #expect(receipts.count == 3)
    }

    @Test @MainActor
    func automaticRouterRequiresAnUnambiguousCandidateOrExplicitAvailableFallback() throws {
        var owner = profile("Owner")
        let first = profile("Candidate"), second = profile("Candidate")
        var member = HanlinAgentTeamMember(title: "Selection", task: .literal(.string("Unmatched work")),
            routing: .init(mode: .automatic, candidates: [.init(agentID: first.id), .init(agentID: second.id)]))
        var team = HanlinAgentTeamDefinition(title: "Router", goal: "Unique decision", members: [member])
        owner.teams = [team]
        do {
            _ = try HanlinAgentTeamInvocation(definition: team, parentProfile: owner, availableProfiles: [first, second],
                availability: { _ in .init(modelFeatures: [.text], declaredCapabilities: []) })
            Issue.record("Ambiguous candidates must not silently choose by list or UUID order.")
        } catch {}
        member.routing?.fallbackAgentID = second.id
        team.members = [member]; owner.teams = [team]
        let invocation = try HanlinAgentTeamInvocation(definition: team, parentProfile: owner, availableProfiles: [first, second],
            availability: { _ in .init(modelFeatures: [.text], declaredCapabilities: []) })
        #expect(invocation.requests.first?.profile.id == second.id)
        #expect(invocation.routingDecisions.first?.fallbackUsed == true)
        do {
            _ = try HanlinAgentTeamInvocation(definition: team, parentProfile: owner, availableProfiles: [first, second],
                availability: { _ in .init(modelFeatures: [], declaredCapabilities: [], unavailabilityReason: "Actual host reports unavailable") })
            Issue.record("The explicit fallback cannot bypass current host availability.")
        } catch {}
        member.routing?.mode = .parentManaged
        team.members = [member]; owner.teams = [team]
        do {
            _ = try HanlinAgentTeamInvocation(definition: team, parentProfile: owner, availableProfiles: [first, second],
                availability: { _ in .init(modelFeatures: [.text], declaredCapabilities: []) })
            Issue.record("A parent-managed member requires the parent's actual assignment.")
        } catch {}
        let assigned = try HanlinAgentTeamInvocation(definition: team, parentProfile: owner, availableProfiles: [first, second],
            assignments: [member.id: first.id], availability: { _ in .init(modelFeatures: [.text], declaredCapabilities: []) })
        #expect(assigned.requests.first?.profile.id == first.id)
        #expect(assigned.routingDecisions.first?.fallbackUsed == false)
        member.routing?.mode = .manual
        team.members = [member]; owner.teams = [team]
        do {
            _ = try HanlinAgentTeamInvocation(definition: team, parentProfile: owner, availableProfiles: [first, second],
                assignments: [member.id: first.id], assignmentSource: .parent,
                availability: { _ in .init(modelFeatures: [.text], declaredCapabilities: []) })
            Issue.record("Model arguments must not impersonate a manual user assignment.")
        } catch {}
        let manual = try HanlinAgentTeamInvocation(definition: team, parentProfile: owner, availableProfiles: [first, second],
            assignments: [member.id: first.id], assignmentSource: .user,
            availability: { _ in .init(modelFeatures: [.text], declaredCapabilities: []) })
        #expect(manual.routingDecisions.first?.assignmentSource == "user")
    }

    @Test(.timeLimit(.minutes(1))) @MainActor
    func failedTeamOutputContractPreservesActualCompletionWithoutRetry() async throws {
        let parent = try identity(), source = DelegationModelSource(answer: "Completed but not JSON")
        let store = HanlinInMemoryConversationStore()
        var owner = profile("Owner")
        owner.runtime.allowsDynamicChildren = true
        let coordinator = HanlinAgentDelegationCoordinator(parent: parent, parentRunID: UUID(), parentProfile: owner) { _ in
            self.session(parent: parent, source: source, store: store)
        }
        let result = try await coordinator.run(.init(profile: profile(), task: "Return the required object",
            expectedOutputSchema: .object(["type": .string("object")])))
        #expect(result.outcome == .failed)
        #expect(result.text == "Completed but not JSON")
        #expect(result.error?.contains("output did not satisfy the team contract") == true)
        #expect(await source.requests.count == 1)
        let child = try #require(result.session), run = try #require(result.runID)
        let record = try #require(await store.load(child.conversationID, namespace: parent.context.namespace))
        #expect(record.entries.contains { entry in
            guard entry.runID == run, case .finished = entry.payload else { return false }
            return true
        })
        #expect(record.entries.contains { if case .text("Completed but not JSON") = $0.payload { true } else { false } })
    }

    @Test @MainActor
    func dynamicTeamTemplatesGetFreshIdentitiesAndCannotExpandTheParentScope() async throws {
        let parent = try identity()
        var owner = profile("Owner"), template = profile("Temporary specialist")
        owner.runtime.allowsDynamicChildren = true
        owner.defaultToolExposure = .disabled
        template.defaultToolExposure = .direct
        let member = HanlinAgentTeamMember(title: "Temporary", task: .literal(.string("Inspect")),
            dynamicProfile: template)
        let team = HanlinAgentTeamDefinition(title: "Dynamic", goal: "Temporary child", members: [member])
        owner.teams = [team]
        let availability: @MainActor (HanlinAgentProfile) -> HanlinAgentRoutingAvailability = { _ in
            .init(modelFeatures: [.text, .toolUse], declaredCapabilities: [])
        }
        let first = try HanlinAgentTeamInvocation(definition: team, parentProfile: owner, availableProfiles: [], availability: availability)
        let second = try HanlinAgentTeamInvocation(definition: team, parentProfile: owner, availableProfiles: [], availability: availability)
        #expect(first.requests.first?.profile.id != template.id)
        #expect(first.requests.first?.profile.id != second.requests.first?.profile.id)
        var factories = 0
        let coordinator = HanlinAgentDelegationCoordinator(parent: parent, parentRunID: UUID(), parentProfile: owner) { _ in
            factories += 1; throw HanlinHostError.invalidContext
        }
        do {
            _ = try await coordinator.runTeam(first.requests)
            Issue.record("A dynamic template cannot broaden the owner's disabled tool scope.")
        } catch {
            #expect(error as? HanlinHostError == .denied)
        }
        #expect(factories == 0)
    }

    @Test(.timeLimit(.minutes(1))) @MainActor
    func teamCandidatesCannotBeAdmittedOutsideTheirOriginalDefinition() async throws {
        let parent = try identity(), store = HanlinInMemoryConversationStore(), source = DelegationModelSource()
        var owner = profile("Owner")
        let child = profile("Team-only specialist")
        let member = HanlinAgentTeamMember(title: "Specialist", task: .literal(.string("Allowed team task")),
            agent: .init(agentID: child.id))
        let team = HanlinAgentTeamDefinition(title: "Explicit team", goal: "Scoped assignment", members: [member])
        owner.teams = [team]
        let invocation = try HanlinAgentTeamInvocation(definition: team, parentProfile: owner, availableProfiles: [child],
            availability: { _ in .init(modelFeatures: [.text], declaredCapabilities: []) })
        var factories = 0
        let coordinator = HanlinAgentDelegationCoordinator(parent: parent, parentRunID: UUID(), parentProfile: owner) { request in
            factories += 1
            return self.session(parent: parent, source: source, store: store)
        }
        do {
            _ = try await coordinator.run(.init(profile: child, task: "Unbound ad-hoc assignment"))
            Issue.record("A router candidate does not grant unrelated ad-hoc delegation.")
        } catch {
            #expect(error as? HanlinAgentProfileError == .invalid("This child is not configured and dynamic children are disabled."))
        }
        #expect(factories == 0)
        let bound = invocation.requests.map {
            $0.addingHostContext([.init(role: .user, text: "Original host knowledge")], ancestorAgentIDs: [])
        }
        let values = try await coordinator.runTeam(bound)
        #expect(values.count == 1 && values[0].outcome == .completed)
        #expect(factories == 1)
        let result = try #require(values.first), identity = try #require(result.session), runID = try #require(result.runID)
        let record = try #require(await store.load(identity.conversationID, namespace: parent.context.namespace))
        #expect(record.agentRunLineage?[runID]?.team?.invocationID == invocation.id)
        #expect(record.agentRunLineage?[runID]?.team?.memberID == member.id)
        var changedOwner = owner
        changedOwner.teams[0].goal = "A different definition without changing its claimed revision"
        let stale = HanlinAgentDelegationCoordinator(parent: parent, parentRunID: UUID(), parentProfile: changedOwner) { _ in
            factories += 1; throw HanlinHostError.invalidContext
        }
        do {
            _ = try await stale.runTeam(invocation.requests)
            Issue.record("An unchanged ID/revision cannot reuse a request bound to a different actual profile.")
        } catch { #expect(error as? HanlinHostError == .staleContext) }
        #expect(factories == 1)
    }

    private func retainedTeamFixture(revision: Int? = 1, routing: Bool = false)
        -> (owner: HanlinAgentProfile, original: HanlinAgentProfile,
            current: HanlinAgentProfile, team: HanlinAgentTeamDefinition) {
        var owner = profile("Owner"), original = profile("Retained r1")
        original.instructions = "Exact retained instructions"
        original.model = .init(provider: "fixture", modelID: "retained-model")
        var current = original
        current.revision = 2; current.name = "Current r2"
        current.instructions = "Different current instructions"
        current.model = .init(provider: "fixture", modelID: "current-model")
        let reference = HanlinAgentChildReference(agentID: original.id, revision: revision)
        let member = HanlinAgentTeamMember(title: "Pinned specialist", task: .literal(.string("Run the saved version")),
            agent: routing ? nil : reference,
            routing: routing ? .init(mode: .automatic, candidates: [reference]) : nil)
        let team = HanlinAgentTeamDefinition(title: "Versioned team", goal: "Use the explicit original revision", members: [member])
        owner.teams = [team]
        return (owner, original, current, team)
    }

    @Test(.timeLimit(.minutes(1)), arguments: [false, true]) @MainActor
    func retainedPinnedTeamRunsExactR1AfterCurrentAdvancesToR2(routing: Bool) async throws {
        let value = retainedTeamFixture(routing: routing)
        let history = HanlinAgentProfileHistory(snapshots: [value.original])
        var references: [HanlinAgentChildReference] = []
        var observed: [HanlinAgentProfile] = []
        let invocation = try HanlinAgentTeamInvocation(definition: value.team, parentProfile: value.owner,
            availableProfiles: [value.current], resolveSavedProfile: { reference in
                references.append(reference)
                return try history.profile(revision: #require(reference.revision), current: value.current)
            }, availability: { selected in
                observed.append(selected)
                return .init(modelFeatures: [.text], declaredCapabilities: [])
            })
        #expect(references.count == 1 && references[0].revision == 1)
        #expect(observed == [value.original])
        #expect(invocation.requests.first?.profile == value.original)
        #expect(invocation.routingDecisions.first?.agentRevision == 1)
        #expect(invocation.routingDecisions.first?.model == value.original.model)
        let parent = try identity(), store = HanlinInMemoryConversationStore()
        let source = DelegationModelSource(answer: "Actual retained revision result")
        let coordinator = HanlinAgentDelegationCoordinator(parent: parent, parentRunID: UUID(),
            parentProfile: value.owner) { request in
                #expect(request.profile == value.original)
                do {
                    let reference = try request.configuredSavedReference(owner: value.owner)
                    #expect(reference?.revision == 1)
                } catch {
                    Issue.record(error, "The admitted retained request must preserve its exact saved reference.")
                }
                return self.session(parent: parent, source: source, store: store, modelID: request.profile.model.modelID)
            }
        let results = try await coordinator.runTeam(invocation.requests)
        #expect(results.count == 1 && results[0].outcome == .completed)
        #expect(results[0].profile == value.original)
        #expect(results[0].text == "Actual retained revision result")
        #expect(await source.modelIDs == ["retained-model"])
        let result = try #require(results.first)
        let child = try #require(result.session), run = try #require(result.runID)
        let record = try #require(await store.load(child.conversationID, namespace: parent.context.namespace))
        #expect(record.agentRunLineage?[run]?.team?.invocationID == invocation.id)
        #expect(record.agentRunLineage?[run]?.team?.memberID == value.team.members[0].id)
    }

    @Test @MainActor
    func unversionedAndCurrentPinsNeverInvokeTheHistoricalResolver() throws {
        let revisions: [Int?] = [nil, 2]
        for revision in revisions {
            let value = retainedTeamFixture(revision: revision)
            var resolutions = 0
            let invocation = try HanlinAgentTeamInvocation(definition: value.team, parentProfile: value.owner,
                availableProfiles: [value.current], resolveSavedProfile: { _ in
                    resolutions += 1; return value.original
                }, availability: { _ in .init(modelFeatures: [.text], declaredCapabilities: []) })
            #expect(resolutions == 0)
            #expect(invocation.requests.first?.profile == value.current)
        }
    }

    @Test @MainActor
    func retainedPinsNeedAnOriginalResolverAndAnExistingCurrentIdentity() throws {
        let value = retainedTeamFixture()
        #expect(throws: HanlinAgentProfileError.missingRevision(1)) {
            try HanlinAgentTeamInvocation(definition: value.team, parentProfile: value.owner,
                availableProfiles: [value.current],
                availability: { _ in .init(modelFeatures: [.text], declaredCapabilities: []) })
        }
        var resolutions = 0
        #expect(throws: (any Error).self) {
            try HanlinAgentTeamInvocation(definition: value.team, parentProfile: value.owner,
                availableProfiles: [], resolveSavedProfile: { _ in
                    resolutions += 1; return value.original
                }, availability: { _ in .init(modelFeatures: [.text], declaredCapabilities: []) })
        }
        #expect(resolutions == 0)
        #expect(throws: HanlinAgentProfileError.missingRevision(1)) {
            try HanlinAgentTeamInvocation(definition: value.team, parentProfile: value.owner,
                availableProfiles: [value.current], resolveSavedProfile: { reference in
                    try HanlinAgentProfileHistory().profile(revision: #require(reference.revision), current: value.current)
                }, availability: { _ in .init(modelFeatures: [.text], declaredCapabilities: []) })
        }
    }

    @Test(arguments: [0, 1, 2]) @MainActor
    func retainedResolverCannotSubstituteAnotherIdentityRevisionOrInvalidProfile(mode: Int) throws {
        let value = retainedTeamFixture()
        var result = value.original
        switch mode {
        case 0: result = value.original.duplicated()
        case 1: result = value.current
        default: result.name = ""
        }
        var observations = 0
        #expect(throws: (any Error).self) {
            try HanlinAgentTeamInvocation(definition: value.team, parentProfile: value.owner,
                availableProfiles: [value.current], resolveSavedProfile: { _ in result },
                availability: { _ in
                    observations += 1
                    return .init(modelFeatures: [.text], declaredCapabilities: [])
                })
        }
        #expect(observations == 0)
    }

    @Test @MainActor
    func retainedSelectionStillRequiresLiveAvailabilityAndCannotResolveFutureRevisions() throws {
        let value = retainedTeamFixture()
        #expect(throws: (any Error).self) {
            try HanlinAgentTeamInvocation(definition: value.team, parentProfile: value.owner,
                availableProfiles: [value.current], resolveSavedProfile: { _ in value.original },
                availability: { _ in .init(modelFeatures: [], declaredCapabilities: [],
                    unavailabilityReason: "Original model is now unavailable") })
        }
        let future = retainedTeamFixture(revision: 3)
        var resolutions = 0
        #expect(throws: HanlinAgentProfileError.missingRevision(3)) {
            try HanlinAgentTeamInvocation(definition: future.team, parentProfile: future.owner,
                availableProfiles: [future.current], resolveSavedProfile: { _ in
                    resolutions += 1; return future.original
                }, availability: { _ in .init(modelFeatures: [.text], declaredCapabilities: []) })
        }
        #expect(resolutions == 0)
    }

    @Test @MainActor
    func aTeamPinCannotBecomeAnUnboundAdHocHistoricalReference() throws {
        let value = retainedTeamFixture()
        let unbound = HanlinAgentDelegationRequest(profile: value.original, task: "Unbound")
        #expect(try unbound.configuredSavedReference(owner: value.owner) == nil)
        let invocation = try HanlinAgentTeamInvocation(definition: value.team, parentProfile: value.owner,
            availableProfiles: [value.current], resolveSavedProfile: { _ in value.original },
            availability: { _ in .init(modelFeatures: [.text], declaredCapabilities: []) })
        let bound = try #require(invocation.requests.first)
        #expect(try bound.configuredSavedReference(owner: value.owner)?.revision == 1)
        var changed = value.owner
        changed.teams[0].goal = "Different saved authority"
        #expect(throws: HanlinHostError.staleContext) {
            try bound.configuredSavedReference(owner: changed)
        }
    }


    @Test(.timeLimit(.minutes(1)), arguments: ["direct", "branch", "loop", "reusable"]) @MainActor
    func savedWorkflowOnlyPinsRetainTheOriginalScheduledDelegation(placement: String) async throws {
        let value = retainedTeamFixture()
        var owner = value.owner
        owner.children = []; owner.teams = []; owner.runtime.allowsDynamicChildren = false
        var reference = HanlinAgentChildReference(agentID: value.original.id, revision: 1)
        reference.instructions = "Retained step instructions"; reference.role = "Versioned specialist"
        let agent = HanlinWorkflowStep(id: "retained", kind: .agent, agent: reference,
            value: .literal(.string("Run exact saved task")))
        var definition = HanlinAgentWorkflowDefinition(title: "Original saved workflow", steps: [agent])
        switch placement {
        case "branch":
            definition.steps = [.init(id: "choose", kind: .branch,
                condition: .equals(.literal(.bool(true)), .literal(.bool(true))), steps: [agent])]
        case "loop":
            definition.steps = [.init(id: "repeat", kind: .forEach, variable: "item",
                value: .literal(.array([.string("first"), .string("second")])), steps: [agent])]
        case "reusable":
            let nested = HanlinAgentWorkflowDefinition(title: "Original reusable workflow", steps: [agent])
            definition.steps = [.init(id: "nested", kind: .workflow, workflowID: nested.id)]
            owner.workflows = [nested]
        default: break
        }
        owner.workflows.insert(definition, at: 0)
        let savedOwner = owner
        let parent = try identity(), parentRunID = UUID()
        let store = HanlinInMemoryConversationStore()
        let source = DelegationModelSource(answer: "Actual retained workflow child")
        var completedChildren: [HanlinAgentDelegationResult] = []
        let delegates = HanlinAgentDelegationCoordinator(parent: parent, parentRunID: parentRunID,
            parentProfile: savedOwner) { request in
                let configured = try request.configuredSavedReference(owner: savedOwner)
                #expect(configured == reference)
                #expect(request.profile == value.original)
                #expect(request.task == "Retained step instructions\n\nRun exact saved task")
                return self.session(parent: parent, source: source, store: store,
                    modelID: request.profile.model.modelID)
            }
        let workflows = HanlinAgentWorkflowCoordinator(namespace: parent.context.namespace, store: store,
            admission: { run in #expect(run.profile == savedOwner) }, performer: { invocation in
                let request = try invocation.agentDelegation(profile: value.original)
                    .addingHostContext([], ancestorAgentIDs: [])
                #expect(request.id == invocation.invocationID && request.teamBinding == nil)
                let results = try await delegates.runTeam([request])
                let result = try #require(results.first)
                #expect(results.count == 1 && result.outcome == .completed)
                completedChildren.append(result)
                return .init(output: .string(result.text), receipt: .init(
                    invocationID: invocation.invocationID, sessionID: result.session?.id, runID: result.runID))
            })
        let completed = try await workflows.start(.init(definition: definition, profile: savedOwner,
            parentSession: parent, parentRunID: parentRunID, inputs: .object([:])))
        let count = placement == "loop" ? 2 : 1
        #expect(completed.state == .completed && completedChildren.count == count)
        #expect(await source.modelIDs == Array(repeating: "retained-model", count: count))
        #expect(Set(completedChildren.map(\.delegationID)).count == count)
        for child in completedChildren {
            let identity = try #require(child.session), runID = try #require(child.runID)
            let record = try #require(await store.load(identity.conversationID, namespace: parent.context.namespace))
            #expect(record.agentProfileSnapshots?[runID] == value.original)
            #expect(record.agentRunLineage?[runID]?.parentRunID == parentRunID)
            #expect(completed.checkpoints.values.contains { $0.invocationID == child.delegationID
                && $0.receipt?.sessionID == identity.id && $0.receipt?.runID == runID })
        }
        #expect(value.current.revision == 2 && value.current.model.modelID == "current-model")
    }

    @Test @MainActor
    func workflowOnlyPinCannotAuthorizeAnUnboundGenericDelegation() async throws {
        let value = retainedTeamFixture()
        var owner = value.owner
        owner.children = []; owner.teams = []; owner.runtime.allowsDynamicChildren = false
        owner.workflows = [.init(title: "Saved pin", steps: [.init(id: "child", kind: .agent,
            agent: .init(agentID: value.original.id, revision: 1), value: .literal(.string("Run")))])]
        let request = HanlinAgentDelegationRequest(profile: value.original, task: "Unbound request")
        #expect(try request.configuredSavedReference(owner: owner) == nil)
        var factories = 0
        let coordinator = HanlinAgentDelegationCoordinator(parent: try identity(), parentRunID: UUID(),
            parentProfile: owner) { _ in factories += 1; throw HanlinHostError.invalidContext }
        do {
            _ = try await coordinator.runTeam([request])
            Issue.record("A saved workflow pin cannot authorize an unrelated ad-hoc request.")
        } catch {}
        #expect(factories == 0)
    }

    @Test @MainActor
    func scheduledWorkflowBindingRejectsAnotherRevisionAndChangedOwner() async throws {
        let value = retainedTeamFixture()
        var owner = value.owner; owner.children = []; owner.teams = []
        let definition = HanlinAgentWorkflowDefinition(title: "Exact original", steps: [
            .init(id: "child", kind: .agent, agent: .init(agentID: value.original.id, revision: 1),
                value: .literal(.string("Run")))])
        owner.workflows = [definition]
        let savedOwner = owner, parent = try identity()
        var performed = 0
        let workflow = HanlinAgentWorkflowCoordinator(namespace: parent.context.namespace,
            store: HanlinInMemoryConversationStore(), admission: { _ in }, performer: { invocation in
                performed += 1
                #expect(throws: HanlinHostError.invalidArguments) {
                    try invocation.agentDelegation(profile: value.current)
                }
                let request = try invocation.agentDelegation(profile: value.original)
                var altered = savedOwner; altered.name = "Another same-ID configuration"
                #expect(throws: HanlinHostError.staleContext) {
                    try request.configuredSavedReference(owner: altered)
                }
                #expect(try request.configuredSavedReference(owner: savedOwner)?.revision == 1)
                return .init(output: .null, receipt: .init(invocationID: invocation.invocationID))
            })
        let run = try await workflow.start(.init(definition: definition, profile: savedOwner,
            parentSession: parent, parentRunID: UUID(), inputs: .object([:])))
        #expect(run.state == .completed && performed == 1)
    }

    @Test @MainActor
    func adHocWorkflowCannotInventRetainedSavedReferenceAuthority() async throws {
        let value = retainedTeamFixture()
        var owner = value.owner; owner.children = []; owner.teams = []; owner.workflows = []
        owner.runtime.allowsDynamicChildren = true
        let definition = HanlinAgentWorkflowDefinition(title: "Not in saved profile", steps: [
            .init(id: "child", kind: .agent, agent: .init(agentID: value.original.id, revision: 1),
                value: .literal(.string("Run")))])
        let parent = try identity()
        var rejected = 0
        let workflow = HanlinAgentWorkflowCoordinator(namespace: parent.context.namespace,
            store: HanlinInMemoryConversationStore(), admission: { _ in }, performer: { invocation in
                #expect(throws: HanlinHostError.staleContext) {
                    try invocation.agentDelegation(profile: value.original)
                }
                rejected += 1
                return .init(output: .null, receipt: .init(invocationID: invocation.invocationID))
            })
        let run = try await workflow.start(.init(definition: definition, profile: owner,
            parentSession: parent, parentRunID: UUID(), inputs: .object([:])))
        #expect(run.state == .completed && rejected == 1)
    }

}
