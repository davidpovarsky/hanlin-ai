import AISDKProvider
import Foundation
import HanlinAgentCore
import HanlinChatCore
import HanlinHostContracts
import HanlinPersistenceAdapters
import HanlinPlatformContracts
import HanlinSDKTestFixtures
import Testing

// Original v2 reader/validator, copied from 2bfd9c60f69b80e6cf8cc80d6852d25dec6d8ad2
// HanlinConversationStore.swift (SHA256 e38647178fa879541ececc82d91e4219d9ffe016e820e0b3e58b2810e784149f).
// Only the type declaration is renamed/private to coexist with the current producer.
// This executes the old source contract; it does not claim an old SDK binary was run.
private struct OriginalV2ConversationRecordFixture: Codable, Hashable, Sendable {
    public static let currentFormat = 2
    public let formatVersion: Int
    public let namespace: HanlinConversationNamespace
    public let conversationID: UUID
    public let revision: UInt64
    public let model: HanlinModelReference?
    public let draft: String
    public let entries: [HanlinTranscriptEntry]
    public let agentProfileSnapshots: [UUID: HanlinAgentProfile]?
    public let agentRunLineage: [UUID: HanlinAgentRunLineage]?
    public let workflowRun: HanlinAgentWorkflowRun?
    public init(formatVersion: Int = Self.currentFormat, namespace: HanlinConversationNamespace,
                conversationID: UUID, revision: UInt64, model: HanlinModelReference? = nil,
                draft: String = "", entries: [HanlinTranscriptEntry] = [],
                agentProfileSnapshots: [UUID: HanlinAgentProfile]? = nil,
                agentRunLineage: [UUID: HanlinAgentRunLineage]? = nil,
                workflowRun: HanlinAgentWorkflowRun? = nil) {
        self.formatVersion = formatVersion; self.namespace = namespace; self.conversationID = conversationID
        self.revision = revision; self.model = model; self.draft = draft; self.entries = entries
        self.agentProfileSnapshots = agentProfileSnapshots; self.agentRunLineage = agentRunLineage
        self.workflowRun = workflowRun
    }
    public func validate() throws {
        // Read old metadata records without rewriting them. New saves use the explicit v2 format.
        guard (1...Self.currentFormat).contains(formatVersion) else { throw HanlinHostError.unsupportedVersion }
        for profile in agentProfileSnapshots?.values ?? Dictionary<UUID, HanlinAgentProfile>().values { try profile.validate() }
        if let workflowRun {
            try workflowRun.validate()
            guard workflowRun.id == conversationID, workflowRun.parentSession.context.namespace == namespace else {
                throw HanlinHostError.invalidRecord
            }
        }
        var last: UInt64?
        var structured = [UUID: HanlinChatStructuredPartSequence]()
        for entry in entries {
            guard entry.step >= 0, last.map({ entry.sequence > $0 }) ?? true else { throw HanlinHostError.invalidRecord }
            if case .workflowHostReceipt(let receipt) = entry.payload {
                guard receipt.session.context.namespace == namespace, receipt.runID == entry.runID,
                      receipt.invocationID == conversationID || receipt.session.conversationID == conversationID,
                      !receipt.operationID.isEmpty else { throw HanlinHostError.invalidRecord }
            }
            if case .toolResult(_, let outcome) = entry.payload {
                guard outcome.context.namespace == namespace else { throw HanlinHostError.invalidRecord }
            }
            if case .hostResultIdentity(_, let call) = entry.payload {
                guard formatVersion >= 2, call.session.context.namespace == namespace,
                      call.session.conversationID == conversationID, call.runID == entry.runID,
                      call.step == entry.step else { throw HanlinHostError.invalidRecord }
            }
            if case .structuredPart(let part, let context) = entry.payload {
                guard formatVersion >= 2, context.namespace == namespace else { throw HanlinHostError.invalidRecord }
                var ordering = structured[entry.runID] ?? HanlinChatStructuredPartSequence()
                _ = try ordering.admit(part)
                structured[entry.runID] = ordering
            }
            last = entry.sequence
        }
    }

    /// Read-only original entries in global transcript order, including exact typed text/Surface
    /// bytes and original context. This never registers live interaction admission.
    public func structuredEntries(runID: UUID, messageID: UUID) throws -> [HanlinTranscriptEntry] {
        try validate()
        var ordering = HanlinChatStructuredPartSequence()
        return try entries.filter { entry in
            guard entry.runID == runID, case .structuredPart(let part, _) = entry.payload,
                  part.messageID == messageID else { return false }
            return try ordering.admit(part)
        }
    }
}


