import Foundation
import Testing
import HanlinHostContracts
import HanlinAgentCore
import HanlinPlatformContracts
@testable import HanlinExternalBridge

@Suite struct HanlinExternalHostBridgeTests {
    @Test func originalDispatcherUsedForEmbeddedAndExternal() async throws {
        let f = try await BridgeFixture.make()
        _ = try await f.dispatcher.dispatch(alias: "bridge_read", argumentsJSON: #"{"text":"embedded"}"#,
            providerCallID: "embedded-call", runID: UUID(), step: 0, session: f.activation.session,
            catalog: f.catalog, limits: .init())
        let response = try await f.bridge.execute(f.request())
        #expect(BridgeFixture.effect(response) == "confirmedNoEffect")
        #expect(await f.host.executionCount == 2)
        #expect(await f.host.lastOrigin == .assistantModel)
        #expect(await f.host.lastGrantCount == 0)
    }

    @Test func largeCatalogIncludesAllGrantedAliasesAndFiltersWrites() async throws {
        let context = try BridgeFixture.context()
        let aliases = (0..<160).map { "bridge_read_\($0)" }
        let host = BridgeTestHost(context: context, extraReadAliases: aliases)
        let bridge = HanlinExternalHostBridge(host: host, dispatcher: .init(host: host))
        let session = HanlinHostSession(conversationID: UUID(), context: context)
        let access = HanlinExternalAccess(session: session, allowedAliases: Set(aliases + ["bridge_edit"]),
                                          expiresAt: .now.addingTimeInterval(60))
        let (wire, summaries, _) = try await bridge.prepare(.init(session: session, access: access),
                                                            device: BridgeFixture.device())
        guard case .object(let registration) = wire, case .array(let tools)? = registration["tools"] else {
            Issue.record("Expected registered tools")
            return
        }
        #expect(tools.count == aliases.count)
        #expect(Set(summaries.map(\.id)) == Set(aliases))
    }

    @Test func catalogIsPlainSchemaAndFiltersWrites() async throws {
        let c = try BridgeFixture.context()
        let host = BridgeTestHost(context: c)
        let bridge = HanlinExternalHostBridge(host: host, dispatcher: .init(host: host))
        let session = HanlinHostSession(conversationID: UUID(), context: c)
        let (wire, summaries, _) = try await bridge.prepare(.init(session: session,
            access: .init(session: session, allowedAliases: ["bridge_read", "bridge_edit"],
                          expiresAt: .now.addingTimeInterval(60))), device: BridgeFixture.device())
        guard case .object(let registration) = wire, case .array(let tools)? = registration["tools"],
              case .object(let tool) = tools[0], case .object(let schema)? = tool["inputSchema"] else {
            Issue.record("Expected plain MCP JSON schema"); return
        }
        #expect(tools.count == 1)
        #expect(summaries.count == 1)
        #expect(schema["type"] == .string("object"))
        #expect(registration["allowsWrites"] == .bool(false))
    }

