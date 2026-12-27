import AISDKProvider
import Foundation
import HanlinAgentCore
import HanlinChatCore
import HanlinHostContracts
import HanlinPlatformContracts
import SwiftData
import Testing
@testable import AI_Hanlin

@MainActor
private final class DisplayedSourcePreparationGate {
    private var entered = false
    private var released = false
    private var producerEnded = false
    private var enteredWaiters: [CheckedContinuation<Bool, Never>] = []
    private var releaseWaiters: [CheckedContinuation<Void, Never>] = []

    func pause() async {
        entered = true
        finishEnteredWaiters(paused: true)
        if !released {
            await withTaskCancellationHandler {
                await withCheckedContinuation { continuation in
                    if released || Task.isCancelled { continuation.resume() }
                    else { releaseWaiters.append(continuation) }
                }
            } onCancel: {
                Task { @MainActor in self.release() }
            }
        }
    }

    /// A producer that fails before the pause must wake the test, not strand it.
    /// The caller still joins the actual producer task and observes its result.
    func waitUntilPaused() async -> Bool {
        if entered { return true }
        if producerEnded || Task.isCancelled { return false }
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                if entered { continuation.resume(returning: true) }
                else if producerEnded || Task.isCancelled { continuation.resume(returning: false) }
                else { enteredWaiters.append(continuation) }
            }
        } onCancel: {
            Task { @MainActor in
                self.finishEnteredWaiters(paused: false)
                self.release()
            }
        }
    }

    func producerFinished() {
        producerEnded = true
        finishEnteredWaiters(paused: false)
        release()
    }

    private func finishEnteredWaiters(paused: Bool) {
        let waiters = enteredWaiters
        enteredWaiters.removeAll()
        for waiter in waiters { waiter.resume(returning: paused) }
    }

    func release() {
        released = true
        let waiters = releaseWaiters
        releaseWaiters.removeAll()
        for waiter in waiters { waiter.resume() }
    }
}

/// The original Session/engine/store run with deterministic provider output.
/// This model never performs HTTP or native tool execution.
private struct DisplayedSourceTextModel: LanguageModelV3 {
    let provider = "displayed-source-fixture"
    let modelId = "displayed-source-fixture"
    let gate: DisplayedSourcePreparationGate?

    func doGenerate(options: LanguageModelV3CallOptions) async throws -> LanguageModelV3GenerateResult {
        throw HanlinHostError.unsupportedProviderCapability
    }

    func doStream(options: LanguageModelV3CallOptions) async throws -> LanguageModelV3StreamResult {
        if let gate { await gate.pause() }
        return .init(stream: AsyncThrowingStream { continuation in
            continuation.yield(.textStart(id: "answer", providerMetadata: nil))
            continuation.yield(.textDelta(id: "answer", delta: "Original displayed source response", providerMetadata: nil))
            continuation.yield(.textEnd(id: "answer", providerMetadata: nil))
            continuation.yield(.finish(finishReason: .init(unified: .stop), usage: .init(), providerMetadata: nil))
            continuation.finish()
        })
    }
}

/// Uses the already installed application context and its original storage and
/// configuration. A custom configured-factory/native consumer integration case
/// belongs to that host's fixture; these tests never replace the process runtime.
@MainActor
@Suite("Original application displayed source issuance", .serialized)
struct HanlinApplicationDisplayedSourceTests {
    @MainActor private final class Source {
        var current = true
        func validate() throws {
            guard current else { throw HanlinHostError.staleContext }
        }
    }

    @MainActor private final class Observer {
        var invalidated: [HanlinHostSession] = []
    }

    @MainActor private final class Fixture {
        let application: HanlinApplicationContext
        let sourceRecord: ChatRecords
        let targetRecord: ChatRecords
        let source = Source()
        let displayedOwner = HanlinAppAgentSessionOwner()
        let owner = HanlinAppAgentSessionOwner()
        let sourceSceneID = UUID()
        let targetSceneID = UUID()
        var lifetimes: [HanlinConversationLifetime] = []
        var workflowRecords: [ChatRecords] = []
        var providers: [APIKeys] = []
        var models: [AllModels] = []
        var controllers: [HanlinConversationController] = []
        var engineCreations = 0

        var context: ModelContext { application.modelContainer.mainContext }
        var configuration: HanlinChatModelConfiguration {
            .init(modelID: "displayed-source-fixture", endpoint: URL(filePath: "/fixture"), apiKey: "")
        }

