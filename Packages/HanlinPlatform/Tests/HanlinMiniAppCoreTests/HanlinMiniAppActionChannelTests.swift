import Foundation
import HanlinMiniAppCore
import HanlinPlatformContracts
import Testing

@Suite("Prepared MiniApp action delivery")
struct HanlinMiniAppActionChannelTests {
    @Test("An invocation returns its actual registered JavaScript result")
    func requestReplyPreservesIdentityAndPayload() async throws {
        let channel = HanlinMiniAppActionChannel()
        try await channel.register(actions: ["search"])
        let id = UUID()
        var nested: HanlinValue = .bool(true)
        for _ in 0..<65 { nested = .array([nested]) }
        let parameters: HanlinValue = .object([
            "query": .string("שלום {{origin}}"),
            "document": .string(String(repeating: "x", count: 1_048_577)),
            "nested": nested,
            "items": .array(Array(repeating: .null, count: 100_001))
        ])
        let task = Task { try await channel.invoke(id: id, action: "search", caller: "hanlin.host",
            parameters: parameters) }
        let request = try await channel.next()
        #expect(request.id == id)
        #expect(request.action == "search")
        #expect(request.parameters == parameters)
        let wire = try HanlinJSONValue.decodeCanonicalJSON(request.jsonData(), limits: .unbounded)
        guard case let .object(object) = wire else { Issue.record("Expected object"); return }
        #expect(object["caller"] == .string("hanlin.host"))
        #expect(try HanlinValue(jsonValue: #require(object["parameters"])) == parameters)
        try await channel.complete(id: id, result: .success(.object(["total": .integer(7)])))
        #expect(try await task.value == .object(["total": .integer(7)]))
        await channel.close()
    }

