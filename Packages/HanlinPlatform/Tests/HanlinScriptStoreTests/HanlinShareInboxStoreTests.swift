import CryptoKit
import Foundation
import HanlinScriptStore
import Testing
import UniformTypeIdentifiers

@Suite("Owned Share ingress transactions")
struct HanlinShareInboxStoreTests {
    @Test func copiedFilesSurviveProviderDeletionAndPublishOnlyWithTheirWholeBatch() throws {
        let root = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try HanlinShareInboxStore(container: root)
        let id = try store.begin()
        let source = root.appending(path: "provider.pdf")
        let bytes = Data(String(repeating: "שלום🙂\n", count: 200_000).utf8)
        try bytes.write(to: source)
        let file = try store.copyFile(source, batchID: id, ordinal: 2, typeIdentifier: UTType.pdf.identifier, suggestedName: "document.pdf")
        try FileManager.default.removeItem(at: source)
        #expect(try store.scan().batches.isEmpty)
        let items: [HanlinShareItem] = [.text("exact שלום🙂", ordinal: 0, typeIdentifier: UTType.plainText.identifier),
            .text("https://example.org/a?q=1", ordinal: 1, typeIdentifier: UTType.url.identifier, isURL: true), file,
            .rejected(ordinal: 3, typeIdentifier: "unknown", failure: .providerFailed)]
        let batch = try store.commit(id, items: items)
        let reopened = try HanlinShareInboxStore(container: root)
        #expect(try reopened.scan().batches == [batch])
        let owned = try reopened.ownedFile(batchID: id, itemID: file.id)
        #expect(try Data(contentsOf: owned) == bytes)
        #expect(file.bytes == Int64(bytes.count) && file.name == "document.pdf")
        #expect(file.sha256 == SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined())
        let metadata = try String(contentsOf: owned.deletingLastPathComponent().deletingLastPathComponent().appending(path: "batch.json"), encoding: .utf8)
        #expect(!metadata.contains(source.path))
        #expect(throws: (any Error).self) { _ = try store.commit(id, items: items) }
        #expect(try reopened.scan().batches == [batch])
    }

    @Test func independentConcurrentBatchesNeverOverwriteEachOtherOrHistoricalInbox() async throws {
        let root = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let historical = root.appending(path: "share-inbox.json")
        let historicalBytes = Data("preserve original, including malformed old records".utf8)
        try historicalBytes.write(to: historical)
        let ids = try await withThrowingTaskGroup(of: UUID.self) { group in
            for n in 0..<24 {
                group.addTask {
                    let store = try HanlinShareInboxStore(container: root)
                    let id = try store.begin()
                    _ = try store.commit(id, items: [.text("item \(n)", ordinal: 0, typeIdentifier: UTType.plainText.identifier)])
                    return id
                }
            }
            var result: [UUID] = []
            for try await id in group { result.append(id) }
            return result
        }
        let scan = try HanlinShareInboxStore(container: root).scan()
        #expect(scan.batches.count == 24 && scan.rejected.isEmpty)
        #expect(Set(scan.batches.map(\.id)) == Set(ids))
        #expect(try Data(contentsOf: historical) == historicalBytes)
    }

    @Test func existingInboxPathsMustBeRealDirectoriesWhenReopened() throws {
        let root = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let inbox = root.appending(path: "ShareInbox"), outside = root.appending(path: "outside")
        try Data("preserve".utf8).write(to: inbox)
        #expect(throws: (any Error).self) { _ = try HanlinShareInboxStore(container: root) }
        #expect(try Data(contentsOf: inbox) == Data("preserve".utf8))
        try FileManager.default.removeItem(at: inbox)
        try FileManager.default.createDirectory(at: outside, withIntermediateDirectories: false)
        try FileManager.default.createSymbolicLink(at: inbox, withDestinationURL: outside)
        #expect(throws: (any Error).self) { _ = try HanlinShareInboxStore(container: root) }
        #expect(try FileManager.default.contentsOfDirectory(at: outside, includingPropertiesForKeys: nil).isEmpty)
    }

