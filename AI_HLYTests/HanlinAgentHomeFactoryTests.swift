import Foundation
import HanlinAgentCore
import HanlinChatCore
import HanlinHostContracts
import HanlinPlatformContracts
import SwiftData
import Testing
@testable import AI_Hanlin

@MainActor
private final class HomeFactorySignal {
    private var signalled = false
    private var waiters: [CheckedContinuation<Void, Never>] = []
    func wait() async {
        if signalled { return }
        await withCheckedContinuation { waiters.append($0) }
    }
    func signal() {
        signalled = true
        let pending = waiters; waiters.removeAll()
        for waiter in pending { waiter.resume() }
    }
}

@MainActor
private final class HomeFactoryGate {
    let entered = HomeFactorySignal()
    private var released = false
    private var continuation: CheckedContinuation<Void, Never>?
    private(set) var emergencyCleanupFired = false

    func pause() async {
        await withCheckedContinuation { value in
            if released { value.resume() }
            else { continuation = value }
            entered.signal()
        }
    }
    func release() {
        released = true
        continuation?.resume(); continuation = nil
    }
    func watchdog() -> Task<Void, Never> {
        Task { @MainActor [self] in
            do { try await Task.sleep(for: .seconds(5)) } catch { return }
            emergencyCleanupFired = true
            release(); entered.signal()
        }
    }
}

@MainActor
private final class HomeFactoryFixture {
    let container: ModelContainer
    let conversation: ChatRecords
    let conversationID: UUID
    let sceneID = UUID()
    let temporary: Bool
    let profile: HanlinAgentProfile
    var selectedProfile: HanlinAgentProfile
    let owner = HanlinAppAgentSessionOwner()
    var context: ModelContext { container.mainContext }

    init(temporary: Bool = false, profile suppliedProfile: HanlinAgentProfile? = nil) throws {
        self.temporary = temporary
        container = try ModelContainer(for: HanlinApplicationContext.schema,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        conversation = ChatRecords(name: "Original rowless Home factory", type: "chat")
        conversationID = try #require(conversation.id)
        if !temporary { container.mainContext.insert(conversation); try container.mainContext.save() }
        let original = suppliedProfile ?? HanlinAgentProfile(name: "Actual Home profile",
            model: .init(provider: "fixture", modelID: "not-acquired"), defaultToolExposure: .direct)
        profile = original; selectedProfile = original
    }

    func requireProfile() throws {
        guard selectedProfile == profile else { throw HanlinHostError.staleContext }
    }

    func emptyAdapter(profile: HanlinAgentProfile? = nil) throws -> HanlinAISDKToolAdapter {
        let authority = try HanlinCanonicalToolAuthority.build(nativeSources: [], mcpTools: [])
        let executors = AssistantToolBridge.Executors(executeNative: { _, _, _, _ in
            Issue.record("Home preparation dispatched a native tool")
            return .init(modelText: "Unexpected dispatch", outcome: .failed)
        }, executeScripting: { _, _ in
            Issue.record("Home preparation dispatched a script")
            return .init(modelText: "Unexpected dispatch", outcome: .failed)
        })
        return .init(session: .init(chatID: conversationID.uuidString, isTemporaryChat: temporary,
                                   agentProfile: profile ?? self.profile),
            preparedTools: .init(authority: authority, executors: executors), modelContext: context)
    }

    func searchAdapter(execute: @escaping @MainActor (NativeToolExecutionContext) async -> NativeToolResult)
        throws -> HanlinAISDKToolAdapter {
        // Use the existing declared read-only legacy source and original Host executor.
        // Only its network operation is controlled; no Session/Host/dispatcher is replaced.
        let source = try #require(LegacyToolCanonicalAdapter.sources(memoryEnabled: false, mapEnabled: false,
            calendarEnabled: false, searchEnabled: true, knowledgeEnabled: false, codeEnabled: false,
            healthEnabled: false, weatherEnabled: false, canvasEnabled: false).first { $0.toolName == "search_online" })
        let authority = try HanlinCanonicalToolAuthority.build(nativeSources: [], mcpTools: [], legacySources: [source])
        let executors = AssistantToolBridge.Executors(executeNative: { _, _, _, _ in
            Issue.record("Original legacy query escaped into another executor")
            return .init(modelText: "Unexpected dispatch", outcome: .failed)
        }, executeScripting: { _, _ in
            Issue.record("Original legacy query escaped into a script")
            return .init(modelText: "Unexpected dispatch", outcome: .failed)
        }, executeLegacy: { name, _, context in
            #expect(name == "search_online")
            return await execute(context)
        })
        return .init(session: .init(chatID: conversationID.uuidString, isTemporaryChat: temporary, agentProfile: profile),
            preparedTools: .init(authority: authority, executors: executors, legacySources: [source]), modelContext: context)
    }

    func prepare(_ builder: @escaping @MainActor (HanlinAppAgentSessionOwner.HomePreparation) async throws -> HanlinAISDKToolAdapter)
        async throws -> HanlinAppAgentSessionOwner.HomeBinding {
        try await owner.prepareAgentHome(conversation: conversation, conversationID: conversationID, sceneID: sceneID,
            temporary: temporary, modelContext: context, profile: profile, prepareToolAdapter: builder,
            requireCurrentProfile: { [weak self] in
                guard let self else { throw HanlinHostError.staleContext }
                try self.requireProfile()
            })
    }

    func query(_ binding: HanlinAppAgentSessionOwner.HomeBinding, invocationID: UUID = UUID()) async throws
        -> HanlinAgentHostOperationResult {
        let catalog = try await owner.agentHomeCatalog(binding)
        let tool = try #require(catalog.tools.first { $0.route.alias == "search_online" })
        #expect(tool.writeGuarantee == .readOnly)
        return try await owner.readHomeQuery(binding, logicalToolID: tool.route.logicalToolID,
            catalogRevision: catalog.revision,
            arguments: .object(["query": .string("Original Home query אבג"),
                "progress_summary": .string("Reading original source"), "result_presentation": .string("card")]),
            invocationID: invocationID)
    }

    func prepareAPI(modelFactory: @escaping () -> HanlinChatEngine) async throws
        -> (APIManager, HanlinAppAgentSessionOwner.HomeBinding) {
        let flags = UserInfo(useMemory: true, useMap: false, useCalendar: false, useSearch: false,
            useKnowledge: false, useCode: false, useHealth: false, useWeather: false, useCanvas: false)
        flags.useCrossMemory = false
        context.insert(flags); try context.save()
        let api = APIManager(context: context, chatEngineFactory: modelFactory,
            agentSessionOwner: owner, expectedAgentProfile: profile)
        let binding = try await api.prepareAgentHome(conversation: conversation, conversationID: conversationID,
            sceneID: sceneID, temporary: temporary, profile: profile, localeIdentifier: "en",
            requireCurrentProfile: { [weak self] in
                guard let self else { throw HanlinHostError.staleContext }
                try self.requireProfile()
            })
        return (api, binding)
    }
}

