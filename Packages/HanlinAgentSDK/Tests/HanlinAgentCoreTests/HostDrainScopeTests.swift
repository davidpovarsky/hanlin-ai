import Foundation
import HanlinAgentCore
import HanlinHostContracts
import HanlinPlatformContracts
import HanlinSDKTestFixtures
import Testing

/// Runs the original dispatcher with independently held original Host calls.
/// Cancellation releases only the invocation named by the dispatcher.
private actor DrainScopeHost: HanlinHostCancellationDrainSource {
    nonisolated let apiVersion = HanlinAPIVersion(major: 1, minor: 0)
    let base: SyntheticFixtureHost
    private var invocations: [String: HanlinHostInvocation] = [:]
    private var held: [String: CheckedContinuation<Void, Never>] = [:]
    private var entryWaiters: [String: [CheckedContinuation<Void, Never>]] = [:]
    private(set) var cancelled: [HanlinToolInvocationID] = []
    private(set) var drained: [HanlinToolInvocationID] = []
    private(set) var watchdogFired = false

    init(context: HanlinHostContext) { base = .init(context: context) }
    func context(for session: HanlinHostSession) async -> HanlinHostContext {
        await base.context(for: session)
    }
    func catalog(for context: HanlinHostContext) async throws -> HanlinHostCatalog {
        try await base.catalog(for: context)
    }
    func execute(_ invocation: HanlinHostInvocation,
                 progress: @escaping HanlinHostProgressHandler) async throws -> HanlinHostExecutionResult {
        invocations[invocation.providerCallID] = invocation
        if invocation.providerCallID.hasSuffix("/held") {
            await withCheckedContinuation { continuation in
                held[invocation.providerCallID] = continuation
                for waiter in entryWaiters.removeValue(forKey: invocation.providerCallID) ?? [] { waiter.resume() }
            }
        }
        return receipt(invocation)
    }
    func waitUntilHeld(_ provider: String) async {
        if held[provider] != nil { return }
        await withCheckedContinuation { entryWaiters[provider, default: []].append($0) }
    }
    func isHeld(_ provider: String) -> Bool { held[provider] != nil }
    func release(_ provider: String) { held.removeValue(forKey: provider)?.resume() }
    func releaseForWatchdog() {
        watchdogFired = true
        let continuations = Array(held.values)
        held.removeAll()
        for continuation in continuations { continuation.resume() }
    }
    func cancel(_ id: HanlinToolInvocationID) {
        cancelled.append(id)
        if let original = invocations.values.first(where: { $0.request.id == id }) {
            release(original.providerCallID)
        }
    }
    func drainCancelledInvocation(_ id: HanlinToolInvocationID) -> HanlinHostExecutionResult? {
        drained.append(id)
        return invocations.values.first(where: { $0.request.id == id }).map(receipt)
    }
    func open(_ destination: HanlinHostDestination) throws -> HanlinHostNavigationResult {
        throw HanlinHostError.denied
    }
    private func receipt(_ invocation: HanlinHostInvocation) -> HanlinHostExecutionResult {
        .init(result: .init(invocationID: invocation.request.id, logicalToolID: invocation.request.logicalToolID,
            outcome: .completed([.text("Original scoped receipt")]), completedAt: .now),
            effectState: .confirmedNoEffect, context: invocation.session.context)
    }
}

@Suite struct HostDrainScopeTests {
    private func identities(changeContext: Bool) throws -> (HanlinHostSession, HanlinHostSession) {
        let namespace = try HanlinConversationNamespace(app: "fixture", account: "a", workspace: "w", space: "s")
        let context = HanlinHostContext(namespace: namespace, sceneID: UUID(), generation: UUID())
        let original = HanlinHostSession(conversationID: UUID(), context: context)
        let otherContext = HanlinHostContext(namespace: namespace, sceneID: context.sceneID, generation: UUID())
        let other = HanlinHostSession(id: original.id,
            conversationID: changeContext ? original.conversationID : UUID(),
            context: changeContext ? otherContext : context)
        return (original, other)
    }

    private func execute(_ identity: HanlinHostSession, run: UUID, provider: String,
                         host: DrainScopeHost, dispatcher: HanlinHostDispatcher) async throws -> HanlinHostResultEvent {
        let catalog = try await host.catalog(for: identity.context)
        return try await dispatcher.dispatchEvent(alias: "fixture_read", argumentsJSON: #"{"text":"scope"}"#,
            providerCallID: provider, runID: run, step: 0, session: identity, catalog: catalog, limits: .init())
    }

    @Test(arguments: [false, true], [false, true])
    func drainCacheUsesFullSessionInEitherCallOrder(changeContext: Bool, mismatchedFirst: Bool) async throws {
        let (original, other) = try identities(changeContext: changeContext)
        let host = DrainScopeHost(context: original.context)
        let dispatcher = HanlinHostDispatcher(host: host)
        let run = UUID()
        let event = try await execute(original, run: run, provider: "original", host: host, dispatcher: dispatcher)
        if mismatchedFirst {
            #expect(await dispatcher.drainOriginalWorkers(runID: run, session: other).isEmpty)
            #expect(await host.drained.isEmpty)
        }
        let receipts = await dispatcher.drainOriginalWorkers(runID: run, session: original)
        #expect(receipts.count == 1)
        #expect(receipts.first?.resultID == event.resultID)
        #expect(receipts.first?.call.session == original)
        #expect(await dispatcher.drainOriginalWorkers(runID: run, session: other).isEmpty)
        let repeated = await dispatcher.drainOriginalWorkers(runID: run, session: original)
        #expect(repeated.first?.resultID == event.resultID)
        #expect(await host.drained == [event.call.invocationID])
    }

