    @Test func directorySourceIsRejectedAndOrdinaryFileStillCommits() throws {
        let root = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try HanlinShareInboxStore(container: root), id = try store.begin()
        let directory = root.appending(path: "provider-directory", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        let source = directory.appending(path: "retained.bin"), bytes = Data([0, 1, 2, 255])
        try bytes.write(to: source)

        #expect(throws: HanlinShareInboxError.invalidFile) {
            _ = try store.copyFile(directory, batchID: id, ordinal: 0, typeIdentifier: UTType.data.identifier)
        }
        let stagedFiles = store.directory.appending(path: "Staging/\(id.uuidString.lowercased())/Files")
        #expect(try FileManager.default.contentsOfDirectory(at: stagedFiles, includingPropertiesForKeys: nil).isEmpty)
        #expect(try Data(contentsOf: source) == bytes)
        #expect(try store.scan().batches.isEmpty)

        let item = try store.copyFile(source, batchID: id, ordinal: 0, typeIdentifier: UTType.data.identifier)
        let batch = try store.commit(id, items: [item])
        #expect(try store.scan().batches == [batch])
        #expect(try Data(contentsOf: store.ownedFile(batchID: id, itemID: item.id)) == bytes)
        #expect(item.bytes == Int64(bytes.count))
        #expect(item.sha256 == SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined())
    }

    @Test func directoryOwnedFileIsRejectedWithoutChangingHealthyBatchOrRetryRecords() throws {
        let root = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try HanlinShareInboxStore(container: root), id = try store.begin()
        let source = root.appending(path: "ordinary.bin"), bytes = Data([3, 5, 8])
        try bytes.write(to: source)
        let item = try store.copyFile(source, batchID: id, ordinal: 0, typeIdentifier: UTType.data.identifier)
        let original = try store.commit(id, items: [item])
        let healthyID = try store.begin()
        let healthy = try store.commit(healthyID, items: [.text("retained", ordinal: 0, typeIdentifier: UTType.plainText.identifier)])
        let owned = try store.ownedFile(batchID: id, itemID: item.id)
        let metadata = owned.deletingLastPathComponent().deletingLastPathComponent().appending(path: "batch.json")
        let metadataBytes = try Data(contentsOf: metadata)
        try FileManager.default.removeItem(at: owned)
        try FileManager.default.createDirectory(at: owned, withIntermediateDirectories: false)
        let child = owned.appending(path: "retained.txt"), marker = Data("owned directory member".utf8)
        try marker.write(to: child)

        #expect(throws: HanlinShareInboxError.invalidFile) { _ = try store.ownedFile(batchID: id, itemID: item.id) }
        #expect(throws: HanlinShareInboxError.invalidFile) { _ = try store.retryBatch(id) }
        #expect(try store.batch(id) == original)
        #expect(try store.batch(healthyID) == healthy)
        #expect(Set(try store.scan().batches.map(\.id)) == Set([id, healthyID]))
        #expect(try Data(contentsOf: metadata) == metadataBytes)
        #expect(try Data(contentsOf: child) == marker)
        #expect(try Data(contentsOf: source) == bytes)
        let retry = store.directory.appending(path: "Retries/\(id.uuidString.lowercased()).json")
        #expect(!FileManager.default.fileExists(atPath: retry.path))
        #expect(try FileManager.default.contentsOfDirectory(at: store.directory.appending(path: "Staging"), includingPropertiesForKeys: nil).isEmpty)
    }

    @Test func directoryBatchMetadataIsRejectedWithoutStarvingHealthyIngress() throws {
        let root = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try HanlinShareInboxStore(container: root), healthyID = try store.begin()
        let source = root.appending(path: "healthy.bin"), bytes = Data([13, 21, 34])
        try bytes.write(to: source)
        let item = try store.copyFile(source, batchID: healthyID, ordinal: 0, typeIdentifier: UTType.data.identifier)
        let healthy = try store.commit(healthyID, items: [item])
        let rejectedID = UUID()
        let rejected = store.directory.appending(path: "Batches/\(rejectedID.uuidString.lowercased())", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: rejected, withIntermediateDirectories: false)
        let metadata = rejected.appending(path: "batch.json", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: metadata, withIntermediateDirectories: false)
        let child = metadata.appending(path: "retained.txt"), marker = Data("metadata directory member".utf8)
        try marker.write(to: child)

        let scan = try store.scan()
        #expect(scan.batches == [healthy])
        #expect(scan.rejected.compactMap { $0 } == [rejectedID])
        #expect(throws: HanlinShareInboxError.invalidFile) { _ = try store.batch(rejectedID) }
        #expect(try Data(contentsOf: child) == marker)
        #expect(try store.batch(healthyID) == healthy)
        #expect(try Data(contentsOf: store.ownedFile(batchID: healthyID, itemID: item.id)) == bytes)
    }

