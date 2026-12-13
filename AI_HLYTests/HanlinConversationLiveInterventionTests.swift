// Original owner/Session/store and original HTTP engine coverage for the public
// live-intervention seam. The private gated model follows the existing
// HanlinAppLiveInterventionAttachmentTests fixture; no production engine or
// authority is replaced. No external provider endpoint is called.

import AISDKProvider
import Foundation
import HanlinAgentCore
import HanlinChatCore
import HanlinHostContracts
import HanlinPlatformContracts
import SwiftData
import Testing
@testable import AI_Hanlin

private actor InterventionFrontdoorGate {
    private var entered = false
    private var released = false
    private var waiters: [CheckedContinuation<Void, Never>] = []
    private var observers: [CheckedContinuation<Bool, Never>] = []
    func wait() async {
        entered = true
        for observer in observers { observer.resume(returning: true) }
        observers.removeAll()
        if !released { await withCheckedContinuation { waiters.append($0) } }
    }
    func waitUntilEntered() async -> Bool {
        if entered { return true }
        if released { return false }
        return await withCheckedContinuation { observers.append($0) }
    }
    func release() {
        released = true
        for waiter in waiters { waiter.resume() }
        waiters.removeAll()
        for observer in observers { observer.resume(returning: entered) }
        observers.removeAll()
    }
}

private struct InterventionFrontdoorPrompt: Sendable {
    var userText: [Data] = []
    var systemText: [Data] = []
    init(_ options: LanguageModelV3CallOptions) {
        for message in options.prompt {
            switch message {
            case .system(let text, _): systemText.append(Data(text.utf8))
            case .user(let parts, _):
                for part in parts { if case .text(let value) = part { userText.append(Data(value.text.utf8)) } }
            default: break
            }
        }
    }
}

private actor InterventionFrontdoorModelSource {
    private var gate = InterventionFrontdoorGate()
    private var callsInTurn = 0
    private(set) var prompts: [InterventionFrontdoorPrompt] = []
    private(set) var drains = 0
    func enter(_ options: LanguageModelV3CallOptions) -> (Int, InterventionFrontdoorGate) {
        callsInTurn += 1
        prompts.append(.init(options))
        return (callsInTurn, gate)
    }
    func waitUntilEntered() async -> Bool { await gate.waitUntilEntered() }
    func release() async { await gate.release() }
    func drained() { drains += 1 }
    func nextTurn() throws {
        guard callsInTurn == 2 else { throw HanlinHostError.invalidArguments }
        callsInTurn = 0; gate = InterventionFrontdoorGate()
    }
}

/// Uses the existing unknown-tool repair step to reach a second original model
/// boundary. No Host tool is advertised, dispatched or replaced by this fixture.
private struct InterventionFrontdoorModel: LanguageModelV3 {
    let provider = "original-app-attachment-fixture"
    let modelId = "original-live-attachment"
    let source: InterventionFrontdoorModelSource
    func doGenerate(options: LanguageModelV3CallOptions) async throws -> LanguageModelV3GenerateResult {
        throw HanlinHostError.unsupportedProviderCapability
    }
    func doStream(options: LanguageModelV3CallOptions) async throws -> LanguageModelV3StreamResult {
        let (call, gate) = await source.enter(options)
        if call == 1 { await gate.wait() }
        try Task.checkCancellation()
        if options.abortSignal?() == true { throw CancellationError() }
        return .init(stream: AsyncThrowingStream { continuation in
            if call == 1 {
                continuation.yield(.toolCall(.init(toolCallId: "unavailable-original-attachment-tool",
                    toolName: "not_in_the_original_host_catalog", input: "{}")))
            } else {
                continuation.yield(.textStart(id: "answer", providerMetadata: nil))
                continuation.yield(.textDelta(id: "answer", delta: "Original attachment response", providerMetadata: nil))
                continuation.yield(.textEnd(id: "answer", providerMetadata: nil))
            }
            continuation.yield(.finish(finishReason: .init(unified: call == 1 ? .toolCalls : .stop),
                usage: .init(), providerMetadata: nil))
            continuation.finish()
        })
    }
}

private enum InterventionFrontdoorCompletion: Equatable, Sendable {
    case completed
    case failed(HanlinHostError?)
}

@MainActor
private final class InterventionFrontdoorAppFixture {
    let container: ModelContainer
    let conversation: ChatRecords
    let conversationID: UUID
    let owner: HanlinAppAgentSessionOwner
    let configuration: HanlinChatModelConfiguration
    let profile: HanlinAgentProfile
    let parentSource = InterventionFrontdoorModelSource()
    var request: HanlinAppAgentSessionOwner.Request
    var access: HanlinAppAgentSessionOwner.DataAccess
    var context: ModelContext { container.mainContext }
    var parentCollector: Task<InterventionFrontdoorCompletion, Never>?
    var childCollectors: [Task<InterventionFrontdoorCompletion, Never>] = []
    var childSources: [InterventionFrontdoorModelSource] = []
    var handles: [String] = []
    var engineConstructions = 0
    var emergencyCleanupFired = false