        init() throws {
            application = try #require(HanlinApplicationContextRegistry.soleContext())
            sourceRecord = ChatRecords(name: "Displayed source fixture", type: "chat")
            targetRecord = ChatRecords(name: "Different original target fixture", type: "chat")
            context.insert(sourceRecord)
            context.insert(targetRecord)
            try context.save()
            #expect(sourceRecord.id != targetRecord.id && sourceSceneID != targetSceneID)
        }

        func makeLifetime(retain: Bool = true, bind: Bool = true) throws -> HanlinConversationLifetime {
            let source = source
            let lifetime = try HanlinConversationLifetime(context: application,
                conversationID: #require(sourceRecord.id), executionSceneID: sourceSceneID,
                validateSource: { try source.validate() })
            if bind {
                let originalOwner = displayedOwner
                try lifetime.bind(owner: originalOwner, sourceID: sourceSceneID, record: sourceRecord,
                    modelContext: context, sceneID: sourceSceneID, validate: { try source.validate() },
                    retire: { { try await originalOwner.invalidateAndDrain() } })
            }
            if retain { lifetimes.append(lifetime) }
            return lifetime
        }

        func request(_ displayedSource: HanlinWorkspaceLifetimeBinding? = nil) throws -> HanlinAppAgentSessionOwner.Request {
            let response = ChatMessages(id: UUID(), role: "assistant", text: "", record: targetRecord)
            context.insert(response)
            try context.save()
            return .init(conversation: targetRecord, conversationID: try #require(targetRecord.id),
                sceneID: targetSceneID, rowID: response.id, uiRunID: UUID(), temporary: false,
                interaction: nil, displayedSource: displayedSource)
        }

        func replacingSource(of request: HanlinAppAgentSessionOwner.Request,
                             with source: HanlinWorkspaceLifetimeBinding?) -> HanlinAppAgentSessionOwner.Request {
            .init(conversation: request.conversation, conversationID: request.conversationID,
                sceneID: request.sceneID, rowID: request.rowID, uiRunID: request.uiRunID,
                temporary: request.temporary, interaction: request.interaction, displayedSource: source)
        }

        func engine(gate: DisplayedSourcePreparationGate? = nil) -> HanlinAISDKAgentEngine {
            engineCreations += 1
            return .init(configuration: configuration, model: .v3(DisplayedSourceTextModel(gate: gate)),
                descriptor: .init(kind: .openAICompatible, modelID: configuration.modelID,
                                  baseURL: URL(filePath: "/fixture")))
        }

        func run(_ request: HanlinAppAgentSessionOwner.Request) async throws -> HanlinAgentSession {
            let stream = try await owner.stream(request: request, modelContext: context, configuration: configuration,
                engineFactory: { self.engine() }, toolAdapter: nil,
                messages: [.init(role: .user, text: "Keep the original source and target distinct")], systemPrompt: nil)
            let session = try #require(owner.session)
            for try await event in stream { try owner.receive(event, uiRunID: request.uiRunID) }
            try owner.producerStreamDrained(uiRunID: request.uiRunID)
            return session
        }

