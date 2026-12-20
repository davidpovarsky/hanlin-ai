import Foundation
import HanlinHostContracts
import HanlinAgentCore
import HanlinPlatformContracts
@testable import HanlinExternalBridge

struct BridgeFixture: Sendable {
    let host: BridgeTestHost
    let dispatcher: HanlinHostDispatcher
    let bridge: HanlinExternalHostBridge
    let activation: HanlinExternalActivation
    let catalog: HanlinHostCatalog
    let lease: HanlinBridgeLease

    static func make(writes: Bool = false) async throws -> Self {
        let context = try Self.context()
        let host = BridgeTestHost(context: context)
        let dispatcher = HanlinHostDispatcher(host: host)
        let bridge = HanlinExternalHostBridge(host: host, dispatcher: dispatcher)
        let session = HanlinHostSession(conversationID: UUID(), context: context)
        let activation = HanlinExternalActivation(session: session, access: .init(session: session,
            allowedAliases: ["bridge_read", "bridge_edit"], allowsWrites: writes,
            expiresAt: .now.addingTimeInterval(300)))
        let (_, _, catalog) = try await bridge.prepare(activation, device: device())
        let lease = HanlinBridgeLease(wireVersion: 1, routeID: "route-a",
            leaseExpiresAt: .now.addingTimeInterval(30), heartbeatIntervalSeconds: 10)
        try await bridge.admit(activation, catalog: catalog, lease: lease)
        return .init(host: host, dispatcher: dispatcher, bridge: bridge, activation: activation, catalog: catalog, lease: lease)
    }

    func freshSession() async throws -> Self {
        let session = HanlinHostSession(conversationID: activation.session.conversationID, context: activation.session.context)
        let next = HanlinExternalActivation(session: session, access: .init(session: session,
            allowedAliases: activation.access.allowedAliases, allowsSelection: activation.access.allowsSelection,
            allowsWrites: activation.access.allowsWrites, expiresAt: .now.addingTimeInterval(300)))
        let (_, _, catalog) = try await bridge.prepare(next, device: Self.device())
        let lease = HanlinBridgeLease(wireVersion: 1, routeID: UUID().uuidString,
            leaseExpiresAt: .now.addingTimeInterval(30), heartbeatIntervalSeconds: 10)
        try await bridge.admit(next, catalog: catalog, lease: lease)
        return .init(host: host, dispatcher: dispatcher, bridge: bridge, activation: next, catalog: catalog, lease: lease)
    }

    static func context(selection: [String] = [], account: String = "account-a") throws -> HanlinHostContext {
        .init(namespace: try .init(app: "notebook", account: account, workspace: "workspace-a", space: "space-a"),
              sceneID: UUID(), generation: UUID(), objectReference: "document-a",
              selectionReferences: selection, sourceRevision: "r1", localeIdentifier: "he")
    }
    static func device() throws -> HanlinBridgeDeviceIdentity {
        try .init(deviceID: "ipad-a", deviceName: "iPad", appName: "Notebook")
    }
    func request(alias: String = "bridge_read", id: UUID = UUID(), runID: UUID? = nil, context: HanlinHostContext? = nil,
                 arguments: String = #"{"text":"authorized"}"#, revision: String? = nil,
                 deadline: Date = .now.addingTimeInterval(20)) -> HanlinBridgeInvocation {
        .init(requestID: id, runID: runID ?? activation.session.conversationID, providerCallID: id.uuidString,
              routeID: lease.routeID, sessionID: activation.session.id,
              context: context ?? activation.session.context, capabilityRevision: "1",
              alias: alias, argumentsJSON: arguments, expectedRevision: revision, deadline: deadline)
    }
    static func effect(_ result: HanlinJSONValue) -> String? {
        guard case .object(let members) = result, case .string(let value)? = members["effectState"] else { return nil }
        return value
    }
}