    init() throws {
        let container = try ModelContainer(for: ChatRecords.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let row = ChatRecords(name: "Original live attachment admission", type: "chat")
        let responseID = UUID()
        container.mainContext.insert(row)
        container.mainContext.insert(ChatMessages(id: responseID, role: "assistant", text: "", record: row))
        try container.mainContext.save()
        let conversationID = try #require(row.id), owner = HanlinAppAgentSessionOwner()
        let request = HanlinAppAgentSessionOwner.Request(conversation: row, conversationID: conversationID,
            sceneID: UUID(), rowID: responseID, uiRunID: UUID(), temporary: false, interaction: nil)
        let access = try owner.prepareDataAccess(request: request, modelContext: container.mainContext)
        self.container = container; conversation = row; self.conversationID = conversationID
        self.owner = owner; self.request = request; self.access = access
        configuration = .init(modelID: "original-live-attachment", company: "fixture",
            endpoint: URL(filePath: "/fixture"), apiKey: "")
        profile = .init(name: "Frozen original attachment profile",
            model: .init(provider: "fixture", modelID: "original-live-attachment"), defaultToolExposure: .direct)
    }

    func register(_ bytes: Data) async throws -> AuthorizedAttachmentRegistry.Metadata {
        let metadata = try await owner.registerAttachmentData(bytes, mediaType: "text/plain",
            access: access, uiRunID: request.uiRunID)
        handles.append(metadata.handle)
        return metadata
    }

    func engine(_ source: InterventionFrontdoorModelSource) -> HanlinAISDKAgentEngine {
        .init(configuration: configuration, model: .v3(InterventionFrontdoorModel(source: source)),
            descriptor: .init(kind: .openAICompatible, modelID: configuration.modelID, baseURL: URL(filePath: "/fixture")),
            providerDrain: { await source.drained() })
    }

    func startRoot() async throws -> HanlinAgentSession {
        let owner = owner, uiRunID = request.uiRunID
        let responses = try context.fetch(FetchDescriptor<ChatMessages>()).filter { $0.id == request.rowID }
        let response = try #require(responses.first)
        #expect(responses.count == 1 && response.record === conversation)
        let stream = try await owner.stream(request: request, modelContext: context, configuration: configuration,
            engineFactory: { self.engineConstructions += 1; return self.engine(self.parentSource) }, toolAdapter: nil,
            messages: [.init(role: .user, text: "Original user request")], systemPrompt: nil,
            dataAccess: access, agentProfile: profile)
        let session = try #require(owner.session)
        parentCollector = Task { @MainActor in
            do {
                for try await event in stream { try owner.receive(event, uiRunID: uiRunID) }
                try owner.producerStreamDrained(uiRunID: uiRunID)
                return .completed
            } catch { return .failed(error as? HanlinHostError) }
        }
        #expect(await parentSource.waitUntilEntered())
        return session
    }

    func makeChild(parent: HanlinAgentSession) async throws -> (HanlinAgentSession, InterventionFrontdoorModelSource) {
        let source = InterventionFrontdoorModelSource()
        let child = try await owner.makeDelegatedSession(parent: parent, request: request, modelContext: context,
            access: access, engine: engine(source), childConversationID: UUID(), adapter: nil)
        childSources.append(source)
        return (child, source)
    }

    func startChild(_ child: HanlinAgentSession, source: InterventionFrontdoorModelSource) async throws
        -> Task<InterventionFrontdoorCompletion, Never> {
        let stream = try await child.stream(messages: [.init(role: .user, text: "Original delegated request")],
            modelReference: profile.model, agentProfile: profile)
        let collector = Task { @MainActor in
            do { for try await _ in stream {}; return InterventionFrontdoorCompletion.completed }
            catch { return .failed(error as? HanlinHostError) }
        }
        childCollectors.append(collector)
        #expect(await source.waitUntilEntered())
        return collector
    }

    func instruction(for session: HanlinAgentSession, reference: HanlinAttachmentReference,
                     sequence: UInt64 = 0) throws -> HanlinAgentInterventionRequest {
        .init(scope: .init(session: session.identity, runID: try #require(session.currentRunID)),
            expectedSequence: sequence, instruction: "Use the original attached user data", attachments: [reference])
    }

    func completeRoot() async throws {
        await parentSource.release()
        #expect(await (try #require(parentCollector)).value == .completed)
    }

    func prepareNextRequest() async throws {
        let previous = request, responseID = UUID()
        let next = HanlinAppAgentSessionOwner.Request(conversation: conversation, conversationID: conversationID,
            sceneID: previous.sceneID, rowID: responseID, uiRunID: UUID(), temporary: false, interaction: nil)
        let admission = try owner.beginRequestAdmission(replacing: previous, request: next, modelContext: context)
        try await owner.drainRequestAdmission(admission)
        context.insert(ChatMessages(id: responseID, role: "assistant", text: "", record: conversation))
        try context.save()
        let nextAccess = try owner.prepareDataAccess(request: next, modelContext: context)
        try await parentSource.nextTurn()
        request = next; access = nextAccess
    }

    func releaseAll() async {
        await parentSource.release()
        for source in childSources { await source.release() }
    }

    func cleanup() async {
        await releaseAll()
        owner.cancel()
        _ = await parentCollector?.value
        for collector in childCollectors { _ = await collector.value }
        do { try await owner.invalidateAndDrain() }
        catch { Issue.record("Original attachment fixture failed its real drain: \(error)") }
        for handle in handles { await AuthorizedAttachmentRegistry.shared.revoke(handle: handle) }
    }
}


@MainActor
@Suite("Original live-intervention frontdoor", .serialized)
struct HanlinConversationLiveInterventionTests {
    private func withOwner(_ body: @MainActor (InterventionFrontdoorAppFixture) async throws -> Void) async throws {
        let fixture = try InterventionFrontdoorAppFixture()
        let emergency = Task { @MainActor in
            do {
                try await Task.sleep(for: .seconds(45)); try Task.checkCancellation()
                fixture.emergencyCleanupFired = true
                await fixture.releaseAll()
            } catch { }
        }
        var failure: (any Error)?
        do { try await body(fixture) } catch { failure = error }
        await fixture.cleanup(); emergency.cancel()
        await emergency.value
        #expect(!fixture.emergencyCleanupFired, "The original producer did not drain within the fixture bound")
        if let failure { throw failure }
    }

    @Test(.timeLimit(.minutes(1)), arguments: [false, true])
    func originalRootAndRegisteredChildReceiveTheUnmodifiedRequest(childTarget: Bool) async throws {
        try await withOwner { f in
            let attached = Data("Original attached user bytes עברית 🙂".utf8)
            let metadata = try await f.register(attached)
            let root = try await f.startRoot()
            let target: HanlinAgentSession, source: InterventionFrontdoorModelSource
            let childCollector: Task<InterventionFrontdoorCompletion, Never>?
            if childTarget {
                (target, source) = try await f.makeChild(parent: root)
                childCollector = try await f.startChild(target, source: source)
            } else { target = root; source = f.parentSource; childCollector = nil }
            let scope = try f.owner.interventionScope(target: childTarget ? target.identity : nil,
                request: f.request, modelContext: f.context)
            #expect(scope.session == target.identity && scope.runID == target.currentRunID)
            let reference = try await f.owner.attachmentReference(handle: metadata.handle, identity: target.identity)
            let instruction = "Keep the exact user instruction e\u{301} עברית 🙂"
            let request = HanlinAgentInterventionRequest(scope: scope, expectedSequence: 0,
                instruction: instruction, attachments: [reference])
            let receipt = try await f.owner.submitIntervention(request, request: f.request, modelContext: f.context)
            #expect(receipt.status == .accepted && receipt.sequence == 2 && receipt.appliedStep == nil)
            #expect(try receipt.request.canonicalPayloadData() == request.canonicalPayloadData())
            let before = try await f.owner.interventionEvents(in: scope, request: f.request, modelContext: f.context)
            #expect(before.map(\.status) == [.queued, .accepted])
            #expect(before == (try await target.interventionEvents(runID: scope.runID)))
            await source.release()
            if let childCollector { #expect(await childCollector.value == .completed) }
            else { #expect(await (try #require(f.parentCollector)).value == .completed) }
            let prompts = await source.prompts
            #expect(prompts.count == 2)
            #expect(!prompts[0].userText.contains(Data(instruction.utf8)))
            #expect(prompts[1].userText.filter { $0 == Data(instruction.utf8) }.count == 1)
            #expect(prompts[1].userText.filter { $0 == attached }.count == 1)
            #expect(prompts.allSatisfy { !$0.systemText.contains(Data(instruction.utf8)) && !$0.systemText.contains(attached) })
            let after = try await f.owner.interventionEvents(in: scope, request: f.request, modelContext: f.context)
            #expect(after.map(\.sequence) == [1, 2, 3])
            #expect(after.map(\.status) == [.queued, .accepted, .applied])
            #expect(after.last?.appliedStep == 1 && after.last?.request.scope.session == target.identity)
            if childTarget { try await f.completeRoot() }
            #expect(await source.drains == 1 && f.engineConstructions == 1)
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func originalUUIDPayloadAndSequenceRulesRemainUnchanged() async throws {
        try await withOwner { f in
            let root = try await f.startRoot()
            let scope = try f.owner.interventionScope(request: f.request, modelContext: f.context)
            let request = HanlinAgentInterventionRequest(scope: scope, expectedSequence: 0, instruction: "é")
            let accepted = try await f.owner.submitIntervention(request, request: f.request, modelContext: f.context)
            #expect(try await f.owner.submitIntervention(request, request: f.request, modelContext: f.context) == accepted)
            let differentBytes = HanlinAgentInterventionRequest(id: request.id, scope: scope,
                expectedSequence: 0, instruction: "e\u{301}")
            #expect(request.instruction == differentBytes.instruction)
            #expect(try request.canonicalPayloadData() != differentBytes.canonicalPayloadData())
            await #expect(throws: HanlinHostError.idempotencyConflict) {
                try await f.owner.submitIntervention(differentBytes, request: f.request, modelContext: f.context)
            }
            await #expect(throws: HanlinHostError.storeConflict) {
                try await f.owner.submitIntervention(.init(scope: scope, expectedSequence: 0, instruction: "Stale sequence"),
                    request: f.request, modelContext: f.context)
            }
            // The original SDK rejects a foreign active run as cancelled before its stale-context guard.
            await #expect(throws: HanlinHostError.cancelled) {
                try await f.owner.submitIntervention(.init(scope: .init(session: root.identity, runID: UUID()),
                    expectedSequence: 0, instruction: "Foreign run"), request: f.request, modelContext: f.context)
            }
            #expect(try await f.owner.interventionEvents(in: scope, request: f.request,
                modelContext: f.context).map(\.status) == [.queued, .accepted])
            try await f.completeRoot()
            let applied = try await f.owner.submitIntervention(request, request: f.request, modelContext: f.context)
            #expect(applied.status == .applied && applied.sequence == 3 && applied.appliedStep == 1)
            #expect(try applied.request.canonicalPayloadData() == request.canonicalPayloadData())
            #expect(try await f.owner.interventionEvents(in: scope, request: f.request, modelContext: f.context).count == 3)
            #expect(throws: HanlinHostError.staleContext) {
                try f.owner.interventionScope(request: f.request, modelContext: f.context)
            }
            #expect(await f.parentSource.prompts.count == 2 && f.engineConstructions == 1)
        }
    }