        func originalHost(for identity: HanlinHostSession) throws -> HanlinAppHostIntegration {
            let store = HanlinAppConversationStore(context: context, conversation: targetRecord,
                namespace: identity.context.namespace, conversationID: try #require(targetRecord.id), temporary: false)
            let owner = owner
            return .init(identity: identity, store: store, isCurrent: { [weak owner] in
                owner?.session?.identity == identity
            })
        }

        /// The original standalone assign workflow needs no provider request.
        /// These are saved fixture records in the already installed application.
        func makeWorkflowController() throws
            -> (controller: HanlinConversationController, command: HanlinAgentWorkflowCommand, profileID: UUID) {
            let identifier = "DISPLAYED_SOURCE_RECEIPTS_" + UUID().uuidString
            let provider = APIKeys(name: "Original source receipt fixture", company: identifier,
                requestURL: "https://displayed-source-receipts.invalid/v1/chat/completions",
                isHidden: false, autoProbeCapabilities: false)
            let baseModel = AllModels(name: "displayed-source-receipt-model", displayName: "Original receipt model",
                position: 0, company: identifier, systemProvision: false)
            let definition = HanlinAgentWorkflowDefinition(title: "Original displayed source receipt workflow",
                steps: [.init(id: "value", kind: .assign, variable: "value", value: .literal(.integer(1)))])
            let profile = HanlinAgentProfile(name: "Original displayed source receipt fixture",
                model: .init(provider: identifier, modelID: "displayed-source-receipt-model"), workflows: [definition])
            let agent = AllModels(id: profile.id,
                name: "displayed-source-receipt-model_agent_" + profile.id.uuidString,
                displayName: profile.name, identity: "agent", position: 1, company: identifier)
            context.insert(provider)
            providers.append(provider)
            context.insert(baseModel)
            models.append(baseModel)
            try agent.setAgentProfile(profile, in: context)
            context.insert(agent)
            models.append(agent)
            try context.save()
            try #require(try agent.agentProfileSnapshot() == profile)
            let id = try application.createAgentConversation(profileID: profile.id,
                title: definition.title, requiresProvider: false)
            workflowRecords.append(try application.record(id))
            let controller = try application.conversationController(id)
            controllers.append(controller)
            let command = HanlinAgentWorkflowCommand(operation: .run, workflowID: definition.id,
                inputs: .object([:]), expectedRevision: definition.revision)
            return (controller, command, profile.id)
        }

        func cleanup() async {
            var drainsSucceeded = true
            for controller in controllers {
                if let token = controller.lastRequestID { controller.stop(ifCurrent: token) }
            }
            do { try await owner.invalidateAndDrain() }
            catch { drainsSucceeded = false; Issue.record("Original target drain failed: \(error)") }
            for lifetime in lifetimes {
                do { try await lifetime.invalidateAndDrain() }
                catch { drainsSucceeded = false; Issue.record("Original displayed source drain failed: \(error)") }
            }
            for controller in controllers {
                do { try await controller.sessionOwner.invalidateAndDrain() }
                catch { drainsSucceeded = false; Issue.record("Original controller drain failed: \(error)") }
            }
            do { try await displayedOwner.invalidateAndDrain() }
            catch { drainsSucceeded = false; Issue.record("Original displayed owner drain failed: \(error)") }
            // Failed original drains retain their actual rows for diagnosis and
            // any still-owned final writer; fixture cleanup must not delete them.
            guard drainsSucceeded else { return }
            for row in workflowRecords { context.delete(row) }
            context.delete(targetRecord)
            context.delete(sourceRecord)
            for model in models { context.delete(model) }
            for provider in providers { context.delete(provider) }
            do { try context.save() }
            catch { Issue.record("Original displayed source fixture cleanup failed: \(error)") }
        }
    }

    private func withFixture(_ operation: (Fixture) async throws -> Void) async throws {
        let fixture = try Fixture()
        do { try await operation(fixture) }
        catch {
            let original = error
            await fixture.cleanup()
            throw original
        }
        await fixture.cleanup()
    }

