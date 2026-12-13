import AISDKProvider
import Foundation
import HanlinAgentCore
import HanlinChatCore
import HanlinHostContracts
import HanlinPlatformContracts
import SwiftData
import Testing
@testable import AI_Hanlin

private actor LiveAttachmentGate {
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

private struct LiveAttachmentPrompt: Sendable {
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

private actor LiveAttachmentModelSource {
    private var gate = LiveAttachmentGate()
    private var callsInTurn = 0
    private(set) var prompts: [LiveAttachmentPrompt] = []
    private(set) var drains = 0
    func enter(_ options: LanguageModelV3CallOptions) -> (Int, LiveAttachmentGate) {
        callsInTurn += 1
        prompts.append(.init(options))
        return (callsInTurn, gate)
    }
    func waitUntilEntered() async -> Bool { await gate.waitUntilEntered() }
    func release() async { await gate.release() }
    func drained() { drains += 1 }
    func nextTurn() throws {
        guard callsInTurn == 2 else { throw HanlinHostError.invalidArguments }
        callsInTurn = 0; gate = LiveAttachmentGate()
    }
}

/// Uses the existing unknown-tool repair step to reach a second original model
/// boundary. No Host tool is advertised, dispatched or replaced by this fixture.
private struct LiveAttachmentModel: LanguageModelV3 {
    let provider = "original-app-attachment-fixture"
    let modelId = "original-live-attachment"
    let source: LiveAttachmentModelSource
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

private enum LiveAttachmentCompletion: Equatable, Sendable {
    case completed
    case failed(HanlinHostError?)
}

@MainActor
private final class LiveAttachmentAppFixture {
    let container: ModelContainer
    let conversation: ChatRecords
    let conversationID: UUID
    let owner: HanlinAppAgentSessionOwner
    let configuration: HanlinChatModelConfiguration
    let profile: HanlinAgentProfile
    let parentSource = LiveAttachmentModelSource()
    var request: HanlinAppAgentSessionOwner.Request
    var access: HanlinAppAgentSessionOwner.DataAccess
    var context: ModelContext { container.mainContext }
    var parentCollector: Task<LiveAttachmentCompletion, Never>?
    var childCollectors: [Task<LiveAttachmentCompletion, Never>] = []
    var childSources: [LiveAttachmentModelSource] = []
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

    func engine(_ source: LiveAttachmentModelSource) -> HanlinAISDKAgentEngine {
        .init(configuration: configuration, model: .v3(LiveAttachmentModel(source: source)),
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

    func makeChild(parent: HanlinAgentSession) async throws -> (HanlinAgentSession, LiveAttachmentModelSource) {
        let source = LiveAttachmentModelSource()
        let child = try await owner.makeDelegatedSession(parent: parent, request: request, modelContext: context,
            access: access, engine: engine(source), childConversationID: UUID(), adapter: nil)
        childSources.append(source)
        return (child, source)
    }

    func startChild(_ child: HanlinAgentSession, source: LiveAttachmentModelSource) async throws
        -> Task<LiveAttachmentCompletion, Never> {
        let stream = try await child.stream(messages: [.init(role: .user, text: "Original delegated request")],
            modelReference: profile.model, agentProfile: profile)
        let collector = Task { @MainActor in
            do { for try await _ in stream {}; return LiveAttachmentCompletion.completed }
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

@Suite @MainActor
struct HanlinAppLiveInterventionAttachmentTests {
    private func withFixture(_ body: @MainActor (LiveAttachmentAppFixture) async throws -> Void) async throws {
        let fixture = try LiveAttachmentAppFixture()
        let emergency = Task { @MainActor in
            do {
                try await Task.sleep(for: .seconds(45)); try Task.checkCancellation()
                fixture.emergencyCleanupFired = true
                await fixture.releaseAll()
            } catch { /* Ordinary cleanup owns these exact gates. */ }
        }
        var failure: Error?
        do { try await body(fixture) } catch { failure = error }
        await fixture.cleanup(); emergency.cancel()
        #expect(!fixture.emergencyCleanupFired, "An original attachment boundary failed to finish")
        if let failure { throw failure }
    }

    @Test(.timeLimit(.minutes(1)), arguments: [false, true])
    func originalRootAndAdmittedChildUseTheSameAuthorizedBytes(childTarget: Bool) async throws {
        try await withFixture { fixture in
            let bytes = Data("Original user attachment עברית 🙂".utf8), metadata = try await fixture.register(bytes)
            let root = try await fixture.startRoot()
            let target: HanlinAgentSession, source: LiveAttachmentModelSource
            let childCollector: Task<LiveAttachmentCompletion, Never>?
            if childTarget {
                (target, source) = try await fixture.makeChild(parent: root)
                childCollector = try await fixture.startChild(target, source: source)
                #expect(target.identity != root.identity && target.identity.conversationID != root.identity.conversationID)
            } else { target = root; source = fixture.parentSource; childCollector = nil }
            let reference = try await fixture.owner.attachmentReference(handle: metadata.handle, identity: target.identity)
            let instruction = try fixture.instruction(for: target, reference: reference)
            #expect(try await target.submitIntervention(instruction).status == .accepted)
            // The original record remains root-bound. An actual child can read
            // only through its original Owner's live, authorized FileAccess.
            #expect(try await AuthorizedAttachmentRegistry.shared.read(reference, session: root.identity) == bytes)
            if childTarget {
                await #expect(throws: HanlinHostError.staleContext) {
                    try await AuthorizedAttachmentRegistry.shared.read(reference, session: target.identity)
                }
            }
            await source.release()
            if let childCollector { #expect(await childCollector.value == .completed) }
            else { #expect(await (try #require(fixture.parentCollector)).value == .completed) }
            let prompts = await source.prompts
            #expect(prompts.count == 2 && !prompts[0].userText.contains(bytes))
            #expect(prompts[1].userText.filter { $0 == bytes }.count == 1)
            #expect(prompts.allSatisfy { !$0.systemText.contains(bytes) })
            let events = try await target.interventionEvents(runID: instruction.scope.runID)
            #expect(events.map(\.status) == [.queued, .accepted, .applied])
            #expect(events.last?.appliedStep == 1 && events.last?.request.scope.session == target.identity)
            if childTarget { try await fixture.completeRoot() }
            #expect(await source.drains == 1)
        }
    }

    @Test(.timeLimit(.minutes(1)), arguments: ["namespace", "mime", "count", "handle"])
    func typedReferenceCannotRewriteOriginalRegistryMetadata(field: String) async throws {
        try await withFixture { fixture in
            let bytes = Data("Do not admit forged reference bytes".utf8), metadata = try await fixture.register(bytes)
            let root = try await fixture.startRoot()
            let original = try await fixture.owner.attachmentReference(handle: metadata.handle, identity: root.identity)
            let foreignNamespace = try HanlinConversationNamespace(app: "foreign-app", account: original.namespace.account,
                workspace: original.namespace.workspace, space: original.namespace.space)
            let changed = HanlinAttachmentReference(handle: field == "handle" ? UUID() : original.handle,
                namespace: field == "namespace" ? foreignNamespace : original.namespace,
                mediaType: field == "mime" ? "text/html" : original.mediaType,
                byteCount: field == "count" ? original.byteCount + 1 : original.byteCount)
            await #expect(throws: HanlinHostError.staleContext) {
                try await fixture.owner.attachmentFileAccess(reference: changed, identity: root.identity)
            }
            let instruction = try fixture.instruction(for: root, reference: changed)
            if field == "namespace" {
                await #expect(throws: (any Error).self) { try await root.submitIntervention(instruction) }
                #expect(try await root.interventionEvents(runID: instruction.scope.runID).isEmpty)
            } else {
                #expect(try await root.submitIntervention(instruction).status == .rejected)
                #expect(try await root.interventionEvents(runID: instruction.scope.runID).map(\.status) == [.queued, .rejected])
            }
            try await fixture.completeRoot()
            #expect(await fixture.parentSource.prompts.allSatisfy { !$0.userText.contains(bytes) })
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func aSameSessionRegistryReferenceCannotBypassOriginalOwnerRequestAdmission() async throws {
        try await withFixture { fixture in
            let root = try await fixture.startRoot(), bytes = Data("Outside the original UI request".utf8)
            #expect(root.identity.id != fixture.request.uiRunID)
            // This is a real registry reference, not a forged handle. The
            // original generic importer scopes it to Session.id, whereas App
            // input requires the actual Owner-admitted UI request/DataAccess.
            let registry: any HanlinAttachmentStore = AuthorizedAttachmentRegistry.shared
            let reference = try await registry.importData(bytes, mediaType: "text/plain", session: root.identity)
            fixture.handles.append(AuthorizedAttachmentRegistry.handle(for: reference.handle))
            #expect(try await registry.read(reference, session: root.identity) == bytes)
            await #expect(throws: (any Error).self) {
                try await fixture.owner.attachmentFileAccess(reference: reference, identity: root.identity)
            }
            let instruction = try fixture.instruction(for: root, reference: reference)
            let receipt = try await root.submitIntervention(instruction)
            #expect(receipt.status == .rejected && receipt.reason == .rejected(.denied))
            try await fixture.completeRoot()
            #expect(try await root.interventionEvents(runID: instruction.scope.runID).map(\.status) == [.queued, .rejected])
            #expect(await fixture.parentSource.prompts.allSatisfy { !$0.userText.contains(bytes) })
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func childAttachmentAuthorityRequiresItsActualLiveOwnerAndRevokesIndependently() async throws {
        try await withFixture { fixture in
            let bytes = Data("Original parent resource".utf8), metadata = try await fixture.register(bytes)
            let root = try await fixture.startRoot(), (child, source) = try await fixture.makeChild(parent: root)
            await #expect(throws: HanlinHostError.staleContext) {
                try await fixture.owner.attachmentReference(handle: metadata.handle, identity: child.identity)
            }
            let collector = try await fixture.startChild(child, source: source)
            let reference = try await fixture.owner.attachmentReference(handle: metadata.handle, identity: child.identity)
            let access = try await fixture.owner.attachmentFileAccess(reference: reference, identity: child.identity)
            #expect(try await access.read() == bytes)
            let forgedChild = HanlinHostSession(conversationID: child.identity.conversationID, context: child.identity.context)
            await #expect(throws: HanlinHostError.staleContext) {
                try await fixture.owner.attachmentReference(handle: metadata.handle, identity: forgedChild)
            }
            await child.invalidate()
            await #expect(throws: HanlinHostError.staleContext) { try await access.read() }
            await #expect(throws: HanlinHostError.staleContext) {
                try await fixture.owner.attachmentReference(handle: metadata.handle, identity: child.identity)
            }
            await source.release(); _ = await collector.value
            try await child.invalidateAndDrain()
            let parentAccess = try await fixture.owner.attachmentFileAccess(reference: reference, identity: root.identity)
            #expect(try await parentAccess.read() == bytes && root.isRunning)
            try await fixture.completeRoot()
        }
    }

    @Test(.timeLimit(.minutes(1)), arguments: [false, true])
    func originalRequestOrRegistryRevocationPreventsLaterStepInput(registryRevocation: Bool) async throws {
        try await withFixture { fixture in
            let bytes = Data("Revoked before the next original step".utf8), metadata = try await fixture.register(bytes)
            let root = try await fixture.startRoot()
            let reference = try await fixture.owner.attachmentReference(handle: metadata.handle, identity: root.identity)
            let instruction = try fixture.instruction(for: root, reference: reference)
            #expect(try await root.submitIntervention(instruction).status == .accepted)
            if registryRevocation { await AuthorizedAttachmentRegistry.shared.revoke(handle: metadata.handle) }
            else { fixture.owner.finishAttachmentRequest(uiRunID: fixture.request.uiRunID) }
            await #expect(throws: HanlinHostError.staleContext) {
                try await fixture.owner.attachmentFileAccess(reference: reference, identity: root.identity)
            }
            try await fixture.completeRoot()
            let events = try await root.interventionEvents(runID: instruction.scope.runID)
            #expect(events.map(\.status) == [.queued, .accepted, .rejected])
            #expect(events.last?.reason == .rejected(.staleContext))
            #expect(await fixture.parentSource.prompts.allSatisfy { !$0.userText.contains(bytes) })
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func nextOriginalRequestKeepsSessionIdentityButCannotReuseAnOldAttachmentGrant() async throws {
        try await withFixture { fixture in
            let oldBytes = Data("Only the original first request".utf8), first = try await fixture.register(oldBytes)
            let root = try await fixture.startRoot()
            let oldReference = try await fixture.owner.attachmentReference(handle: first.handle, identity: root.identity)
            let oldInstruction = try fixture.instruction(for: root, reference: oldReference)
            #expect(try await root.submitIntervention(oldInstruction).status == .accepted)
            try await fixture.completeRoot()
            let previousAccess = fixture.access
            try await fixture.prepareNextRequest()
            #expect(fixture.access != previousAccess)
            let newBytes = Data("Only the current second request".utf8), second = try await fixture.register(newBytes)
            let current = try await fixture.startRoot()
            #expect(current === root && fixture.engineConstructions == 1)
            await #expect(throws: HanlinHostError.staleContext) {
                try await fixture.owner.attachmentFileAccess(reference: oldReference, identity: current.identity)
            }
            let newReference = try await fixture.owner.attachmentReference(handle: second.handle, identity: current.identity)
            let instruction = try fixture.instruction(for: current, reference: newReference)
            #expect(instruction.scope.runID != oldInstruction.scope.runID)
            #expect(try await current.submitIntervention(instruction).status == .accepted)
            try await fixture.completeRoot()
            let prompts = await fixture.parentSource.prompts
            #expect(prompts.count == 4 && prompts[3].userText.filter { $0 == newBytes }.count == 1)
            #expect(!prompts[3].userText.contains(oldBytes))
            #expect(try await current.interventionEvents(runID: oldInstruction.scope.runID).map(\.status) == [.queued, .accepted, .applied])
            #expect(try await current.interventionEvents(runID: instruction.scope.runID).map(\.status) == [.queued, .accepted, .applied])
            #expect(await fixture.parentSource.drains == 2)
        }
    }
}