/// Deliberately bounded fixture: exercises real dispatcher, never claims app/iPad E2E.
actor BridgeTestHost: HanlinHostIntegration {
    nonisolated let apiVersion = HanlinAPIVersion(major: 1, minor: 0)
    enum Mode: Sendable { case normal, deny, throwAfterWrite, changeContext }
    private var current: HanlinHostContext
    private var mode: Mode = .normal
    private var revision: UInt64 = 1
    private var catalogBarriers: [BridgeTestBarrier] = []
    private var executionBarriers: [BridgeTestBarrier] = []
    private var contextBarriers: [BridgeTestBarrier] = []
    private var cancelBarriers: [BridgeTestBarrier] = []
    private(set) var executionCount = 0
    private(set) var writeCount = 0
    private(set) var lastArguments: Data?
    private(set) var lastOrigin: HanlinExecutionOrigin?
    private(set) var lastGrantCount = -1

    private let extraReadAliases: [String]

    init(context: HanlinHostContext, extraReadAliases: [String] = []) {
        current = context
        self.extraReadAliases = extraReadAliases
    }
    func setMode(_ mode: Mode) { self.mode = mode }
    func changeCatalog() { revision += 1 }
    func replaceContext(_ context: HanlinHostContext) { current = context }
    func pauseCatalogs(_ barriers: [BridgeTestBarrier]) { catalogBarriers = barriers }
    func pauseExecutions(_ barriers: [BridgeTestBarrier]) { executionBarriers = barriers }
    func pauseContexts(_ barriers: [BridgeTestBarrier]) { contextBarriers = barriers }
    func pauseCancellations(_ barriers: [BridgeTestBarrier]) { cancelBarriers = barriers }

    func context(for session: HanlinHostSession) async -> HanlinHostContext {
        if !contextBarriers.isEmpty {
            let barrier = contextBarriers.removeFirst()
            await barrier.pause()
        }
        return current
    }
    func catalog(for context: HanlinHostContext) async throws -> HanlinHostCatalog {
        if !catalogBarriers.isEmpty {
            let barrier = catalogBarriers.removeFirst()
            await barrier.pause()
        }
        return .init(revision: .init(revision), context: current,
              tools: try [tool("bridge_read", write: false), tool("bridge_edit", write: true)]
                + extraReadAliases.map { try tool($0, write: false) })
    }
    private func tool(_ alias: String, write: Bool) throws -> HanlinHostTool {
        let logical = HanlinLogicalToolID(providerInstanceID: try .init(validating: "bridge.fixture"),
                                         localToolID: try .init(validating: alias))
        let schema = try HanlinJSONSchemaDocument.decodeCanonicalJSON(
            Data(#"{"type":"object","properties":{"text":{"type":"string"},"number":{"type":"number"}},"required":["text"],"additionalProperties":false}"#.utf8),
            defaultDialect: .draft2020_12)
        let revision = try HanlinDescriptorRevision(1)
        return .init(route: .init(alias: alias, logicalToolID: logical, descriptorRevision: revision),
            descriptor: .init(logicalID: logical, descriptorRevision: revision, owner: .system,
                title: try .init(["en": alias]), summary: try .init(["en": "Bridge fixture"]),
                inputSchema: schema, risk: write ? .write : .read, presentation: .init()),
            writeGuarantee: write ? .atomicRevisionMutation : .readOnly)
    }
    func execute(_ invocation: HanlinHostInvocation,
                 progress: @escaping HanlinHostProgressHandler) async throws -> HanlinHostExecutionResult {
        executionCount += 1
        lastArguments = invocation.originalArgumentsJSON
        lastOrigin = invocation.request.origin
        lastGrantCount = invocation.request.grantIDs.count
        guard invocation.session.context == current else { throw HanlinHostError.staleContext }
        let write = invocation.writeGuarantee != .readOnly
        if mode == .deny {
            return .init(result: .init(invocationID: invocation.request.id,
                logicalToolID: invocation.request.logicalToolID,
                outcome: .failed(.init(code: .permissionDenied, userMessage: "private diagnostic omitted")),
                completedAt: .now), effectState: .notDispatched, context: invocation.session.context)
        }
        try Task.checkCancellation()
        if write {
            guard invocation.expectedRevision == current.sourceRevision else { throw HanlinHostError.staleContext }
            writeCount += 1
        }
        if !executionBarriers.isEmpty {
            let barrier = executionBarriers.removeFirst()
            await barrier.pause()
        }
        if mode == .throwAfterWrite { throw CancellationError() }
        if mode == .changeContext {
            current = .init(namespace: current.namespace, sceneID: current.sceneID,
                            generation: UUID(), objectReference: current.objectReference, sourceRevision: "r2")
        }
        return .init(result: .init(invocationID: invocation.request.id,
            logicalToolID: invocation.request.logicalToolID, outcome: .completed([.text("authorized fixture content")]),
            completedAt: .now), effectState: write ? .confirmedCommitted : .confirmedNoEffect,
            context: invocation.session.context, reconciliationReference: write ? invocation.request.id.rawValue : nil)
    }
    func cancel(_ invocation: HanlinToolInvocationID) async {
        if !cancelBarriers.isEmpty {
            let barrier = cancelBarriers.removeFirst()
            await barrier.pause()
        }
    }
    func open(_ destination: HanlinHostDestination) -> HanlinHostNavigationResult {
        .queued(requestID: destination.requestID, context: current)
    }
}

/// Explicit test-only checkpoints: synchronization never depends on scheduler sleeps.
actor BridgeTestBarrier {
    private var entered = false
    private var released = false
    private var entryWaiters: [CheckedContinuation<Void, Never>] = []
    private var releaseWaiter: CheckedContinuation<Void, Never>?

    func pause() async {
        entered = true
        for waiter in entryWaiters { waiter.resume() }
        entryWaiters.removeAll()
        guard !released else { return }
        await withCheckedContinuation { releaseWaiter = $0 }
    }

    func waitUntilEntered() async {
        guard !entered else { return }
        await withCheckedContinuation { entryWaiters.append($0) }
    }

    func release() {
        released = true
        releaseWaiter?.resume()
        releaseWaiter = nil
    }
}