    @Test("Registration rejects missing handlers rather than claiming success")
    func missingHandlerIsAnError() async throws {
        let channel = HanlinMiniAppActionChannel()
        try await channel.register(actions: ["search"])
        await #expect(throws: HanlinMiniAppActionChannel.ChannelError.actionNotRegistered("missing")) {
            try await channel.invoke(action: "missing", caller: "hanlin.host", parameters: .null)
        }
        await channel.close()
    }

    @Test("Session teardown completes pending readers and invokes with an error")
    func closeDoesNotLeakSuspendedInvocation() async throws {
        let channel = HanlinMiniAppActionChannel()
        try await channel.register(actions: ["search"])
        let task = Task { try await channel.invoke(action: "search", caller: "hanlin.host", parameters: .null) }
        let request = try await channel.next()
        await channel.close()
        await #expect(throws: HanlinMiniAppActionChannel.ChannelError.closed) { try await task.value }
        await #expect(throws: HanlinMiniAppActionChannel.ChannelError.unknownInvocation) {
            try await channel.complete(id: request.id, result: .success(.null))
        }
        await #expect(throws: HanlinMiniAppActionChannel.ChannelError.closed) { try await channel.next() }
    }

    @Test("A late result from a cancelled call cannot complete another invocation")
    func cancellationInvalidatesOnlyItsOwnRequest() async throws {
        let channel = HanlinMiniAppActionChannel()
        try await channel.register(actions: ["search"])
        let first = Task { try await channel.invoke(action: "search", caller: "hanlin.host", parameters: .string("first")) }
        let request = try await channel.next()
        first.cancel()
        await #expect(throws: CancellationError.self) { try await first.value }
        await #expect(throws: HanlinMiniAppActionChannel.ChannelError.unknownInvocation) {
            try await channel.complete(id: request.id, result: .success(.null))
        }
        let second = Task { try await channel.invoke(action: "search", caller: "hanlin.host", parameters: .string("second")) }
        let next = try await channel.next()
        #expect(next.id != request.id)
        try await channel.complete(id: next.id, result: .success(.string("second-result")))
        #expect(try await second.value == .string("second-result"))
        await channel.close()
    }

    @Test("An exact runtime ACK retires cancellation and permits the next handler")
    func runtimeCancellationACKKeepsServiceAvailable() async throws {
        let channel = HanlinMiniAppActionChannel()
        try await channel.register(actions: ["search"])
        let first = Task { try await channel.invoke(action: "search", caller: "hanlin.host", parameters: .null) }
        let request = try await channel.nextForRuntime()
        let deliveryID = try #require(request.deliveryID)
        let wire = try HanlinJSONValue.decodeCanonicalJSON(request.jsonData(), limits: .unbounded)
        guard case let .object(object) = wire else { Issue.record("Expected object"); return }
        #expect(object["deliveryID"] == .string(deliveryID.uuidString))
        first.cancel()
        await #expect(throws: CancellationError.self) { try await first.value }
        // The original API does not become a cancellation-success fallback.
        await #expect(throws: HanlinMiniAppActionChannel.ChannelError.unknownInvocation) {
            try await channel.complete(id: request.id, result: .success(.string("late")))
        }
        #expect(try await channel.acknowledgeCompletion(id: request.id, deliveryID: deliveryID,
            result: .success(.string("late"))) == .cancelled)
        await #expect(throws: HanlinMiniAppActionChannel.ChannelError.unknownInvocation) {
            try await channel.acknowledgeCompletion(id: request.id, deliveryID: deliveryID,
                result: .success(.string("duplicate")))
        }
        let second = Task { try await channel.invoke(action: "search", caller: "hanlin.host", parameters: .null) }
        let next = try await channel.nextForRuntime()
        let nextDeliveryID = try #require(next.deliveryID)
        #expect(try await channel.acknowledgeCompletion(id: next.id, deliveryID: nextDeliveryID,
            result: .success(.string("second-result"))) == .completed)
        #expect(try await second.value == .string("second-result"))
        await channel.close()
    }

    @Test("Only runtime reads are serial; independent generic readers keep their old behavior")
    func runtimeDeliveryLimitLeavesGenericReadersIndependent() async throws {
        let channel = HanlinMiniAppActionChannel()
        try await channel.register(actions: ["search"])
        let runtime = Task { try await channel.invoke(action: "search", caller: "hanlin.host", parameters: .null) }
        let runtimeRequest = try await channel.nextForRuntime()
        let runtimeToken = try #require(runtimeRequest.deliveryID)
        await #expect(throws: HanlinMiniAppActionChannel.ChannelError.duplicateReader) {
            try await channel.nextForRuntime()
        }
        let generic = Task { try await channel.invoke(action: "search", caller: "hanlin.host", parameters: .null) }
        let genericRequest = try await channel.next()
        #expect(genericRequest.deliveryID == nil)
        let wire = try HanlinJSONValue.decodeCanonicalJSON(genericRequest.jsonData(), limits: .unbounded)
        guard case let .object(object) = wire else { Issue.record("Expected object"); return }
        #expect(object["deliveryID"] == nil)
        runtime.cancel()
        await #expect(throws: CancellationError.self) { try await runtime.value }
        generic.cancel()
        await #expect(throws: CancellationError.self) { try await generic.value }
        await #expect(throws: HanlinMiniAppActionChannel.ChannelError.unknownInvocation) {
            try await channel.acknowledgeCompletion(id: genericRequest.id, deliveryID: UUID(), result: .success(.null))
        }
        await #expect(throws: HanlinMiniAppActionChannel.ChannelError.duplicateReader) {
            try await channel.nextForRuntime()
        }
        #expect(try await channel.acknowledgeCompletion(id: runtimeRequest.id, deliveryID: runtimeToken,
            result: .failure(.executionFailed("late error"))) == .cancelled)
        await channel.close()
    }

    @Test("Cancelling a queued undelivered invocation cannot retire the running handler")
    func queuedCancellationDoesNotChangeRunningDelivery() async throws {
        let channel = HanlinMiniAppActionChannel()
        try await channel.register(actions: ["search"])
        let running = Task { try await channel.invoke(action: "search", caller: "hanlin.host", parameters: .null) }
        let request = try await channel.nextForRuntime()
        let token = try #require(request.deliveryID)
        let queuedID = UUID()
        let (events, continuation) = AsyncStream<Result<HanlinValue, any Error>>.makeStream()
        // The duplicate error proves the other invocation is actually enqueued;
        // no sleep, scheduler assumption or test-only channel inspection is used.
        let queued = (0..<2).map { _ in Task {
            do {
                continuation.yield(.success(try await channel.invoke(id: queuedID, action: "search",
                    caller: "hanlin.host", parameters: .string("queued"))))
            } catch { continuation.yield(.failure(error)) }
        } }
        var iterator = events.makeAsyncIterator()
        let firstEvent = try #require(await iterator.next())
        guard case let .failure(duplicateError) = firstEvent else { Issue.record("Expected duplicate invocation"); return }
        #expect(duplicateError as? HanlinMiniAppActionChannel.ChannelError == .duplicateInvocation)
        for task in queued { task.cancel() }
        let cancelledEvent = try #require(await iterator.next())
        guard case let .failure(cancellationError) = cancelledEvent else { Issue.record("Expected queued cancellation"); return }
        #expect(cancellationError is CancellationError)
        for task in queued { await task.value }
        continuation.finish()
        await #expect(throws: HanlinMiniAppActionChannel.ChannelError.unknownInvocation) {
            try await channel.acknowledgeCompletion(id: queuedID, deliveryID: token, result: .success(.null))
        }
        #expect(try await channel.acknowledgeCompletion(id: request.id, deliveryID: token,
            result: .success(.string("running-result"))) == .completed)
        #expect(try await running.value == .string("running-result"))
        await channel.close()
    }

    @Test("UUID reuse and generic completion cannot consume an older runtime cancellation")
    func reusedInvocationIDCannotConsumeCancelledDelivery() async throws {
        let channel = HanlinMiniAppActionChannel()
        try await channel.register(actions: ["search"])
        let id = UUID()
        let first = Task { try await channel.invoke(id: id, action: "search", caller: "hanlin.host", parameters: .null) }
        let old = try await channel.nextForRuntime()
        let oldToken = try #require(old.deliveryID)
        first.cancel()
        await #expect(throws: CancellationError.self) { try await first.value }
        let generic = Task { try await channel.invoke(id: id, action: "search", caller: "hanlin.host", parameters: .null) }
        let reused = try await channel.next()
        #expect(reused.id == id)
        try await channel.complete(id: id, result: .success(.string("generic-result")))
        #expect(try await generic.value == .string("generic-result"))
        // Legacy completion of the reused id must not erase the old token slot.
        #expect(try await channel.acknowledgeCompletion(id: id, deliveryID: oldToken,
            result: .success(.string("old-result"))) == .cancelled)
        let current = Task { try await channel.invoke(id: id, action: "search", caller: "hanlin.host", parameters: .null) }
        let fresh = try await channel.nextForRuntime()
        let freshToken = try #require(fresh.deliveryID)
        #expect(freshToken != oldToken)
        await #expect(throws: HanlinMiniAppActionChannel.ChannelError.unknownInvocation) {
            try await channel.acknowledgeCompletion(id: id, deliveryID: oldToken,
                result: .success(.string("duplicate-old-result")))
        }
        #expect(try await channel.acknowledgeCompletion(id: id, deliveryID: freshToken,
            result: .success(.string("current-result"))) == .completed)
        #expect(try await current.value == .string("current-result"))
        await channel.close()
    }

    @Test("Wrong token, unknown id and another session cannot acknowledge a delivery")
    func unrelatedRuntimeCompletionIsRejected() async throws {
        let channel = HanlinMiniAppActionChannel()
        let other = HanlinMiniAppActionChannel()
        try await channel.register(actions: ["search"])
        try await other.register(actions: ["search"])
        let invocation = Task { try await channel.invoke(action: "search", caller: "hanlin.host", parameters: .null) }
        let request = try await channel.nextForRuntime()
        let token = try #require(request.deliveryID)
        await #expect(throws: HanlinMiniAppActionChannel.ChannelError.unknownInvocation) {
            try await channel.acknowledgeCompletion(id: request.id, deliveryID: UUID(), result: .success(.null))
        }
        await #expect(throws: HanlinMiniAppActionChannel.ChannelError.unknownInvocation) {
            try await channel.acknowledgeCompletion(id: UUID(), deliveryID: token, result: .success(.null))
        }
        await #expect(throws: HanlinMiniAppActionChannel.ChannelError.unknownInvocation) {
            try await other.acknowledgeCompletion(id: request.id, deliveryID: token, result: .success(.null))
        }
        #expect(try await channel.acknowledgeCompletion(id: request.id, deliveryID: token,
            result: .success(.string("valid"))) == .completed)
        #expect(try await invocation.value == .string("valid"))
        await channel.close()
        await other.close()
    }

    @Test("Closing the session clears cancelled runtime delivery without accepting its late result")
    func closeRemovesRuntimeCancellationSlot() async throws {
        let channel = HanlinMiniAppActionChannel()
        try await channel.register(actions: ["search"])
        let invocation = Task { try await channel.invoke(action: "search", caller: "hanlin.host", parameters: .null) }
        let request = try await channel.nextForRuntime()
        let token = try #require(request.deliveryID)
        invocation.cancel()
        await #expect(throws: CancellationError.self) { try await invocation.value }
        await channel.close()
        await #expect(throws: HanlinMiniAppActionChannel.ChannelError.unknownInvocation) {
            try await channel.acknowledgeCompletion(id: request.id, deliveryID: token, result: .success(.null))
        }
        await #expect(throws: HanlinMiniAppActionChannel.ChannelError.closed) { try await channel.nextForRuntime() }
        await #expect(throws: HanlinMiniAppActionChannel.ChannelError.closed) {
            try await channel.invoke(id: request.id, action: "search", caller: "hanlin.host", parameters: .null)
        }
    }

    @Test("A runtime error completes transport but still fails its native invocation")
    func runtimeHandlerFailureRemainsFailure() async throws {
        let channel = HanlinMiniAppActionChannel()
        try await channel.register(actions: ["search"])
        let invocation = Task { try await channel.invoke(action: "search", caller: "hanlin.host", parameters: .null) }
        let request = try await channel.nextForRuntime()
        let token = try #require(request.deliveryID)
        #expect(try await channel.acknowledgeCompletion(id: request.id, deliveryID: token,
            result: .failure(.executionFailed("handler failed"))) == .completed)
        await #expect(throws: HanlinMiniAppActionChannel.ChannelError.executionFailed("handler failed")) {
            try await invocation.value
        }
        await channel.close()
    }

    @Test("The legacy no-token completion still releases a normally completed runtime delivery")
    func legacyNoTokenCompletionReleasesRuntimeSlot() async throws {
        let channel = HanlinMiniAppActionChannel()
        try await channel.register(actions: ["search"])
        let legacy = Task { try await channel.invoke(action: "search", caller: "hanlin.host", parameters: .null) }
        let request = try await channel.nextForRuntime()
        try await channel.complete(id: request.id, result: .success(.string("legacy-result")))
        #expect(try await legacy.value == .string("legacy-result"))
        let current = Task { try await channel.invoke(action: "search", caller: "hanlin.host", parameters: .null) }
        let next = try await channel.nextForRuntime()
        let token = try #require(next.deliveryID)
        #expect(try await channel.acknowledgeCompletion(id: next.id, deliveryID: token,
            result: .success(.null)) == .completed)
        #expect(try await current.value == .null)
        await channel.close()
    }
}