    @Test(.timeLimit(.minutes(1)), arguments: ["context", "record", "conversation", "scene", "row", "uiRun", "temporary"])
    func originalRequestAuthorityIsRequiredAtEveryFrontdoor(field: String) async throws {
        try await withOwner { f in
            let root = try await f.startRoot()
            let scope = try f.owner.interventionScope(request: f.request, modelContext: f.context)
            let foreign = ChatRecords(name: "Same identifier, different original object", type: "chat")
            foreign.id = f.conversationID
            let request = HanlinAppAgentSessionOwner.Request(
                conversation: field == "record" ? foreign : f.conversation,
                conversationID: field == "conversation" ? UUID() : f.conversationID,
                sceneID: field == "scene" ? UUID() : f.request.sceneID,
                rowID: field == "row" ? UUID() : f.request.rowID,
                uiRunID: field == "uiRun" ? UUID() : f.request.uiRunID,
                temporary: field == "temporary", interaction: nil)
            let context = field == "context" ? ModelContext(f.container) : f.context
            #expect(throws: HanlinHostError.staleContext) {
                try f.owner.interventionScope(request: request, modelContext: context)
            }
            await #expect(throws: HanlinHostError.staleContext) {
                try await f.owner.submitIntervention(.init(scope: scope, expectedSequence: 0,
                    instruction: "This mismatched original request must not be queued"), request: request, modelContext: context)
            }
            await #expect(throws: HanlinHostError.staleContext) {
                try await f.owner.interventionEvents(in: scope, request: request, modelContext: context)
            }
            #expect(try await root.interventionEvents(runID: scope.runID).isEmpty)
            #expect(root.isRunning && f.engineConstructions == 1)
            try await f.completeRoot()
        }
    }

    @Test(.timeLimit(.minutes(1)), arguments: ["session", "conversation", "namespace", "scene", "generation"])
    func serializedScopeCannotSelectAnUnregisteredIdentity(field: String) async throws {
        try await withOwner { f in
            let root = try await f.startRoot(), original = root.identity
            let namespace = field == "namespace"
                ? try HanlinConversationNamespace(app: "foreign", account: original.context.namespace.account,
                    workspace: original.context.namespace.workspace, space: original.context.namespace.space)
                : original.context.namespace
            let context = HanlinHostContext(namespace: namespace,
                sceneID: field == "scene" ? UUID() : original.context.sceneID,
                generation: field == "generation" ? UUID() : original.context.generation,
                objectReference: original.context.objectReference, selectionReferences: original.context.selectionReferences,
                sourceRevision: original.context.sourceRevision, localeIdentifier: original.context.localeIdentifier)
            let foreign = HanlinHostSession(id: field == "session" ? UUID() : original.id,
                conversationID: field == "conversation" ? UUID() : original.conversationID, context: context)
            let scope = HanlinAgentInterventionScope(session: foreign, runID: try #require(root.currentRunID))
            #expect(throws: HanlinHostError.staleContext) {
                try f.owner.interventionScope(target: foreign, request: f.request, modelContext: f.context)
            }
            await #expect(throws: HanlinHostError.staleContext) {
                try await f.owner.submitIntervention(.init(scope: scope, expectedSequence: 0, instruction: "Foreign target"),
                    request: f.request, modelContext: f.context)
            }
            await #expect(throws: HanlinHostError.staleContext) {
                try await f.owner.interventionEvents(in: scope, request: f.request, modelContext: f.context)
            }
            #expect(try await root.interventionEvents(runID: scope.runID).isEmpty)
            try await f.completeRoot()
        }
    }

    @Test(.timeLimit(.minutes(1)), arguments: [false, true])
    func parentRevocationClosesItsRegisteredChildFrontdoor(replaceRequest: Bool) async throws {
        try await withOwner { f in
            let root = try await f.startRoot()
            let (child, source) = try await f.makeChild(parent: root)
            _ = try await f.startChild(child, source: source)
            let scope = try f.owner.interventionScope(target: child.identity, request: f.request, modelContext: f.context)
            let request = HanlinAgentInterventionRequest(scope: scope, expectedSequence: 0, instruction: "Queued before revoke")
            #expect(try await f.owner.submitIntervention(request, request: f.request, modelContext: f.context).status == .accepted)
            var admission: HanlinAppAgentSessionOwner.RequestAdmission?
            if replaceRequest {
                let next = HanlinAppAgentSessionOwner.Request(conversation: f.conversation, conversationID: f.conversationID,
                    sceneID: f.request.sceneID, rowID: UUID(), uiRunID: UUID(), temporary: false, interaction: nil)
                admission = try f.owner.beginRequestAdmission(replacing: f.request, request: next, modelContext: f.context)
            } else { f.owner.cancel() }
            #expect(throws: HanlinHostError.staleContext) {
                try f.owner.interventionScope(target: child.identity, request: f.request, modelContext: f.context)
            }
            await #expect(throws: HanlinHostError.staleContext) {
                try await f.owner.submitIntervention(request, request: f.request, modelContext: f.context)
            }
            await #expect(throws: HanlinHostError.staleContext) {
                try await f.owner.interventionEvents(in: scope, request: f.request, modelContext: f.context)
            }
            await f.releaseAll()
            if let admission { try await f.owner.drainRequestAdmission(admission) }
            #expect(await source.prompts.count == 1 && f.engineConstructions == 1)
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func newAdmissionCannotAdoptThePreviousOwnerRequest() async throws {
        try await withOwner { f in
            let root = try await f.startRoot(), oldRequest = f.request
            let oldScope = try f.owner.interventionScope(request: oldRequest, modelContext: f.context)
            let instruction = HanlinAgentInterventionRequest(scope: oldScope, expectedSequence: 0, instruction: "First run only")
            _ = try await f.owner.submitIntervention(instruction, request: oldRequest, modelContext: f.context)
            try await f.completeRoot()
            try await f.prepareNextRequest()
            let current = try await f.startRoot()
            #expect(current === root)
            let newScope = try f.owner.interventionScope(request: f.request, modelContext: f.context)
            #expect(newScope.runID != oldScope.runID)
            await #expect(throws: HanlinHostError.staleContext) {
                try await f.owner.submitIntervention(instruction, request: oldRequest, modelContext: f.context)
            }
            await #expect(throws: HanlinHostError.staleContext) {
                try await f.owner.interventionEvents(in: oldScope, request: oldRequest, modelContext: f.context)
            }
            // The currently admitted owner may read an exact old receipt; the
            // original SDK must not apply its UUID to the new producer.
            #expect(try await f.owner.submitIntervention(instruction, request: f.request, modelContext: f.context).status == .applied)
            #expect(try await f.owner.interventionEvents(in: newScope, request: f.request, modelContext: f.context).isEmpty)
            try await f.completeRoot()
            let prompts = await f.parentSource.prompts
            #expect(prompts.count == 4)
            #expect(try await f.owner.interventionEvents(in: newScope, request: f.request, modelContext: f.context).isEmpty)
            #expect(f.engineConstructions == 1)
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func cancelledReceiptCallerDoesNotWithdrawAnAcceptedInstruction() async throws {
        try await withOwner { f in
            let root = try await f.startRoot()
            let scope = try f.owner.interventionScope(request: f.request, modelContext: f.context)
            let request = HanlinAgentInterventionRequest(scope: scope, expectedSequence: 0, instruction: "Retain accepted instruction")
            _ = try await f.owner.submitIntervention(request, request: f.request, modelContext: f.context)
            // Cancellation is deliberately before this retry enters. This case
            // does not claim a controlled mid-save suspension in the SDK store.
            let caller = Task { @MainActor in
                try await f.owner.submitIntervention(request, request: f.request, modelContext: f.context)
            }
            caller.cancel()
            switch await caller.result {
            case .success: Issue.record("A cancelled receipt caller entered the original frontdoor")
            case .failure(let error): #expect(error is CancellationError)
            }
            #expect(root.isRunning)
            #expect(try await f.owner.interventionEvents(in: scope, request: f.request, modelContext: f.context).map(\.status) == [.queued, .accepted])
            try await f.completeRoot()
            #expect(try await f.owner.interventionEvents(in: scope, request: f.request, modelContext: f.context).map(\.status) == [.queued, .accepted, .applied])
        }
    }

    private func withHTTP(_ body: @MainActor (InterventionFrontdoorHTTPFixture) async throws -> Void) async throws {
        let f = try InterventionFrontdoorHTTPFixture()
        let emergency = Task { @MainActor in
            do {
                try await Task.sleep(for: .seconds(45)); try Task.checkCancellation()
                f.emergencyCleanupFired = true
                for controller in f.controllers { controller.stop() }
            } catch { }
        }
        var failure: (any Error)?
        do { try await body(f) } catch { failure = error }
        do { try await f.close() } catch { if failure == nil { failure = error } }
        emergency.cancel()
        await emergency.value
        #expect(!f.emergencyCleanupFired)
        if let failure { throw failure }
    }

    @Test(.timeLimit(.minutes(1)))
    func publicControllerAdmitsTheOriginalInstructionIntoTheNextHTTPBody() async throws {
        try await withHTTP { f in
            let (owner, controller) = try f.create(agent: true)
            #expect(throws: HanlinHostError.staleContext) { try controller.interventionScope() }
            // The fixture's unknown-tool repair requires the original tool adapter to reach step two.
            let stream = try controller.send(.init(text: "Original first user question", modelRecordID: f.model.id,
                tools: true, systemMessage: "Original live intervention acceptance", userInitiated: false))
            let consumer = f.collect(stream)
            try await f.waitForFirstRequest()
            let firstBody = try #require(InterventionFrontdoorURLProtocol.snapshot(host: f.host).bodies.first)
            let firstRequest = try #require(try JSONSerialization.jsonObject(with: firstBody) as? [String: Any])
            let advertisedTools = try #require(firstRequest["tools"] as? [[String: Any]])
            #expect(!advertisedTools.isEmpty)
            #expect(advertisedTools.allSatisfy {
                ($0["function"] as? [String: Any])?["name"] as? String != "not_in_the_original_host_catalog"
            })
            let admission = try #require(controller.lastAdmission)
            let beginToken = try #require(controller.lastRequestID)
            #expect(beginToken != admission.uiRunID)
            let scope = try controller.interventionScope()
            let session = try #require(owner.sessionOwner.session)
            #expect(scope.session == session.identity && scope.runID == session.currentRunID)
            let instruction = "Original instruction e\u{301} עברית 🙂"
            let request = HanlinAgentInterventionRequest(scope: scope, expectedSequence: 0, instruction: instruction)
            let receipt = try await controller.submitIntervention(request)
            #expect(receipt.status == .accepted && receipt.appliedStep == nil && receipt.sequence == 2)
            #expect(try receipt.request.canonicalPayloadData() == request.canonicalPayloadData())
            #expect(try await controller.interventionEvents(in: scope).map(\.status) == [.queued, .accepted])
            #expect(InterventionFrontdoorURLProtocol.snapshot(host: f.host).bodies.count == 1)
            #expect(InterventionFrontdoorURLProtocol.releasePaused(host: f.host))
            try await consumer.value
            #expect(controller.state == .completed)
            let bodies = InterventionFrontdoorURLProtocol.snapshot(host: f.host).bodies
            #expect(bodies.count == 2)
            let first = try f.userText(in: try #require(bodies.first))
            let second = try f.userText(in: try #require(bodies.last))
            #expect(!first.contains(Data(instruction.utf8)))
            #expect(second.filter { $0 == Data(instruction.utf8) }.count == 1)
            #expect(controller.messages.contains { $0.role == "assistant" && $0.text == "Original intervention answer" })
            let events = try await controller.interventionEvents(in: scope)
            #expect(events.map(\.sequence) == [1, 2, 3] && events.map(\.status) == [.queued, .accepted, .applied])
            #expect(events.last?.appliedStep == 1)
            let applied = try #require(events.last)
            #expect(try await controller.submitIntervention(request) == applied)
            #expect(InterventionFrontdoorURLProtocol.snapshot(host: f.host).bodies.count == 2)
            try f.verifyNeverInserted(owner)
        }
    }

    @Test(.timeLimit(.minutes(1)), arguments: [false, true])
    func publicControllerAdmitsPersistedAgentAndWorkflowCapabilities(workflow: Bool) async throws {
        try await withHTTP { f in
            let (owner, controller) = try f.create(agent: true)
            let exported = try f.persistCapabilityAgent()
            // Select the original descriptor from a fresh reader of the saved store,
            // rather than supplying a replacement catalog to the controller.
            let descriptor = try f.persistedCapabilityDescriptor(for: exported, workflow: workflow)
            let selection = descriptor.makeAttachment()
            let profileBytes = exported.agentProfileJSON
            var admissions = 0
            let request = HanlinConversationRequest(
                text: "Use the selected saved capability עברית", modelRecordID: f.model.id,
                tools: true, systemMessage: "Original SDK capability admission",
                capabilityAttachments: [selection], userInitiated: false, capabilityRestriction: [selection])
            let consumer = f.collect(try controller.send(request, onAdmission: { _ in admissions += 1 }))
            try await f.waitForFirstRequest()

            let firstBody = try #require(InterventionFrontdoorURLProtocol.snapshot(host: f.host).bodies.first)
            let body = try #require(try JSONSerialization.jsonObject(with: firstBody) as? [String: Any])
            let tools = try #require(body["tools"] as? [[String: Any]])
            #expect(!descriptor.summary.isEmpty)
            #expect(tools.contains {
                let function = $0["function"] as? [String: Any]
                return (function?["description"] as? String)?.contains(descriptor.summary) == true
            }, "The original provider request must advertise this saved export, not only carry its selection label")
            #expect(try f.userText(in: firstBody).contains {
                String(decoding: $0, as: UTF8.self).contains(selection.reference.capabilityID)
            })
            #expect(admissions == 1 && controller.lastAdmission?.conversationID == owner.conversationID)
            #expect(owner.sessionOwner.session != nil)
            let user = try #require(owner.record.messages?.first { $0.role == "user" })
            #expect(try user.decodedCapabilityAttachments() == [selection])
            let storedSelectionBytes = try #require(user.capabilityAttachmentsData)

            #expect(InterventionFrontdoorURLProtocol.releasePaused(host: f.host))
            try await consumer.value
            #expect(controller.state == .completed)
            #expect(InterventionFrontdoorURLProtocol.snapshot(host: f.host).bodies.count == 2)
            #expect(controller.messages.contains {
                $0.role == "assistant" && $0.text == "Original intervention answer"
            })
            #expect(controller.messages.first { $0.role == "user" }?.capabilityAttachments == [selection])
            #expect(user.capabilityAttachmentsData == storedSelectionBytes)
            #expect(exported.agentProfileJSON == profileBytes)
            #expect(controller.lastWorkflowResult == nil && controller.lastTeamResult == nil,
                    "Attaching a capability must not execute it without an original tool call")
            try f.verifyNeverInserted(owner)
        }
    }

    @Test(.timeLimit(.minutes(1)), arguments: [false, true],
          ["stale-attachment", "disabled-attachment", "stale-restriction", "disabled-restriction"])
    func publicControllerRejectsChangedSavedCapabilitiesBeforeRowsOrHTTP(
        workflow: Bool, rejection: String
    ) async throws {
        try await withHTTP { f in
            let (owner, controller) = try f.create(agent: true)
            let exported = try f.persistCapabilityAgent()
            let descriptor = try f.persistedCapabilityDescriptor(for: exported, workflow: workflow)
            let selection = descriptor.makeAttachment()
            var changed = try #require(try exported.agentProfileSnapshot())
            let disabled = rejection.hasPrefix("disabled")
            if disabled {
                if workflow { changed.workflows[0].toolExposure = .disabled }
                else { changed.toolExports[0].exposure = .disabled }
            } else {
                changed.summary = "A saved revision after the SDK selection"
            }
            try exported.setAgentProfile(changed, in: f.context)
            try f.context.save()
            let current = try HanlinComposerCapabilities.catalog(in: f.context)
                .first { $0.id == selection.reference.id }
            if disabled { #expect(current == nil) }
            else {
                #expect(try #require(current).reference.revision != selection.reference.revision)
            }
            let savedChangedProfile = exported.agentProfileJSON
            try #require((owner.record.messages ?? []).isEmpty)
            var admissions = 0
            let restrictionOnly = rejection.hasSuffix("restriction")
            let request = HanlinConversationRequest(
                text: "Reject this obsolete saved selection", modelRecordID: f.model.id,
                tools: true, systemMessage: "Original SDK stale capability rejection",
                capabilityAttachments: restrictionOnly ? [] : [selection], userInitiated: false,
                capabilityRestriction: restrictionOnly ? [selection] : nil)
            let consumer = f.collect(try controller.send(request, onAdmission: { _ in admissions += 1 }))
            let failure: HanlinComposerCapabilityError
            switch await consumer.result {
            case .success:
                Issue.record("An obsolete original capability entered the SDK conversation")
                return
            case .failure(let error):
                failure = try #require(error as? HanlinComposerCapabilityError)
            }
            switch failure {
            case .unavailable:
                #expect(disabled, "A disabled export must be absent from the live catalog")
            case .invalid:
                #expect(!disabled, "A retained export with a changed revision must reject the old snapshot")
            case .toolsUnsupported:
                Issue.record("The fixture supports tools; rejection must identify the changed capability")
            }

            #expect(controller.lastRequestID != nil,
                    "The real SDK begin path must run; it may retain its own request token")
            #expect(admissions == 0 && controller.lastAdmission == nil)
            #expect(!controller.isRunning && owner.sessionOwner.session == nil)
            if case .failed = controller.state { }
            else { Issue.record("The SDK must surface the capability admission error") }
            let transport = InterventionFrontdoorURLProtocol.snapshot(host: f.host)
            #expect(transport.bodies.isEmpty && !transport.paused && transport.stopped == 0)
            #expect((owner.record.messages ?? []).isEmpty && controller.messages.isEmpty,
                    "Reject before creating either a user row or an assistant response")
            #expect(exported.agentProfileJSON == savedChangedProfile)
            try f.verifyNeverInserted(owner)
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func publicStopRevokesTheOriginalScopeAndDrainsThePausedHTTPProducer() async throws {
        try await withHTTP { f in
            let (owner, controller) = try f.create(agent: true)
            let stream = try controller.send(.init(text: "Pause the actual request", modelRecordID: f.model.id,
                tools: false, systemMessage: "Original cancellation acceptance", userInitiated: false))
            let consumer = f.collect(stream)
            try await f.waitForFirstRequest()
            let scope = try controller.interventionScope()
            let request = HanlinAgentInterventionRequest(scope: scope, expectedSequence: 0, instruction: "Do not revive after stop")
            _ = try await controller.submitIntervention(request)
            controller.stop()
            #expect(throws: HanlinHostError.staleContext) { try controller.interventionScope() }
            await #expect(throws: HanlinHostError.staleContext) { try await controller.submitIntervention(request) }
            await #expect(throws: HanlinHostError.staleContext) { try await controller.interventionEvents(in: scope) }
            try await f.application.closeTemporaryConversation(owner.conversationID)
            if case .success = await consumer.result { Issue.record("A stopped original HTTP producer completed") }
            #expect(owner.isClosed && controller.state == .cancelled)
            let snapshot = InterventionFrontdoorURLProtocol.snapshot(host: f.host)
            #expect(snapshot.stopped > 0 && snapshot.bodies.count == 1)
            #expect(!InterventionFrontdoorURLProtocol.releasePaused(host: f.host))
            try f.verifyNeverInserted(owner)
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func plainTextRequestCannotInventACanonicalInterventionRun() async throws {
        try await withHTTP { f in
            let (owner, controller) = try f.create(agent: false)
            let stream = try controller.send(.init(text: "Original plain request", modelRecordID: f.model.id,
                tools: false, systemMessage: "Original plain acceptance", userInitiated: false))
            let consumer = f.collect(stream)
            try await consumer.value
            #expect(controller.state == .completed && owner.sessionOwner.session == nil)
            #expect(throws: HanlinHostError.staleContext) { try controller.interventionScope() }
            #expect(InterventionFrontdoorURLProtocol.snapshot(host: f.host).bodies.count == 1)
            #expect(controller.messages.contains { $0.text == "Original intervention answer" })
            try f.verifyNeverInserted(owner)
        }
    }
}

@MainActor
private final class InterventionFrontdoorHTTPFixture {
    let application: HanlinApplicationContext
    let context: ModelContext
    let model: AllModels
    let provider: APIKeys
    let host = UUID().uuidString.lowercased() + ".live-intervention.invalid"
    private var owners: [HanlinTemporaryConversationOwner] = []
    private var exportedModels: [AllModels] = []
    private var consumers: [Task<Void, Error>] = []
    private var sessions: [HanlinAgentSession] = []
    private(set) var controllers: [HanlinConversationController] = []
    var emergencyCleanupFired = false

    init() throws {
        application = try #require(HanlinApplicationContextRegistry.soleContext())
        context = application.modelContainer.mainContext
        let company = "LIVE_INTERVENTION_TEST_" + UUID().uuidString
        model = AllModels(name: "original-live-intervention-model", displayName: "Original intervention model",
            position: 99_999, company: company, systemProvision: false)
        provider = APIKeys(name: "Original live intervention fixture", company: company,
            key: "fixture-only-never-network", isHidden: false, from: .custom, autoProbeCapabilities: false)
        context.insert(model); context.insert(provider)
        try context.save()
        try #require(provider.resolvedKey == "fixture-only-never-network")
        try #require(!model.systemProvision && !model.isDeleted && model.modelContext === context)
    }

    func create(agent: Bool) throws -> (HanlinTemporaryConversationOwner, HanlinConversationController) {
        model.supportsToolUse = agent
        try #require(model.agentCapabilities.supportsNativeToolCalling == agent)
        provider.requestURL = "https://" + host + "/v1/chat/completions"
        try context.save()
        InterventionFrontdoorURLProtocol.configure(host: host, agent: agent)
        let id = try application.createTemporaryConversation(title: "Original live intervention", modelID: model.id)
        let owner = try application.temporaryConversationOwner(id)
        owners.append(owner)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [InterventionFrontdoorURLProtocol.self]
        let controller = try HanlinConversationController(application: application, conversationID: id,
            temporaryOwner: owner, chatEngineFactory: { HanlinChatEngine(sessionConfiguration: configuration) })
        controllers.append(controller)
        return (owner, controller)
    }

    func persistCapabilityAgent() throws -> AllModels {
        let marker = UUID().uuidString
        let profile = HanlinAgentProfile(name: "Saved SDK capability " + marker,
            model: .init(provider: try #require(model.company), modelID: try #require(model.name)),
            toolExports: [.init(id: "sdk-review", title: "Saved agent review",
                summary: "Original saved agent export " + marker, exposure: .deferred)],
            workflows: [.init(title: "Saved workflow review",
                summary: "Original saved workflow export " + marker, toolExposure: .deferred)])
        let row = AllModels(id: profile.id,
            name: "original-live-intervention-model_agent_" + profile.id.uuidString,
            displayName: profile.name, identity: "agent", position: 99_998, company: model.company,
            systemProvision: false)
        try row.setAgentProfile(profile, in: context)
        context.insert(row)
        exportedModels.append(row)
        try context.save()
        return row
    }

    func persistedCapabilityDescriptor(for row: AllModels, workflow: Bool) throws
        -> HanlinComposerCapabilityDescriptor {
        let reader = ModelContext(application.modelContainer)
        reader.autosaveEnabled = false
        let id = row.id
        let persisted = try #require(reader.fetch(
            FetchDescriptor<AllModels>(predicate: #Predicate { $0.id == id })).first)
        #expect(persisted.agentProfileJSON == row.agentProfileJSON)
        let profile = try #require(try persisted.agentProfileSnapshot())
        let name = workflow
            ? HanlinAgentWorkflowTools.toolName(profileID: profile.id, workflowID: profile.workflows[0].id)
            : HanlinAgentAssistantToolExports.toolName(profileID: profile.id, actionID: profile.toolExports[0].id)
        let descriptor = try #require(try HanlinComposerCapabilities.catalog(in: reader).first {
            $0.reference.sourceID == HanlinAgentAssistantToolExports.providerID
                && $0.reference.capabilityID == name
        })
        #expect(descriptor.reference.revision == String(profile.revision))
        #expect(!reader.hasChanges, "Discovering saved capabilities must not rewrite the source profile")
        return descriptor
    }

    func collect(_ stream: AsyncThrowingStream<HanlinConversationUpdate, Error>) -> Task<Void, Error> {
        let consumer = Task { @MainActor in for try await _ in stream { } }
        consumers.append(consumer)
        return consumer
    }

    func waitForFirstRequest() async throws {
        let deadline = Date().addingTimeInterval(20)
        while InterventionFrontdoorURLProtocol.snapshot(host: host).bodies.isEmpty && Date() < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        try #require(InterventionFrontdoorURLProtocol.snapshot(host: host).bodies.count == 1)
        for controller in controllers {
            if let session = controller.sessionOwner.session { sessions.append(session) }
        }
    }

    func userText(in body: Data) throws -> [Data] {
        let object = try #require(try JSONSerialization.jsonObject(with: body) as? [String: Any])
        let messages = try #require(object["messages"] as? [[String: Any]])
        return messages.filter { $0["role"] as? String == "user" }.flatMap { message -> [Data] in
            if let text = message["content"] as? String { return [Data(text.utf8)] }
            return (message["content"] as? [[String: Any]] ?? []).compactMap { part in
                guard part["type"] as? String == "text", let text = part["text"] as? String else { return nil }
                return Data(text.utf8)
            }
        }
    }

    func verifyNeverInserted(_ owner: HanlinTemporaryConversationOwner) throws {
        let rows = owner.record.messages ?? []
        #expect(owner.record.modelContext == nil && rows.allSatisfy { $0.modelContext == nil })
        #expect(!context.insertedModelsArray.contains { $0 === owner.record })
        model.displayName = "Unrelated original save"
        try context.save()
        let reader = ModelContext(application.modelContainer)
        reader.autosaveEnabled = false
        let id: UUID? = owner.conversationID
        #expect(try reader.fetch(FetchDescriptor<ChatRecords>(predicate: #Predicate { $0.id == id })).isEmpty)
        let rowIDs = Set(rows.map(\.id)), allRows = try reader.fetch(FetchDescriptor<ChatMessages>())
        #expect(!allRows.contains { $0.record?.id == id || rowIDs.contains($0.id) })
        #expect(try application.conversations().allSatisfy { $0.id != owner.conversationID })
    }

    func close() async throws {
        for controller in controllers {
            if let session = controller.sessionOwner.session { sessions.append(session) }
            controller.stop()
        }
        var failure: (any Error)?
        for owner in owners where !owner.isClosed {
            do { try await application.closeTemporaryConversation(owner.conversationID) }
            catch { if failure == nil { failure = error } }
        }
        for consumer in consumers { _ = await consumer.result }
        // The actual temporary owner joins its retained producer, diagnostics
        // and consumer tails. Transport/model teardown is strictly after it.
        guard sessions.allSatisfy({ !$0.isRunning }),
              !InterventionFrontdoorURLProtocol.snapshot(host: host).paused else {
            throw HanlinHostError.unresolvedWrite
        }
        InterventionFrontdoorURLProtocol.remove(host: host)
        for row in exportedModels { context.delete(row) }
        context.delete(model); context.delete(provider)
        try context.save()
        if let failure { throw failure }
    }
}

/// This handler is installed only in the injected original URLSession configuration.
/// It rejects unregistered hosts, so the fixture cannot reach an external provider.
private final class InterventionFrontdoorURLProtocol: URLProtocol, @unchecked Sendable {
    struct Snapshot { let bodies: [Data]; let stopped: Int; let paused: Bool }
    private enum Reply { case originalUnknownTool, originalAnswer }
    private struct Fixture {
        var replies: [Reply]
        var bodies: [Data] = []
        let pauseFirst: Bool
        var paused: InterventionFrontdoorURLProtocol?
        var stopped = 0
    }
    private static let lock = NSLock()
    private nonisolated(unsafe) static var fixtures: [String: Fixture] = [:]
    private var pausedReply: Reply?
    private var stopped = false

    static func configure(host: String, agent: Bool) {
        lock.lock(); defer { lock.unlock() }
        fixtures[host] = Fixture(replies: agent ? [.originalUnknownTool, .originalAnswer] : [.originalAnswer],
            pauseFirst: agent)
    }
    static func snapshot(host: String) -> Snapshot {
        lock.lock(); defer { lock.unlock() }
        return .init(bodies: fixtures[host]?.bodies ?? [], stopped: fixtures[host]?.stopped ?? 0,
            paused: fixtures[host]?.paused != nil)
    }
    static func remove(host: String) {
        lock.lock(); defer { lock.unlock() }
        // All real producers have already joined; removal cannot manufacture EOF.
        fixtures.removeValue(forKey: host)
    }
    static func releasePaused(host: String) -> Bool {
        lock.lock()
        let value = fixtures[host]?.paused
        fixtures[host]?.paused = nil
        let reply = value?.pausedReply
        value?.pausedReply = nil
        lock.unlock()
        guard let value, let reply else { return false }
        value.deliver(reply)
        return true
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        guard let host = request.url?.host else {
            client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL)); return
        }
        let body = Self.bodyData(request)
        Self.lock.lock()
        guard var fixture = Self.fixtures[host], !fixture.replies.isEmpty else {
            Self.lock.unlock()
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse)); return
        }
        let reply = fixture.replies.removeFirst()
        fixture.bodies.append(body)
        let pause = fixture.pauseFirst && fixture.bodies.count == 1
        if pause { fixture.paused = self; pausedReply = reply }
        Self.fixtures[host] = fixture
        Self.lock.unlock()
        if !pause { deliver(reply) }
    }
    override func stopLoading() {
        Self.lock.lock(); defer { Self.lock.unlock() }
        stopped = true; pausedReply = nil
        guard let host = request.url?.host else { return }
        Self.fixtures[host]?.stopped += 1
        if Self.fixtures[host]?.paused === self { Self.fixtures[host]?.paused = nil }
    }
    private func deliver(_ reply: Reply) {
        Self.lock.lock()
        let alreadyStopped = stopped
        Self.lock.unlock()
        guard !alreadyStopped else { return }
        let chunks: [[String: Any]]
        switch reply {
        case .originalUnknownTool:
            chunks = [
                ["choices": [["index": 0, "delta": ["role": "assistant", "tool_calls": [
                    ["index": 0, "id": "original-live-intervention-call", "type": "function",
                     "function": ["name": "not_in_the_original_host_catalog", "arguments": "{}"]]
                ]]]]],
                ["choices": [["index": 0, "delta": [:], "finish_reason": "tool_calls"]]]
            ]
        case .originalAnswer:
            chunks = [["choices": [["index": 0, "delta": ["role": "assistant", "content": "Original intervention answer"],
                "finish_reason": "stop"]]]]
        }
        do {
            let strings = try chunks.map { chunk in
                "data: " + String(decoding: try JSONSerialization.data(withJSONObject: chunk,
                    options: [.sortedKeys]), as: UTF8.self) + "\n\n"
            }
            let bytes = Data((strings.joined() + "data: [DONE]\n\n").utf8)
            let responseURL = try #require(request.url)
            let response = try #require(HTTPURLResponse(url: responseURL, statusCode: 200,
                httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "text/event-stream",
                    "x-request-id": "original-live-intervention-fixture"]))
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: bytes)
            client?.urlProtocolDidFinishLoading(self)
        } catch { client?.urlProtocol(self, didFailWithError: error) }
    }
    private static func bodyData(_ request: URLRequest) -> Data {
        if let body = request.httpBody { return body }
        guard let stream = request.httpBodyStream else { return Data() }
        stream.open(); defer { stream.close() }
        var data = Data(), buffer = [UInt8](repeating: 0, count: 4_096)
        while true {
            let count = stream.read(&buffer, maxLength: buffer.count)
            guard count > 0 else { break }
            data.append(contentsOf: buffer.prefix(count))
        }
        return data
    }
}