    @Test func selectionRequiresExplicitLocalOptIn() async throws {
        let c = try BridgeFixture.context(selection: ["range-a"])
        let host = BridgeTestHost(context: c)
        let bridge = HanlinExternalHostBridge(host: host, dispatcher: .init(host: host))
        let session = HanlinHostSession(conversationID: UUID(), context: c)
        await #expect(throws: HanlinExternalBridgeError.denied) {
            _ = try await bridge.prepare(.init(session: session, access: .init(session: session,
                allowedAliases: ["bridge_read"], expiresAt: .now.addingTimeInterval(60))), device: BridgeFixture.device())
        }
        #expect(await host.executionCount == 0)
    }

    @Test func wrongAccountNeverReachesHost() async throws {
        let f = try await BridgeFixture.make()
        let other = try BridgeFixture.context(account: "account-b")
        await #expect(throws: HanlinExternalBridgeError.staleRoute) {
            _ = try await f.bridge.execute(f.request(context: other))
        }
        #expect(await f.host.executionCount == 0)
    }

    @Test func externalWriteOptInDoesNotBypassConsent() async throws {
        let f = try await BridgeFixture.make(writes: true)
        await f.host.setMode(.deny)
        let result = try await f.bridge.execute(f.request(alias: "bridge_edit", revision: "r1"))
        #expect(BridgeFixture.effect(result) == "notDispatched")
        #expect(await f.host.writeCount == 0)
        let bytes = try result.canonicalJSONData()
        #expect(!String(decoding: bytes, as: UTF8.self).contains("private diagnostic"))
    }

    @Test func writesDeniedWithoutLocalOptIn() async throws {
        let f = try await BridgeFixture.make()
        await #expect(throws: HanlinExternalBridgeError.denied) {
            _ = try await f.bridge.execute(f.request(alias: "bridge_edit", revision: "r1"))
        }
        #expect(await f.host.executionCount == 0)
    }

    @Test func staleRevisionDoesNotDispatch() async throws {
        let f = try await BridgeFixture.make(writes: true)
        await #expect(throws: HanlinHostError.staleContext) {
            _ = try await f.bridge.execute(f.request(alias: "bridge_edit", revision: "r0"))
        }
        #expect(await f.host.writeCount == 0)
        #expect(await f.host.executionCount == 0)
    }

    @Test func replayReturnsSameReceiptAndSingleCommit() async throws {
        let f = try await BridgeFixture.make(writes: true)
        let command = f.request(alias: "bridge_edit", revision: "r1")
        let first = try await f.bridge.execute(command)
        let repeated = try await f.bridge.execute(command)
        #expect(first == repeated)
        #expect(BridgeFixture.effect(first) == "confirmedCommitted")
        #expect(await f.host.writeCount == 1)
    }

    @Test func longActivationKeepsExecutingWithoutReplayingRetiredWrites() async throws {
        let f = try await BridgeFixture.make(writes: true)
        let committed = f.request(alias: "bridge_edit", revision: "r1")
        let uncertain = f.request(alias: "bridge_edit", revision: "r1")
        let first = try await f.bridge.execute(committed)
        #expect(BridgeFixture.effect(first) == "confirmedCommitted")
        await f.host.setMode(.throwAfterWrite)
        let interrupted = try await f.bridge.execute(uncertain)
        #expect(BridgeFixture.effect(interrupted) == "uncertain")
        await f.host.setMode(.normal)
        for _ in 0..<80 {
            let read = try await f.bridge.execute(f.request())
            #expect(BridgeFixture.effect(read) == "confirmedNoEffect")
            let write = f.request(alias: "bridge_edit", revision: "r1")
            let receipt = try await f.bridge.execute(write)
            #expect(BridgeFixture.effect(receipt) == "confirmedCommitted")
            let replay = try await f.bridge.execute(write)
            #expect(receipt == replay)
        }
        for retired in [committed, uncertain, f.request(id: committed.requestID, runID: UUID())] {
            await #expect(throws: HanlinExternalBridgeError.unresolvedWrite) {
                _ = try await f.bridge.execute(retired)
            }
        }
        #expect(await f.host.executionCount == 162)
        #expect(await f.host.writeCount == 82)
        await f.bridge.suspend()
        let successor = try await f.freshSession()
        await #expect(throws: HanlinExternalBridgeError.staleRoute) {
            _ = try await successor.bridge.execute(uncertain)
        }
        _ = try await successor.bridge.execute(successor.request())
        #expect(await f.host.writeCount == 82)
    }

    @Test func sameKeyChangedArgumentsConflicts() async throws {
        let f = try await BridgeFixture.make(writes: true)
        let first = f.request(alias: "bridge_edit", revision: "r1")
        _ = try await f.bridge.execute(first)
        let changed = f.request(alias: "bridge_edit", id: first.requestID, arguments: #"{"text":"changed"}"#, revision: "r1")
        await #expect(throws: HanlinExternalBridgeError.idempotencyConflict) {
            _ = try await f.bridge.execute(changed)
        }
        #expect(await f.host.writeCount == 1)
    }

    @Test func uncertainCommitIsNeverRepeated() async throws {
        let f = try await BridgeFixture.make(writes: true)
        await f.host.setMode(.throwAfterWrite)
        let command = f.request(alias: "bridge_edit", revision: "r1")
        let first = try await f.bridge.execute(command)
        let repeated = try await f.bridge.execute(command)
        #expect(BridgeFixture.effect(first) == "uncertain")
        #expect(first == repeated)
        #expect(await f.host.writeCount == 1)
    }

    @Test func contextChangeSuppressesPrivateResult() async throws {
        let f = try await BridgeFixture.make(writes: true)
        await f.host.setMode(.changeContext)
        await #expect(throws: HanlinExternalBridgeError.staleRoute) {
            _ = try await f.bridge.execute(f.request(alias: "bridge_edit", revision: "r1"))
        }
        #expect(await f.host.writeCount == 1)
    }

    @Test func suspendRejectsOldCallsAndOldSession() async throws {
        let f = try await BridgeFixture.make()
        await f.bridge.suspend()
        await #expect(throws: HanlinExternalBridgeError.offline) { _ = try await f.bridge.execute(f.request()) }
        await #expect(throws: HanlinExternalBridgeError.staleRoute) {
            _ = try await f.bridge.prepare(f.activation, device: BridgeFixture.device())
        }
        #expect(await f.host.executionCount == 0)
    }

    @Test func expiredLeaseCannotRenew() async throws {
        let f = try await BridgeFixture.make()
        await #expect(throws: HanlinExternalBridgeError.expiredLease) {
            try await f.bridge.renew(routeID: "route-a", expiresAt: .now.addingTimeInterval(60),
                                     now: .now.addingTimeInterval(31))
        }
    }

    @Test func deadlinesAndCatalogChangeFailBeforeDispatch() async throws {
        let f = try await BridgeFixture.make()
        await #expect(throws: HanlinExternalBridgeError.deadlineExceeded) {
            _ = try await f.bridge.execute(f.request(deadline: .now.addingTimeInterval(-1)))
        }
        await f.host.changeCatalog()
        await #expect(throws: HanlinExternalBridgeError.staleRoute) { _ = try await f.bridge.execute(f.request()) }
        #expect(await f.host.executionCount == 0)
    }

    @Test func originalArgumentBytesPreserved() async throws {
        let f = try await BridgeFixture.make()
        let arguments = #"{ "text": "שלום", "number": 31.81660000000000001 }"#
        _ = try await f.bridge.execute(f.request(arguments: arguments))
        #expect(await f.host.lastArguments == Data(arguments.utf8))
    }

    @Test func inactiveAndExpiredStateAreNotLive() {
        let now = Date()
        var state = HanlinBridgeConnectionSnapshot(phase: .busy, leaseExpiresAt: now,
            appDisplayName: "Notebook", deviceDisplayName: "iPad")
        #expect(!state.hasLiveLease(at: now))
        state.leaseExpiresAt = now.addingTimeInterval(1)
        #expect(state.hasLiveLease(at: now))
        state.phase = .reconnecting
        #expect(!state.hasLiveLease(at: now))
        #expect(!HanlinBridgeSceneAvailability.background.permitsLiveConnection)
        #expect(!HanlinBridgeSceneAvailability.locked.permitsLiveConnection)
        #expect(HanlinBridgeSceneAvailability.foregroundInactive.permitsLiveConnection)
    }
}

@Suite struct AccountBridgeCredentialTests {
    @Test func unboundOrWrongResourceNeverReadsAccountSession() async throws {
        let credentials = HanlinAccountBridgeCredentials(service: "notebook", appID: "test", deviceID: "test") {
            Issue.record("Session requested outside the bound device audience")
            throw HanlinExternalBridgeError.denied
        }
        let audience = try #require(URL(string: "https://mcp.itorah.pp.ua/mcp"))
        await #expect(throws: HanlinExternalBridgeError.self) { try await credentials.accessToken(for: audience) }
        await credentials.bind(try BridgeFixture.context())
        await #expect(throws: HanlinExternalBridgeError.self) {
            try await credentials.accessToken(for: audience.appendingPathComponent("notebook"))
        }
        try await credentials.revoke()
        await #expect(throws: HanlinExternalBridgeError.self) { try await credentials.accessToken(for: audience) }
    }
}
