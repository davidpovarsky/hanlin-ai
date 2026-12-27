import Foundation
import HanlinHostContracts
import HanlinPlatformContracts

/// One instance per native scene. The host calls setAvailability on scene/lock changes,
/// and supplies fresh original sessions rather than replaying serialized grants.
public actor HanlinExternalBridgeClient {
    public typealias SessionProvider = @Sendable () async throws -> HanlinExternalActivation

    private let bridge: HanlinExternalHostBridge
    private let transport: any HanlinBridgeTransport
    private let device: HanlinBridgeDeviceIdentity
    private var snapshot: HanlinBridgeConnectionSnapshot
    private var observers: [UUID: AsyncStream<HanlinBridgeConnectionSnapshot>.Continuation] = [:]
    private var availability: HanlinBridgeSceneAvailability = .background
    private var provider: SessionProvider?
    private var connectionTask: Task<Void, Never>?
    private var operations: [UUID: Task<Void, Never>] = [:]
    private var epoch = UUID()
    private var route: (id: String, session: UUID)?
    private var bridgeSessionID: UUID?
    private var enabled = false
    private var credentialRevocations = 0

    public init(bridge: HanlinExternalHostBridge, transport: HanlinBridgeHTTPTransport,
                device: HanlinBridgeDeviceIdentity) {
        self.bridge = bridge
        self.transport = transport
        self.device = device
        snapshot = .init(appDisplayName: device.appName, deviceDisplayName: device.deviceName)
    }

    // Internal deterministic test seam; the public initializer retains the HTTPS transport.
    init(bridge: HanlinExternalHostBridge, testingTransport: any HanlinBridgeTransport,
         device: HanlinBridgeDeviceIdentity) {
        self.bridge = bridge
        self.transport = testingTransport
        self.device = device
        snapshot = .init(appDisplayName: device.appName, deviceDisplayName: device.deviceName)
    }

    public func states() -> AsyncStream<HanlinBridgeConnectionSnapshot> {
        let id = UUID()
        let (stream, continuation) = AsyncStream<HanlinBridgeConnectionSnapshot>.makeStream(bufferingPolicy: .bufferingNewest(1))
        observers[id] = continuation
        continuation.yield(snapshot)
        continuation.onTermination = { [weak self] _ in
            Task { await self?.removeObserver(id) }
        }
        return stream
    }

    public func currentState() -> HanlinBridgeConnectionSnapshot { snapshot }

    public func start(sessionProvider: @escaping SessionProvider) async {
        provider = sessionProvider
        enabled = true
        let stoppedAt = await stopRoute(disabled: false)
        if epoch == stoppedAt, enabled, availability.permitsLiveConnection { launch() }
    }

    public func setAvailability(_ value: HanlinBridgeSceneAvailability) async {
        availability = value
        if value.permitsLiveConnection {
            if enabled && connectionTask == nil { launch() }
        } else {
            await stopRoute(disabled: !enabled)
        }
    }

    public func disconnect(revokeCredentials: Bool = false) async throws {
        if revokeCredentials { credentialRevocations += 1 }
        defer {
            if revokeCredentials {
                credentialRevocations -= 1
                if credentialRevocations == 0, enabled, availability.permitsLiveConnection { launch() }
            }
        }
        enabled = false
        provider = nil
        await stopRoute(disabled: true)
        if revokeCredentials { try await transport.revokeCredentials() }
    }

    /// A document, selection, account, grant or tool-catalog change invalidates the route.
    /// Reconnection calls the host provider for fresh authority; it never changes old receipts.
    public func contextChanged() async {
        let stoppedAt = await stopRoute(disabled: !enabled)
        if epoch == stoppedAt, enabled, availability.permitsLiveConnection { launch() }
    }

    private func launch() {
        guard connectionTask == nil, credentialRevocations == 0, provider != nil, enabled, availability.permitsLiveConnection else { return }
        let token = UUID()
        epoch = token
        connectionTask = Task { [weak self] in await self?.run(token: token) }
    }

    private func run(token: UUID) async {
        var attempt = 0
        while isCurrent(token) {
            var ownedSessionID: UUID?
            do {
                guard let provider else { return }
                snapshot.phase = attempt == 0 ? .connecting : .reconnecting
                snapshot.lastErrorCode = nil
                publish()
                let activation = try await provider()
                guard isCurrent(token) else { return }
                ownedSessionID = activation.session.id
                bridgeSessionID = activation.session.id
                let (registration, tools, catalog) = try await bridge.prepare(activation, device: device)
                guard isCurrent(token) else { await bridge.suspend(expectedSessionID: activation.session.id); return }
                let lease = try await register(registration, activation: activation, catalog: catalog, token: token)
                guard isCurrent(token) else {
                    await revokeRemote(id: lease.routeID, session: activation.session.id)
                    await bridge.suspend(expectedSessionID: activation.session.id)
                    return
                }
                route = (lease.routeID, activation.session.id)
                snapshot.phase = .connected
                snapshot.leaseExpiresAt = min(lease.leaseExpiresAt, activation.access.expiresAt)
                snapshot.allowedTools = tools
                snapshot.allowsSelection = activation.access.allowsSelection
                snapshot.allowsWrites = activation.access.allowsWrites
                snapshot.clientNames = []
                publish()
                attempt = 0
                try await withThrowingTaskGroup(of: Void.self) { group in
                    group.addTask { try await self.poll(token: token, lease: lease, activation: activation) }
                    group.addTask { try await self.heartbeat(token: token, lease: lease, activation: activation, revision: String(catalog.revision.rawValue)) }
                    defer { group.cancelAll() }
                    _ = try await group.next()
                }
                if isCurrent(token) { throw HanlinExternalBridgeError.transportFailure }
            } catch {
                guard isCurrent(token) else { return }
                let code = error as? HanlinExternalBridgeError ?? .transportFailure
                let oldRoute = route
                route = nil
                snapshot.leaseExpiresAt = nil
                snapshot.clientNames = []
                snapshot.phase = .reconnecting
                snapshot.lastErrorCode = code.rawValue
                publish()
                for operation in operations.values { operation.cancel() }
                operations.removeAll()
                if bridgeSessionID == ownedSessionID { bridgeSessionID = nil }
                if let ownedSessionID { await bridge.suspend(expectedSessionID: ownedSessionID) }
                if let oldRoute { await revokeRemote(id: oldRoute.id, session: oldRoute.session) }
                guard isCurrent(token) else { return }
                if [.unauthenticated, .denied, .invalidConfiguration, .invalidEnvelope, .invalidResponse].contains(code) {
                    snapshot.phase = .failed
                    publish()
                    connectionTask = nil
                    return
                }
                attempt += 1
                let delay = min(30.0, pow(2.0, Double(min(attempt - 1, 5)))) + Double.random(in: 0 ... 0.25)
                do { try await Task.sleep(for: .seconds(delay)) }
                catch { return }
            }
        }
    }

    private func poll(token: UUID, lease: HanlinBridgeLease, activation: HanlinExternalActivation) async throws {
        while isCurrent(token) {
            try Task.checkCancellation()
            let response = try await transport.post("/v1/devices/poll",
                body: .object(HanlinBridgeWire.route(lease.routeID, sessionID: activation.session.id)), as: HanlinBridgePoll.self)
            guard isCurrent(token) else { return }
            try await updateLease(response.leaseExpiresAt, clients: response.clientNames ?? [],
                                  routeID: lease.routeID, sessionID: activation.session.id,
                                  accessExpiry: activation.access.expiresAt, token: token)
            guard ownsRoute(token, routeID: lease.routeID, sessionID: activation.session.id) else { return }
            guard response.commands.count <= 16 else { throw HanlinExternalBridgeError.invalidResponse }
            for command in response.commands {
                switch command {
                case .cancel(let requestID):
                    operations[requestID]?.cancel()
                case .invoke(let request):
                    guard operations[request.requestID] == nil, operations.count < 8 else {
                        throw HanlinExternalBridgeError.invalidEnvelope
                    }
                    operations[request.requestID] = Task { [weak self] in
                        await self?.perform(request, token: token)
                    }
                    snapshot.phase = .busy
                    publish()
                }
            }
        }
    }

    private func heartbeat(token: UUID, lease: HanlinBridgeLease, activation: HanlinExternalActivation, revision: String) async throws {
        while isCurrent(token) {
            try await Task.sleep(for: .seconds(lease.heartbeatIntervalSeconds))
            guard isCurrent(token) else { return }
            try await bridge.validateLiveScope()
            guard ownsRoute(token, routeID: lease.routeID, sessionID: activation.session.id) else { return }
            var body = HanlinBridgeWire.route(lease.routeID, sessionID: activation.session.id)
            body["capabilityRevision"] = .string(revision)
            let response = try await transport.post("/v1/devices/heartbeat", body: .object(body), as: HanlinBridgeHeartbeat.self)
            guard isCurrent(token) else { return }
            try await updateLease(response.leaseExpiresAt, clients: response.clientNames ?? [],
                                  routeID: lease.routeID, sessionID: activation.session.id,
                                  accessExpiry: activation.access.expiresAt, token: token)
        }
    }

    private func updateLease(_ expires: Date, clients: [String], routeID: String,
                             sessionID: UUID, accessExpiry: Date, token: UUID) async throws {
        guard ownsRoute(token, routeID: routeID, sessionID: sessionID) else { throw CancellationError() }
        try await bridge.renew(routeID: routeID, expiresAt: expires, sessionID: sessionID)
        guard ownsRoute(token, routeID: routeID, sessionID: sessionID) else { throw CancellationError() }
        guard clients.count <= 16, clients.allSatisfy({ $0.utf8.count <= 128 }) else {
            throw HanlinExternalBridgeError.invalidResponse
        }
        snapshot.leaseExpiresAt = min(expires, accessExpiry)
        snapshot.clientNames = clients
        publish()
    }

    private func perform(_ request: HanlinBridgeInvocation, token: UUID) async {
        defer {
            if hasRouteOwnership(token, routeID: request.routeID, sessionID: request.sessionID) {
                operations[request.requestID] = nil
                snapshot.phase = operations.isEmpty ? .connected : .busy
                publish()
            }
        }
        guard isCurrent(token), let currentRoute = route,
              HanlinBridgeWire.exact(currentRoute.id, request.routeID),
              currentRoute.session == request.sessionID else { return }
        let result: HanlinJSONValue
        do {
            result = try await bridge.execute(request)
        } catch {
            // Failure before or after dispatch is not interpreted as rollback. The safe result
            // only reports refusal; any actual uncertain write stays in original host receipts.
            result = .object([
                "effectState": .string("uncertain"),
                "structuredContent": .object(["bridgeError": .string("deliveryUnconfirmed")]),
                "content": .array([.object(["type": .string("text"),
                    "text": .string("The request could not be delivered. Check its outcome in the original app before retrying.")])]),
                "isError": .bool(true), "reconciliationReference": .string(request.requestID.uuidString)
            ])
        }
        guard ownsRoute(token, routeID: currentRoute.id, sessionID: currentRoute.session) else { return }
        var body = HanlinBridgeWire.route(currentRoute.id, sessionID: currentRoute.session)
        body["requestID"] = .string(request.requestID.uuidString)
        body["result"] = result
        do {
            let ack = try await transport.post("/v1/devices/result", body: .object(body), as: HanlinBridgeAcknowledgement.self)
            guard ownsRoute(token, routeID: currentRoute.id, sessionID: currentRoute.session) else { return }
            guard ack.accepted == true else { throw HanlinExternalBridgeError.invalidResponse }
            let effect: String
            if case .object(let object) = result, case .string(let value)? = object["effectState"] {
                effect = value
            } else { effect = "uncertain" }
            snapshot.audit.append(.init(id: request.requestID, date: .now, toolAlias: request.alias, outcome: effect))
            if snapshot.audit.count > 50 { snapshot.audit.removeFirst(snapshot.audit.count - 50) }
            publish()
        } catch {
            // Never retry a result submission by re-executing the operation.
            if hasRouteOwnership(token, routeID: request.routeID, sessionID: request.sessionID) {
                snapshot.lastErrorCode = "unresolvedWrite"
                await contextChanged()
            }
        }
    }

    @discardableResult
    private func stopRoute(disabled: Bool) async -> UUID {
        let stoppedAt = UUID()
        epoch = stoppedAt
        let previous = route
        let previousSessionID = bridgeSessionID
        bridgeSessionID = nil
        route = nil
        connectionTask?.cancel()
        connectionTask = nil
        for operation in operations.values { operation.cancel() }
        operations.removeAll()
        snapshot.phase = disabled ? .disabled : .disconnected
        snapshot.leaseExpiresAt = nil
        snapshot.clientNames = []
        publish()
        if let previousSessionID { await bridge.suspend(expectedSessionID: previousSessionID) }
        if let previous { await revokeRemote(id: previous.id, session: previous.session) }
        return stoppedAt
    }

    private struct CatalogAcknowledgement: Decodable, Sendable {
        let accepted: Bool
        let offset: Int
        let complete: Bool
    }

    private func register(_ registration: HanlinJSONValue, activation: HanlinExternalActivation,
                          catalog: HanlinHostCatalog, token: UUID) async throws -> HanlinBridgeLease {
        guard case .object(var header) = registration, case .array(let tools)? = header["tools"] else {
            throw HanlinExternalBridgeError.invalidEnvelope
        }
        // Keep the original single POST for wire-v1 catalogs that fit.
        let staged = ((try? registration.canonicalJSONData().count) ?? Int.max) > HanlinBridgeWire.maximumBytes
        if staged {
            header["tools"] = .array([])
            header["catalogSize"] = .integer(Int64(tools.count))
        }
        let lease = try await transport.post("/v1/devices/register", body: .object(header), as: HanlinBridgeLease.self)
        let sessionID = activation.session.id
        do {
            guard (1 ... 15).contains(lease.heartbeatIntervalSeconds), lease.wireVersion == 1,
                  !lease.routeID.isEmpty, lease.routeID.utf8.count <= 128 else {
                throw HanlinExternalBridgeError.invalidResponse
            }
            if staged {
                var offset = 0
                while offset < tools.count {
                    guard isCurrent(token) else { throw CancellationError() }
                    var page = HanlinBridgeWire.route(lease.routeID, sessionID: sessionID)
                    page["offset"] = .integer(Int64(offset))
                    var end = offset
                    var bytes = 0
                    // Reserve framing space for the route, session, offset and JSON keys.
                    while end < tools.count {
                        let size = try tools[end].canonicalJSONData().count + 1
                        guard bytes + size <= HanlinBridgeWire.maximumBytes - 1024 else { break }
                        bytes += size
                        end += 1
                    }
                    guard end > offset else { throw HanlinExternalBridgeError.invalidEnvelope }
                    page["tools"] = .array(Array(tools[offset..<end]))
                    try await bridge.validatePendingCatalog(activation, catalog: catalog)
                    guard isCurrent(token), lease.leaseExpiresAt > .now else { throw HanlinExternalBridgeError.staleRoute }
                    let ack = try await transport.post("/v1/devices/catalog", body: .object(page), as: CatalogAcknowledgement.self)
                    guard ack.accepted, ack.offset == end, ack.complete == (end == tools.count) else {
                        throw HanlinExternalBridgeError.invalidResponse
                    }
                    offset = end
                }
                try await bridge.validatePendingCatalog(activation, catalog: catalog)
            }
            guard isCurrent(token) else { throw CancellationError() }
            try await bridge.admit(activation, catalog: catalog, lease: lease)
            return lease
        } catch {
            await revokeRemote(id: lease.routeID, session: sessionID)
            throw error
        }
    }

    private func revokeRemote(id: String, session: UUID) async {
        _ = try? await transport.post("/v1/devices/revoke",
            body: .object(HanlinBridgeWire.route(id, sessionID: session)), as: HanlinBridgeAcknowledgement.self)
    }

    private func ownsRoute(_ token: UUID, routeID: String, sessionID: UUID) -> Bool {
        hasRouteOwnership(token, routeID: routeID, sessionID: sessionID) && !Task.isCancelled
    }

    // Bookkeeping must run for a cancelled operation only while its original route still owns it.
    private func hasRouteOwnership(_ token: UUID, routeID: String, sessionID: UUID) -> Bool {
        epoch == token && enabled && availability.permitsLiveConnection && route?.session == sessionID &&
        route.map { HanlinBridgeWire.exact($0.id, routeID) } == true
    }

    private func isCurrent(_ token: UUID) -> Bool {
        epoch == token && enabled && availability.permitsLiveConnection && !Task.isCancelled
    }
    private func publish() { for observer in observers.values { observer.yield(snapshot) } }
    private func removeObserver(_ id: UUID) { observers[id] = nil }
}