private actor HomeFallbackProbe {
    private(set) var calls = 0
    private(set) var drains = 0
    func entered() { calls += 1 }
    func drained() { drains += 1 }
}

/// Injected into the original SDK engine. No URLSession or live provider is used.
private struct HomeFallbackModel: LanguageModelV3 {
    let provider = "session-fallback-fixture"
    let modelId: String
    let failsAcquisition: Bool
    let probe: HomeFallbackProbe
    func doGenerate(options: LanguageModelV3CallOptions) async throws -> LanguageModelV3GenerateResult {
        throw HanlinHostError.unsupportedProviderCapability
    }
    func doStream(options: LanguageModelV3CallOptions) async throws -> LanguageModelV3StreamResult {
        await probe.entered()
        if failsAcquisition { throw URLError(.timedOut) }
        return .init(stream: AsyncThrowingStream { continuation in
            continuation.yield(.textStart(id: "original", providerMetadata: nil))
            continuation.yield(.textDelta(id: "original", delta: "Selected fallback response", providerMetadata: nil))
            continuation.yield(.textEnd(id: "original", providerMetadata: nil))
            continuation.yield(.finish(finishReason: .init(unified: .stop), usage: .init(), providerMetadata: nil))
            continuation.finish()
        })
    }
}

/// Holds the actual original CAS after its durable save, at one requested phase.
/// It lets a test revoke authority while the producer-side observer is suspended.
private actor HomeFallbackGateStore: HanlinConversationStore {
    enum Gate: Sendable { case attempt(HanlinModelAttemptEvent.Phase), pendingTool }
    let base = HanlinInMemoryConversationStore()
    let gate: Gate
    private var reached = false
    private var released = false
    private var held: CheckedContinuation<Void, Never>?
    private var observer: CheckedContinuation<Void, Never>?
    init(_ gate: Gate) { self.gate = gate }
    func load(_ id: UUID, namespace: HanlinConversationNamespace) async throws -> HanlinConversationRecord? {
        await base.load(id, namespace: namespace)
    }
    func save(_ record: HanlinConversationRecord, replacing revision: UInt64?) async throws {
        try await base.save(record, replacing: revision)
        guard !reached else { return }
        let matches: Bool
        switch gate {
        case .attempt(let phase):
            matches = record.modelAttempts?.values.contains {
                $0.last?.selection == .fallback && $0.last?.phase == phase
            } == true
        case .pendingTool:
            if case .toolCall = record.entries.last?.payload { matches = true } else { matches = false }
        }
        guard matches else { return }
        reached = true
        if !released {
            await withCheckedContinuation { continuation in
                held = continuation; observer?.resume(); observer = nil
            }
        }
    }
    func delete(_ id: UUID, namespace: HanlinConversationNamespace, replacing revision: UInt64) async throws {
        try await base.delete(id, namespace: namespace, replacing: revision)
    }
    func waitUntilHeld() async {
        if reached { return }
        await withCheckedContinuation { observer = $0 }
    }
    func release() { released = true; held?.resume(); held = nil }
}

@Suite @MainActor struct HanlinAgentHomeAndFallbackTests {
    private func identity() throws -> HanlinHostSession {
        .init(conversationID: UUID(), context: .init(
            namespace: try .init(app: "original-session-home", account: "fixture-account", workspace: "fixture-workspace", space: "fixture-space"),
            sceneID: UUID(), generation: UUID()))
    }
    private func configuration(_ model: String) -> HanlinChatModelConfiguration {
        .init(modelID: model, company: "fixture", endpoint: URL(filePath: "/fixture"), apiKey: "")
    }
    private func profile(fallback: Bool = true) -> HanlinAgentProfile {
        .init(name: "Original frozen profile", model: .init(provider: "fixture", modelID: "primary"),
            defaultToolExposure: .disabled, freeAPIAccess: false,
            runtime: .init(fallbackModel: fallback ? .init(provider: "fixture", modelID: "fallback") : nil))
    }
    private func candidate(_ probe: HomeFallbackProbe, model: String = "fallback") -> HanlinAISDKModelCandidate {
        .init(configuration: configuration(model),
            model: .v3(HomeFallbackModel(modelId: model, failsAcquisition: false, probe: probe)),
            providerDrain: { await probe.drained() })
    }
    private func primary(_ probe: HomeFallbackProbe) -> HanlinAISDKAgentEngine {
        .init(configuration: configuration("primary"),
            model: .v3(HomeFallbackModel(modelId: "primary", failsAcquisition: true, probe: probe)),
            providerDrain: { await probe.drained() })
    }
    private func state(_ identity: HanlinHostSession, profile: HanlinAgentProfile) -> HanlinAgentHomeState {
        .init(key: .init(profileID: profile.id, profileRevision: profile.revision,
                        conversationID: identity.conversationID, sceneID: identity.context.sceneID),
              value: .object(["form": .string("Original retained Hebrew אבג and Unicode 🙂")]))
    }