    @Test func cancelledStagingAndCorruptBatchesCannotRemoveOrStarveHealthyItems() throws {
        let root = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try HanlinShareInboxStore(container: root)
        let abandoned = try store.begin(), healthy = try store.begin()
        _ = try store.commit(healthy, items: [.text("kept", ordinal: 0, typeIdentifier: UTType.plainText.identifier)])
        try store.abort(abandoned)
        let batches = store.directory.appending(path: "Batches")
        let corruptID = UUID(), corrupt = batches.appending(path: corruptID.uuidString.lowercased())
        try FileManager.default.createDirectory(at: corrupt, withIntermediateDirectories: false)
        let malformed = Data("not a manifest".utf8)
        try malformed.write(to: corrupt.appending(path: "batch.json"))
        let external = root.appending(path: "external")
        try FileManager.default.createDirectory(at: external, withIntermediateDirectories: false)
        let linkID = UUID()
        try FileManager.default.createSymbolicLink(at: batches.appending(path: linkID.uuidString.lowercased()), withDestinationURL: external)
        let scan = try store.scan()
        #expect(scan.batches.map(\.id) == [healthy])
        #expect(Set(scan.rejected.compactMap { $0 }) == Set([corruptID, linkID]))
        #expect(try Data(contentsOf: corrupt.appending(path: "batch.json")) == malformed)
        #expect(throws: (any Error).self) { _ = try store.commit(try store.begin(), items: [.text("wrong order", ordinal: 1, typeIdentifier: UTType.plainText.identifier)]) }
    }

