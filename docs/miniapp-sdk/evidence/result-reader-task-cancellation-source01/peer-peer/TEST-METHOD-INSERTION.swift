    @Test func preCancelledReaderTaskPreservesBothInvocationsAndAllowsAnExactRetry() async throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = HanlinScriptExtensionStore(root: root)
        let selected = try command(), other = try command()
        #expect(selected.id != other.id)
        let selectedClaim = try #require(try store.enqueueAndClaim(selected))
        let otherClaim = try #require(try store.enqueueAndClaim(other))
        try store.complete(selectedClaim, status: .succeeded, value: .string("SELECTED_RESULT"))
        try store.complete(otherClaim, status: .succeeded, value: .string("OTHER_RESULT"))
        let selectedBefore = try #require(try store.receipt(for: selected.id))
        let otherBefore = try #require(try store.receipt(for: other.id))
        #expect(selectedBefore.status == .succeeded && otherBefore.status == .succeeded)
        let recordsBefore = try recordBytes(in: store)
        #expect(!recordsBefore.isEmpty)

        let selectedID = selected.id
        let reader = Task<Void, Error> {
            // Self-cancellation precedes the original synchronous read; no scheduling race.
            withUnsafeCurrentTask { $0?.cancel() }
            #expect(Task.isCancelled)
            _ = try HanlinInvocationResultFile.read(selectedID, from: store)
        }
        do {
            try await reader.value
            Issue.record("A pre-cancelled result reader returned a file.")
        } catch is CancellationError {}

        #expect(!Task.isCancelled)
        #expect(try store.receipt(for: selected.id) == selectedBefore)
        #expect(try store.receipt(for: other.id) == otherBefore)
        #expect(try recordBytes(in: store) == recordsBefore)
        #expect(try HanlinInvocationResultFile.read(selected.id, from: store).data == Data("SELECTED_RESULT".utf8))
        #expect(try HanlinInvocationResultFile.read(other.id, from: store).data == Data("OTHER_RESULT".utf8))
        #expect(try store.receipt(for: selected.id) == selectedBefore)
        #expect(try store.receipt(for: other.id) == otherBefore)
        #expect(try recordBytes(in: store) == recordsBefore)
    }

