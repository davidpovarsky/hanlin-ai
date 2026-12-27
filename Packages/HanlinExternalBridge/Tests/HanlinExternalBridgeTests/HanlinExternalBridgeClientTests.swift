import Foundation
import Testing
import HanlinHostContracts
import HanlinAgentCore
import HanlinPlatformContracts
@testable import HanlinExternalBridge

@Suite(.timeLimit(.minutes(1)))
struct HanlinExternalBridgeClientTests {
    @Test(arguments: ["success", "changed", "invalidAck"])
    func stagedRegistrationValidatesEveryPageBeforeConnecting(_ outcome: String) async throws {
        let f = try ClientFixture(extraReadAliases: (0..<1800).map { "bridge_read_\($0)" })
        await f.start()
        let registration = await f.channel.next("/v1/devices/register")
        guard case .object(let header) = registration.body, header["catalogSize"] == .integer(1802),
              header["tools"] == .array([]) else {
            Issue.record("Expected staged registration")
            await f.channel.finish()
            return
        }
        await f.channel.reply(registration, body: f.lease("large"))
        var offset = 0
        while offset < 1802 {
            let post = await f.channel.next("/v1/devices/catalog")
            guard case .object(let page) = post.body, case .array(let tools)? = page["tools"] else {
                throw ClientTestError.invalidFixture
            }
            #expect(try post.body.canonicalJSONData().count <= HanlinBridgeWire.maximumBytes)
            #expect(page["offset"] == .integer(Int64(offset)))
            #expect(await f.channel.count("/v1/devices/poll") == 0)
            offset += tools.count
            if outcome == "changed" { await f.host.changeCatalog() }
            await f.channel.reply(post, body: .object([
                "accepted": .bool(true), "offset": .integer(Int64(outcome == "invalidAck" ? 0 : offset)),
                "complete": .bool(offset == 1802)
            ]))
            if outcome != "success" { break }
        }
        if outcome == "success" {
            _ = await f.channel.next("/v1/devices/poll")
            #expect(await f.channel.count("/v1/devices/catalog") > 1)
            #expect(await f.client.currentState().allowedTools.count == 1802)
        } else {
            _ = await f.channel.next("/v1/devices/revoke")
            #expect(await f.channel.count("/v1/devices/poll") == 0)
            #expect(await f.channel.count("/v1/devices/catalog") == 1)
        }
        await f.client.setAvailability(.background)
        await f.channel.finish()
    }

