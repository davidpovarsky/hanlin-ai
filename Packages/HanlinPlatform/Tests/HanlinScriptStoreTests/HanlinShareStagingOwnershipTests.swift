import Darwin
import Foundation
import HanlinScriptStore
import Testing

@Suite("Durable Share staging ownership")
struct HanlinShareStagingOwnershipTests {
    @Test func reopenedStoreAbortsOriginalAfterNormalContentChanges() throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let id = try fixture.store.begin()
        let staging = stagingDirectory(fixture.store, id: id)
        let originalIdentity = try identity(staging)
        let receiptBefore = try Data(contentsOf: receipt(staging))
        let copied = try fixture.store.copyFile(fixture.source, batchID: id, ordinal: 0,
                                                typeIdentifier: "public.data")
        let name = try #require(copied.file)
        #expect(try Data(contentsOf: staging.appending(path: "Files").appending(path: name)) == fixture.bytes)
        try Data("normal staging content".utf8).write(to: staging.appending(path: "additional-content"))
        #expect(try identity(staging) == originalIdentity)
        #expect(try Data(contentsOf: receipt(staging)) == receiptBefore)
        let reopened = try HanlinShareInboxStore(container: fixture.root)
        try reopened.abort(id)
        #expect(!FileManager.default.fileExists(atPath: staging.path))
        try requireHealthy(fixture)
    }

    @Test(arguments: [false, true])
    func replacementDirectoryIsNotAdopted(copyOriginal: Bool) throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let id = try fixture.store.begin()
        let staging = stagingDirectory(fixture.store, id: id)
        let original = fixture.root.appending(path: "original-staging", directoryHint: .isDirectory)
        let originalIdentity = try identity(staging)
        let originalReceipt = try Data(contentsOf: receipt(staging))
        try Data("original private content".utf8).write(to: staging.appending(path: "content"))
        try FileManager.default.moveItem(at: staging, to: original)
        if copyOriginal {
            try FileManager.default.copyItem(at: original, to: staging)
        } else {
            try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: false)
        }
        try Data("replacement survives".utf8).write(to: staging.appending(path: "replacement"))
        let replacementIdentity = try identity(staging)
        #expect(replacementIdentity != originalIdentity)
        let reopened = try HanlinShareInboxStore(container: fixture.root)
        let expected: HanlinShareInboxError = copyOriginal ? .invalidPath : .invalidFile
        #expect(throws: expected) { try reopened.abort(id) }
        #expect(try identity(staging) == replacementIdentity)
        #expect(try Data(contentsOf: staging.appending(path: "replacement")) == Data("replacement survives".utf8))
        #expect(try identity(original) == originalIdentity)
        #expect(try Data(contentsOf: original.appending(path: "content")) == Data("original private content".utf8))
        #expect(try Data(contentsOf: receipt(original)) == originalReceipt)
        if copyOriginal { #expect(try Data(contentsOf: receipt(staging)) == originalReceipt) }
        try requireHealthy(fixture)
    }

    @Test(arguments: [false, true])
    func symlinkReplacementAndItsTargetArePreserved(dangling: Bool) throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let id = try fixture.store.begin()
        let staging = stagingDirectory(fixture.store, id: id)
        let original = fixture.root.appending(path: "original-staging", directoryHint: .isDirectory)
        try FileManager.default.moveItem(at: staging, to: original)
        let originalIdentity = try identity(original)
        let originalReceipt = try Data(contentsOf: receipt(original))
        let target = fixture.root.appending(path: dangling ? "missing-target" : "kept-target", directoryHint: .isDirectory)
        if !dangling {
            try FileManager.default.createDirectory(at: target, withIntermediateDirectories: false)
            try Data("target survives".utf8).write(to: target.appending(path: "content"))
        }
        try FileManager.default.createSymbolicLink(at: staging, withDestinationURL: target)
        let linkIdentity = try identity(staging)
        let destination = try FileManager.default.destinationOfSymbolicLink(atPath: staging.path)
        let reopened = try HanlinShareInboxStore(container: fixture.root)
        #expect(throws: (any Error).self) { try reopened.abort(id) }
        #expect(try identity(staging) == linkIdentity)
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: staging.path) == destination)
        #expect(try identity(original) == originalIdentity)
        #expect(try Data(contentsOf: receipt(original)) == originalReceipt)
        if dangling { #expect(!FileManager.default.fileExists(atPath: target.path)) }
        else { #expect(try Data(contentsOf: target.appending(path: "content")) == Data("target survives".utf8)) }
        try requireHealthy(fixture)
    }

    enum InvalidReceipt: String, CaseIterable, Sendable {
        case missing, malformed, oversized, unsupportedVersion, extraField, duplicateField, wrongType, unreadable
    }

    @Test(arguments: InvalidReceipt.allCases)
    func invalidReceiptPreservesTheEntireStaging(kind: InvalidReceipt) throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let id = try fixture.store.begin()
        let staging = stagingDirectory(fixture.store, id: id), receiptURL = receipt(staging)
        let stagingIdentity = try identity(staging)
        let originalBytes = try Data(contentsOf: receiptURL)
        let sentinel = staging.appending(path: "keep")
        try Data("staging survives".utf8).write(to: sentinel)
        var changedBytes = originalBytes
        switch kind {
        case .missing:
            try FileManager.default.removeItem(at: receiptURL)
        case .malformed:
            changedBytes = Data("not JSON".utf8)
        case .oversized:
            changedBytes = Data(repeating: 0x20, count: 4097)
        case .unsupportedVersion, .extraField, .wrongType:
            var value = try #require(JSONSerialization.jsonObject(with: originalBytes) as? [String: Any])
            if kind == .unsupportedVersion { value["schemaVersion"] = 2 }
            else if kind == .extraField { value["unexpectedAuthority"] = true }
            else { value["schemaVersion"] = true }
            changedBytes = try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys])
        case .duplicateField:
            let text = String(decoding: originalBytes, as: UTF8.self)
            changedBytes = Data((String(text.dropLast()) + ",\"schemaVersion\":1}").utf8)
        case .unreadable:
            try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: receiptURL.path)
        }
        if kind != .missing && kind != .unreadable { try changedBytes.write(to: receiptURL) }
        defer {
            if kind == .unreadable {
                try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: receiptURL.path)
            }
        }
        let isFileFailure = kind == .missing || kind == .oversized || kind == .unreadable
        let expected: HanlinShareInboxError = isFileFailure ? .invalidFile : .invalidBatch
        let reopened = try HanlinShareInboxStore(container: fixture.root)
        #expect(throws: expected) { try reopened.abort(id) }
        #expect(try identity(staging) == stagingIdentity)
        #expect(try Data(contentsOf: sentinel) == Data("staging survives".utf8))
        if kind == .unreadable {
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: receiptURL.path)
        }
        if kind == .missing { #expect(!FileManager.default.fileExists(atPath: receiptURL.path)) }
        else { #expect(try Data(contentsOf: receiptURL) == changedBytes) }
        try requireHealthy(fixture)
    }

    @Test func anotherCurrentBatchReceiptCannotAuthorizeAbort() throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let first = try fixture.store.begin(), second = try fixture.store.begin()
        let firstDirectory = stagingDirectory(fixture.store, id: first)
        let secondDirectory = stagingDirectory(fixture.store, id: second)
        let firstIdentity = try identity(firstDirectory), secondIdentity = try identity(secondDirectory)
        let secondReceipt = try Data(contentsOf: receipt(secondDirectory))
        try secondReceipt.write(to: receipt(firstDirectory))
        try Data("first survives".utf8).write(to: firstDirectory.appending(path: "keep"))
        let reopened = try HanlinShareInboxStore(container: fixture.root)
        #expect(throws: HanlinShareInboxError.invalidBatch) { try reopened.abort(first) }
        #expect(try identity(firstDirectory) == firstIdentity)
        #expect(try identity(secondDirectory) == secondIdentity)
        #expect(try Data(contentsOf: receipt(firstDirectory)) == secondReceipt)
        #expect(try Data(contentsOf: receipt(secondDirectory)) == secondReceipt)
        #expect(try Data(contentsOf: firstDirectory.appending(path: "keep")) == Data("first survives".utf8))
        try reopened.abort(second)
        #expect(!FileManager.default.fileExists(atPath: secondDirectory.path))
        #expect(try identity(firstDirectory) == firstIdentity)
        try requireHealthy(fixture)
    }

    enum ReceiptSubstitution: String, CaseIterable, Sendable { case symlink, hardLink, fifo }

    @Test(arguments: ReceiptSubstitution.allCases)
    func substitutedReceiptObjectIsPreserved(kind: ReceiptSubstitution) throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let id = try fixture.store.begin()
        let staging = stagingDirectory(fixture.store, id: id), receiptURL = receipt(staging)
        let keptReceipt = fixture.root.appending(path: "original-receipt")
        try FileManager.default.moveItem(at: receiptURL, to: keptReceipt)
        let originalBytes = try Data(contentsOf: keptReceipt)
        switch kind {
        case .symlink: try FileManager.default.createSymbolicLink(at: receiptURL, withDestinationURL: keptReceipt)
        case .hardLink: try FileManager.default.linkItem(at: keptReceipt, to: receiptURL)
        case .fifo: try #require(mkfifo(receiptURL.path, 0o600) == 0)
        }
        let stagingIdentity = try identity(staging), receiptIdentity = try identity(receiptURL)
        let reopened = try HanlinShareInboxStore(container: fixture.root)
        #expect(throws: HanlinShareInboxError.invalidFile) { try reopened.abort(id) }
        #expect(try identity(staging) == stagingIdentity)
        #expect(try identity(receiptURL) == receiptIdentity)
        #expect(try Data(contentsOf: keptReceipt) == originalBytes)
        try requireHealthy(fixture)
    }

    @Test func legacyUnboundStagingRemainsReadableAndIsNotAdopted() throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let id = UUID(), staging = stagingDirectory(fixture.store, id: id)
        let files = staging.appending(path: "Files", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: false)
        try FileManager.default.createDirectory(at: files, withIntermediateDirectories: false)
        let preserved = files.appending(path: "legacy-content")
        try fixture.bytes.write(to: preserved)
        let before = try identity(staging)
        let reopened = try HanlinShareInboxStore(container: fixture.root)
        #expect(throws: HanlinShareInboxError.invalidFile) { try reopened.abort(id) }
        #expect(try identity(staging) == before)
        #expect(try Data(contentsOf: preserved) == fixture.bytes)
        #expect(!FileManager.default.fileExists(atPath: receipt(staging).path))
        try requireHealthy(fixture)
    }

    @Test func repeatedAbortCannotAuthorizeALaterReplacement() throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let id = try fixture.store.begin(), staging = stagingDirectory(fixture.store, id: id)
        let oldReceipt = try Data(contentsOf: receipt(staging))
        try fixture.store.abort(id)
        let reopened = try HanlinShareInboxStore(container: fixture.root)
        #expect(throws: (any Error).self) { try reopened.abort(id) }
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: false)
        try oldReceipt.write(to: receipt(staging))
        try Data("later replacement".utf8).write(to: staging.appending(path: "keep"))
        let replacementIdentity = try identity(staging)
        #expect(throws: HanlinShareInboxError.invalidPath) { try reopened.abort(id) }
        #expect(try identity(staging) == replacementIdentity)
        #expect(try Data(contentsOf: receipt(staging)) == oldReceipt)
        #expect(try Data(contentsOf: staging.appending(path: "keep")) == Data("later replacement".utf8))
        try requireHealthy(fixture)
    }

    @Test func independentConcurrentStoresOnlyRemoveTheirOriginalStaging() async throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let id = try fixture.store.begin(), root = fixture.root
        let staging = stagingDirectory(fixture.store, id: id)
        let succeeded = await withTaskGroup(of: Bool.self) { group in
            for _ in 0..<2 {
                group.addTask {
                    do {
                        let reopened = try HanlinShareInboxStore(container: root)
                        try reopened.abort(id)
                        return true
                    } catch { return false }
                }
            }
            var count = 0
            for await success in group { if success { count += 1 } }
            return count
        }
        // Independent stores do not share an exclusive removal claim. Both
        // calls may validate the original directory before either removes it.
        // Require successful cleanup, without assuming a single winning caller.
        #expect((1...2).contains(succeeded))
        #expect(!FileManager.default.fileExists(atPath: staging.path))
        try requireHealthy(fixture)
    }

    @Test func committedBatchesDoNotRequireAStagingOwnershipReceipt() throws {
        let fixture = try makeFixture()
        defer { try? FileManager.default.removeItem(at: fixture.root) }
        let committed = fixture.store.directory.appending(path: "Batches")
            .appending(path: fixture.healthyBatch.id.uuidString.lowercased(), directoryHint: .isDirectory)
        let metadata = try Data(contentsOf: committed.appending(path: "batch.json"))
        try FileManager.default.removeItem(at: receipt(committed))
        let reopened = try HanlinShareInboxStore(container: fixture.root)
        #expect(try reopened.batch(fixture.healthyBatch.id) == fixture.healthyBatch)
        #expect(try Data(contentsOf: committed.appending(path: "batch.json")) == metadata)
        try requireHealthy(fixture)
    }

    private struct Fixture {
        let root: URL
        let store: HanlinShareInboxStore
        let source: URL
        let bytes: Data
        let historical: URL
        let historicalBytes: Data
        let healthyBatch: HanlinShareBatch
        let healthyFile: HanlinShareItem
    }

    private func makeFixture() throws -> Fixture {
        let root = FileManager.default.temporaryDirectory.resolvingSymlinksInPath()
            .appending(path: "HanlinShareStagingOwnership-" + UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        let store = try HanlinShareInboxStore(container: root)
        let source = root.appending(path: "provider-data")
        let bytes = Data("original provider bytes".utf8)
        try bytes.write(to: source)
        let historical = root.appending(path: "share-inbox.json")
        let historicalBytes = Data("preserve historical inbox bytes".utf8)
        try historicalBytes.write(to: historical)
        let id = try store.begin()
        let file = try store.copyFile(source, batchID: id, ordinal: 0, typeIdentifier: "public.data")
        let batch = try store.commit(id, items: [file])
        return Fixture(root: root, store: store, source: source, bytes: bytes,
                       historical: historical, historicalBytes: historicalBytes,
                       healthyBatch: batch, healthyFile: file)
    }

    private func requireHealthy(_ fixture: Fixture) throws {
        let reopened = try HanlinShareInboxStore(container: fixture.root)
        let scan = try reopened.scan()
        #expect(scan.batches == [fixture.healthyBatch] && scan.rejected.isEmpty)
        let owned = try reopened.ownedFile(batchID: fixture.healthyBatch.id, itemID: fixture.healthyFile.id)
        #expect(try Data(contentsOf: owned) == fixture.bytes)
        #expect(try Data(contentsOf: fixture.source) == fixture.bytes)
        #expect(try Data(contentsOf: fixture.historical) == fixture.historicalBytes)
    }

    private func stagingDirectory(_ store: HanlinShareInboxStore, id: UUID) -> URL {
        store.directory.appending(path: "Staging")
            .appending(path: id.uuidString.lowercased(), directoryHint: .isDirectory)
    }

    private func receipt(_ directory: URL) -> URL {
        directory.appending(path: ".hanlin-staging-ownership-v1.json")
    }

    private func identity(_ url: URL) throws -> [String] {
        var info = stat()
        guard lstat(url.path, &info) == 0 else { throw CocoaError(.fileReadNoSuchFile) }
        return [String(info.st_dev), String(info.st_ino), String(info.st_mode),
                String(info.st_birthtimespec.tv_sec), String(info.st_birthtimespec.tv_nsec)]
    }
}