    @Test(.timeLimit(.minutes(1)), arguments: [false, true])
    func mismatchedStopCannotCancelOrFenceOriginalRun(changeContext: Bool) async throws {
        let (original, other) = try identities(changeContext: changeContext)
        let host = DrainScopeHost(context: original.context)
        let dispatcher = HanlinHostDispatcher(host: host)
        let run = UUID()
        let pending = Task {
            try await execute(original, run: run, provider: "original/held", host: host, dispatcher: dispatcher)
        }
        await host.waitUntilHeld("original/held")
        #expect(await dispatcher.cancelAndDrain(runID: run, session: other).isEmpty)
        #expect(await host.cancelled.isEmpty)
        #expect(await host.drained.isEmpty)
        #expect(await host.isHeld("original/held"))
        // The mismatched Stop must not insert an original-owner admission fence.
        let next = try await execute(original, run: run, provider: "original/next", host: host, dispatcher: dispatcher)
        await host.release("original/held")
        let first = try await pending.value
        let receipts = await dispatcher.drainOriginalWorkers(runID: run, session: original)
        #expect(Set(receipts.map(\.resultID)) == [first.resultID, next.resultID])
        #expect(receipts.allSatisfy { $0.call.session == original })
        #expect(Set(await host.drained) == [first.call.invocationID, next.call.invocationID])
    }

    @Test(.timeLimit(.minutes(1)))
    func stopWaiterJoinsOnlyItsExactOriginalSession() async throws {
        let (original, other) = try identities(changeContext: false)
        let host = DrainScopeHost(context: original.context)
        let dispatcher = HanlinHostDispatcher(host: host)
        let run = UUID()
        let first = Task {
            try await execute(original, run: run, provider: "original/held", host: host, dispatcher: dispatcher)
        }
        await host.waitUntilHeld("original/held")
        let second = Task {
            try await execute(other, run: run, provider: "other/held", host: host, dispatcher: dispatcher)
        }
        await host.waitUntilHeld("other/held")
        // Failure containment only: no delay is needed for the successful path.
        // A broken cross-session waiter must release its fixture and fail instead of hanging.
        let watchdog = Task {
            do { try await Task.sleep(for: .seconds(10)) } catch { return }
            await host.releaseForWatchdog()
        }
        let receipts = await dispatcher.cancelAndDrain(runID: run, session: other)
        watchdog.cancel()
        await watchdog.value
        #expect(await host.isHeld("original/held"))
        #expect(!(await host.watchdogFired))
        #expect(receipts.count == 1 && receipts.first?.call.session == other)
        #expect(await host.cancelled == receipts.map(\.call.invocationID))
        #expect(await host.drained == receipts.map(\.call.invocationID))
        await host.release("original/held")
        let firstEvent = try await first.value
        do {
            _ = try await second.value
            Issue.record("The stopped original call delivered a live result")
        } catch { #expect(error as? HanlinHostError == .cancelled) }
        let retained = await dispatcher.drainOriginalWorkers(runID: run, session: original)
        #expect(retained.count == 1 && retained.first?.resultID == firstEvent.resultID)
    }

    @Test
    func revokedOriginalSessionRetainsItsOwnReceipt() async throws {
        let (original, other) = try identities(changeContext: true)
        let host = DrainScopeHost(context: original.context)
        let dispatcher = HanlinHostDispatcher(host: host)
        let run = UUID()
        let event = try await execute(original, run: run, provider: "original", host: host, dispatcher: dispatcher)
        await dispatcher.invalidate(original)
        await host.base.setContext(other.context)
        let receipts = await dispatcher.cancelAndDrain(runID: run, session: original)
        #expect(receipts.count == 1 && receipts.first?.resultID == event.resultID)
        #expect(receipts.first?.call.session == original)
        #expect(await dispatcher.drainOriginalWorkers(runID: run, session: other).isEmpty)
        #expect(await host.drained == [event.call.invocationID])
    }

    @Test
    func emptyDrainDoesNotCacheFutureAdmission() async throws {
        let (original, _) = try identities(changeContext: false)
        let host = DrainScopeHost(context: original.context)
        let dispatcher = HanlinHostDispatcher(host: host)
        let run = UUID()
        #expect(await dispatcher.drainOriginalWorkers(runID: run, session: original).isEmpty)
        let event = try await execute(original, run: run, provider: "original", host: host, dispatcher: dispatcher)
        let receipts = await dispatcher.drainOriginalWorkers(runID: run, session: original)
        #expect(receipts.count == 1 && receipts.first?.resultID == event.resultID)
        #expect(await host.drained == [event.call.invocationID])
    }
}