    @Test(.timeLimit(.minutes(1)))
    func issuedServicesRequireExactSessionAndPreserveOriginalPortsAndObservers() async throws {
        try await withFixture { f in
            let session = try await f.run(f.request())
            let lifetime = try f.makeLifetime()
            let host = try f.originalHost(for: session.identity)
            let observer = Observer()
            let original = HanlinApplicationHostServices(host: host, capabilities: host, interactions: host,
                onHostResult: { _ in }, onHostProgress: { _ in }, onRunCompletion: { _ in },
                onSessionInvalidated: { observer.invalidated.append($0) })
            let issued = original.bindingOriginalDisplayedSource(HanlinWorkspaceLifetimeBinding(lifetime),
                for: session.identity)
            #expect(try original.originalDisplayedLifetime(for: session.identity) == nil)
            #expect(try issued.originalDisplayedLifetime(for: session.identity) === lifetime)
            #expect(lifetime.conversationID != session.identity.conversationID)
            #expect(lifetime.executionSceneID != session.identity.context.sceneID)
            #expect((issued.host as? HanlinAppHostIntegration) === host)
            #expect((issued.capabilities as? HanlinAppHostIntegration) === host)
            #expect((issued.interactions as? HanlinAppHostIntegration) === host)
            #expect(issued.onHostResult != nil && issued.onHostProgress != nil && issued.onRunCompletion != nil)
            issued.onSessionInvalidated?(session.identity)
            #expect(observer.invalidated == [session.identity])

            let identity = session.identity, context = identity.context
            let lookalikes = [
                HanlinHostSession(conversationID: identity.conversationID, context: context),
                HanlinHostSession(id: identity.id, conversationID: UUID(), context: context),
                HanlinHostSession(id: identity.id, conversationID: identity.conversationID,
                    context: .init(namespace: context.namespace, sceneID: context.sceneID, generation: UUID(),
                        objectReference: context.objectReference, selectionReferences: context.selectionReferences,
                        sourceRevision: context.sourceRevision, localeIdentifier: context.localeIdentifier))
            ]
            for lookalike in lookalikes {
                #expect(lookalike != identity)
                #expect(throws: HanlinHostError.staleContext) {
                    _ = try issued.originalDisplayedLifetime(for: lookalike)
                }
            }
            lifetime.invalidate()
            #expect(throws: HanlinHostError.staleContext) {
                _ = try issued.originalDisplayedLifetime(for: session.identity)
            }
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func releasedSourceRemainsSuppliedInRequestScopeAndServices() async throws {
        try await withFixture { f in
            let session = try await f.run(f.request())
            var lifetime: HanlinConversationLifetime? = try f.makeLifetime(retain: false)
            weak var weakLifetime = lifetime
            let captured = HanlinWorkspaceLifetimeBinding(lifetime)
            let request = try f.request(captured)
            let scope = HanlinAppAgentSessionOwner.RequestScope(request)
            let host = try f.originalHost(for: session.identity)
            let original = HanlinApplicationHostServices(host: host)
            let issued = original.bindingOriginalDisplayedSource(captured, for: session.identity)
            lifetime = nil
            #expect(weakLifetime == nil, "Requests and factory provenance must not keep the displayed lifetime alive")
            #expect(throws: HanlinHostError.staleContext) { _ = try request.displayedSource.requireCurrent() }
            #expect(throws: HanlinHostError.staleContext) { try scope.requireDisplayedSource(modelContext: f.context) }
            #expect(throws: HanlinHostError.staleContext) {
                _ = try issued.originalDisplayedLifetime(for: session.identity)
            }
            let omitted = try f.request()
            try HanlinAppAgentSessionOwner.RequestScope(omitted).requireDisplayedSource(modelContext: f.context)
            let legacy = original.bindingOriginalDisplayedSource(omitted.displayedSource, for: session.identity)
            #expect(try legacy.originalDisplayedLifetime(for: session.identity) == nil)
            #expect(!captured.matches(omitted.displayedSource))
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func admissionAndDataAccessKeepOriginDistinctFromTargetAndRejectSubstitution() async throws {
        try await withFixture { f in
            let first = try f.makeLifetime(), replacement = try f.makeLifetime()
            let request = try f.request(HanlinWorkspaceLifetimeBinding(first))
            let admission = try f.owner.beginRequestAdmission(replacing: nil, request: request, modelContext: f.context)
            let access = try f.owner.prepareDataAccess(request: request, modelContext: f.context)
            try f.owner.requireRequestAdmission(admission)
            try f.owner.requireDataAccess(access, request: request, modelContext: f.context)
            #expect(request.conversationID != first.conversationID && request.sceneID != first.executionSceneID)
            #expect(request.conversationID == f.targetRecord.id && request.sceneID == f.targetSceneID)

            for substituted in [HanlinWorkspaceLifetimeBinding(replacement), HanlinWorkspaceLifetimeBinding(nil)] {
                let changed = f.replacingSource(of: request, with: substituted)
                #expect(throws: HanlinHostError.staleContext) {
                    try f.owner.requireDataAccess(access, request: changed, modelContext: f.context)
                }
            }
            // A raw container does not install or replace the application runtime.
            let other = try ModelContainer(for: ChatRecords.self,
                configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
            #expect(throws: HanlinHostError.staleContext) {
                try HanlinAppAgentSessionOwner.RequestScope(request).requireDisplayedSource(modelContext: other.mainContext)
            }
            let unmounted = try f.makeLifetime(bind: false)
            #expect(throws: HanlinHostError.staleContext) {
                _ = try f.owner.prepareDataAccess(request: f.replacingSource(of: request,
                    with: HanlinWorkspaceLifetimeBinding(unmounted)), modelContext: f.context)
            }
            f.source.current = false
            #expect(throws: HanlinHostError.staleContext) { try f.owner.requireRequestAdmission(admission) }
            #expect(throws: HanlinHostError.staleContext) {
                try f.owner.requireDataAccess(access, request: request, modelContext: f.context)
            }
            #expect(f.owner.session == nil && f.targetRecord.agentSDKRecordData == nil)
            f.source.current = true
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func sameTargetReusesOnlyTheSameLiveSourceAndReplaysOnReplacement() async throws {
        try await withFixture { f in
            let firstSource = try f.makeLifetime()
            let first = try await f.run(f.request(HanlinWorkspaceLifetimeBinding(firstSource)))
            let firstRecord = try JSONDecoder().decode(HanlinConversationRecord.self,
                from: #require(f.targetRecord.agentSDKRecordData))
            #expect(!firstRecord.entries.isEmpty)
            let same = try await f.run(f.request(HanlinWorkspaceLifetimeBinding(firstSource)))
            #expect(same === first && f.engineCreations == 1)

            // Both sources name the same real original record/scene/owner. Only
            // the lifetime object differs; target IDs and engine inputs do not.
            let replacement = try f.makeLifetime()
            #expect(replacement.conversationID == firstSource.conversationID
                && replacement.executionSceneID == firstSource.executionSceneID)
            let next = try await f.run(f.request(HanlinWorkspaceLifetimeBinding(replacement)))
            #expect(next !== first && next.identity != first.identity && first.isInvalidated)
            #expect(next.identity.conversationID == first.identity.conversationID)
            #expect(next.identity.context.sceneID == first.identity.context.sceneID && f.engineCreations == 2)
            let replayed = try JSONDecoder().decode(HanlinConversationRecord.self,
                from: #require(f.targetRecord.agentSDKRecordData))
            #expect(replayed.revision > firstRecord.revision && replayed.entries.starts(with: firstRecord.entries))

            let legacy = try await f.run(f.request())
            #expect(legacy !== next && next.isInvalidated && f.engineCreations == 3)
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func sourceRetirementDuringAwaitedEnginePreparationPreventsSessionPublication() async throws {
        try await withFixture { f in
            let lifetime = try f.makeLifetime()
            let request = try f.request(HanlinWorkspaceLifetimeBinding(lifetime))
            let gate = DisplayedSourcePreparationGate()
            let original = Task { @MainActor in
                defer { gate.producerFinished() }
                return try await f.owner.stream(request: request, modelContext: f.context, configuration: f.configuration,
                    engineFactory: { await gate.pause(); return f.engine() }, toolAdapter: nil,
                    messages: [.init(role: .user, text: "Retire the actual source during preparation")], systemPrompt: nil)
            }
            let paused = await gate.waitUntilPaused()
            if Task.isCancelled { original.cancel() }
            if paused { lifetime.invalidate() }
            gate.release()
            let completion = await original.result
            guard paused else {
                _ = try completion.get()
                Issue.record("Original preparation ended before reaching the engine factory pause")
                return
            }
            do {
                _ = try completion.get()
                Issue.record("An expired supplied source was published after the original awaited engine factory")
            } catch { #expect(error as? HanlinHostError == .staleContext) }
            #expect(f.engineCreations == 1 && f.owner.session == nil && f.targetRecord.agentSDKRecordData == nil)
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func delegatedIssuanceKeepsTargetIdentityAndRefusesChangedOrRetiredOrigin() async throws {
        try await withFixture { f in
            let lifetime = try f.makeLifetime(), replacement = try f.makeLifetime()
            let request = try f.request(HanlinWorkspaceLifetimeBinding(lifetime))
            let access = try f.owner.prepareDataAccess(request: request, modelContext: f.context)
            let gate = DisplayedSourcePreparationGate()
            let stream = try await f.owner.stream(request: request, modelContext: f.context, configuration: f.configuration,
                engineFactory: { f.engine(gate: gate) }, toolAdapter: nil,
                messages: [.init(role: .user, text: "Keep the actual parent active for child issuance")],
                systemPrompt: nil, dataAccess: access)
            let consumer = Task { @MainActor in
                defer { gate.producerFinished() }
                for try await event in stream { try f.owner.receive(event, uiRunID: request.uiRunID) }
                try f.owner.producerStreamDrained(uiRunID: request.uiRunID)
            }
            let paused = await gate.waitUntilPaused()
            if Task.isCancelled { consumer.cancel() }
            guard paused else {
                gate.release()
                try await consumer.value
                Issue.record("Original parent stream ended before reaching the provider pause")
                return
            }
            do {
                let parent = try #require(f.owner.session)
                let childID = UUID()
                let child = try await f.owner.makeDelegatedSession(parent: parent, request: request,
                    modelContext: f.context, access: access, engine: nil, childConversationID: childID, adapter: nil)
                #expect(child.identity.conversationID == childID && child.identity.conversationID != lifetime.conversationID)
                #expect(child.identity.context.sceneID == request.sceneID && child.identity.context.sceneID != lifetime.executionSceneID)
                #expect(child.identity.context.namespace == parent.identity.context.namespace)
                let changed = f.replacingSource(of: request, with: HanlinWorkspaceLifetimeBinding(replacement))
                do {
                    _ = try await f.owner.makeDelegatedSession(parent: parent, request: changed,
                        modelContext: f.context, access: access, engine: nil, childConversationID: UUID(), adapter: nil)
                    Issue.record("A different originating lifetime reused the original parent's data access")
                } catch { #expect(error as? HanlinHostError == .staleContext) }
                lifetime.invalidate()
                do {
                    _ = try await f.owner.makeDelegatedSession(parent: parent, request: request,
                        modelContext: f.context, access: access, engine: nil, childConversationID: UUID(), adapter: nil)
                    Issue.record("A retired displayed source admitted a new delegated Session")
                } catch { #expect(error as? HanlinHostError == .staleContext) }
                await child.invalidate()
                gate.release()
                try await consumer.value
                #expect(!parent.isRunning && child.isInvalidated && f.targetRecord.agentSDKRecordData != nil)
            } catch {
                let original = error
                gate.release()
                let completion = await consumer.result
                if case .failure(let failure) = completion {
                    Issue.record("Original parent consumer failed while joining: \(failure)")
                }
                throw original
            }
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func completedControllerKeepsExactOriginForReceiptsAndRejectsReplacementAndRetirement() async throws {
        try await withFixture { f in
            let workflow = try f.makeWorkflowController(), controller = workflow.controller
            let firstLifetime = try f.makeLifetime(), replacement = try f.makeLifetime()

            @MainActor
            func consume(_ stream: AsyncThrowingStream<HanlinConversationUpdate, Error>) async throws
                -> HanlinAgentInterventionScope {
                var actualScope: HanlinAgentInterventionScope?
                var completedWorkflow = false
                for try await value in stream {
                    if case .agentEvent(let event) = value,
                       event.session == controller.sessionOwner.session?.identity {
                        actualScope = .init(session: event.session, runID: event.runID)
                    }
                    if case .workflowResult = value { completedWorkflow = true }
                }
                #expect(completedWorkflow && controller.state == .completed)
                return try #require(actualScope)
            }

            let firstStream = try controller.sendWorkflow(workflow.command, profileID: workflow.profileID,
                userInitiated: false, lifetime: firstLifetime)
            let firstToken = try #require(controller.lastRequestID)
            let firstScope = try await consume(firstStream)
            #expect(firstScope.session.conversationID == controller.conversationID)
            #expect(firstScope.session.conversationID != firstLifetime.conversationID)
            #expect(firstScope.session.context.sceneID != firstLifetime.executionSceneID)
            #expect(controller.lastRequestID == firstToken && !controller.isRunning)
            // This public receipt query reconstructs the original Request after
            // the actual stream's EOF. Its Session/run came from original events.
            _ = try await controller.interventionEvents(in: firstScope)

            let nextStream = try controller.sendWorkflow(workflow.command, profileID: workflow.profileID,
                userInitiated: false, lifetime: replacement)
            let nextToken = try #require(controller.lastRequestID)
            let nextScope = try await consume(nextStream)
            #expect(nextToken != firstToken && nextScope.session != firstScope.session)
            try await firstLifetime.invalidateAndDrain()
            #expect(controller.lastRequestID == nextToken)
            _ = try await controller.interventionEvents(in: nextScope)
            do {
                _ = try await controller.interventionEvents(in: firstScope)
                Issue.record("A replaced originating request retained receipt authority")
            } catch { #expect(error as? HanlinHostError == .staleContext) }

            try await replacement.invalidateAndDrain()
            do {
                _ = try await controller.interventionEvents(in: nextScope)
                Issue.record("A retired supplied source became an omitted post-EOF receipt origin")
            } catch { #expect(error as? HanlinHostError == .staleContext) }
        }
    }
}