    @Test(arguments: [1, 2])
    func oldRecordDecodesWithoutGrantingHomeOrModelAttempts(formatVersion: Int) throws {
        let original = try identity()
        let bytes = try JSONEncoder().encode(HanlinConversationRecord(formatVersion: formatVersion, namespace: original.context.namespace,
            conversationID: original.conversationID, revision: 0))
        var json = try #require(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
        json.removeValue(forKey: "agentHomeStates"); json.removeValue(forKey: "modelAttempts")
        let decoded = try JSONDecoder().decode(HanlinConversationRecord.self,
            from: JSONSerialization.data(withJSONObject: json))
        try decoded.validate()
        #expect(decoded.agentHomeStates == nil && decoded.modelAttempts == nil)
        #expect(decoded.conversationID == original.conversationID && decoded.entries.isEmpty)
        #expect(decoded.formatVersion == formatVersion)
    }

    @Test func newRecordCannotBeSilentlyRewrittenByOriginalV2Reader() throws {
        let original = try identity(), profile = profile(), run = UUID()
        let attempt = HanlinModelAttemptEvent(sequence: 1, candidateID: UUID(), selection: .primary,
            step: 0, acquisitionIndex: 1, phase: .admitted, providerKind: "fixture", modelID: "primary")
        let record = HanlinConversationRecord(namespace: original.context.namespace,
            conversationID: original.conversationID, revision: 0,
            modelAttempts: [run: [attempt]], agentHomeStates: [state(original, profile: profile)])
        let bytes = try JSONEncoder().encode(record)
        let restored = try JSONDecoder().decode(HanlinConversationRecord.self, from: bytes)
        try restored.validate()
        #expect(restored == record && restored.formatVersion == 3)
        let originalReader = try JSONDecoder().decode(OriginalV2ConversationRecordFixture.self, from: bytes)
        #expect(throws: HanlinHostError.unsupportedVersion) { try originalReader.validate() }
    }

    @Test(arguments: [1, 2])
    func newMetadataCannotBeSmuggledIntoLegacyRecord(formatVersion: Int) throws {
        let original = try identity(), profile = profile()
        let record = HanlinConversationRecord(formatVersion: formatVersion, namespace: original.context.namespace,
            conversationID: original.conversationID, revision: 0,
            agentHomeStates: [state(original, profile: profile)])
        #expect(throws: HanlinHostError.unsupportedVersion) { try record.validate() }
        let attempts = HanlinConversationRecord(formatVersion: formatVersion, namespace: original.context.namespace,
            conversationID: original.conversationID, revision: 0, modelAttempts: [:])
        #expect(throws: HanlinHostError.unsupportedVersion) { try attempts.validate() }
    }

    @Test(arguments: [0, 1, 2, 3])
    func homeMetadataRejectsDuplicateAndWrongIdentityOrVersion(mode: Int) throws {
        let original = try identity(), profile = profile(), saved = state(original, profile: profile)
        let wrong = HanlinAgentHomeState(formatVersion: mode == 3 ? 2 : 1,
            key: .init(profileID: profile.id, profileRevision: mode == 2 ? 0 : profile.revision,
                conversationID: mode == 1 ? UUID() : original.conversationID, sceneID: original.context.sceneID), value: .null)
        let record = HanlinConversationRecord(namespace: original.context.namespace, conversationID: original.conversationID,
            revision: 0, agentHomeStates: mode == 0 ? [saved, saved] : [wrong])
        #expect(throws: mode == 3 ? HanlinHostError.unsupportedVersion : .invalidRecord) { try record.validate() }
    }

