    @Test func legacyWaitPreservesARealCancelledReceiptAndTheOtherInvocation() async throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = HanlinScriptExtensionStore(root: root)
        let cancelled = try command(), other = try command()
        try store.enqueue(cancelled)
        _ = try store.requestCancellation(cancelled.id)
        let otherClaim = try #require(try store.enqueueAndClaim(other))
        try store.complete(otherClaim, status: .succeeded, value: .string("OTHER_WAIT_RESULT"))
        let cancelledBefore = try #require(try store.receipt(for: cancelled.id))
        let otherBefore = try #require(try store.receipt(for: other.id))
        #expect(cancelledBefore.status == .cancelled && cancelledBefore.cancellationRequested)
        #expect(otherBefore.status == .succeeded)
        let beforeBytes = try recordBytes(in: store)
        #expect(!beforeBytes.isEmpty && !Task.isCancelled)

        do {
            _ = try await HanlinAwaitInvocationResultIntent.waitForResult(cancelled.id, from: store)
            Issue.record("A cancelled invocation returned a legacy Wait result.")
        } catch is CancellationError {}
        #expect(try store.receipt(for: cancelled.id) == cancelledBefore)
        #expect(try store.receipt(for: other.id) == otherBefore)
        #expect(try recordBytes(in: store) == beforeBytes)

        let result = try await HanlinAwaitInvocationResultIntent.waitForResult(other.id, from: store)
        #expect(result == "OTHER_WAIT_RESULT")
        #expect(try store.receipt(for: cancelled.id) == cancelledBefore)
        #expect(try store.receipt(for: other.id) == otherBefore)
        #expect(try recordBytes(in: store) == beforeBytes)
    }

    @Test(arguments: ["text", "data", "json"])
    func legacyWaitKeepsSucceededValuesAfterCancellationRequestAndTheOriginalDeadline(format: String) async throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = HanlinScriptExtensionStore(root: root)
        let fixtures: [String: (HanlinValue, String)] = [
            "text": (.string("תוצאה מקורית"), "תוצאה מקורית"),
            "data": (.data(Data([0, 255, 10])), "AP8K"),
            "json": (.object(["a": .integer(7), "b": .bool(true)]), #"{"a":7,"b":true}"#)
        ]
        let (value, expected) = try #require(fixtures[format])
        let original = try command()
        let delivery = try #require(original.invocation.delivery)
        let createdAt = Date(timeIntervalSince1970: 1_700_000_000)
        let expiresAt = createdAt.addingTimeInterval(600)
        let historical = HanlinScriptResumeCommand(
            id: original.id, createdAt: createdAt,
            invocation: .init(identity: original.invocation.identity,
                entityID: original.invocation.entityID, parameters: original.invocation.parameters,
                delivery: .init(appID: delivery.appID, source: .shortcuts, expiresAt: expiresAt)))
        let claim = try #require(try store.enqueueAndClaim(historical, now: createdAt.addingTimeInterval(1)))
        _ = try store.requestCancellation(historical.id, now: createdAt.addingTimeInterval(2))
        try store.complete(claim, status: .succeeded, value: value, now: createdAt.addingTimeInterval(3))
        let before = try #require(try store.receipt(for: historical.id))
        #expect(before.status == .succeeded && before.cancellationRequested)
        #expect(expiresAt < .now && !Task.isCancelled)
        let beforeBytes = try recordBytes(in: store)
        #expect(!beforeBytes.isEmpty)

        let result = try await HanlinAwaitInvocationResultIntent.waitForResult(historical.id, from: store)
        #expect(result == expected)
        #expect(try store.receipt(for: historical.id) == before)
        #expect(try recordBytes(in: store) == beforeBytes)
    }