    @Test(arguments: [#"{"accepted":false}"#, #"{}"#])
    func invalidOrMissingAcknowledgementRetiresRouteWithoutRepeatingWrite(_ acknowledgement: String) async throws {
        try await withClientFixture { f in
            let first = try await f.connect(route: "first-route")
            let call = try f.request(first.registration, route: "first-route")
            await f.channel.reply(first.poll, body: try f.poll([call]))
            let result = await f.channel.next("/v1/devices/result")
            await f.channel.reply(result, data: Data(acknowledgement.utf8))
            let successor = await f.channel.next("/v1/devices/register")
            let successorID = try f.session(successor).id
            let previousID = try f.session(first.registration).id
            #expect(successorID != previousID)
            #expect(await f.host.executionCount == 1)
            #expect(await f.host.writeCount == 1)
            #expect(await f.channel.count("/v1/devices/result") == 1)
            #expect(await f.channel.revokedRoutes() == ["first-route"])
            let state = await f.client.currentState()
            #expect(state.phase == .connecting)
            #expect(state.audit.isEmpty)
        }
    }

    @Test func failedOldResultCannotStopSuccessorOrRemoveItsBusyOperation() async throws {
        try await withClientFixture { f in
            let first = try await f.connect(route: "first-route")
            await f.channel.reply(first.poll, body: try f.poll([f.request(first.registration, route: "first-route")]))
            let oldResult = await f.channel.next("/v1/devices/result")
            await f.client.contextChanged()
            let secondRegistration = await f.channel.next("/v1/devices/register")
            await f.channel.reply(secondRegistration, body: f.lease("second-route"))
            let secondPoll = await f.channel.next("/v1/devices/poll", route: "second-route")
            let executing = BridgeTestBarrier()
            await f.host.pauseExecutions([executing])
            let nextCall = try f.request(secondRegistration, route: "second-route")
            await f.channel.reply(secondPoll, body: try f.poll([nextCall]))
            await executing.waitUntilEntered()
            #expect(await f.client.currentState().phase == .busy)
            await f.channel.fail(oldResult)
            await f.channel.waitUntilReturned(oldResult)
            #expect(await f.client.currentState().phase == .busy)
            await executing.release()
            let nextResult = await f.channel.next("/v1/devices/result")
            let nextResultRoute = try nextResult.string("routeID")
            #expect(nextResultRoute == "second-route")
            await f.channel.reply(nextResult, body: .object(["accepted": .bool(true)]))
            let completed = await f.state { $0.audit.contains(where: { $0.id == nextCall.requestID }) }
            #expect(completed.phase == .busy || completed.phase == .connected)
            #expect(await f.channel.revokedRoutes() == ["first-route"])
            #expect(await f.channel.count("/v1/devices/register") == 2)
            #expect(await f.host.writeCount == 2)
        }
    }

    @Test func backgroundDuringRegistrationRevokesLateLeaseWithoutPublishingConnected() async throws {
        try await withClientFixture { f in
            await f.start()
            let registration = await f.channel.next("/v1/devices/register")
            await f.client.setAvailability(.background)
            await f.channel.reply(registration, body: f.lease("late-route"))
            _ = await f.channel.next("/v1/devices/revoke")
            let state = await f.client.currentState()
            #expect(state.phase == .disconnected)
            #expect(state.leaseExpiresAt == nil)
            #expect(state.clientNames.isEmpty)
            #expect(await f.channel.count("/v1/devices/poll") == 0)
            #expect(await f.host.executionCount == 0)
            await f.client.setAvailability(.visible)
            let successor = await f.channel.next("/v1/devices/register")
            let successorID = try f.session(successor).id
            let previousID = try f.session(registration).id
            #expect(successorID != previousID)
        }
    }

    @Test func stalePollCannotDispatchOrPublishNamesIntoSuccessor() async throws {
        try await withClientFixture { f in
            let first = try await f.connect(route: "first-route")
            await f.client.setAvailability(.locked)
            await f.client.setAvailability(.visible)
            let registration = await f.channel.next("/v1/devices/register")
            let leaseDate = Date.now.addingTimeInterval(25)
            await f.channel.reply(registration, body: f.lease("second-route", expires: leaseDate))
            let currentPoll = await f.channel.next("/v1/devices/poll", route: "second-route")
            await f.channel.reply(first.poll, body: try f.poll(
                [f.request(first.registration, route: "first-route")], clients: ["old-private-client"]))
            await f.channel.waitUntilReturned(first.poll)
            await f.channel.reply(currentPoll, body: try f.poll([], clients: ["current-client"], expires: leaseDate))
            _ = await f.channel.next("/v1/devices/poll", route: "second-route")
            let state = await f.client.currentState()
            #expect(state.phase == .connected)
            #expect(state.clientNames == ["current-client"])
            let actualLease = try #require(state.leaseExpiresAt)
            #expect(abs(actualLease.timeIntervalSince(leaseDate)) < 1)
            #expect(await f.host.executionCount == 0)
            #expect(await f.channel.count("/v1/devices/result") == 0)
            #expect(await f.channel.revokedRoutes() == ["first-route"])
        }
    }

    @Test func credentialRevocationFinishesBeforeConcurrentStartCanRegister() async throws {
        try await withClientFixture { f in
            let first = try await f.connect(route: "first-route")
            let revoking = BridgeTestBarrier()
            await f.channel.pauseCredentialRevocation(revoking)
            let disconnect = Task { try await f.client.disconnect(revokeCredentials: true) }
            await revoking.waitUntilEntered()
            await f.client.start(sessionProvider: f.provider)
            #expect(await f.channel.count("/v1/devices/register") == 1)
            #expect(await f.client.currentState().phase == .disconnected)
            await revoking.release()
            try await disconnect.value
            let successor = await f.channel.next("/v1/devices/register")
            let successorID = try f.session(successor).id
            let previousID = try f.session(first.registration).id
            #expect(successorID != previousID)
            #expect(await f.channel.credentialRevocationCount == 1)
            #expect(await f.channel.revokedRoutes() == ["first-route"])
        }
    }
}

private enum ClientTestError: Error { case invalidFixture }

private struct RecordedBridgePost: Sendable {
    let id: UUID
    let path: String
    let body: HanlinJSONValue

    func string(_ key: String) throws -> String {
        guard case .object(let object) = body, case .string(let value)? = object[key] else {
            throw ClientTestError.invalidFixture
        }
        return value
    }
}

/// Responses intentionally remain controllable after cancellation, modelling late network callbacks.
/// Fixture cleanup closes every continuation; production transport behavior is unchanged.
private actor ScriptedBridgeChannel: HanlinBridgeTransport {
    private var history: [RecordedBridgePost] = []
    private var unclaimed: [RecordedBridgePost] = []
    private var waiters: [String: [CheckedContinuation<RecordedBridgePost, Never>]] = [:]
    private var replies: [UUID: CheckedContinuation<Data, any Error>] = [:]
    private var returned = Set<UUID>()
    private var returnWaiters: [UUID: [CheckedContinuation<Void, Never>]] = [:]
    private var revocation: BridgeTestBarrier?
    private var closed = false
    private(set) var credentialRevocationCount = 0

    func post<Response: Decodable & Sendable>(_ path: String, body: HanlinJSONValue,
                                             as: Response.Type) async throws -> Response {
        guard !closed else { throw CancellationError() }
        let record = RecordedBridgePost(id: UUID(), path: path, body: body)
        defer {
            returned.insert(record.id)
            for waiter in returnWaiters.removeValue(forKey: record.id) ?? [] { waiter.resume() }
        }
        let data: Data
        if path == "/v1/devices/revoke" {
            recordArrival(record)
            data = Data(#"{"revoked":true}"#.utf8)
        } else {
            data = try await withCheckedThrowingContinuation { continuation in
                replies[record.id] = continuation
                recordArrival(record)
            }
        }
        return try HanlinBridgeWire.decoder().decode(Response.self, from: data)
    }

    private func recordArrival(_ record: RecordedBridgePost) {
        history.append(record)
        let routeKey = record.path + "|" + ((try? record.string("routeID")) ?? "")
        let key = waiters[routeKey]?.isEmpty == false ? routeKey : record.path
        if var pending = waiters[key], !pending.isEmpty {
            let first = pending.removeFirst()
            waiters[key] = pending
            first.resume(returning: record)
        } else { unclaimed.append(record) }
    }

    func next(_ path: String, route: String? = nil) async -> RecordedBridgePost {
        if let index = unclaimed.firstIndex(where: { $0.path == path && (route == nil || (try? $0.string("routeID")) == route) }) {
            return unclaimed.remove(at: index)
        }
        let key = route.map { path + "|" + $0 } ?? path
        return await withCheckedContinuation { waiters[key, default: []].append($0) }
    }

    func reply(_ record: RecordedBridgePost, data: Data) { replies.removeValue(forKey: record.id)?.resume(returning: data) }
    func reply(_ record: RecordedBridgePost, body: HanlinJSONValue) {
        do { reply(record, data: try body.canonicalJSONData()) }
        catch { replies.removeValue(forKey: record.id)?.resume(throwing: error) }
    }
    func fail(_ record: RecordedBridgePost) { replies.removeValue(forKey: record.id)?.resume(throwing: HanlinExternalBridgeError.transportFailure) }
    func count(_ path: String) -> Int { history.filter { $0.path == path }.count }
    func revokedRoutes() -> [String] { history.filter { $0.path == "/v1/devices/revoke" }.compactMap { try? $0.string("routeID") } }
    func waitUntilReturned(_ record: RecordedBridgePost) async {
        guard !returned.contains(record.id) else { return }
        await withCheckedContinuation { returnWaiters[record.id, default: []].append($0) }
    }
    func pauseCredentialRevocation(_ barrier: BridgeTestBarrier) { revocation = barrier }
    func revokeCredentials() async throws {
        credentialRevocationCount += 1
        if let revocation { await revocation.pause() }
    }
    func finish() {
        closed = true
        let pending = replies.values
        replies.removeAll()
        for continuation in pending { continuation.resume(throwing: CancellationError()) }
    }
}

private struct ClientFixture: Sendable {
    let host: BridgeTestHost
    let channel: ScriptedBridgeChannel
    let client: HanlinExternalBridgeClient
    let provider: HanlinExternalBridgeClient.SessionProvider

    init(extraReadAliases: [String] = []) throws {
        let context = try BridgeFixture.context()
        let host = BridgeTestHost(context: context, extraReadAliases: extraReadAliases)
        let bridge = HanlinExternalHostBridge(host: host, dispatcher: HanlinHostDispatcher(host: host))
        let channel = ScriptedBridgeChannel()
        self.host = host
        self.channel = channel
        client = HanlinExternalBridgeClient(bridge: bridge, testingTransport: channel, device: try BridgeFixture.device())
        let conversationID = UUID()
        provider = {
            let session = HanlinHostSession(conversationID: conversationID, context: context)
            return .init(session: session, access: .init(session: session,
                allowedAliases: Set(extraReadAliases + ["bridge_read", "bridge_edit"]), allowsWrites: true,
                expiresAt: .now.addingTimeInterval(300)))
        }
    }

    func start() async {
        await client.setAvailability(.visible)
        await client.start(sessionProvider: provider)
    }
    func connect(route: String) async throws -> (registration: RecordedBridgePost, poll: RecordedBridgePost) {
        await start()
        let registration = await channel.next("/v1/devices/register")
        await channel.reply(registration, body: lease(route))
        return (registration, await channel.next("/v1/devices/poll"))
    }
    func session(_ registration: RecordedBridgePost) throws -> HanlinHostSession {
        guard case .object(let body) = registration.body, let value = body["session"] else {
            throw ClientTestError.invalidFixture
        }
        return try HanlinBridgeWire.decoder().decode(HanlinHostSession.self, from: value.canonicalJSONData())
    }
    func request(_ registration: RecordedBridgePost, route: String) throws -> HanlinBridgeInvocation {
        let session = try session(registration)
        let id = UUID()
        return .init(requestID: id, runID: session.conversationID, providerCallID: id.uuidString,
            routeID: route, sessionID: session.id, context: session.context, capabilityRevision: "1",
            alias: "bridge_edit", argumentsJSON: #"{"text":"authorized"}"#,
            expectedRevision: "r1", deadline: .now.addingTimeInterval(20))
    }
    func lease(_ route: String, expires: Date = .now.addingTimeInterval(30)) -> HanlinJSONValue {
        .object(["wireVersion": .integer(1), "routeID": .string(route),
                 "leaseExpiresAt": .string(expires.ISO8601Format()), "heartbeatIntervalSeconds": .integer(10)])
    }
    func poll(_ calls: [HanlinBridgeInvocation], clients: [String] = [],
              expires: Date = .now.addingTimeInterval(30)) throws -> HanlinJSONValue {
        let commands = try calls.map { call -> HanlinJSONValue in
            guard case .object(var command) = try HanlinBridgeWire.json(call) else { throw ClientTestError.invalidFixture }
            command["kind"] = .string("invoke")
            return .object(command)
        }
        return .object(["commands": .array(commands), "leaseExpiresAt": .string(expires.ISO8601Format()),
                        "clientNames": .array(clients.map { .string($0) })])
    }
    func state(matching predicate: @Sendable (HanlinBridgeConnectionSnapshot) -> Bool) async -> HanlinBridgeConnectionSnapshot {
        for await state in await client.states() { if predicate(state) { return state } }
        return await client.currentState()
    }
    func close() async {
        try? await client.disconnect()
        await channel.finish()
    }
}

private func withClientFixture(_ body: @Sendable (ClientFixture) async throws -> Void) async throws {
    let fixture = try ClientFixture()
    do { try await body(fixture) }
    catch { await fixture.close(); throw error }
    await fixture.close()
}