@Suite(.serialized)
@MainActor
struct HanlinAgentHomeFactoryTests {
    private func withFixture(temporary: Bool = false,
                             _ operation: (HomeFactoryFixture) async throws -> Void) async throws {
        let fixture = try HomeFactoryFixture(temporary: temporary)
        do { try await operation(fixture) }
        catch { try? await fixture.owner.invalidateAndDrain(); throw error }
        try await fixture.owner.invalidateAndDrain()
    }

    @Test(.timeLimit(.minutes(1)), arguments: [false, true])
    func builderReceivesOriginalRowlessPreparationAndGrantExpiresAtInstallation(temporary: Bool) async throws {
        try await withFixture(temporary: temporary) { fixture in
            var captured: HanlinAppAgentSessionOwner.HomePreparation?
            let binding = try await fixture.prepare { preparation in
                try preparation.requireCurrent()
                #expect(preparation.request.conversation === fixture.conversation)
                #expect(preparation.request.conversationID == fixture.conversationID)
                #expect(preparation.request.sceneID == fixture.sceneID && preparation.request.rowID == nil)
                #expect(preparation.request.temporary == temporary && preparation.profile == fixture.profile)
                try fixture.owner.requireDataAccess(preparation.access, request: preparation.request, modelContext: fixture.context)
                #expect(fixture.owner.session == nil && (fixture.conversation.messages?.isEmpty ?? true))
                captured = preparation
                return try fixture.emptyAdapter()
            }
            let preparation = try #require(captured)
            #expect(binding.session == fixture.owner.session?.identity)
            #expect(try fixture.owner.agentHomeProfile(binding) == fixture.profile)
            #expect(fixture.owner.bindings.isEmpty && fixture.owner.session?.isRunning == false)
            #expect(throws: HanlinHostError.staleContext) { try preparation.requireCurrent() }
            #expect(throws: HanlinHostError.staleContext) {
                try fixture.owner.requireDataAccess(preparation.access, request: preparation.request, modelContext: fixture.context)
            }
            #expect(fixture.conversation.agentSDKRecordData == nil && (fixture.conversation.messages?.isEmpty ?? true))
            // Full snapshot identity matters even if display ID/revision were reused.
            fixture.selectedProfile.instructions = "A different snapshot with unchanged ID/revision"
            #expect(throws: HanlinHostError.staleContext) { try fixture.owner.agentHomeProfile(binding) }
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func suspendedBuilderRejectsRevokedProfileAndReleasesOriginalLease() async throws {
        try await withFixture { fixture in
            let gate = HomeFactoryGate(), watchdog = gate.watchdog()
            defer { watchdog.cancel(); gate.release() }
            let preparation = Task { @MainActor in
                try await fixture.prepare { captured in
                    try captured.requireCurrent()
                    await gate.pause()
                    return try fixture.emptyAdapter()
                }
            }
            await gate.entered.wait()
            fixture.selectedProfile.revision += 1
            gate.release()
            do { _ = try await preparation.value; Issue.record("A revoked profile installed a Home") }
            catch { #expect(error as? HanlinHostError == .staleContext) }
            let lease = try HanlinConversationRunLease.acquire(container: fixture.container, conversationID: fixture.conversationID)
            lease.release()
            #expect(!gate.emergencyCleanupFired && fixture.owner.session == nil)
            #expect(fixture.conversation.agentSDKRecordData == nil && (fixture.conversation.messages?.isEmpty ?? true))
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func cancellationJoinsExactBuilderAndOldCompletionCannotRetireReplacement() async throws {
        try await withFixture { fixture in
            let gate = HomeFactoryGate(), watchdog = gate.watchdog()
            defer { watchdog.cancel(); gate.release() }
            var oldPreparation: HanlinAppAgentSessionOwner.HomePreparation?
            let first = Task { @MainActor in
                try await fixture.prepare { preparation in
                    oldPreparation = preparation
                    await gate.pause()
                    return try fixture.emptyAdapter()
                }
            }
            await gate.entered.wait()
            fixture.owner.cancel()
            let drainStarted = HomeFactorySignal()
            var drained = false, replacementEntered = false
            let drain = Task { @MainActor in
                drainStarted.signal()
                try await fixture.owner.invalidateAndDrain()
                drained = true
            }
            await drainStarted.wait()
            #expect(!drained)
            let replacement = Task { @MainActor in
                try await fixture.prepare { preparation in
                    try preparation.requireCurrent()
                    replacementEntered = true
                    return try fixture.emptyAdapter()
                }
            }
            #expect(!replacementEntered)
            gate.release()
            do { _ = try await first.value; Issue.record("Cancelled old builder installed its binding") }
            catch { #expect(error is CancellationError || error as? HanlinHostError == .staleContext) }
            try await drain.value
            let binding = try await replacement.value
            try fixture.owner.requireAgentHome(binding)
            #expect(drained && replacementEntered && !gate.emergencyCleanupFired)
            #expect(throws: HanlinHostError.staleContext) { try #require(oldPreparation).requireCurrent() }
            #expect(fixture.owner.session?.identity == binding.session && fixture.owner.bindings.isEmpty)
            #expect(fixture.conversation.messages?.isEmpty ?? true)
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func actualHostCallsCaptureDistinctEpochsAndRejectMountOrPriorCallScopes() async throws {
        try await withFixture { fixture in
            var binding: HanlinAppAgentSessionOwner.HomeBinding?
            var mount: HanlinAppAgentSessionOwner.HomePreparation?
            var scopes: [HanlinAppAgentSessionOwner.HomeOperationScope] = []
            var escapedCapabilities: AssistantCapabilitySession?
            var escapedCallID: String?
            let prepared = try await fixture.prepare { preparation in
                mount = preparation
                return try fixture.searchAdapter { [weak fixture] context in
                    guard let fixture, let binding, let capabilities = context.capabilitySession,
                          let callID = context.toolCallID else {
                        Issue.record("Original Host correlation was missing")
                        return .init(modelText: "Missing correlation", outcome: .failed)
                    }
                    do {
                        let scope = try fixture.owner.captureAgentHomeOperation(binding, capabilitySession: capabilities,
                            callID: callID, modelContext: fixture.context)
                        try fixture.owner.requireAgentHomeOperation(scope)
                        #expect(scope.request.rowID == nil && scope.request.conversation === fixture.conversation)
                        #expect(scope.call.session == binding.session && scope.profile == fixture.profile)
                        #expect(scope.call.runID == fixture.owner.session?.currentRunID)
                        #expect(scope.access != mount?.access)
                        for previous in scopes {
                            #expect(previous.call.runID != scope.call.runID && previous.access != scope.access)
                            #expect(throws: HanlinHostError.staleContext) { try fixture.owner.requireAgentHomeOperation(previous) }
                        }
                        let parent = try fixture.owner.delegationParent(uiRunID: scope.request.uiRunID)
                        let childStore = try fixture.owner.workflowStore(id: UUID(), parent: parent,
                            request: scope.request, modelContext: fixture.context, access: scope.access)
                        #expect(childStore.namespace == scope.access.namespace)
                        if let mount {
                            #expect(throws: HanlinHostError.staleContext) {
                                _ = try fixture.owner.workflowStore(id: UUID(), parent: parent, request: scope.request,
                                    modelContext: fixture.context, access: mount.access)
                            }
                        }
                        scopes.append(scope); escapedCapabilities = capabilities; escapedCallID = callID
                        return .init(modelText: "Original query receipt", outcome: .succeeded)
                    } catch {
                        Issue.record("Original current Home scope was rejected: \(error)")
                        return .init(modelText: "Scope rejected", outcome: .failed)
                    }
                }
            }
            binding = prepared
            let first = try await fixture.query(prepared)
            let second = try await fixture.query(prepared)
            #expect(first.runID != second.runID && scopes.count == 2)
            #expect(first.session == prepared.session && second.session == prepared.session)
            for scope in scopes {
                #expect(throws: HanlinHostError.staleContext) { try fixture.owner.requireAgentHomeOperation(scope) }
            }
            #expect(throws: HanlinHostError.staleContext) {
                _ = try fixture.owner.captureAgentHomeOperation(prepared, capabilitySession: #require(escapedCapabilities),
                    callID: #require(escapedCallID), modelContext: fixture.context)
            }
            #expect(fixture.owner.bindings.isEmpty && (fixture.conversation.messages?.isEmpty ?? true))
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func cancelledHomeCallRevokesCapturedScopeAndJoinsItsOriginalExecutor() async throws {
        try await withFixture { fixture in
            let gate = HomeFactoryGate(), watchdog = gate.watchdog()
            defer { watchdog.cancel(); gate.release() }
            var binding: HanlinAppAgentSessionOwner.HomeBinding?
            var captured: HanlinAppAgentSessionOwner.HomeOperationScope?
            var executorReturned = false
            let prepared = try await fixture.prepare { _ in
                try fixture.searchAdapter { [weak fixture] context in
                    guard let fixture, let binding, let capabilities = context.capabilitySession, let callID = context.toolCallID else {
                        Issue.record("Missing actual original Host callback")
                        return .init(modelText: "Missing original callback", outcome: .failed)
                    }
                    do {
                        captured = try fixture.owner.captureAgentHomeOperation(binding, capabilitySession: capabilities,
                            callID: callID, modelContext: fixture.context)
                        await gate.pause()
                        executorReturned = true
                        do {
                            try fixture.owner.requireAgentHomeOperation(#require(captured))
                            Issue.record("A cancelled original Host call retained data authority")
                        } catch { #expect(error is CancellationError || error as? HanlinHostError == .staleContext) }
                        return .init(modelText: "Original controlled executor has joined", outcome: .succeeded)
                    } catch {
                        Issue.record("Scope capture failed before controlled admission: \(error)")
                        return .init(modelText: "Admission failed", outcome: .failed)
                    }
                }
            }
            binding = prepared
            let invocation = UUID()
            let call = Task { @MainActor in try await fixture.query(prepared, invocationID: invocation) }
            await gate.entered.wait()
            let cancellationStarted = HomeFactorySignal()
            var joined = false
            let cancellation = Task { @MainActor in
                cancellationStarted.signal()
                try await fixture.owner.cancelAgentHomeInvocation(prepared, invocationID: invocation)
                joined = true
            }
            await cancellationStarted.wait()
            #expect(!joined && !executorReturned)
            #expect(throws: HanlinHostError.staleContext) { try fixture.owner.requireAgentHomeOperation(#require(captured)) }
            gate.release()
            try await cancellation.value
            do { _ = try await call.value; Issue.record("Cancelled Home query reported live success") }
            catch { #expect(error is HanlinAgentHostOperationFailure || error is CancellationError) }
            #expect(joined && executorReturned && !gate.emergencyCleanupFired)
            #expect(fixture.owner.session?.isRunning == false && fixture.owner.bindings.isEmpty)
            #expect(fixture.conversation.messages?.isEmpty ?? true)
        }
    }

    @Test(.timeLimit(.minutes(1)), arguments: [false, true])
    func builderReentrantInvalidationRevokesWithoutJoiningItself(explicitDrain: Bool) async throws {
        let fixture = try HomeFactoryFixture()
        let deadline = HomeFactoryGate(), watchdog = deadline.watchdog()
        defer { watchdog.cancel(); deadline.release() }
        var returned = false, builderReturned = false
        let work = Task { @MainActor in
            defer { returned = true; deadline.entered.signal() }
            do {
                _ = try await fixture.prepare { preparation in
                    try preparation.requireCurrent()
                    if explicitDrain {
                        do {
                            try await fixture.owner.invalidateAndDrain()
                            Issue.record("A builder awaited its own retirement")
                        } catch { #expect(error as? HanlinHostError == .unresolvedWrite) }
                    } else { await fixture.owner.invalidate() }
                    builderReturned = true
                    do {
                        try preparation.requireCurrent()
                        Issue.record("Reentrant invalidation retained the preparation grant")
                    } catch { #expect(error is CancellationError || error as? HanlinHostError == .staleContext) }
                    return try fixture.emptyAdapter()
                }
                Issue.record("A revoked reentrant builder installed a binding")
            } catch { #expect(error is CancellationError || error as? HanlinHostError == .staleContext) }
        }
        await deadline.entered.wait()
        // A failing predecessor must report a bounded failure, not make the test
        // itself join the demonstrated cyclic dependency during cleanup.
        guard returned else { work.cancel(); Issue.record("Original builder self-joined"); return }
        await work.value
        try await fixture.owner.invalidateAndDrain()
        let lease = try HanlinConversationRunLease.acquire(container: fixture.container, conversationID: fixture.conversationID)
        lease.release()
        #expect(builderReturned && !deadline.emergencyCleanupFired && fixture.owner.session == nil)
        #expect(fixture.conversation.agentSDKRecordData == nil && (fixture.conversation.messages?.isEmpty ?? true))
    }

    @Test(.timeLimit(.minutes(1)))
    func receiptRecoveryPreservesOriginalIdentityAcrossDuplicateAndReopen() async throws {
        try await withFixture { fixture in
            var dispatches = 0
            let binding = try await fixture.prepare { _ in
                try fixture.searchAdapter { _ in dispatches += 1; return .init(modelText: "Original retained output אבג", outcome: .succeeded) }
            }
            let missing = try await fixture.owner.agentHomeInvocationReceipt(binding, invocationID: UUID())
            #expect(missing.status == .missing && missing.effectState == .uncertain && missing.result == nil && missing.output == nil)
            let invocation = UUID()
            let completed = try await fixture.query(binding, invocationID: invocation)
            let retained = try await fixture.owner.agentHomeInvocationReceipt(binding, invocationID: invocation)
            let original = try #require(retained.result)
            #expect(retained.status == .retained && retained.effectState == completed.receipt.effectState)
            #expect(original.call.session == completed.session && original.call.runID == completed.runID)
            #expect(original.result == completed.receipt.metadataReceipt())
            #expect(retained.workflowReceipt?.session == completed.session && retained.workflowReceipt?.runID == completed.runID)
            #expect(retained.output == .string(completed.output.modelText))
            do { _ = try await fixture.query(binding, invocationID: invocation); Issue.record("Duplicate Home invocation was replayed") }
            catch { #expect(error is HanlinAgentHostOperationFailure) }
            let duplicate = try await fixture.owner.agentHomeInvocationReceipt(binding, invocationID: invocation)
            #expect(duplicate.result?.resultID == original.resultID && duplicate.result?.call == original.call)
            #expect(duplicate.effectState == retained.effectState && dispatches == 1)

            try await fixture.owner.releaseAgentHome(binding)
            try await fixture.owner.invalidateAndDrain()
            let reopened = try await fixture.prepare { _ in try fixture.searchAdapter { _ in
                Issue.record("Receipt recovery dispatched a query"); return .init(modelText: "Unexpected dispatch", outcome: .failed)
            } }
            #expect(reopened.session != completed.session)
            let recovered = try await fixture.owner.agentHomeInvocationReceipt(reopened, invocationID: invocation)
            #expect(recovered.result?.resultID == original.resultID && recovered.result?.call == original.call)
            #expect(recovered.workflowReceipt == retained.workflowReceipt && recovered.output == retained.output)
            #expect(dispatches == 1 && fixture.owner.bindings.isEmpty && (fixture.conversation.messages?.isEmpty ?? true))
            do { _ = try await fixture.owner.agentHomeInvocationReceipt(binding, invocationID: invocation); Issue.record("Retired binding recovered a receipt") }
            catch { #expect(error as? HanlinHostError == .staleContext) }
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func inheritedBuilderMarkerExpiresAfterItsActualPreparationJoins() async throws {
        try await withFixture { fixture in
            let gate = HomeFactoryGate(), watchdog = gate.watchdog()
            defer { watchdog.cancel(); gate.release() }
            var later: Task<Void, Error>?
            let binding = try await fixture.prepare { _ in
                later = Task { @MainActor in
                    await gate.pause()
                    try await fixture.owner.invalidateAndDrain()
                }
                return try fixture.emptyAdapter()
            }
            try fixture.owner.requireAgentHome(binding)
            gate.release()
            try await #require(later).value
            #expect(!gate.emergencyCleanupFired && fixture.owner.session == nil)
            #expect(throws: HanlinHostError.staleContext) { try fixture.owner.requireAgentHome(binding) }
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func nestedOwnerBuilderCannotJoinAnActiveAncestorPreparation() async throws {
        let ancestor = try HomeFactoryFixture(), child = try HomeFactoryFixture()
        let deadline = HomeFactoryGate(), watchdog = deadline.watchdog()
        defer { watchdog.cancel(); deadline.release() }
        var returned = false, rejectedAncestorJoin = false
        let work = Task { @MainActor in
            defer { returned = true; deadline.entered.signal() }
            do {
                _ = try await ancestor.prepare { _ in
                    _ = try await child.prepare { _ in
                        do {
                            try await ancestor.owner.invalidateAndDrain()
                            Issue.record("Nested builder joined its active ancestor")
                        } catch {
                            #expect(error as? HanlinHostError == .unresolvedWrite)
                            rejectedAncestorJoin = true
                        }
                        return try child.emptyAdapter()
                    }
                    return try ancestor.emptyAdapter()
                }
                Issue.record("Revoked ancestor preparation installed a binding")
            } catch { #expect(error is CancellationError || error as? HanlinHostError == .staleContext) }
        }
        await deadline.entered.wait()
        guard returned else { work.cancel(); Issue.record("Nested original preparation self-joined"); return }
        await work.value
        try await ancestor.owner.invalidateAndDrain()
        try await child.owner.invalidateAndDrain()
        #expect(rejectedAncestorJoin && !deadline.emergencyCleanupFired)
        #expect(ancestor.owner.session == nil && child.owner.session == nil)
        #expect(ancestor.conversation.agentSDKRecordData == nil && child.conversation.agentSDKRecordData == nil)
    }

    @Test(.timeLimit(.minutes(1)), arguments: [false, true])
    func incompleteOrAmbiguousReceiptRetainsUncertainty(duplicateIdentity: Bool) async throws {
        try await withFixture { fixture in
            let binding = try await fixture.prepare { _ in try fixture.searchAdapter { _ in
                .init(modelText: "Original receipt source", outcome: .succeeded)
            } }
            let invocation = UUID()
            _ = try await fixture.query(binding, invocationID: invocation)
            let store = HanlinAppConversationStore(context: fixture.context, conversation: fixture.conversation,
                namespace: binding.session.context.namespace, conversationID: fixture.conversationID, temporary: false)
            let record = try #require(try store.canonicalHistorySnapshot())
            let providerCallID = "workflow:" + invocation.uuidString.lowercased()
            var entries: [HanlinTranscriptEntry]
            if duplicateIdentity {
                let identity = try #require(record.entries.first { if case .hostResultIdentity = $0.payload { return true }; return false })
                entries = record.entries + [.init(runID: identity.runID, step: identity.step,
                    sequence: try #require(record.entries.last).sequence + 1, payload: identity.payload)]
            } else {
                entries = record.entries.filter { if case .toolCall(let id, _, _) = $0.payload { return id == providerCallID }; return false }
            }
            try await store.save(.init(namespace: record.namespace, conversationID: record.conversationID,
                revision: record.revision + 1, model: record.model, draft: record.draft, entries: entries,
                agentProfileSnapshots: record.agentProfileSnapshots, agentRunLineage: record.agentRunLineage,
                workflowRun: record.workflowRun, modelAttempts: record.modelAttempts, agentHomeStates: record.agentHomeStates),
                replacing: record.revision)
            let recovered = try await fixture.owner.agentHomeInvocationReceipt(binding, invocationID: invocation)
            #expect(recovered.status == (duplicateIdentity ? .ambiguous : .pending))
            #expect(recovered.effectState == .uncertain && recovered.result == nil && recovered.workflowReceipt == nil && recovered.output == nil)
            #expect(try store.canonicalHistorySnapshot()?.revision == record.revision + 1)
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func receiptRecoveryRejectsForeignBindingAndRevokedProfile() async throws {
        try await withFixture { fixture in
            let binding = try await fixture.prepare { _ in try fixture.searchAdapter { _ in
                .init(modelText: "Actual scoped receipt", outcome: .succeeded)
            } }
            let invocation = UUID()
            _ = try await fixture.query(binding, invocationID: invocation)
            try await withFixture { foreign in
                let foreignBinding = try await foreign.prepare { _ in try foreign.emptyAdapter() }
                do { _ = try await foreign.owner.agentHomeInvocationReceipt(binding, invocationID: invocation); Issue.record("A different Owner read this binding") }
                catch { #expect(error as? HanlinHostError == .staleContext) }
                do { _ = try await fixture.owner.agentHomeInvocationReceipt(foreignBinding, invocationID: invocation); Issue.record("A foreign binding read this receipt") }
                catch { #expect(error as? HanlinHostError == .staleContext) }
            }
            try await fixture.owner.releaseAgentHome(binding)
            let restricted = try await fixture.prepare { _ in try fixture.emptyAdapter() }
            do { _ = try await fixture.owner.agentHomeInvocationReceipt(restricted, invocationID: invocation); Issue.record("A removed current tool still authorized receipt payload access") }
            catch { #expect(error as? HanlinHostError == .denied) }
            fixture.selectedProfile.instructions = "Revoked full profile with unchanged revision"
            do { _ = try await fixture.owner.agentHomeInvocationReceipt(restricted, invocationID: invocation); Issue.record("Revoked profile read a retained payload") }
            catch { #expect(error as? HanlinHostError == .staleContext) }
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func originalAPIFactoryNeedsNoModelAndMemoryWriteRetainsActualOrigin() async throws {
        try await withFixture { fixture in
            var modelAcquisitions = 0
            let (api, binding) = try await fixture.prepareAPI {
                modelAcquisitions += 1
                Issue.record("Home mount acquired a chat engine")
                return AgentRuntimeUIAcceptanceProvider.makeChatEngine()
            }
            // The actual APIManager is retained until this binding's original drain.
            #expect(api.agentSessionOwner === fixture.owner && modelAcquisitions == 0)
            #expect(try fixture.owner.agentHomeProfile(binding) == fixture.profile)
            #expect(try fixture.context.fetch(FetchDescriptor<AllModels>()).isEmpty)
            #expect(try fixture.context.fetch(FetchDescriptor<APIKeys>()).isEmpty)
            #expect(fixture.conversation.agentSDKRecordData == nil && (fixture.conversation.messages?.isEmpty ?? true))
            #expect(!HanlinAgentProfileContext.$current.withValue(fixture.profile) { api.saveMemory(content: "Mount is not an invocation") })
            #expect(throws: HanlinHostError.staleContext) {
                _ = try api.credential(for: fixture.profile.model, namespace: binding.session.context.namespace)
            }
            var createdGrants: [UUID] = []
            fixture.owner.consent.onChange = { [weak fixture] request, choice in
                guard let fixture, choice == nil else { return }
                let previous = Set(HanlinToolApprovalStore.shared.grants.map(\.id))
                fixture.owner.consent.answer(id: request.id, allowed: true)
                if let scope = request.approvalScope {
                    createdGrants += HanlinToolApprovalStore.shared.grants
                        .filter { $0.scope == scope && !previous.contains($0.id) }.map(\.id)
                }
            }
            defer {
                fixture.owner.consent.onChange = nil
                for id in createdGrants { _ = HanlinToolApprovalStore.shared.revoke(id: id) }
            }
            let catalog = try await fixture.owner.agentHomeCatalog(binding)
            let tool = try #require(catalog.tools.first { $0.route.alias == "save_memory" })
            let invocation = UUID(), text = "Original rowless Home memory אבג"
            let result = try await fixture.owner.executeHomeAction(binding, logicalToolID: tool.route.logicalToolID,
                catalogRevision: catalog.revision,
                arguments: .object(["content": .string(text), "progress_summary": .string("Saving an original note")]),
                invocationID: invocation)
            #expect(result.receipt.effectState == .confirmedCommitted)
            let memories = try fixture.context.fetch(FetchDescriptor<MemoryArchive>())
            let memory = try #require(memories.count == 1 ? memories.first : nil)
            #expect(memory.content == text && memory.agentProfileID == fixture.profile.id)
            #expect(memory.originConversationID == fixture.conversationID && memory.agentScope == fixture.profile.memoryScope.rawValue)
            let origin = try JSONDecoder().decode(HanlinConversationNamespace.self, from: Data(try #require(memory.originNamespaceJSON).utf8))
            #expect(origin == binding.session.context.namespace)
            #expect(!HanlinAgentProfileContext.$current.withValue(fixture.profile) { api.saveMemory(content: "A finished call has no write grant") })
            #expect(try fixture.context.fetch(FetchDescriptor<MemoryArchive>()).count == 1)
            #expect(modelAcquisitions == 0 && fixture.owner.bindings.isEmpty && (fixture.conversation.messages?.isEmpty ?? true))
            let record = try JSONDecoder().decode(HanlinConversationRecord.self, from: #require(fixture.conversation.agentSDKRecordData))
            #expect(record.conversationID == fixture.conversationID && record.agentProfileSnapshots?[result.runID] == fixture.profile)
            try await fixture.owner.releaseAgentHome(binding)
            #expect(!HanlinAgentProfileContext.$current.withValue(fixture.profile) { api.saveMemory(content: "Released binding") })
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func originalAPIMemoryWriteDoesNotCrossProfileRevocationAtConsent() async throws {
        try await withFixture { fixture in
            var modelAcquisitions = 0
            let (api, binding) = try await fixture.prepareAPI {
                modelAcquisitions += 1
                Issue.record("Home action acquired a model")
                return AgentRuntimeUIAcceptanceProvider.makeChatEngine()
            }
            let gate = HomeFactoryGate(), watchdog = gate.watchdog()
            var consent: HanlinAppToolConsent.Request?
            fixture.owner.consent.onChange = { request, choice in
                guard choice == nil else { return }
                consent = request; gate.entered.signal()
            }
            let priorGrants = Set(HanlinToolApprovalStore.shared.grants.map(\.id))
            defer {
                watchdog.cancel(); gate.release(); fixture.owner.consent.onChange = nil
                if let scope = consent?.approvalScope {
                    for grant in HanlinToolApprovalStore.shared.grants where grant.scope == scope && !priorGrants.contains(grant.id) {
                        _ = HanlinToolApprovalStore.shared.revoke(id: grant.id)
                    }
                }
            }
            let catalog = try await fixture.owner.agentHomeCatalog(binding)
            let tool = try #require(catalog.tools.first { $0.route.alias == "save_memory" })
            let invocation = UUID()
            // This case must actually suspend at the original consent boundary.
            // A test process with an existing user's matching grant is not an
            // eligible fixture; fail explicitly instead of revoking that grant.
            let namespace = binding.session.context.namespace
            try #require(!HanlinToolApprovalStore.shared.grants.contains {
                $0.scope.app == namespace.app && $0.scope.account == namespace.account
                    && $0.scope.workspace == namespace.workspace
                    && $0.scope.providerID == tool.route.logicalToolID.providerInstanceID.rawValue
                    && $0.scope.toolID == tool.route.logicalToolID.localToolID.rawValue
            }, "The original consent fixture requires an isolated test process without a pre-existing matching grant")
            let operation = Task { @MainActor in
                try await fixture.owner.executeHomeAction(binding, logicalToolID: tool.route.logicalToolID,
                    catalogRevision: catalog.revision,
                    arguments: .object(["content": .string("Revoked before original memory execution"),
                        "progress_summary": .string("Saving original memory")]), invocationID: invocation)
            }
            await gate.entered.wait()
            guard let consent else {
                operation.cancel()
                try await fixture.owner.cancelAgentHomeInvocation(binding, invocationID: invocation)
                _ = await operation.result
                Issue.record("Original consent was not reached"); return
            }
            #expect(try fixture.context.fetch(FetchDescriptor<MemoryArchive>()).isEmpty)
            fixture.selectedProfile.instructions = "The admitted profile snapshot was revoked"
            fixture.owner.consent.answer(id: consent.id, allowed: true)
            do { _ = try await operation.value; Issue.record("Revoked profile wrote memory") }
            catch { #expect(error is HanlinAgentHostOperationFailure || error as? HanlinHostError == .staleContext) }
            #expect(try fixture.context.fetch(FetchDescriptor<MemoryArchive>()).isEmpty)
            #expect(!HanlinAgentProfileContext.$current.withValue(fixture.profile) { api.saveMemory(content: "Revoked stale callback") })
            #expect(modelAcquisitions == 0 && !gate.emergencyCleanupFired)
            #expect(fixture.owner.session?.isRunning == false && (fixture.conversation.messages?.isEmpty ?? true))
        }
    }
}


// Share the original provider suite's serialization because the original URLProtocol
// fixture owns a finite response queue. Session, APIManager, workflow and memory
// execution all remain production implementations.
extension ProductionProviderConformanceTests {
    @Test(.timeLimit(.minutes(1)), arguments: ["retained", "current"])
    func originalAPIDelegationExecutesSelectedVersionsOwnWorkflow(selection: String) async throws {
        let marker = UUID().uuidString
        let retainedText = "Retained workflow note אבג " + marker
        let currentText = "Current workflow note אבג " + marker
        let workflow = HanlinAgentWorkflowDefinition(title: "Original memory workflow", steps: [
            .init(id: "save", title: "Save original memory", kind: .tool,
                reference: .init(kind: .tool,
                    sourceID: LegacyToolCanonicalAdapter.providerInstanceIDString, capabilityID: "save_memory"),
                arguments: .object([
                    "content": .literal(.string(retainedText)),
                    "progress_summary": .literal(.string("Saving the selected version's original memory"))
                ]))
        ])
        let retained = HanlinAgentProfile(name: "Retained child", instructions: "Retained instructions " + marker,
            model: .init(provider: "CONFORMANCE", modelID: "conformance-model"),
            defaultToolExposure: .direct, workflows: [workflow])
        let parent = HanlinAgentProfile(name: "Original Home parent",
            model: retained.model, defaultToolExposure: .direct,
            children: [.init(agentID: retained.id, revision: selection == "retained" ? 1 : nil)])
        let fixture = try HomeFactoryFixture(profile: parent)
        defer { ProductionConformanceURLProtocol.reset() }
        do {
            let base = AllModels(name: retained.model.modelID, displayName: "Original provider",
                position: 0, company: retained.model.provider, supportsTextGen: true, supportsToolUse: true)
            fixture.context.insert(base)
            fixture.context.insert(APIKeys(name: "Original conformance credential", company: "CONFORMANCE",
                key: ProductionConformanceFixtures.secretAPIKey,
                requestURL: ProductionConformanceFixtures.endpointURL, apiType: .openAI))
            try fixture.context.save()
            let row = AllModels(id: retained.id, name: "conformance-model_agent_" + retained.id.uuidString,
                displayName: retained.name, identity: "agent", position: 1, company: "CONFORMANCE")
            try row.setAgentProfile(retained, in: fixture.context)
            fixture.context.insert(row); try fixture.context.save()
            var edited = retained
            edited.instructions = "Current instructions " + marker
            edited.workflows[0].revision = 2
            edited.workflows[0].steps[0].arguments = .object([
                "content": .literal(.string(currentText)),
                "progress_summary": .literal(.string("Saving the current version's original memory"))
            ])
            try row.setAgentProfile(edited, in: fixture.context); try fixture.context.save()
            let current = try #require(try row.agentProfileSnapshot())
            try #require(current.revision == 2)
            // Home is rowless, but its saved parent profile still owns the original
            // durable authority. An unpersisted fixture profile must fail closed.
            let parentRow = AllModels(id: parent.id, name: "conformance-model_agent_" + parent.id.uuidString,
                displayName: parent.name, identity: "agent", position: 2, company: "CONFORMANCE")
            try parentRow.setAgentProfile(parent, in: fixture.context)
            fixture.context.insert(parentRow); try fixture.context.save()
            try #require(try parentRow.agentProfileSnapshot() == parent)
            try HanlinAgentAssistantToolExports.requireCurrent(parent, context: fixture.context)
            let expected = selection == "retained" ? retained : current
            let historyBefore = try row.agentVersionHistory()
            try #require(historyBefore.snapshots == [retained])
            let workflowRunID = UUID(), delegationID = UUID(), homeInvocationID = UUID()
            let toolCallID = "selected-workflow-" + marker
            let workflowToolName = HanlinAgentWorkflowTools.managementName
            let expectedModelID = retained.model.modelID
            let validateProvider: ProductionConformanceURLProtocol.RequestValidator = { round, request, bytes in
                guard (0...1).contains(round), request.httpMethod == "POST",
                      request.url?.absoluteString == ProductionConformanceFixtures.endpointURL,
                      let body = try JSONSerialization.jsonObject(with: bytes) as? [String: Any],
                      body["model"] as? String == expectedModelID,
                      let tools = body["tools"] as? [[String: Any]],
                      tools.contains(where: { ($0["function"] as? [String: Any])?["name"] as? String == workflowToolName })
                else { throw URLError(.badServerResponse) }
                if round == 1 {
                    guard let messages = body["messages"] as? [[String: Any]],
                          messages.contains(where: {
                              $0["role"] as? String == "tool" && $0["tool_call_id"] as? String == toolCallID
                          })
                    else { throw URLError(.badServerResponse) }
                }
            }
            ProductionConformanceURLProtocol.configure(responses: [
                ProductionConformanceFixtures.sseToolCall(id: toolCallID,
                    name: HanlinAgentWorkflowTools.managementName, arguments: [
                        "operation": "run", "workflowID": workflow.id.uuidString,
                        "runID": workflowRunID.uuidString,
                        "expectedRevision": expected.workflows[0].revision,
                        "inputs": [:] as [String: String],
                        "progress_summary": "Running the selected saved workflow"
                    ]),
                ProductionConformanceFixtures.sseFinalAnswer("Original child workflow completed")
            ], validators: [0: validateProvider, 1: validateProvider])
            let configuration = URLSessionConfiguration.ephemeral
            configuration.protocolClasses = [ProductionConformanceURLProtocol.self]
            var modelAcquisitions = 0
            let (api, binding) = try await fixture.prepareAPI {
                modelAcquisitions += 1
                return HanlinChatEngine(sessionConfiguration: configuration)
            }
            try #require(api.agentSessionOwner === fixture.owner && modelAcquisitions == 0)
            var createdGrants: [UUID] = []
            fixture.owner.consent.onChange = { [weak fixture] request, choice in
                guard let fixture, choice == nil else { return }
                let previous = Set(HanlinToolApprovalStore.shared.grants.map(\.id))
                fixture.owner.consent.answer(id: request.id, allowed: true)
                if let scope = request.approvalScope {
                    createdGrants += HanlinToolApprovalStore.shared.grants
                        .filter { $0.scope == scope && !previous.contains($0.id) }.map(\.id)
                }
            }
            defer {
                fixture.owner.consent.onChange = nil
                for id in createdGrants { _ = HanlinToolApprovalStore.shared.revoke(id: id) }
            }
            let catalog = try await fixture.owner.agentHomeCatalog(binding)
            let delegation = try #require(catalog.tools.first {
                $0.route.alias == HanlinAgentAssistantToolExports.delegationName
            })
            _ = try await fixture.owner.executeHomeAction(binding,
                logicalToolID: delegation.route.logicalToolID, catalogRevision: catalog.revision,
                arguments: .object([
                    "agents": .array([.object([
                        "id": .string(delegationID.uuidString),
                        "agent_id": .string(retained.id.uuidString),
                        "task": .string("Run your saved memory workflow through the original workflow tool.")
                    ])]),
                    "progress_summary": .string("Delegating to the configured child")
                ]), invocationID: homeInvocationID)
            try #require(ProductionConformanceURLProtocol.validationErrors().isEmpty)
            let bodies = ProductionConformanceURLProtocol.allBodies()
            try #require(bodies.count == 2)
            #expect(modelAcquisitions == 1,
                "Only the delegated provider engine is acquired; Home and the native workflow step acquire none.")
            let initial = try #require(JSONSerialization.jsonObject(with: bodies[0]) as? [String: Any])
            #expect(initial["model"] as? String == retained.model.modelID)
            let messages = try #require(initial["messages"] as? [[String: Any]])
            let text = String(decoding: try JSONSerialization.data(withJSONObject: messages), as: UTF8.self)
            #expect(text.contains(expected.instructions))
            let continuation = try #require(JSONSerialization.jsonObject(with: bodies[1]) as? [String: Any])
            let continuationMessages = try #require(continuation["messages"] as? [[String: Any]])
            #expect(continuationMessages.contains {
                $0["role"] as? String == "tool" && $0["tool_call_id"] as? String == toolCallID
            })
            let memories = try fixture.context.fetch(FetchDescriptor<MemoryArchive>())
            let memory = try #require(memories.count == 1 ? memories.first : nil)
            #expect(memory.content == (selection == "retained" ? retainedText : currentText))
            #expect(memory.agentProfileID == retained.id && memory.originConversationID == fixture.conversationID)
            #expect(memory.agentScope == expected.memoryScope.rawValue)
            let namespace = try JSONDecoder().decode(HanlinConversationNamespace.self,
                from: Data(try #require(memory.originNamespaceJSON).utf8))
            #expect(namespace == binding.session.context.namespace)
            let store = HanlinAppConversationStore(context: fixture.context, conversation: fixture.conversation,
                namespace: binding.session.context.namespace, conversationID: fixture.conversationID, temporary: false)
            let children = try store.childRecordSnapshots()
            let runRecord = try #require(children.first { $0.conversationID == workflowRunID })
            let run = try #require(runRecord.workflowRun)
            #expect(run.state == .completed && run.profile == expected && run.definition == expected.workflows[0])
            let checkpoint = try #require(run.checkpoints["save"])
            let receipt = try #require(checkpoint.receipt)
            #expect(checkpoint.state == .completed && receipt.effectState == .confirmedCommitted)
            #expect(receipt.invocationID == checkpoint.invocationID && receipt.sessionID != nil && receipt.runID != nil)
            let nativeRecord = try #require(children.first {
                $0.conversationID == checkpoint.invocationID
            })
            let nativeRunID = try #require(receipt.runID)
            let nativeSessionID = try #require(receipt.sessionID)
            #expect(nativeRecord.agentProfileSnapshots?[nativeRunID] == expected)
            let lineage = try #require(nativeRecord.agentRunLineage?[nativeRunID])
            #expect(lineage.parentSessionID == run.parentSession.id && lineage.parentRunID == run.parentRunID)
            #expect(lineage.delegationID == checkpoint.invocationID)
            let nativeCalls: [HanlinHostCallIdentity] = nativeRecord.entries.compactMap { entry in
                guard entry.runID == nativeRunID,
                      case .hostResultIdentity(_, let call) = entry.payload else { return nil }
                return call
            }
            let nativeCall = try #require(nativeCalls.count == 1 ? nativeCalls.first : nil)
            #expect(nativeCall.session.id == nativeSessionID && nativeCall.runID == nativeRunID)
            #expect(nativeCall.session.conversationID == checkpoint.invocationID)
            #expect(nativeCall.session.context.namespace == binding.session.context.namespace)
            #expect(nativeCall.providerCallID == "workflow:" + checkpoint.invocationID.uuidString.lowercased())
            #expect(nativeCall.logicalToolID.providerInstanceID.rawValue == LegacyToolCanonicalAdapter.providerInstanceIDString)
            #expect(nativeCall.logicalToolID.localToolID.rawValue == "save_memory")
            let delegatedRecord = try #require(children.first { $0.conversationID == delegationID })
            #expect(delegatedRecord.agentProfileSnapshots?.values.contains(expected) == true)
            #expect(try row.agentProfileSnapshot() == current && row.agentVersionHistory() == historyBefore)
            #expect(fixture.owner.bindings.isEmpty && (fixture.conversation.messages?.isEmpty ?? true))
            try await fixture.owner.releaseAgentHome(binding)
        } catch {
            try? await fixture.owner.invalidateAndDrain()
            throw error
        }
        try await fixture.owner.invalidateAndDrain()
    }
}
