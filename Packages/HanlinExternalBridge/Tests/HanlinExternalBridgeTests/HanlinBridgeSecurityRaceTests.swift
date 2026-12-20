import Foundation
import Testing
import HanlinHostContracts
import HanlinPlatformContracts
@testable import HanlinExternalBridge

@Suite(.timeLimit(.minutes(1)))
struct HanlinBridgeSecurityRaceTests {
    @Test func cachedResultRequiresCurrentContext() async throws {
        let f = try await BridgeFixture.make()
        let request = f.request()
        _ = try await f.bridge.execute(request)
        await f.host.replaceContext(try BridgeFixture.context())
        await #expect(throws: HanlinExternalBridgeError.staleRoute) {
            _ = try await f.bridge.execute(request)
        }
        #expect(await f.host.executionCount == 1)
    }

    @Test func cachedResultRequiresCurrentCatalog() async throws {
        let f = try await BridgeFixture.make()
        let request = f.request()
        _ = try await f.bridge.execute(request)
        await f.host.changeCatalog()
        await #expect(throws: HanlinExternalBridgeError.staleRoute) {
            _ = try await f.bridge.execute(request)
        }
        #expect(await f.host.executionCount == 1)
    }

    @Test func catalogRevokedDuringWriteSuppressesPayloadButRetainsOriginalReceipt() async throws {
        let f = try await BridgeFixture.make(writes: true)
        let gate = BridgeTestBarrier()
        await f.host.pauseExecutions([gate])
        let operation = Task { try await f.bridge.execute(f.request(alias: "bridge_edit", revision: "r1")) }
        await gate.waitUntilEntered()
        await f.host.changeCatalog()
        await gate.release()
        await #expect(throws: HanlinExternalBridgeError.staleRoute) { _ = try await operation.value }
        #expect(await f.host.writeCount == 1)
        let receipts = await f.dispatcher.receipts(for: f.activation.session)
        #expect(receipts.count == 1)
        #expect(receipts.first?.effectState == .confirmedCommitted)
    }

    @Test func activeAdmissionRecoversAfterCompletionAndCancellation() async throws {
        let f = try await BridgeFixture.make(writes: true)
        let gates = (0..<64).map { _ in BridgeTestBarrier() }
        await f.host.pauseExecutions(gates)
        var tasks: [Task<HanlinJSONValue, Error>] = []
        for gate in gates {
            tasks.append(Task { try await f.bridge.execute(f.request()) })
            await gate.waitUntilEntered()
        }
        await #expect(throws: HanlinExternalBridgeError.invalidEnvelope) {
            _ = try await f.bridge.execute(f.request())
        }
        tasks[0].cancel()
        await gates[0].release()
        _ = await tasks[0].result
        _ = try await f.bridge.execute(f.request(alias: "bridge_edit", revision: "r1"))
        for gate in gates.dropFirst() { await gate.release() }
        for task in tasks.dropFirst() { _ = try await task.value }
        #expect(await f.host.executionCount == 65)
        #expect(await f.host.writeCount == 1)
    }

    @Test func concurrentConflictingRequestCannotEnterOriginalHostTwice() async throws {
        let f = try await BridgeFixture.make(writes: true)
        let firstCatalog = BridgeTestBarrier(), secondCatalog = BridgeTestBarrier()
        let executing = BridgeTestBarrier()
        await f.host.pauseCatalogs([firstCatalog, secondCatalog])
        await f.host.pauseExecutions([executing])
        let a = f.request(alias: "bridge_edit", revision: "r1")
        let b = f.request(alias: "bridge_edit", id: a.requestID, runID: UUID(), revision: "r1", deadline: a.deadline)
        let operationA = Task { try await f.bridge.execute(a) }
        await firstCatalog.waitUntilEntered()
        let operationB = Task { try await f.bridge.execute(b) }
        await secondCatalog.waitUntilEntered()
        await firstCatalog.release()
        await executing.waitUntilEntered()
        await secondCatalog.release()
        await #expect(throws: HanlinExternalBridgeError.idempotencyConflict) { _ = try await operationB.value }
        await executing.release()
        _ = try await operationA.value
        #expect(await f.host.executionCount == 1)
        #expect(await f.host.writeCount == 1)
    }

    @Test func byteDifferentCanonicallyEquivalentArgumentsConflict() async throws {
        let f = try await BridgeFixture.make()
        let a = f.request(arguments: "{\"text\":\"\u{00e9}\"}")
        let b = f.request(id: a.requestID, arguments: "{\"text\":\"e\u{0301}\"}", deadline: a.deadline)
        #expect(a.argumentsJSON == b.argumentsJSON)
        #expect(Data(a.argumentsJSON.utf8) != Data(b.argumentsJSON.utf8))
        _ = try await f.bridge.execute(a)
        await #expect(throws: HanlinExternalBridgeError.idempotencyConflict) { _ = try await f.bridge.execute(b) }
        #expect(await f.host.executionCount == 1)
    }

    @Test func oldSuspensionCannotEraseSuccessorReservation() async throws {
        let f = try await BridgeFixture.make()
        let executing = BridgeTestBarrier(), cancelling = BridgeTestBarrier()
        await f.host.pauseExecutions([executing])
        let oldOperation = Task { try await f.bridge.execute(f.request()) }
        await executing.waitUntilEntered()
        await f.host.pauseCancellations([cancelling])
        let oldSuspension = Task { await f.bridge.suspend(expectedSessionID: f.activation.session.id) }
        await cancelling.waitUntilEntered()
        let next = try await f.freshSession()
        let request = next.request()
        _ = try await next.bridge.execute(request)
        await cancelling.release()
        await oldSuspension.value
        await executing.release()
        _ = await oldOperation.result
        let changed = next.request(id: request.requestID, runID: UUID(), deadline: request.deadline)
        await #expect(throws: HanlinExternalBridgeError.idempotencyConflict) {
            _ = try await next.bridge.execute(changed)
        }
        #expect(await f.host.executionCount == 2)
    }

    @Test func staleScopedCleanupLeavesSuccessorActive() async throws {
        let f = try await BridgeFixture.make()
        await f.bridge.suspend(expectedSessionID: f.activation.session.id)
        let next = try await f.freshSession()
        await f.bridge.suspend(expectedSessionID: f.activation.session.id)
        _ = try await next.bridge.execute(next.request())
        #expect(await f.host.executionCount == 1)
    }

    @Test func cancellationDuringCachedDeliveryDoesNotReleasePayload() async throws {
        let f = try await BridgeFixture.make()
        let request = f.request()
        _ = try await f.bridge.execute(request)
        let gate = BridgeTestBarrier()
        await f.host.pauseContexts([gate])
        let replay = Task { try await f.bridge.execute(request) }
        await gate.waitUntilEntered()
        replay.cancel()
        await gate.release()
        await #expect(throws: CancellationError.self) { _ = try await replay.value }
        #expect(await f.host.executionCount == 1)
    }
}