    @Test func originalPrivateCheckpointRetainsHomeAndAttempts() async throws {
        let original = try identity(), profile = profile(), run = UUID()
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("hanlin-home-checkpoint-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = try HanlinPrivateConversationStore(directory: directory)
        let attempt = HanlinModelAttemptEvent(sequence: 1, candidateID: UUID(), selection: .primary,
            step: 0, acquisitionIndex: 1, phase: .admitted, providerKind: "fixture", modelID: "primary")
        let record = HanlinConversationRecord(namespace: original.context.namespace, conversationID: original.conversationID,
            revision: 0, agentProfileSnapshots: [run: profile], modelAttempts: [run: [attempt]],
            agentHomeStates: [state(original, profile: profile)])
        try await store.save(record, replacing: nil)
        let checkpoint = try await store.checkpoint(original.conversationID, namespace: original.context.namespace)
        try await store.restoreCheckpoint(checkpoint, namespace: original.context.namespace, replacing: 0)
        let restored = try #require(await store.load(original.conversationID, namespace: original.context.namespace))
        #expect(restored.revision == 1 && restored.agentHomeStates == record.agentHomeStates)
        #expect(restored.modelAttempts == record.modelAttempts && restored.agentProfileSnapshots == record.agentProfileSnapshots)
        #expect(restored.formatVersion == 3)
    }

    @Test(.timeLimit(.minutes(1)))
    func explicitFallbackUsesSameRunAndPreservesOriginalProfileAndHome() async throws {
        let original = try identity(), profile = profile(), first = HomeFallbackProbe(), target = HomeFallbackProbe()
        let host = SyntheticFixtureHost(context: original.context), store = HanlinInMemoryConversationStore()
        let home = state(original, profile: profile)
        try await store.save(.init(namespace: original.context.namespace, conversationID: original.conversationID,
            revision: 0, agentHomeStates: [home]), replacing: nil)
        let session = HanlinAgentSession(identity: original, host: host, engine: primary(first), store: store)
        var reserved: [UUID] = [], resolverRuns: [UUID] = [], observed: [HanlinModelAttemptEvent] = []
        session.onRunStarted = { identity, run in #expect(identity == original); reserved.append(run) }
        let fallback = candidate(target)
        let source = try await session.stream(messages: [.init(role: .user, text: "One original logical run")],
            modelReference: profile.model, agentProfile: profile, fallbackResolver: { request in
                #expect(request.session == original && request.profile == profile)
                #expect(request.model == profile.runtime.fallbackModel)
                #expect(await first.drains == 1)
                resolverRuns.append(request.runID)
                return .init(model: request.model, candidate: fallback)
            })
        var text = "", runs = Set<UUID>()
        for try await event in source {
            runs.insert(event.runID)
            if case .textDelta(let value) = event.event { text += value }
            if case .modelAttempt(let attempt) = event.event { observed.append(attempt) }
        }
        let run = try #require(reserved.first)
        let record = try #require(await store.load(original.conversationID, namespace: original.context.namespace))
        let attempts = try #require(record.modelAttempts?[run])
        #expect(reserved == [run] && resolverRuns == [run] && runs == [run])
        #expect(text == "Selected fallback response" && record.model == profile.runtime.fallbackModel)
        #expect(record.agentProfileSnapshots?[run] == profile && record.agentHomeStates == [home])
        #expect(observed == attempts && attempts.map(\.sequence) == Array(1...UInt64(attempts.count)))
        #expect(Set(attempts.map(\.candidateID)).count == 2)
        #expect(attempts.first?.selection == .primary && attempts.first?.phase == .admitted)
        #expect(attempts.contains { $0.selection == .primary && $0.phase == .failed })
        #expect(attempts.last?.selection == .fallback && attempts.last?.phase == .streamOpened)
        #expect(await first.calls == 1)
        #expect(await target.calls == 1)
        #expect(await first.drains == 1)
        #expect(await target.drains == 1)
        #expect(!session.isRunning)
        #expect(await host.nativeWrites == 0)
    }

    @Test(.timeLimit(.minutes(1)), arguments: [1, 2])
    func existingLegacyRecordUpgradesAtomicallyWhenFirstModelAttemptIsSaved(formatVersion: Int) async throws {
        let original = try identity(), profile = profile(), previousRun = UUID()
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("hanlin-home-upgrade-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = try HanlinPrivateConversationStore(directory: directory)
        let old = HanlinConversationRecord(formatVersion: formatVersion, namespace: original.context.namespace,
            conversationID: original.conversationID, revision: 0, model: profile.model, draft: "retained unsent אבג",
            entries: [.init(runID: previousRun, step: 0, sequence: 0, payload: .text("exact old conversation"))],
            agentProfileSnapshots: [previousRun: profile])
        try await store.save(old, replacing: nil)
        let first = HomeFallbackProbe(), target = HomeFallbackProbe(), host = SyntheticFixtureHost(context: original.context)
        let session = HanlinAgentSession(identity: original, host: host, engine: primary(first), store: store)
        let fallback = candidate(target)
        let stream = try await session.stream(messages: [.init(role: .user, text: "Continue existing conversation")],
            modelReference: profile.model, agentProfile: profile,
            fallbackResolver: { request in .init(model: request.model, candidate: fallback) })
        for try await _ in stream {}
        let reopened = try HanlinPrivateConversationStore(directory: directory)
        let current = try #require(await reopened.load(original.conversationID, namespace: original.context.namespace))
        #expect(current.formatVersion == 3 && current.revision > old.revision)
        #expect(current.draft == old.draft && current.entries.first == old.entries.first)
        #expect(current.agentProfileSnapshots?[previousRun] == profile)
        #expect(current.agentHomeStates == nil)
        #expect(current.modelAttempts?.count == 1)
        #expect(current.modelAttempts?.values.contains { attempts in
            attempts.contains { $0.selection == .fallback && $0.phase == .streamOpened }
        } == true)
    }

    @Test(.timeLimit(.minutes(1)))
    func configuredFallbackWithoutResolverNeverStartsProvider() async throws {
        let original = try identity(), profile = profile(), probe = HomeFallbackProbe()
        let session = HanlinAgentSession(identity: original, host: SyntheticFixtureHost(context: original.context),
            engine: primary(probe), store: HanlinInMemoryConversationStore())
        do {
            _ = try await session.stream(messages: [], modelReference: profile.model, agentProfile: profile)
            Issue.record("A configured fallback silently ignored the missing original resolver")
        } catch { #expect(error as? HanlinHostError == .unsupportedProviderCapability) }
        #expect(await probe.calls == 0)
        #expect(!session.isRunning)
    }

    @Test(.timeLimit(.minutes(1)))
    func resolverCannotSubstituteAnUnselectedModel() async throws {
        let original = try identity(), profile = profile(), first = HomeFallbackProbe(), target = HomeFallbackProbe()
        let session = HanlinAgentSession(identity: original, host: SyntheticFixtureHost(context: original.context),
            engine: primary(first), store: HanlinInMemoryConversationStore())
        let wrong = candidate(target, model: "unselected")
        var rejected = false, resolverEntered = false
        do {
            let source = try await session.stream(messages: [.init(role: .user, text: "Exercise the selected primary before resolver rejection")], modelReference: profile.model, agentProfile: profile,
                fallbackResolver: { request in
                    resolverEntered = true
                    return .init(model: request.model, candidate: wrong)
                })
            for try await _ in source {}
        } catch {
            rejected = true
            #expect(error as? HanlinHostError == .resultMismatch)
        }
        try await session.invalidateAndDrain()
        #expect(rejected && resolverEntered)
        let targetCalls = await target.calls, primaryCalls = await first.calls, primaryDrains = await first.drains
        #expect(targetCalls == 0 && primaryCalls == 1)
        #expect(primaryDrains == 1)
    }

    @Test(.timeLimit(.minutes(1)))
    func resolverCannotSubstituteAnotherProviderWithTheSameModelName() async throws {
        let original = try identity(), profile = profile(), first = HomeFallbackProbe(), target = HomeFallbackProbe()
        let session = HanlinAgentSession(identity: original, host: SyntheticFixtureHost(context: original.context),
            engine: primary(first), store: HanlinInMemoryConversationStore())
        let wrong = HanlinAISDKModelCandidate(configuration: .init(modelID: "fallback", company: "different-provider",
            endpoint: URL(filePath: "/fixture"), apiKey: ""),
            model: .v3(HomeFallbackModel(modelId: "fallback", failsAcquisition: false, probe: target)))
        var rejected = false, resolverEntered = false
        do {
            let source = try await session.stream(messages: [.init(role: .user, text: "Exercise the selected primary before resolver rejection")], modelReference: profile.model, agentProfile: profile,
                fallbackResolver: { request in
                    resolverEntered = true
                    return .init(model: request.model, candidate: wrong)
                })
            for try await _ in source {}
        } catch {
            rejected = true
            #expect(error as? HanlinHostError == .resultMismatch)
        }
        try await session.invalidateAndDrain()
        #expect(rejected && resolverEntered)
        let targetCalls = await target.calls, primaryCalls = await first.calls, primaryDrains = await first.drains
        #expect(targetCalls == 0 && primaryCalls == 1)
        #expect(primaryDrains == 1)
    }

    @Test(.timeLimit(.minutes(1)), arguments: [HanlinModelAttemptEvent.Phase.admitted, .streamOpened])
    func targetRevocationDuringDurableObserverCannotReleaseNativeAdmission(phase: HanlinModelAttemptEvent.Phase) async throws {
        let original = try identity(), profile = profile(), first = HomeFallbackProbe(), target = HomeFallbackProbe()
        let store = HomeFallbackGateStore(.attempt(phase))
        let session = HanlinAgentSession(identity: original, host: SyntheticFixtureHost(context: original.context),
            engine: primary(first), store: store)
        var admitted = true
        let fallback = candidate(target)
        let task = Task { @MainActor () -> Bool in
            do {
                let source = try await session.stream(messages: [.init(role: .user, text: "Original observer gate")],
                    modelReference: profile.model, agentProfile: profile, fallbackResolver: {
                        .init(model: $0.model, candidate: fallback, validateAdmission: {
                            guard admitted else { throw HanlinHostError.staleContext }
                        })
                    })
                for try await _ in source {}
                return false
            } catch { return true }
        }
        defer { task.cancel(); Task { await store.release() } }
        await store.waitUntilHeld()
        admitted = false
        await store.release()
        #expect(await task.value)
        try await session.invalidateAndDrain()
        #expect(await target.calls == (phase == .admitted ? 0 : 1))
        #expect(await target.drains == 1)
        #expect(await first.drains == 1)
        #expect(!session.isRunning)
        let record = try #require(await store.load(original.conversationID, namespace: original.context.namespace))
        #expect(record.modelAttempts?.values.contains { $0.contains { $0.selection == .fallback && $0.phase == phase } } == true)
    }

    @Test(.timeLimit(.minutes(1)))
    func rowlessQueryUsesReadGuaranteeAndExplicitActionRetainsOriginalReceipt() async throws {
        let original = try identity(), host = SyntheticFixtureHost(context: original.context)
        let store = HanlinInMemoryConversationStore(), session = HanlinAgentSession(identity: original, host: host, store: store)
        var profile = profile(fallback: false); profile.defaultToolExposure = .direct
        let catalog = try await session.hostCatalog(for: profile)
        let read = try #require(catalog.tools.first { $0.writeGuarantee == .readOnly })
        let write = try #require(catalog.tools.first { $0.writeGuarantee != .readOnly })
        var reserved = Set<UUID>()
        session.onRunStarted = { identity, run in #expect(identity == original); reserved.insert(run) }
        let query = try await session.executeHostOperation(logicalToolID: read.route.logicalToolID,
            arguments: .object(["text": .string("Real read")]), invocationID: UUID(), profile: profile,
            purpose: .query, expectedCatalogRevision: catalog.revision)
        #expect(query.receipt.effectState == .confirmedNoEffect)
        do {
            _ = try await session.executeHostOperation(logicalToolID: write.route.logicalToolID,
                arguments: .object(["text": .string("A name or argument cannot promote a query")]),
                invocationID: UUID(), profile: profile, purpose: .query, expectedCatalogRevision: catalog.revision)
            Issue.record("Automatic Home query dispatched a mutating tool")
        } catch let failure as HanlinAgentHostOperationFailure { #expect(failure.effectState == .notDispatched) }
        #expect(await host.executions == 1)
        #expect(await host.nativeWrites == 0)
        let id = UUID()
        let action = try await session.executeHostOperation(logicalToolID: write.route.logicalToolID,
            arguments: .object(["text": .string("Explicit action")]), invocationID: id, profile: profile,
            purpose: .explicitAction, expectedCatalogRevision: catalog.revision)
        #expect(action.receipt.effectState == .confirmedCommitted && reserved.contains(action.runID))
        do {
            _ = try await session.executeHostOperation(logicalToolID: write.route.logicalToolID,
                arguments: .object(["text": .string("Do not replay")]), invocationID: id, profile: profile,
                purpose: .explicitAction, expectedCatalogRevision: catalog.revision)
            Issue.record("Original Home invocation was replayed")
        } catch let failure as HanlinAgentHostOperationFailure { #expect(failure.effectState == .notDispatched) }
        #expect(await host.nativeWrites == 1)
        let record = try #require(await store.load(original.conversationID, namespace: original.context.namespace))
        #expect(!record.entries.contains { if case .presentationReference = $0.payload { return true }; return false })
        #expect(record.entries.contains { if case .hostResultIdentity(_, let call) = $0.payload { return call.runID == action.runID }; return false })
    }

    @Test(.timeLimit(.minutes(1)))
    func homeAdmissionRevokedDuringPendingCASPreventsHostEffectAndDoesNotReplay() async throws {
        let original = try identity(), host = SyntheticFixtureHost(context: original.context), store = HomeFallbackGateStore(.pendingTool)
        let session = HanlinAgentSession(identity: original, host: host, store: store)
        var profile = profile(fallback: false); profile.defaultToolExposure = .direct
        let catalog = try await session.hostCatalog(for: profile)
        let tool = try #require(catalog.tools.first { $0.writeGuarantee != .readOnly })
        var admitted = true
        let frozenProfile = profile
        let task = Task { @MainActor () -> HanlinAgentHostOperationFailure? in
            do {
                _ = try await session.executeHostOperation(logicalToolID: tool.route.logicalToolID,
                    arguments: .object(["text": .string("Must not enter the original Host")]), invocationID: UUID(),
                    profile: frozenProfile, purpose: .explicitAction, expectedCatalogRevision: catalog.revision,
                    validateAdmission: { guard admitted else { throw HanlinHostError.staleContext } })
                return nil
            } catch { return error as? HanlinAgentHostOperationFailure }
        }
        defer { task.cancel(); Task { await store.release() } }
        await store.waitUntilHeld()
        admitted = false
        await store.release()
        #expect(await task.value != nil)
        #expect(await host.executions == 0)
        #expect(await host.nativeWrites == 0)
        let record = try #require(await store.load(original.conversationID, namespace: original.context.namespace))
        #expect(record.entries.contains { if case .toolCall = $0.payload { return true }; return false })
        #expect(!session.isRunning)
    }

    @Test(.timeLimit(.minutes(1)))
    func staleHomeCatalogCannotEnterReadAndHostRunPreservesExistingMetadata() async throws {
        let original = try identity(), host = SyntheticFixtureHost(context: original.context), store = HanlinInMemoryConversationStore()
        var profile = profile(fallback: false); profile.defaultToolExposure = .direct
        let home = state(original, profile: profile), oldRun = UUID()
        let attempt = HanlinModelAttemptEvent(sequence: 1, candidateID: UUID(), selection: .primary,
            step: 0, acquisitionIndex: 1, phase: .admitted, providerKind: "fixture", modelID: "primary")
        try await store.save(.init(namespace: original.context.namespace, conversationID: original.conversationID,
            revision: 0, modelAttempts: [oldRun: [attempt]], agentHomeStates: [home]), replacing: nil)
        let session = HanlinAgentSession(identity: original, host: host, store: store)
        let catalog = try await session.hostCatalog(for: profile)
        let tool = try #require(catalog.tools.first { $0.writeGuarantee == .readOnly })
        do {
            _ = try await session.executeHostOperation(logicalToolID: tool.route.logicalToolID,
                arguments: .object(["text": .string("Stale revision")]), invocationID: UUID(), profile: profile,
                purpose: .query, expectedCatalogRevision: .init(99))
            Issue.record("Home dispatch ignored its authored catalog revision")
        } catch let failure as HanlinAgentHostOperationFailure { #expect(failure.effectState == .notDispatched) }
        #expect(await host.executions == 0)
        _ = try await session.executeHostOperation(logicalToolID: tool.route.logicalToolID,
            arguments: .object(["text": .string("Current revision")]), invocationID: UUID(), profile: profile,
            purpose: .query, expectedCatalogRevision: catalog.revision)
        let current = try #require(await store.load(original.conversationID, namespace: original.context.namespace))
        #expect(current.agentHomeStates == [home] && current.modelAttempts == [oldRun: [attempt]])
    }
}