    @Test func tamperedPathsLinksAndBytesCannotBecomeVerifiedOwnedFiles() throws {
        let root = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try HanlinShareInboxStore(container: root)
        let source = root.appending(path: "source.bin")
        try Data([0, 1, 2, 255]).write(to: source)
        let sourceLink = root.appending(path: "source-link")
        try FileManager.default.createSymbolicLink(at: sourceLink, withDestinationURL: source)
        let id = try store.begin()
        #expect(throws: (any Error).self) { _ = try store.copyFile(sourceLink, batchID: id, ordinal: 0, typeIdentifier: UTType.data.identifier) }
        let item = try store.copyFile(source, batchID: id, ordinal: 0, typeIdentifier: UTType.data.identifier)
        _ = try store.commit(id, items: [item])
        let file = try store.ownedFile(batchID: id, itemID: item.id)
        try Data([9, 8, 7, 6]).write(to: file)
        #expect(throws: HanlinShareInboxError.integrityMismatch) { _ = try store.ownedFile(batchID: id, itemID: item.id) }
        try FileManager.default.removeItem(at: file)
        try FileManager.default.createSymbolicLink(at: file, withDestinationURL: source)
        #expect(throws: (any Error).self) { _ = try store.ownedFile(batchID: id, itemID: item.id) }
        let metadata = file.deletingLastPathComponent().deletingLastPathComponent().appending(path: "batch.json")
        var json = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: metadata)) as? [String: Any])
        var entries = try #require(json["items"] as? [[String: Any]])
        entries[0]["file"] = "../../source.bin"
        json["items"] = entries
        try JSONSerialization.data(withJSONObject: json).write(to: metadata)
        #expect(try store.scan().batches.isEmpty)
        #expect(throws: (any Error).self) { _ = try store.ownedFile(batchID: id, itemID: item.id) }
    }

    @Test @MainActor func realItemProvidersCopyFilesAndPreserveTextURLAndPerItemErrors() async throws {
        let root = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try HanlinShareInboxStore(container: root), id = try store.begin()
        let source = root.appending(path: "provider-file.pdf")
        let bytes = Data("%PDF owned שלום🙂".utf8)
        try bytes.write(to: source)
        let fileProvider = NSItemProvider()
        fileProvider.suggestedName = "original.pdf"
        fileProvider.registerFileRepresentation(forTypeIdentifier: UTType.pdf.identifier, visibility: .all) { done in
            done(source, false, nil); return nil
        }
        let textProvider = NSItemProvider(object: "provider שלום🙂" as NSString)
        let url = try #require(URL(string: "https://example.org/share?q=1"))
        let urlProvider = NSItemProvider(object: url as NSURL)
        let failedProvider = NSItemProvider()
        failedProvider.registerFileRepresentation(forTypeIdentifier: UTType.pdf.identifier, visibility: .all) { done in
            done(nil, false, CocoaError(.fileReadUnknown)); return nil
        }
        var items: [HanlinShareItem] = []
        for (ordinal, provider) in [fileProvider, textProvider, urlProvider, failedProvider].enumerated() {
            let item: HanlinShareItem = await withCheckedContinuation { continuation in
                HanlinShareItemLoader.load(provider, store: store, batchID: id, ordinal: ordinal) { continuation.resume(returning: $0) }
            }
            items.append(item)
        }
        try FileManager.default.removeItem(at: source)
        _ = try store.commit(id, items: items)
        #expect(items[0].content == .file && items[0].name == "original.pdf")
        #expect(try Data(contentsOf: store.ownedFile(batchID: id, itemID: items[0].id)) == bytes)
        #expect(items[1].content == .text && items[1].text == "provider שלום🙂")
        #expect(items[2].content == .url && items[2].text == url.absoluteString)
        #expect(items[3].content == .rejected && items[3].failure == .providerFailed)
    }

    @Test func removingOneBatchPersistsWithoutDeletingFilesOrBreakingQueuedPayloadReads() throws {
        let root = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try HanlinShareInboxStore(container: root)
        let source = root.appending(path: "original.pdf")
        let bytes = Data("%PDF original שלום".utf8)
        try bytes.write(to: source)
        let removedID = try store.begin(), retainedID = try store.begin()
        let file = try store.copyFile(source, batchID: removedID, ordinal: 0, typeIdentifier: UTType.pdf.identifier)
        let removed = try store.commit(removedID, items: [file])
        let retained = try store.commit(retainedID, items: [.text("retained", ordinal: 0, typeIdentifier: UTType.plainText.identifier)])
        try store.removeFromInbox(removedID)
        try store.removeFromInbox(removedID)
        let reopened = try HanlinShareInboxStore(container: root)
        #expect(try reopened.scan().batches == [retained])
        #expect(try reopened.batch(removedID) == removed)
        #expect(try Data(contentsOf: reopened.ownedFile(batchID: removedID, itemID: file.id)) == bytes)
        #expect(try Data(contentsOf: source) == bytes)
        try reopened.restoreToInbox(removedID)
        #expect(Set(try reopened.scan().batches.map(\.id)) == Set([removedID, retainedID]))
    }

    @Test func legacyRemovalNeverRewritesHistoricalMetadataAndUsesAnIndependentNamespace() throws {
        let root = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let historical = root.appending(path: "share-inbox.json")
        let bytes = Data("original metadata kept byte-for-byte, including inaccessible links".utf8)
        try bytes.write(to: historical)
        let store = try HanlinShareInboxStore(container: root)
        let id = try store.begin(), other = UUID()
        let batch = try store.commit(id, items: [.text("current", ordinal: 0, typeIdentifier: UTType.plainText.identifier)])
        try store.removeLegacyItemFromInbox(id)
        let reopened = try HanlinShareInboxStore(container: root)
        #expect(try reopened.isLegacyItemRemoved(id))
        #expect(try !reopened.isLegacyItemRemoved(other))
        #expect(try reopened.scan().batches == [batch])
        #expect(try Data(contentsOf: historical) == bytes)
        try reopened.restoreLegacyItemToInbox(id)
        #expect(try !reopened.isLegacyItemRemoved(id))
    }

    @Test func explicitRetriesUseOneDurableSuccessorAndPreserveMixedInput() throws {
        let root = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try HanlinShareInboxStore(container: root), id = try store.begin()
        let source = root.appending(path: "original.txt")
        let bytes = Data("original retry input שלום🙂".utf8)
        try bytes.write(to: source)
        let file = try store.copyFile(source, batchID: id, ordinal: 2, typeIdentifier: UTType.plainText.identifier)
        let original = try store.commit(id, items: [
            .text("source text", ordinal: 0, typeIdentifier: UTType.plainText.identifier),
            .text("https://example.org/original", ordinal: 1, typeIdentifier: UTType.url.identifier, isURL: true), file
        ], createdAt: Date(timeIntervalSince1970: 1_000))
        let next = try store.retryBatch(id)
        #expect(next.id != id && next.createdAt > original.createdAt)
        #expect(next.items.map(\.content) == original.items.map(\.content))
        #expect(next.items.map(\.text) == original.items.map(\.text))
        #expect(Set(next.items.map(\.id)).isDisjoint(with: original.items.map(\.id)))
        #expect(next.items[2].name == file.name && next.items[2].sha256 == file.sha256)
        try FileManager.default.removeItem(at: source)
        let reopened = try HanlinShareInboxStore(container: root)
        #expect(try reopened.retryBatch(id) == next)
        #expect(try reopened.batch(id) == original)
        #expect(try Data(contentsOf: reopened.ownedFile(batchID: next.id, itemID: next.items[2].id)) == bytes)
        #expect(try reopened.scan().batches.count == 2)
    }

    @Test func concurrentRetryRequestsCannotProduceMultipleExecutableSuccessors() async throws {
        let root = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try HanlinShareInboxStore(container: root), id = try store.begin()
        _ = try store.commit(id, items: [.text("once", ordinal: 0, typeIdentifier: UTType.plainText.identifier)])
        let results = try await withThrowingTaskGroup(of: UUID?.self) { group in
            for _ in 0..<12 {
                group.addTask {
                    do { return try HanlinShareInboxStore(container: root).retryBatch(id).id }
                    catch HanlinShareInboxError.retryInProgress { return nil }
                }
            }
            var ids: [UUID] = []
            for try await value in group { if let value { ids.append(value) } }
            return ids
        }
        #expect(!results.isEmpty && Set(results).count == 1)
        #expect(try store.retryBatch(id).id == results.first)
        #expect(try store.scan().batches.count == 2)
    }

    @Test func rejectedAndTamperedInputNeverBecomesARetry() throws {
        let root = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try HanlinShareInboxStore(container: root), rejectedID = try store.begin()
        _ = try store.commit(rejectedID, items: [.rejected(ordinal: 0, typeIdentifier: UTType.data.identifier, failure: .providerFailed)])
        #expect(throws: HanlinShareInboxError.invalidBatch) { _ = try store.retryBatch(rejectedID) }
        let source = root.appending(path: "tampered.bin")
        try Data([1, 2, 3]).write(to: source)
        let id = try store.begin(), item = try store.copyFile(source, batchID: id, ordinal: 0, typeIdentifier: UTType.data.identifier)
        _ = try store.commit(id, items: [item])
        let owned = try store.ownedFile(batchID: id, itemID: item.id)
        try Data([4, 5, 6]).write(to: owned)
        #expect(throws: HanlinShareInboxError.integrityMismatch) { _ = try store.retryBatch(id) }
        #expect(try store.scan().batches.count == 2)
        #expect(try FileManager.default.contentsOfDirectory(at: store.directory.appending(path: "Staging"), includingPropertiesForKeys: nil).isEmpty)
    }

    @Test func corruptRemovalRecordsCannotHideOtherBatchesOrOverwriteOriginalData() throws {
        let root = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try HanlinShareInboxStore(container: root), id = try store.begin(), other = try store.begin()
        let first = try store.commit(id, items: [.text("first", ordinal: 0, typeIdentifier: UTType.plainText.identifier)])
        let second = try store.commit(other, items: [.text("second", ordinal: 0, typeIdentifier: UTType.plainText.identifier)])
        let record = store.directory.appending(path: "RemovedBatches/" + id.uuidString.lowercased() + ".json")
        let corrupt = Data("not a removal record".utf8)
        try corrupt.write(to: record)
        let scan = try store.scan()
        #expect(scan.batches == [second] && scan.rejected.compactMap { $0 } == [id])
        #expect(throws: (any Error).self) { try store.removeFromInbox(id) }
        #expect(try Data(contentsOf: record) == corrupt)
        #expect(try store.batch(id) == first)
    }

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

    private func fixture() throws -> URL {
        let root = FileManager.default.temporaryDirectory.appending(path: "owned-share-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }
}
