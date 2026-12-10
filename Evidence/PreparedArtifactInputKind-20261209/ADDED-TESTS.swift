
    @Test(arguments: ["marker", "ledger"])
    func directoryAccountingLeavesAreRejectedWithoutChangingRetainedRequests(leaf: String) throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let request = try fixture.request(text: "retained request before input-kind rejection")
        let bytes = try request.encoded()
        let budget = try HanlinPreparedRequestStorageBudget(maximumStorageBytes: Int64(bytes.count), maximumArtifacts: 1)
        let file = try make(request, fixture, budget: budget)
        let url = try #require(file.fileURL)
        let beforeMarker = try Data(contentsOf: markerURL(fixture))
        let beforeLedger = try Data(contentsOf: ledgerURL(fixture))
        let next = try fixture.request(text: "must not reset existing accounting")
        let nextURL = try artifactURL(next, fixture)
        let replaced = leaf == "marker" ? markerURL(fixture) : ledgerURL(fixture)
        let retained = leaf == "marker" ? beforeMarker : beforeLedger
        let other = leaf == "marker" ? ledgerURL(fixture) : markerURL(fixture)
        let otherBytes = leaf == "marker" ? beforeLedger : beforeMarker

        try FileManager.default.removeItem(at: replaced)
        try FileManager.default.createDirectory(at: replaced, withIntermediateDirectories: false)
        let sentinel = replaced.appending(path: "private-fixture.txt")
        let sentinelBytes = Data("retain the rejected directory".utf8)
        try sentinelBytes.write(to: sentinel, options: .atomic)
        #expect(throws: HanlinScriptExtensionStoreError.invalidArtifactReference) {
            try make(next, fixture, budget: budget)
        }
        #expect(try replaced.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true)
        #expect(try Data(contentsOf: sentinel) == sentinelBytes)
        #expect(try Data(contentsOf: other) == otherBytes)
        #expect(try Data(contentsOf: url) == bytes)
        #expect(!FileManager.default.fileExists(atPath: nextURL.path))
        #expect(try fixture.store.pendingCommands().isEmpty)
        #expect(try fixture.store.receipt(for: next.invocationID) == nil)

        // Restore only this private fixture's exact original bytes, then prove
        // ordinary reuse and its retained admission charge still have their contract.
        try FileManager.default.removeItem(at: replaced)
        try retained.write(to: replaced, options: .atomic)
        let reuse = try make(request, fixture,
            budget: .init(maximumStorageBytes: 0, maximumArtifacts: 0))
        #expect(reuse.fileURL == url)
        #expect(throws: HanlinScriptExtensionStoreError.preparedRequestBudgetExceeded) {
            try make(next, fixture, budget: budget)
        }
        #expect(try Data(contentsOf: markerURL(fixture)) == beforeMarker)
        #expect(try Data(contentsOf: ledgerURL(fixture)) == beforeLedger)
        #expect(try Data(contentsOf: url) == bytes)
        #expect(!FileManager.default.fileExists(atPath: nextURL.path))
        #expect(try fixture.store.pendingCommands().isEmpty)
        #expect(try fixture.store.receipt(for: request.invocationID) == nil)
        #expect(try fixture.store.receipt(for: next.invocationID) == nil)
    }

