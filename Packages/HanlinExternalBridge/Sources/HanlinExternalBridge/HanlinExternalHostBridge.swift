import Foundation
import HanlinHostContracts
import HanlinAgentCore
import HanlinPlatformContracts

/// Transport adapter around the original host dispatcher. All domain policy/schema/consent
/// and atomic mutation enforcement remain in HanlinHostIntegration.execute.
public actor HanlinExternalHostBridge {
    private struct Active: Sendable {
        let activation: HanlinExternalActivation
        let catalog: HanlinHostCatalog
        let routeID: String
        var leaseExpiresAt: Date
    }
    private struct Reserved: Sendable {
        let request: HanlinBridgeInvocation
        var response: HanlinJSONValue?
    }

    private let host: any HanlinHostIntegration
    private let dispatcher: HanlinHostDispatcher
    private var active: Active?
    private var preparationID = UUID()
    private var pendingSession: HanlinHostSession?
    private var retiredSessionIDs = Set<UUID>()
    // Only active executions consume admission capacity. Keep a short replay
    // window for full payloads, then retain only IDs for this activation.
    // Original receipts remain with the dispatcher and gateway ledger.
    private static let maximumInFlight = 64
    private static let replayWindow = 64
    private var calls: [UUID: Reserved] = [:]
    private var completed: [UUID] = []
    private var retiredRequests = Set<UUID>()

    public init(host: any HanlinHostIntegration, dispatcher: HanlinHostDispatcher) {
        self.host = host
        self.dispatcher = dispatcher
    }

    func prepare(_ activation: HanlinExternalActivation, device: HanlinBridgeDeviceIdentity,
                 now: Date = .now) async throws -> (HanlinJSONValue, [HanlinBridgeToolSummary], HanlinHostCatalog) {
        guard active == nil, !retiredSessionIDs.contains(activation.session.id) else {
            throw HanlinExternalBridgeError.staleRoute
        }
        let ticket = UUID()
        preparationID = ticket
        pendingSession = activation.session
        let session = activation.session
        let access = activation.access
        guard access.sessionID == session.id, access.context == session.context,
              access.expiresAt > now, !access.allowedAliases.isEmpty,
              access.allowsSelection || session.context.selectionReferences.isEmpty else {
            throw HanlinExternalBridgeError.denied
        }
        let current = try await host.context(for: session)
        guard preparationID == ticket, current == session.context else {
            throw HanlinExternalBridgeError.staleRoute
        }
        let catalog = try await host.catalog(for: current)
        try catalog.validate()
        guard preparationID == ticket, catalog.context == current else {
            throw HanlinExternalBridgeError.staleRoute
        }
        let authorizedAliases = Set(access.allowedAliases.map { Data($0.utf8) })
        let tools = catalog.tools.filter { tool in
            authorizedAliases.contains(Data(tool.route.alias.utf8)) &&
            (access.allowsWrites || tool.writeGuarantee == .readOnly)
        }
        guard !tools.isEmpty else { throw HanlinExternalBridgeError.denied }
        let locale = current.localeIdentifier
        let summaries = tools.map {
            HanlinBridgeToolSummary(id: $0.route.alias, title: $0.descriptor.title.preferredValue(forLocale: locale),
                                    readOnly: $0.writeGuarantee == .readOnly)
        }
        let wireTools = try tools.map { tool -> HanlinJSONValue in
            let schema = try tool.originalInputSchemaJSON.map { try HanlinJSONValue.decodeCanonicalJSON($0) }
                ?? tool.descriptor.inputSchema.root
            return .object([
                "alias": .string(tool.route.alias),
                "logicalToolID": .string(tool.route.logicalToolID.providerInstanceID.rawValue + ":" + tool.route.logicalToolID.localToolID.rawValue),
                "title": .string(tool.descriptor.title.preferredValue(forLocale: locale)),
                "description": .string(tool.descriptor.summary.preferredValue(forLocale: locale)),
                "inputSchema": schema,
                "readOnly": .bool(tool.writeGuarantee == .readOnly),
                "requiresSelection": .bool(!current.selectionReferences.isEmpty)
            ])
        }
        let body: HanlinJSONValue = .object([
            "wireVersion": .integer(1),
            "deviceID": .string(device.deviceID),
            "deviceName": .string(device.deviceName),
            "appName": .string(device.appName),
            "session": try HanlinBridgeWire.json(session),
            "capabilityRevision": .string(String(catalog.revision.rawValue)),
            "allowsSelection": .bool(access.allowsSelection),
            "allowsWrites": .bool(access.allowsWrites),
            "tools": .array(wireTools)
        ])
        let finalContext = try await host.context(for: session)
        guard preparationID == ticket, finalContext == session.context else {
            throw HanlinExternalBridgeError.staleRoute
        }
        return (body, summaries, catalog)
    }

    func validatePendingCatalog(_ activation: HanlinExternalActivation, catalog: HanlinHostCatalog) async throws {
        let ticket = preparationID
        let context = try await host.context(for: activation.session)
        guard context == activation.session.context else { throw HanlinExternalBridgeError.staleRoute }
        let current = try await host.catalog(for: context)
        try current.validate()
        guard ticket == preparationID, pendingSession == activation.session, active == nil,
              activation.access.expiresAt > .now, current.context == context, current.revision == catalog.revision else {
            throw HanlinExternalBridgeError.staleRoute
        }
    }

    func admit(_ activation: HanlinExternalActivation, catalog: HanlinHostCatalog,
               lease: HanlinBridgeLease, now: Date = .now) async throws {
        guard active == nil, pendingSession == activation.session, !retiredSessionIDs.contains(activation.session.id),
              lease.wireVersion == 1, !lease.routeID.isEmpty, lease.routeID.utf8.count <= 128,
              lease.leaseExpiresAt > now, lease.leaseExpiresAt <= now.addingTimeInterval(60),
              activation.access.expiresAt > now else { throw HanlinExternalBridgeError.invalidResponse }
        let ticket = preparationID
        guard try await host.context(for: activation.session) == activation.session.context,
              preparationID == ticket, active == nil, pendingSession == activation.session,
              lease.leaseExpiresAt > .now, activation.access.expiresAt > .now else {
            throw HanlinExternalBridgeError.staleRoute
        }
        pendingSession = nil
        active = .init(activation: activation, catalog: catalog, routeID: lease.routeID,
                       leaseExpiresAt: min(lease.leaseExpiresAt, activation.access.expiresAt))
    }

    func renew(routeID: String, expiresAt: Date, sessionID: UUID? = nil, now: Date = .now) throws {
        guard var current = active, HanlinBridgeWire.exact(current.routeID, routeID),
              sessionID == nil || current.activation.session.id == sessionID,
              current.leaseExpiresAt > now, expiresAt > now,
              expiresAt <= now.addingTimeInterval(60), current.activation.access.expiresAt > now else {
            throw HanlinExternalBridgeError.expiredLease
        }
        current.leaseExpiresAt = min(expiresAt, current.activation.access.expiresAt)
        active = current
    }

    func validateLiveScope() async throws {
        guard let current = active else { throw HanlinExternalBridgeError.offline }
        let context = try await host.context(for: current.activation.session)
        let catalog = try await host.catalog(for: context)
        guard let final = active, final.activation.session == current.activation.session,
              final.leaseExpiresAt > .now, context == current.activation.session.context,
              catalog.context == context, catalog.revision == current.catalog.revision else {
            throw HanlinExternalBridgeError.staleRoute
        }
    }

    /// Remove authority before awaiting host cancellation or best-effort remote revoke.
    /// Stale connection tasks must pass their own session ID so they cannot stop a successor.
    public func suspend(expectedSessionID: UUID? = nil) async {
        let session = active?.activation.session ?? pendingSession
        if let expectedSessionID, session?.id != expectedSessionID { return }
        preparationID = UUID()
        pendingSession = nil
        active = nil
        // Clear owned payload/idempotency state before yielding to host cancellation.
        calls.removeAll()
        completed.removeAll()
        retiredRequests.removeAll()
        if let session {
            retiredSessionIDs.insert(session.id)
            await dispatcher.invalidate(session)
        }
    }

    public func execute(_ request: HanlinBridgeInvocation, now: Date = .now) async throws -> HanlinJSONValue {
        guard let state = active else { throw HanlinExternalBridgeError.offline }
        try validate(request, state: state, now: now)
        if let old = calls[request.requestID] {
            return try await replay(old, for: request)
        }
        try checkAdmission(request.requestID)
        let liveCatalog = try await host.catalog(for: state.activation.session.context)
        try liveCatalog.validate()
        guard let afterAwait = active else { throw HanlinExternalBridgeError.offline }
        try validate(request, state: afterAwait, now: .now)
        guard liveCatalog.context == state.catalog.context,
              liveCatalog.revision == state.catalog.revision else {
            throw HanlinExternalBridgeError.staleRoute
        }
        guard let tool = liveCatalog.tools.first(where: {
            HanlinBridgeWire.exact($0.route.alias, request.alias)
        }) else { throw HanlinHostError.unknownTool }
        guard tool.writeGuarantee == .readOnly || state.activation.access.allowsWrites else {
            throw HanlinExternalBridgeError.denied
        }
        if request.expectedRevision != nil && tool.writeGuarantee != .atomicRevisionMutation {
            throw HanlinHostError.unsupportedConditionalWrite
        }
        if tool.writeGuarantee == .atomicRevisionMutation {
            guard request.expectedRevision != nil,
                  state.activation.session.context.matchesRevision(request.expectedRevision) else {
                throw HanlinHostError.staleContext
            }
        }
        try Task.checkCancellation()
        let milliseconds = Int64(min(30_000, max(1, request.deadline.timeIntervalSinceNow * 1_000)))
        let limits = try HanlinToolInvocationLimits(timeoutMilliseconds: milliseconds,
                                                   maximumOutputBytes: 65_536)
        // Actor reentrancy at catalog lookup can admit another envelope with this key.
        // Reserve only after a second check, with no await between checking and writing.
        if let old = calls[request.requestID] {
            return try await replay(old, for: request)
        }
        try checkAdmission(request.requestID)
        calls[request.requestID] = .init(request: request)
        // Cancellation and failed delivery also end admission, but must never
        // make a dispatched mutation eligible for another execution.
        defer { finish(request) }
        let response: HanlinJSONValue
        do {
            let result = try await dispatcher.dispatch(
                alias: request.alias, argumentsJSON: request.argumentsJSON,
                providerCallID: request.providerCallID, runID: request.runID, step: request.step,
                session: state.activation.session, catalog: liveCatalog,
                expectedRevision: request.expectedRevision, limits: limits
            )
            response = try Self.response(result)
        } catch {
            // Dispatcher entry may have committed even when delivery was cancelled/stale.
            // The original host owns durable reconciliation; this layer never retries it.
            let write = tool.writeGuarantee != .readOnly
            response = .object([
                "effectState": .string(write ? "uncertain" : "confirmedNoEffect"),
                "content": .array([.object(["type": .string("text"),
                    "text": .string(write ? "The operation outcome requires reconciliation in the original app." : "The app could not complete the request.")])]),
                "isError": .bool(true),
                "structuredContent": .object(["bridgeError": .string("deliveryUnconfirmed")]),
                "reconciliationReference": .string(request.requestID.uuidString)
            ])
        }
        // Cached and freshly completed payloads cross the same live authorization gate.
        try await validateDelivery(request)
        calls[request.requestID]?.response = response
        return response
    }

    private func checkAdmission(_ id: UUID) throws {
        guard !retiredRequests.contains(id) else { throw HanlinExternalBridgeError.unresolvedWrite }
        guard calls.count - completed.count < Self.maximumInFlight else {
            throw HanlinExternalBridgeError.invalidEnvelope
        }
    }

    private func finish(_ request: HanlinBridgeInvocation) {
        // A suspended operation can resume after a successor reused the ID.
        guard calls[request.requestID]?.request.sessionID == request.sessionID else { return }
        completed.append(request.requestID)
        if completed.count > Self.replayWindow {
            let oldest = completed.removeFirst()
            calls.removeValue(forKey: oldest)
            retiredRequests.insert(oldest)
        }
    }

    private func replay(_ reserved: Reserved, for request: HanlinBridgeInvocation) async throws -> HanlinJSONValue {
        // Swift String equality normalizes Unicode. Idempotency also binds original bytes.
        guard reserved.request == request,
              try HanlinBridgeWire.encoder().encode(reserved.request) == HanlinBridgeWire.encoder().encode(request) else {
            throw HanlinExternalBridgeError.idempotencyConflict
        }
        guard let response = reserved.response else { throw HanlinExternalBridgeError.unresolvedWrite }
        try await validateDelivery(request)
        return response
    }

    private func validateDelivery(_ request: HanlinBridgeInvocation) async throws {
        try Task.checkCancellation()
        guard let before = active else { throw HanlinExternalBridgeError.offline }
        try validate(request, state: before, now: .now)
        let context = try await host.context(for: before.activation.session)
        try Task.checkCancellation()
        guard let afterContext = active else { throw HanlinExternalBridgeError.offline }
        try validate(request, state: afterContext, now: .now)
        guard context == request.context else { throw HanlinExternalBridgeError.staleRoute }
        let catalog = try await host.catalog(for: request.context)
        try catalog.validate()
        try Task.checkCancellation()
        guard let final = active else { throw HanlinExternalBridgeError.offline }
        try validate(request, state: final, now: .now)
        guard catalog.context == request.context, catalog.revision == final.catalog.revision else {
            throw HanlinExternalBridgeError.staleRoute
        }
    }

    private func validate(_ request: HanlinBridgeInvocation, state: Active, now: Date) throws {
        let session = state.activation.session
        let access = state.activation.access
        guard request.sessionID == session.id,
              request.context == session.context,
              HanlinBridgeWire.exact(request.routeID, state.routeID),
              HanlinBridgeWire.exact(request.capabilityRevision, String(state.catalog.revision.rawValue)) else {
            throw HanlinExternalBridgeError.staleRoute
        }
        guard state.leaseExpiresAt > now, access.expiresAt > now else {
            throw HanlinExternalBridgeError.expiredLease
        }
        guard request.deadline > now, request.deadline <= now.addingTimeInterval(120) else {
            throw HanlinExternalBridgeError.deadlineExceeded
        }
        guard request.step >= 0, request.step <= 1024,
              request.providerCallID.lowercased() == request.requestID.uuidString.lowercased(),
              access.allowedAliases.contains(where: { HanlinBridgeWire.exact($0, request.alias) }),
              request.argumentsJSON.utf8.count <= HanlinBridgeWire.maximumArgumentsBytes else {
            throw HanlinExternalBridgeError.invalidEnvelope
        }
        _ = try HanlinJSONValue.decodeCanonicalJSON(Data(request.argumentsJSON.utf8),
            limits: .init(maximumDepth: 32, maximumArrayItems: 4096, maximumStringBytes: HanlinBridgeWire.maximumArgumentsBytes,
                          maximumPayloadBytes: HanlinBridgeWire.maximumArgumentsBytes, maximumNodes: 16_384))
    }

    private static func response(_ receipt: HanlinHostExecutionResult) throws -> HanlinJSONValue {
        let content: [HanlinJSONValue]
        let isError: Bool
        switch receipt.result.outcome {
        case .completed(let values):
            content = try values.map { value in
                let text: String
                switch value {
                case .text(let value): text = value
                case .structured(let value): text = String(decoding: try value.canonicalJSONData(), as: UTF8.self)
                case .resourceLink(let uri, let title): text = [title, uri].compactMap { $0 }.joined(separator: "\n")
                case .attachment: text = "An attachment is available in the original app."
                }
                return .object(["type": .string("text"), "text": .string(text)])
            }
            isError = false
        case .failed, .denied, .cancelled, .timedOut:
            content = [.object(["type": .string("text"), "text": .string("The app did not confirm successful completion.")])]
            isError = true
        }
        guard content.count <= 16 else { throw HanlinExternalBridgeError.responseTooLarge }
        var result: HanlinObject<HanlinJSONValue> = [
            "effectState": .string(receipt.effectState.rawValue),
            "content": .array(content),
            "structuredContent": .object(["originalReceipt": try HanlinBridgeWire.json(isError ? receipt.metadataReceipt() : receipt)]),
            "isError": .bool(isError)
        ]
        if let reference = receipt.reconciliationReference { result["reconciliationReference"] = .string(reference) }
        let value: HanlinJSONValue = .object(result)
        guard try value.canonicalJSONData().count <= HanlinBridgeWire.maximumResultBytes else {
            throw HanlinExternalBridgeError.responseTooLarge
        }
        return value
    }
}
