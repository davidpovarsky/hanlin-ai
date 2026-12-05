import AISDKProvider
import Foundation
import HanlinAgentCore
import HanlinChatCore
import HanlinHostContracts
import HanlinPersistenceAdapters
import HanlinPlatformContracts
import HanlinSDKTestFixtures
import Testing

/// Sticky, test-owned suspension. Cleanup releases even a not-yet-entered gate.
private actor InterventionGate {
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

private struct InterventionPrompt: Sendable {
    var userTexts: [Data] = []
    var systemTexts: [Data] = []
    var imageBytes: [Data] = []
    var fileTypes: [String] = []
    var roles: [String] = []
    var externalFiles = 0
    init(_ options: LanguageModelV3CallOptions) {
        for message in options.prompt {
            switch message {
            case .system(let text, _): roles.append("system"); systemTexts.append(Data(text.utf8))
            case .user(let parts, _):
                roles.append("user")
                for part in parts {
                    switch part {
                    case .text(let text): userTexts.append(Data(text.text.utf8))
                    case .file(let file):
                        fileTypes.append(file.mediaType)
                        switch file.data {
                        case .data(let bytes): imageBytes.append(bytes)
                        case .base64(let value):
                            if let data = Data(base64Encoded: value) { imageBytes.append(data) }
                        case .url: externalFiles += 1
                        }
                    }
                }
            case .assistant: roles.append("assistant")
            case .tool: roles.append("tool")
            }
        }
    }
}

private actor InterventionModelProbe {
    private(set) var prompts: [InterventionPrompt] = []
    private(set) var drains = 0
    func enter(_ prompt: InterventionPrompt) -> Int { prompts.append(prompt); return prompts.count }
    func drained() { drains += 1 }
}

private struct InterventionModel: LanguageModelV3 {
    let provider = "intervention-fixture"
    let modelId = "original-live-input"
    let probe: InterventionModelProbe
    let toolSteps: Int
    let terminalGate: InterventionGate
    let failAfterGate: Bool
    func doGenerate(options: LanguageModelV3CallOptions) async throws -> LanguageModelV3GenerateResult {
        throw HanlinHostError.unsupportedProviderCapability
    }
    func doStream(options: LanguageModelV3CallOptions) async throws -> LanguageModelV3StreamResult {
        let index = await probe.enter(.init(options))
        if toolSteps == 0 { await terminalGate.wait() }
        try Task.checkCancellation()
        if options.abortSignal?() == true { throw CancellationError() }
        if failAfterGate { throw HanlinHostError.denied }
        return .init(stream: AsyncThrowingStream { continuation in
            if index <= toolSteps {
                continuation.yield(.toolCall(.init(toolCallId: "intervention/\(index)",
                    toolName: "fixture_read", input: #"{"text":"Original read"}"#)))
                continuation.yield(.finish(finishReason: .init(unified: .toolCalls), usage: .init(), providerMetadata: nil))
            } else {
                continuation.yield(.textStart(id: "response", providerMetadata: nil))
                continuation.yield(.textDelta(id: "response", delta: "Original response", providerMetadata: nil))
                continuation.yield(.textEnd(id: "response", providerMetadata: nil))
                continuation.yield(.finish(finishReason: .init(unified: .stop), usage: .init(), providerMetadata: nil))
            }
            continuation.finish()
        })
    }
}

private actor InterventionHost: HanlinHostIntegration {
    nonisolated let apiVersion = HanlinAPIVersion(major: 1, minor: 0)
    let base: SyntheticFixtureHost
    let firstToolGate: InterventionGate
    private var calls = 0
    init(context: HanlinHostContext, gate: InterventionGate) {
        base = SyntheticFixtureHost(context: context); firstToolGate = gate
    }
    func context(for session: HanlinHostSession) async -> HanlinHostContext { await base.context(for: session) }
    func catalog(for context: HanlinHostContext) async throws -> HanlinHostCatalog { try await base.catalog(for: context) }
    func execute(_ invocation: HanlinHostInvocation,
                 progress: @escaping HanlinHostProgressHandler) async throws -> HanlinHostExecutionResult {
        calls += 1
        if calls == 1 { await firstToolGate.wait() }
        return try await base.execute(invocation, progress: progress)
    }
    func cancel(_ invocation: HanlinToolInvocationID) async { await base.cancel(invocation) }
    func open(_ destination: HanlinHostDestination) async throws -> HanlinHostNavigationResult { try await base.open(destination) }
}

private actor InterventionTestStore: HanlinConversationStore {
    let base = HanlinInMemoryConversationStore()
    let gate = InterventionGate()
    let heldStatus: HanlinInterventionStatus?
    let failStatus: HanlinInterventionStatus?
    let holdAfterCommit: Bool
    private var selected = false
    init(heldStatus: HanlinInterventionStatus? = nil, failStatus: HanlinInterventionStatus? = nil,
         holdAfterCommit: Bool = false) {
        self.heldStatus = heldStatus; self.failStatus = failStatus; self.holdAfterCommit = holdAfterCommit
    }
    func load(_ id: UUID, namespace: HanlinConversationNamespace) async throws -> HanlinConversationRecord? {
        await base.load(id, namespace: namespace)
    }
    func save(_ record: HanlinConversationRecord, replacing revision: UInt64?) async throws {
        let phase: HanlinInterventionStatus?
        if case .agentIntervention(let event) = record.entries.last?.payload { phase = event.status } else { phase = nil }
        let matches = !selected && phase != nil && (phase == heldStatus || phase == failStatus)
        if matches {
            selected = true
            if phase == failStatus { throw HanlinHostError.storeConflict }
            if !holdAfterCommit { await gate.wait() }
        }
        try await base.save(record, replacing: revision)
        if matches && holdAfterCommit { await gate.wait() }
    }
    func delete(_ id: UUID, namespace: HanlinConversationNamespace, replacing revision: UInt64) async throws {
        try await base.delete(id, namespace: namespace, replacing: revision)
    }
}

/// Controlled implementation of the ORIGINAL attachment protocol. It issues
/// actual fixture references for one Session and exposes no URL/file authority.
private actor InterventionAttachments: HanlinAttachmentStore {
    private struct Item: Sendable {
        let reference: HanlinAttachmentReference
        let session: HanlinHostSession
        var data: Data
    }
    private var values: [UUID: Item] = [:]
    private(set) var reads = 0
    let readGate = InterventionGate()
    private var holdNext = false
    private var readActions: [Int: @MainActor @Sendable () async throws -> Void] = [:]
    func holdNextRead() { holdNext = true }
    func onRead(_ index: Int, perform action: @escaping @MainActor @Sendable () async throws -> Void) {
        readActions[index] = action
    }
    func importData(_ data: Data, mediaType: String, session: HanlinHostSession) -> HanlinAttachmentReference {
        let reference = HanlinAttachmentReference(handle: UUID(), namespace: session.context.namespace,
            mediaType: mediaType, byteCount: data.count)
        values[reference.handle] = .init(reference: reference, session: session, data: data)
        return reference
    }
    func read(_ reference: HanlinAttachmentReference, session: HanlinHostSession) async throws -> Data {
        reads += 1
        guard let item = values[reference.handle], item.reference == reference, item.session == session else {
            throw HanlinHostError.staleContext
        }
        if let action = readActions.removeValue(forKey: reads) { try await action() }
        if holdNext { holdNext = false; await readGate.wait() }
        try Task.checkCancellation()
        guard let current = values[reference.handle], current.reference == reference, current.session == session else {
            throw HanlinHostError.staleContext
        }
        return current.data
    }
    func remove(_ reference: HanlinAttachmentReference, session: HanlinHostSession) throws {
        guard values[reference.handle]?.session == session else { throw HanlinHostError.staleContext }
        values.removeValue(forKey: reference.handle)
    }
    func replaceBytes(_ reference: HanlinAttachmentReference, with data: Data) throws {
        guard values[reference.handle] != nil, data.count == reference.byteCount else { throw HanlinHostError.invalidArguments }
        values[reference.handle]?.data = data
    }
}

private enum InterventionCompletion: Equatable, Sendable { case completed, failed(HanlinHostError?) }

@MainActor private final class InterventionSignal {
    private var reached = false
    private var waiter: CheckedContinuation<Void, Never>?
    func signal() { reached = true; waiter?.resume(); waiter = nil }
    func wait() async { if !reached { await withCheckedContinuation { waiter = $0 } } }
}

@MainActor private final class InterventionCallbackProbe {
    var error: HanlinHostError?
    var returned = false
    var externalStopReturned = false
    var escapedStop: Task<HanlinAgentRunCancellation?, Error>?
}

@MainActor private final class InterventionFixture {
    let identity: HanlinHostSession
    let profile: HanlinAgentProfile
    let hostGate = InterventionGate()
    let modelGate = InterventionGate()
    let probe = InterventionModelProbe()
    let store: InterventionTestStore
    let attachments = InterventionAttachments()
    let host: InterventionHost
    let session: HanlinAgentSession
    let toolSteps: Int
    var collector: Task<InterventionCompletion, Never>?
    var emergencyCleanupFired = false
    var stopReceipt: HanlinAgentRunCancellation?
    var callbackGates: [InterventionGate] = []
    init(toolSteps: Int = 2, failAfterGate: Bool = false, injectAttachments: Bool = true,
         heldStatus: HanlinInterventionStatus? = nil, failStatus: HanlinInterventionStatus? = nil,
         holdAfterCommit: Bool = false) throws {
        identity = .init(conversationID: UUID(), context: .init(namespace: try .init(app: "intervention-tests",
            account: "fixture-account", workspace: "fixture-workspace", space: "fixture-space"),
            sceneID: UUID(), generation: UUID()))
        profile = .init(name: "Frozen live profile", model: .init(provider: "fixture", modelID: "original-live-input"),
            defaultToolExposure: .direct, freeAPIAccess: false)
        self.toolSteps = toolSteps
        store = .init(heldStatus: heldStatus, failStatus: failStatus, holdAfterCommit: holdAfterCommit)
        host = .init(context: identity.context, gate: hostGate)
        let drainProbe = probe
        let engine = HanlinAISDKAgentEngine(configuration: .init(modelID: "original-live-input", company: "fixture",
            endpoint: URL(filePath: "/fixture"), apiKey: ""),
            model: .v3(InterventionModel(probe: probe, toolSteps: toolSteps, terminalGate: modelGate, failAfterGate: failAfterGate)),
            providerDrain: { await drainProbe.drained() })
        session = .init(identity: identity, host: host, engine: engine, store: store,
            attachmentStore: injectAttachments ? attachments : nil)
    }
    func start() async throws -> UUID {
        let stream = try await session.stream(messages: [.init(role: .user, text: "Original user question")],
            systemPrompt: "Frozen system instruction", modelReference: profile.model, agentProfile: profile)
        let run = try #require(session.currentRunID)
        collector = Task { @MainActor in
            do { for try await _ in stream {} ; return .completed }
            catch { return .failed(error as? HanlinHostError) }
        }
        let gate = toolSteps == 0 ? modelGate : hostGate
        #expect(await gate.waitUntilEntered())
        return run
    }
    func request(run: UUID, id: UUID = UUID(), sequence: UInt64 = 0,
                 text: String = "A new user instruction אבג 🙂", attachments: [HanlinAttachmentReference] = []) -> HanlinAgentInterventionRequest {
        .init(id: id, scope: .init(session: identity, runID: run), expectedSequence: sequence,
            instruction: text, attachments: attachments)
    }
    func releaseAll() async {
        await hostGate.release(); await modelGate.release(); await store.gate.release(); await attachments.readGate.release()
        for gate in callbackGates { await gate.release() }
    }
    func complete() async throws -> InterventionCompletion {
        await releaseAll()
        return await (try #require(collector)).value
    }
    func saved() async throws -> HanlinConversationRecord {
        try #require(await store.load(identity.conversationID, namespace: identity.context.namespace))
    }
    func cleanup() async {
        await releaseAll()
        if session.isRunning { stopReceipt = try? await session.cancelCurrentRun() }
        _ = await collector?.value
        do { try await session.invalidateAndDrain() }
        catch {
            let expectedStorageFailure = await store.failStatus != nil && (error as? HanlinHostError) == .storeConflict
            let originalUncertainReceipt = stopReceipt?.requiresReconciliation == true && (error as? HanlinHostError) == .unresolvedWrite
            #expect(expectedStorageFailure || originalUncertainReceipt, "Unexpected original drain failure: \(error)")
        }
    }
}

@Suite @MainActor struct HanlinLiveInterventionSessionTests {
    private func withFixture(_ fixture: InterventionFixture,
                             body: @MainActor (InterventionFixture) async throws -> Void) async throws {
        let emergency = Task { @MainActor in
            do {
                try await Task.sleep(for: .seconds(45))
                try Task.checkCancellation()
                fixture.emergencyCleanupFired = true
                await fixture.releaseAll()
            } catch { /* Normal cleanup owns these exact fixture gates. */ }
        }
        var failure: Error?
        do { try await body(fixture) } catch { failure = error }
        await fixture.cleanup()
        emergency.cancel()
        #expect(!fixture.emergencyCleanupFired, "A deterministic fixture boundary did not complete")
        if let failure { throw failure }
    }

    @Test(.timeLimit(.minutes(1)))
    func instructionEntersNextOriginalStepOnceAndPreservesFrozenProfile() async throws {
        try await withFixture(try .init()) { fixture in
            let run = try await fixture.start(), request = fixture.request(run: run)
            let accepted = try await fixture.session.submitIntervention(request)
            #expect(accepted.status == .accepted && accepted.sequence == 2 && accepted.appliedStep == nil)
            #expect(await fixture.probe.prompts.count == 1)
            #expect(try await fixture.complete() == .completed)
            let prompts = await fixture.probe.prompts, bytes = Data(request.instruction.utf8)
            #expect(prompts.count == 3)
            #expect(prompts[0].userTexts.filter { $0 == bytes }.isEmpty)
            for prompt in prompts.dropFirst() {
                #expect(prompt.userTexts.filter { $0 == bytes }.count == 1)
                #expect(!prompt.systemTexts.contains(bytes))
                #expect(prompt.roles.last == "user" || prompt.roles.contains("tool"))
            }
            let record = try await fixture.saved(), events = try record.interventionEvents(runID: run)
            #expect(events.map(\.status) == [.queued, .accepted, .applied])
            #expect(events.map(\.sequence) == [1, 2, 3] && events.last?.appliedStep == 1)
            #expect(record.agentProfileSnapshots?[run] == fixture.profile)
            #expect(record.modelAttempts == nil) // No implicit fallback/model observer.
            #expect(record.formatVersion == HanlinConversationRecord.currentFormat)
            #expect(await fixture.probe.drains == 1 && !fixture.session.isRunning)
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func identicalConcurrentUUIDJoinsOriginalCASAndChangedUnicodeFailsClosed() async throws {
        try await withFixture(try .init(heldStatus: .queued)) { fixture in
            let run = try await fixture.start(), id = UUID()
            let request = fixture.request(run: run, id: id, text: "caf\u{00e9}")
            let first = Task { @MainActor in try await fixture.session.submitIntervention(request) }
            #expect(await fixture.store.gate.waitUntilEntered())
            let second = Task { @MainActor in try await fixture.session.submitIntervention(request) }
            let changed = fixture.request(run: run, id: id, text: "cafe\u{0301}")
            #expect(request.instruction == changed.instruction)
            #expect(try request.canonicalPayloadData() != changed.canonicalPayloadData())
            await #expect(throws: HanlinHostError.idempotencyConflict) { try await fixture.session.submitIntervention(changed) }
            await fixture.store.gate.release()
            let receipts = try await (first.value, second.value)
            #expect(receipts.0 == receipts.1 && receipts.0.sequence == 2)
            #expect(try await fixture.complete() == .completed)
            let original = try await fixture.session.submitIntervention(request) // Lost ACK after EOF.
            #expect(original.status == .applied && original.sequence == 3)
            #expect(try await fixture.session.interventionEvents(runID: run).count == 3)
            #expect(await fixture.probe.prompts.count == 3)
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func sequenceCountsEveryTransitionWhileExactUUIDRetryKeepsItsOriginalExpectation() async throws {
        try await withFixture(try .init()) { fixture in
            let run = try await fixture.start(), first = fixture.request(run: run, text: "First instruction")
            #expect(try await fixture.session.submitIntervention(first).sequence == 2)
            let stale = fixture.request(run: run, sequence: 1, text: "Stale control cursor")
            await #expect(throws: HanlinHostError.storeConflict) { try await fixture.session.submitIntervention(stale) }
            let second = fixture.request(run: run, sequence: 2, text: "Second instruction")
            #expect(try await fixture.session.submitIntervention(second).sequence == 4)
            #expect(try await fixture.session.submitIntervention(first).sequence == 2)
            let changedExpectation = fixture.request(run: run, id: first.id, sequence: 4, text: first.instruction)
            await #expect(throws: HanlinHostError.idempotencyConflict) { try await fixture.session.submitIntervention(changedExpectation) }
            #expect(try await fixture.complete() == .completed)
            let events = try await fixture.session.interventionEvents(runID: run)
            #expect(events.map(\.sequence) == [1, 2, 3, 4, 5, 6])
            #expect(events.suffix(2).map { $0.request.id } == [first.id, second.id])
            #expect(events.suffix(2).allSatisfy { $0.status == .applied && $0.appliedStep == 1 })
        }
    }

    @Test(.timeLimit(.minutes(1)), arguments: ["run", "session", "namespace", "sequence"])
    func foreignOrStaleAdmissionCannotWriteTheOriginalTranscript(mismatch: String) async throws {
        try await withFixture(try .init()) { fixture in
            let run = try await fixture.start()
            let foreignNamespace = try HanlinConversationNamespace(app: "foreign", account: "fixture-account",
                workspace: "fixture-workspace", space: "fixture-space")
            let context = mismatch == "namespace" ? HanlinHostContext(namespace: foreignNamespace,
                sceneID: fixture.identity.context.sceneID, generation: fixture.identity.context.generation) : fixture.identity.context
            let target = mismatch == "session" || mismatch == "namespace"
                ? HanlinHostSession(conversationID: fixture.identity.conversationID, context: context) : fixture.identity
            let request = HanlinAgentInterventionRequest(scope: .init(session: target, runID: mismatch == "run" ? UUID() : run),
                expectedSequence: mismatch == "sequence" ? 99 : 0, instruction: "Must not enter this producer")
            await #expect(throws: (any Error).self) { try await fixture.session.submitIntervention(request) }
            #expect(try await fixture.session.interventionEvents(runID: run).isEmpty)
            #expect(await fixture.probe.prompts.count == 1)
            #expect(try await fixture.complete() == .completed)
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func authorizedOriginalAttachmentBytesReachUserInputWithoutSerializedAuthority() async throws {
        try await withFixture(try .init()) { fixture in
            let run = try await fixture.start(), text = Data("Attached עברית 🙂".utf8)
            let image = try #require(Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+aXioAAAAASUVORK5CYII="))
            let first = await fixture.attachments.importData(text, mediaType: "text/plain", session: fixture.identity)
            let second = await fixture.attachments.importData(image, mediaType: "image/png", session: fixture.identity)
            let request = fixture.request(run: run, attachments: [first, second])
            #expect(try await fixture.session.submitIntervention(request).status == .accepted)
            #expect(try await fixture.complete() == .completed)
            for prompt in await fixture.probe.prompts.dropFirst() {
                #expect(prompt.userTexts.contains(text) && prompt.imageBytes == [image])
                #expect(prompt.fileTypes == ["image/png"] && prompt.externalFiles == 0)
            }
            let record = try await fixture.saved(), events = try record.interventionEvents(runID: run)
            #expect(events.last?.request.attachments == [first, second])
            #expect(await fixture.attachments.reads >= 8) // Acceptance and real step fences.
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.withoutEscapingSlashes]
            let bytes = try encoder.encode(record)
            #expect(bytes.range(of: Data(image.base64EncodedString().utf8)) == nil)
            #expect(bytes.range(of: Data(second.handle.uuidString.utf8)) != nil)
        }
    }

    @Test(.timeLimit(.minutes(1)), arguments: ["unwired", "foreignSession", "metadata", "unsupported"])
    func attachmentAdmissionUsesOriginalRegistryAndTransportCapabilities(mode: String) async throws {
        try await withFixture(try .init(injectAttachments: mode != "unwired")) { fixture in
            let run = try await fixture.start()
            let owner = mode == "foreignSession" ? HanlinHostSession(conversationID: UUID(), context: fixture.identity.context) : fixture.identity
            let ref = await fixture.attachments.importData(Data("Original bytes".utf8),
                mediaType: mode == "unsupported" ? "application/pdf" : "text/plain", session: owner)
            let reference = mode == "metadata" ? HanlinAttachmentReference(handle: ref.handle, namespace: ref.namespace,
                mediaType: ref.mediaType, byteCount: ref.byteCount + 1) : ref
            let rejected = try await fixture.session.submitIntervention(fixture.request(run: run, attachments: [reference]))
            #expect(rejected.status == .rejected && rejected.appliedStep == nil)
            #expect(try await fixture.complete() == .completed)
            let events = try await fixture.session.interventionEvents(runID: run)
            #expect(events.map(\.status) == [.queued, .rejected])
            #expect(await fixture.probe.prompts.dropFirst().allSatisfy { !$0.userTexts.contains(Data("Original bytes".utf8)) })
        }
    }

    @Test(.timeLimit(.minutes(1)), arguments: [false, true])
    func changedAttachmentCannotBeSubstitutedAfterAcceptanceOrAppliedCAS(afterAppliedCAS: Bool) async throws {
        try await withFixture(try .init(heldStatus: afterAppliedCAS ? .applied : nil, holdAfterCommit: true)) { fixture in
            let run = try await fixture.start()
            let ref = await fixture.attachments.importData(Data("original".utf8), mediaType: "text/plain", session: fixture.identity)
            #expect(try await fixture.session.submitIntervention(fixture.request(run: run, attachments: [ref])).status == .accepted)
            if afterAppliedCAS {
                await fixture.hostGate.release()
                #expect(await fixture.store.gate.waitUntilEntered())
            }
            try await fixture.attachments.replaceBytes(ref, with: Data("replaced".utf8))
            let result = try await fixture.complete()
            let events = try await fixture.session.interventionEvents(runID: run)
            if afterAppliedCAS {
                #expect(result != .completed && events.last?.status == .applied)
                #expect(await fixture.probe.prompts.count == 1) // Admitted does not mean provider entry.
            } else {
                #expect(result == .completed && events.last?.status == .rejected)
                #expect(await fixture.probe.prompts.dropFirst().allSatisfy { !$0.userTexts.contains(Data("replaced".utf8)) })
            }
        }
    }

    @Test(.timeLimit(.minutes(1)), arguments: [HanlinInterventionStatus.queued, .accepted, .applied])
    func failedOriginalCASCannotAdmitAnotherProviderStep(status: HanlinInterventionStatus) async throws {
        try await withFixture(try .init(failStatus: status)) { fixture in
            let run = try await fixture.start(), request = fixture.request(run: run)
            if status == .applied { #expect(try await fixture.session.submitIntervention(request).status == .accepted) }
            else { await #expect(throws: HanlinHostError.storeConflict) { try await fixture.session.submitIntervention(request) } }
            #expect(try await fixture.complete() != .completed)
            #expect(await fixture.probe.prompts.count == 1)
            #expect(!fixture.session.isRunning)
            let record = try await fixture.saved()
            #expect(try record.interventionEvents(runID: run).allSatisfy { $0.status != .applied })
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func contextRevokedDuringAppliedCASCannotEnterProviderOrRewriteOrigin() async throws {
        try await withFixture(try .init(heldStatus: .applied, holdAfterCommit: true)) { fixture in
            let run = try await fixture.start(), request = fixture.request(run: run)
            #expect(try await fixture.session.submitIntervention(request).status == .accepted)
            await fixture.hostGate.release()
            #expect(await fixture.store.gate.waitUntilEntered())
            let original = fixture.identity.context
            await fixture.host.base.setContext(.init(namespace: original.namespace,
                sceneID: original.sceneID, generation: UUID()))
            #expect(try await fixture.complete() != .completed)
            #expect(await fixture.probe.prompts.count == 1)
            let record = try await fixture.saved(), events = try record.interventionEvents(runID: run)
            #expect(events.last?.status == .applied && events.last?.request.scope.session == fixture.identity)
            await #expect(throws: HanlinHostError.staleContext) { try await fixture.session.interventionEvents(runID: run) }
        }
    }

    @Test(.timeLimit(.minutes(1)), arguments: ["EOF", "Stop", "failure"])
    func terminalRunClosesUnappliedInputWithItsActualReason(mode: String) async throws {
        try await withFixture(try .init(toolSteps: 0, failAfterGate: mode == "failure")) { fixture in
            let run = try await fixture.start(), request = fixture.request(run: run)
            #expect(try await fixture.session.submitIntervention(request).status == .accepted)
            if mode == "Stop" {
                let entered = InterventionSignal()
                let stop = Task { @MainActor in entered.signal(); return try await fixture.session.cancelCurrentRun() }
                await entered.wait()
                await fixture.modelGate.release()
                fixture.stopReceipt = try await stop.value
                #expect(fixture.stopReceipt?.runID == run)
            }
            let result = try await fixture.complete()
            let expected: HanlinInterventionReason = mode == "EOF" ? .runEnded : (mode == "Stop" ? .runCancelled : .runFailed)
            let events = try await fixture.session.interventionEvents(runID: run)
            #expect(events.map(\.status) == [.queued, .accepted, .cancelled])
            #expect(events.last?.reason == expected && events.last?.appliedStep == nil)
            #expect(mode == "EOF" ? result == .completed : result != .completed)
            let record = try await fixture.saved()
            if mode == "EOF" {
                guard case .finished = record.entries.last?.payload else {
                    Issue.record("Original workflow reconciliation lost its finished terminal tail"); return
                }
            }
            #expect(await fixture.probe.prompts.count == 1)
            #expect(await fixture.probe.drains == 1)
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func stopJoinsPendingOriginalAttachmentAdmissionAndRecordsCancellation() async throws {
        try await withFixture(try .init(toolSteps: 0)) { fixture in
            let run = try await fixture.start()
            let ref = await fixture.attachments.importData(Data("Original data".utf8), mediaType: "text/plain", session: fixture.identity)
            await fixture.attachments.holdNextRead()
            let admission = Task { @MainActor in
                try await fixture.session.submitIntervention(fixture.request(run: run, attachments: [ref]))
            }
            #expect(await fixture.attachments.readGate.waitUntilEntered())
            let entered = InterventionSignal()
            let stop = Task { @MainActor in entered.signal(); return try await fixture.session.cancelCurrentRun() }
            await entered.wait()
            await fixture.modelGate.release()
            #expect(fixture.session.isRunning)
            await fixture.attachments.readGate.release()
            _ = await admission.result
            fixture.stopReceipt = try await stop.value
            #expect(fixture.stopReceipt?.runID == run && !fixture.session.isRunning)
            let events = try await fixture.session.interventionEvents(runID: run)
            #expect(events.map(\.status) == [.queued, .cancelled] && events.last?.reason == .runCancelled)
            #expect(await fixture.probe.prompts.count == 1)
        }
    }

    @Test(.timeLimit(.minutes(1)), arguments: [1, 2, 3, 4], [false, true])
    func attachmentCallbackRevokesWithoutJoiningItsOwnProducer(readIndex: Int, descendant: Bool) async throws {
        try await withFixture(try .init(toolSteps: readIndex == 1 ? 0 : 1)) { fixture in
            let run = try await fixture.start()
            let reference = await fixture.attachments.importData(Data("Original callback bytes".utf8),
                mediaType: "text/plain", session: fixture.identity)
            let observed = InterventionCallbackProbe(), returned = InterventionSignal()
            let invalidates = readIndex.isMultiple(of: 2)
            let drain: @MainActor @Sendable () async throws -> Void = {
                if invalidates { try await fixture.session.invalidateAndDrain() }
                else { _ = try await fixture.session.cancelCurrentRun() }
            }
            await fixture.attachments.onRead(readIndex) {
                do {
                    if descendant { try await Task { @MainActor in try await drain() }.value }
                    else { try await drain() }
                } catch { observed.error = error as? HanlinHostError }
                observed.returned = true
                returned.signal()
            }
            let admission = Task { @MainActor in
                try await fixture.session.submitIntervention(fixture.request(run: run, attachments: [reference]))
            }
            if readIndex > 1 {
                #expect(try await admission.value.status == .accepted)
                await fixture.hostGate.release()
            }
            await returned.wait()
            #expect(observed.returned && observed.error == .unresolvedWrite)
            #expect(fixture.session.isInvalidated == invalidates)
            await fixture.releaseAll()
            _ = await admission.result
            _ = await fixture.collector?.value
            // This independent caller joins the real producer/CAS after the
            // callback exits; the reentrant error never reports a drained run.
            try await fixture.session.invalidateAndDrain()
            #expect(!fixture.session.isRunning)
            #expect(await fixture.probe.drains == 1)
            #expect(await fixture.probe.prompts.count == 1)
            let events = try await fixture.saved().interventionEvents(runID: run)
            if readIndex == 4 {
                #expect(events.last?.status == .applied && events.last?.appliedStep == 1)
            } else {
                #expect(events.last?.status == .cancelled && events.last?.reason == .runCancelled)
            }
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func nestedAttachmentCallbacksCannotHideAnActiveAncestorSession() async throws {
        try await withFixture(try .init(toolSteps: 0)) { ancestor in
            try await withFixture(try .init(toolSteps: 0)) { nested in
                let ancestorRun = try await ancestor.start(), nestedRun = try await nested.start()
                let ancestorRef = await ancestor.attachments.importData(Data("Ancestor bytes".utf8),
                    mediaType: "text/plain", session: ancestor.identity)
                let nestedRef = await nested.attachments.importData(Data("Nested bytes".utf8),
                    mediaType: "text/plain", session: nested.identity)
                let observed = InterventionCallbackProbe()
                await nested.attachments.onRead(1) {
                    do { _ = try await ancestor.session.cancelCurrentRun() }
                    catch { observed.error = error as? HanlinHostError }
                    observed.returned = true
                }
                await ancestor.attachments.onRead(1) {
                    let receipt = try await nested.session.submitIntervention(
                        nested.request(run: nestedRun, attachments: [nestedRef]))
                    #expect(receipt.status == .accepted)
                }
                let admission = Task { @MainActor in
                    try await ancestor.session.submitIntervention(
                        ancestor.request(run: ancestorRun, attachments: [ancestorRef]))
                }
                _ = await admission.result
                #expect(observed.returned && observed.error == .unresolvedWrite)
                #expect(nested.session.isRunning && !nested.session.isInvalidated)
                await ancestor.releaseAll()
                _ = await ancestor.collector?.value
                try await ancestor.session.invalidateAndDrain()
                #expect(try await nested.complete() == .completed)
                let events = try await ancestor.saved().interventionEvents(runID: ancestorRun)
                #expect(events.map(\.status) == [.queued, .cancelled] && events.last?.reason == .runCancelled)
                #expect(await ancestor.probe.drains == 1)
                #expect(await nested.probe.drains == 1)
            }
        }
    }

    @Test(.timeLimit(.minutes(1)), arguments: [1, 2])
    func attachmentCallbackCannotJoinAnExistingStopWhileExternalCallerStillWaits(readIndex: Int) async throws {
        try await withFixture(try .init(toolSteps: readIndex == 1 ? 0 : 1)) { fixture in
            let run = try await fixture.start()
            let reference = await fixture.attachments.importData(Data("Original held callback".utf8),
                mediaType: "text/plain", session: fixture.identity)
            let callbackEntered = InterventionSignal(), callbackReturned = InterventionSignal(), stopStarted = InterventionSignal()
            let tryNestedStop = InterventionGate(), allowReadReturn = InterventionGate()
            fixture.callbackGates += [tryNestedStop, allowReadReturn]
            let observed = InterventionCallbackProbe()
            await fixture.attachments.onRead(readIndex) {
                callbackEntered.signal()
                await tryNestedStop.wait()
                do { _ = try await fixture.session.cancelCurrentRun() }
                catch { observed.error = error as? HanlinHostError }
                callbackReturned.signal()
                await allowReadReturn.wait()
                observed.returned = true
            }
            let admission = Task { @MainActor in
                try await fixture.session.submitIntervention(fixture.request(run: run, attachments: [reference]))
            }
            if readIndex > 1 {
                #expect(try await admission.value.status == .accepted)
                await fixture.hostGate.release()
            }
            await callbackEntered.wait()
            let stop = Task { @MainActor in
                stopStarted.signal()
                let receipt = try await fixture.session.cancelCurrentRun()
                observed.externalStopReturned = true
                return receipt
            }
            await stopStarted.wait()
            await fixture.modelGate.release()
            await tryNestedStop.release()
            await callbackReturned.wait()
            #expect(observed.error == .unresolvedWrite && !observed.returned)
            #expect(!observed.externalStopReturned && fixture.session.isRunning)
            await allowReadReturn.release()
            _ = await admission.result
            fixture.stopReceipt = try await stop.value
            #expect(observed.returned && observed.externalStopReturned)
            #expect(fixture.stopReceipt?.runID == run && !fixture.session.isRunning)
            let events = try await fixture.session.interventionEvents(runID: run)
            #expect(events.last?.status == .cancelled && events.last?.reason == .runCancelled)
            #expect(await fixture.probe.drains == 1)
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func escapedAttachmentCallbackMarkerExpiresAfterTheActualReadReturns() async throws {
        try await withFixture(try .init(toolSteps: 0)) { fixture in
            let run = try await fixture.start()
            let reference = await fixture.attachments.importData(Data("Original escaped callback".utf8),
                mediaType: "text/plain", session: fixture.identity)
            let startEscapedStop = InterventionGate(), stopStarted = InterventionSignal()
            fixture.callbackGates.append(startEscapedStop)
            let observed = InterventionCallbackProbe()
            await fixture.attachments.onRead(1) {
                observed.escapedStop = Task { @MainActor in
                    await startEscapedStop.wait()
                    stopStarted.signal()
                    return try await fixture.session.cancelCurrentRun()
                }
            }
            #expect(try await fixture.session.submitIntervention(
                fixture.request(run: run, attachments: [reference])).status == .accepted)
            // The escaped task inherited the marker, but the original read is
            // now complete. It must perform the ordinary full Stop, not reject.
            await startEscapedStop.release()
            await stopStarted.wait()
            await fixture.modelGate.release()
            fixture.stopReceipt = try await (try #require(observed.escapedStop)).value
            #expect(fixture.stopReceipt?.runID == run && !fixture.session.isRunning)
            let events = try await fixture.session.interventionEvents(runID: run)
            #expect(events.map(\.status) == [.queued, .accepted, .cancelled])
            #expect(events.last?.reason == .runCancelled)
            #expect(await fixture.probe.drains == 1)
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func reopeningOriginalPendingHistoryDoesNotResumeOrGrantExecution() async throws {
        let fixture = try InterventionFixture(toolSteps: 0)
        try await withFixture(fixture) { fixture in
            let oldRun = UUID(), request = fixture.request(run: oldRun)
            let queued = HanlinAgentInterventionEvent(request: request, sequence: 1, status: .queued)
            try await fixture.store.save(.init(namespace: fixture.identity.context.namespace,
                conversationID: fixture.identity.conversationID, revision: 0, model: fixture.profile.model,
                entries: [.init(runID: oldRun, step: 0, sequence: 0, payload: .agentIntervention(queued))],
                agentProfileSnapshots: [oldRun: fixture.profile]), replacing: nil)
            #expect(try await fixture.session.interventionEvents(runID: oldRun) == [queued])
            #expect(!fixture.session.isRunning)
            #expect(await fixture.probe.prompts.isEmpty)
            await #expect(throws: (any Error).self) { try await fixture.session.submitIntervention(request) }
            let newRun = try await fixture.start()
            #expect(newRun != oldRun)
            let reused = fixture.request(run: newRun, id: request.id)
            await #expect(throws: HanlinHostError.idempotencyConflict) { try await fixture.session.submitIntervention(reused) }
            #expect(try await fixture.complete() == .completed)
            #expect(try await fixture.session.interventionEvents(runID: oldRun) == [queued])
            #expect(await fixture.probe.prompts.allSatisfy { !$0.userTexts.contains(Data(request.instruction.utf8)) })
        }
    }
}
