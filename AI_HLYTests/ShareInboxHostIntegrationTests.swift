import Foundation
import HanlinScriptStore
import Testing
import UniformTypeIdentifiers
@testable import AI_Hanlin

@Suite("Actual App Group Share ingress reader", .serialized)
@MainActor
struct ShareInboxHostIntegrationTests {
    @Test func mixedBatchBecomesNamedVerifiedChatAttachmentsWithoutConsumingTheInbox() async throws {
        let (store, id, source, item) = try makeDraftFile()
        defer { removeOwnedBatch(store, id: id, source: source) }
        let text = "shared שלום🙂", link = "https://example.org/original?q=1"
        let batch = try store.commit(id, items: [
            .text(text, ordinal: 0, typeIdentifier: UTType.plainText.identifier),
            .text(link, ordinal: 1, typeIdentifier: UTType.url.identifier, isURL: true), item
        ])
        let prepared = try await ChavrusaShareInbox.shared.prepareDraft(batchID: id, availableFileSlots: 1)
        #expect(prepared.text == text + "\n\n" + link)
        #expect(prepared.files.count == 1 && prepared.files[0].lastPathComponent == "original.txt")
        #expect(try Data(contentsOf: prepared.files[0]) == Data(contentsOf: source))
        #expect(prepared.files[0].path.contains("/Library/Application Support/SharedChatAttachments/"))
        #expect(try store.batch(id) == batch)
        await ChavrusaShareInbox.shared.discardPreparedDraft(prepared)
        #expect(!FileManager.default.fileExists(atPath: prepared.files[0].path))
        #expect(try Data(contentsOf: store.ownedFile(batchID: id, itemID: item.id)) == Data(contentsOf: source))
    }

    @Test func invalidCapacityRejectedItemsAndTamperedBytesCannotChangeTheSourceBatch() async throws {
        let (store, id, source, item) = try makeDraftFile(ordinal: 0)
        defer { removeOwnedBatch(store, id: id, source: source) }
        let batch = try store.commit(id, items: [item])
        do {
            _ = try await ChavrusaShareInbox.shared.prepareDraft(batchID: id, availableFileSlots: 0)
            Issue.record("A full Composer must reject the entire addition")
        } catch ChavrusaShareDraftError.fileLimit { }
        let owned = try store.ownedFile(batchID: id, itemID: item.id)
        try Data("tampered".utf8).write(to: owned)
        do {
            _ = try await ChavrusaShareInbox.shared.prepareDraft(batchID: id, availableFileSlots: 5)
            Issue.record("Corrupt source bytes must never become a chat attachment")
        } catch HanlinShareInboxError.integrityMismatch { }
        #expect(try store.batch(id) == batch)
        #expect(try Data(contentsOf: owned) == Data("tampered".utf8))
        let rejected = try store.begin()
        defer { removeOwnedBatch(store, id: rejected, source: nil) }
        _ = try store.commit(rejected, items: [.rejected(ordinal: 0, typeIdentifier: "public.data", failure: .providerFailed)])
        do {
            _ = try await ChavrusaShareInbox.shared.prepareDraft(batchID: rejected, availableFileSlots: 5)
            Issue.record("An incomplete batch must not silently omit an item")
        } catch ChavrusaShareDraftError.incompleteBatch { }
        #expect(try store.batch(rejected).items.count == 1)
    }

    @Test func cancelledDraftPreparationKeepsTheOriginalFile() async throws {
        let (store, id, source, item) = try makeDraftFile(ordinal: 0)
        defer { removeOwnedBatch(store, id: id, source: source) }
        let batch = try store.commit(id, items: [item])
        let operation = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await ChavrusaShareInbox.shared.prepareDraft(batchID: id, availableFileSlots: 5)
        }
        do { _ = try await operation.value; Issue.record("Cancelled preparation returned content") }
        catch is CancellationError { }
        #expect(try store.batch(id) == batch)
        #expect(try Data(contentsOf: store.ownedFile(batchID: id, itemID: item.id)) == Data(contentsOf: source))
    }

    private func makeDraftFile(ordinal: Int = 2) throws -> (HanlinShareInboxStore, UUID, URL, HanlinShareItem) {
        let group = try #require(FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group.com.itorah.chavrusachat"))
        let store = try HanlinShareInboxStore(container: group), id = try store.begin()
        let source = FileManager.default.temporaryDirectory.appending(path: "share-draft-test-" + id.uuidString + ".txt")
        try Data("original bytes שלום🙂".utf8).write(to: source)
        let item = try store.copyFile(source, batchID: id, ordinal: ordinal,
            typeIdentifier: UTType.plainText.identifier, suggestedName: "../original.txt")
        return (store, id, source, item)
    }

    private func removeOwnedBatch(_ store: HanlinShareInboxStore, id: UUID, source: URL?) {
        if let source { try? FileManager.default.removeItem(at: source) }
        try? FileManager.default.removeItem(at: store.directory.appending(path: "Batches").appending(path: id.uuidString.lowercased()))
        try? store.abort(id)
    }

    @Test func providerBatchSurvivesSourceDeletionAndIsReadByTheRealHostInbox() async throws {
        let group = try #require(FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group.com.itorah.chavrusachat"))
        let store = try HanlinShareInboxStore(container: group), id = try store.begin()
        let directory = FileManager.default.temporaryDirectory.appending(path: "host-share-\(id.uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        let source = directory.appending(path: "original.pdf")
        let bytes = Data("%PDF actual App Group provider שלום🙂".utf8)
        try bytes.write(to: source)
        let batchRoot = store.directory.appending(path: "Batches").appending(path: id.uuidString.lowercased())
        defer {
            try? FileManager.default.removeItem(at: directory)
            try? FileManager.default.removeItem(at: batchRoot)
            try? store.abort(id)
        }
        let provider = NSItemProvider()
        provider.registerFileRepresentation(forTypeIdentifier: UTType.pdf.identifier, visibility: .all) { done in
            done(source, false, nil); return nil
        }
        let item: HanlinShareItem = await withCheckedContinuation { continuation in
            HanlinShareItemLoader.load(provider, store: store, batchID: id, ordinal: 0) { continuation.resume(returning: $0) }
        }
        try FileManager.default.removeItem(at: source)
        #expect(item.content == .file)
        let batch = try store.commit(id, items: [item])
        let pending = try await ChavrusaShareInbox.shared.pendingBatches()
        #expect(pending.batches.first(where: { $0.id == id }) == batch)
        let owned = try await ChavrusaShareInbox.shared.ownedFile(batchID: id, itemID: item.id)
        #expect(try Data(contentsOf: owned) == bytes)
        #expect(owned.path.hasPrefix(batchRoot.path + "/Files/"))
    }
}

extension ShareInboxHostIntegrationTests {
    @Test(arguments: [false, true])
    func preparedDraftCopiesCannotDeleteAReplacementAfterDiscard(discardCopyFirst: Bool) async throws {
        let fixture = try await makePreparedDraftOwnershipFixture()
        defer { cleanPreparedDraftOwnershipFixture(fixture) }
        let copy = fixture.draft
        let first = discardCopyFirst ? copy : fixture.draft
        let later = discardCopyFirst ? fixture.draft : copy

        await ChavrusaShareInbox.shared.discardPreparedDraft(first)
        #expect(!FileManager.default.fileExists(atPath: fixture.directory.path))
        let replacement = try makeDraftReplacement(at: fixture.directory)

        await ChavrusaShareInbox.shared.discardPreparedDraft(later)
        await ChavrusaShareInbox.shared.discardPreparedDraft(first)

        #expect(try Data(contentsOf: replacement) == draftReplacementBytes)
        try expectDraftSourceUnchanged(fixture)
    }

    @Test(arguments: [false, true])
    func stalePreparedDraftKeepsAReplacementDirectory(removeMovedOriginal: Bool) async throws {
        let fixture = try await makePreparedDraftOwnershipFixture()
        defer { cleanPreparedDraftOwnershipFixture(fixture) }
        let moved = fixture.sidecars.appending(path: "moved-original")
        try FileManager.default.moveItem(at: fixture.directory, to: moved)
        if removeMovedOriginal { try FileManager.default.removeItem(at: moved) }
        let replacement = try makeDraftReplacement(at: fixture.directory)

        await ChavrusaShareInbox.shared.discardPreparedDraft(fixture.draft)

        #expect(try Data(contentsOf: replacement) == draftReplacementBytes)
        if removeMovedOriginal {
            #expect(!FileManager.default.fileExists(atPath: moved.path))
        } else {
            let movedFile = moved.appending(path: fixture.item.id.uuidString).appending(path: "original.txt")
            #expect(try Data(contentsOf: movedFile) == Data(contentsOf: fixture.source))
        }
        try expectDraftSourceUnchanged(fixture)
    }

    @Test(arguments: [false, true])
    func stalePreparedDraftKeepsReplacementSymlinksAndTargets(targetExists: Bool) async throws {
        let fixture = try await makePreparedDraftOwnershipFixture()
        defer { cleanPreparedDraftOwnershipFixture(fixture) }
        let moved = fixture.sidecars.appending(path: "moved-original")
        try FileManager.default.moveItem(at: fixture.directory, to: moved)
        let target = fixture.sidecars.appending(path: "separate-target")
        if targetExists { _ = try makeDraftReplacement(at: target) }
        try FileManager.default.createSymbolicLink(at: fixture.directory, withDestinationURL: target)
        let originalLink = try FileManager.default.destinationOfSymbolicLink(atPath: fixture.directory.path)

        await ChavrusaShareInbox.shared.discardPreparedDraft(fixture.draft)

        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: fixture.directory.path) == originalLink)
        if targetExists {
            #expect(try Data(contentsOf: target.appending(path: "replacement.txt")) == draftReplacementBytes)
        } else {
            #expect(!FileManager.default.fileExists(atPath: target.path))
        }
        let movedFile = moved.appending(path: fixture.item.id.uuidString).appending(path: "original.txt")
        #expect(try Data(contentsOf: movedFile) == Data(contentsOf: fixture.source))
        try expectDraftSourceUnchanged(fixture)
    }

    @Test func absentDraftPathConsumesCleanupBeforeTheOriginalReturns() async throws {
        let fixture = try await makePreparedDraftOwnershipFixture()
        defer { cleanPreparedDraftOwnershipFixture(fixture) }
        let copy = fixture.draft
        let moved = fixture.sidecars.appending(path: "moved-original")
        try FileManager.default.moveItem(at: fixture.directory, to: moved)

        await ChavrusaShareInbox.shared.discardPreparedDraft(copy)
        try FileManager.default.moveItem(at: moved, to: fixture.directory)
        await ChavrusaShareInbox.shared.discardPreparedDraft(fixture.draft)

        #expect(try Data(contentsOf: fixture.draft.files[0]) == Data(contentsOf: fixture.source))
        try expectDraftSourceUnchanged(fixture)
    }

    @Test func concurrentPreparedDraftDiscardsShareOneLifetime() async throws {
        let fixture = try await makePreparedDraftOwnershipFixture()
        defer { cleanPreparedDraftOwnershipFixture(fixture) }
        let draft = fixture.draft
        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<16 {
                group.addTask { await ChavrusaShareInbox.shared.discardPreparedDraft(draft) }
            }
        }
        #expect(!FileManager.default.fileExists(atPath: fixture.directory.path))
        let replacement = try makeDraftReplacement(at: fixture.directory)

        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<16 {
                group.addTask { await ChavrusaShareInbox.shared.discardPreparedDraft(draft) }
            }
        }

        #expect(try Data(contentsOf: replacement) == draftReplacementBytes)
        try expectDraftSourceUnchanged(fixture)
    }

    @Test func releasingAcceptedDraftKeepsComposerAttachmentURLs() async throws {
        let (store, id, source, item) = try makeDraftFile(ordinal: 0)
        defer { removeOwnedBatch(store, id: id, source: source) }
        let batch = try store.commit(id, items: [item])

        func prepareAndReturnOnlyAttachmentPaths() async throws -> (URL, [URL]) {
            let draft = try await ChavrusaShareInbox.shared.prepareDraft(batchID: id, availableFileSlots: 1)
            let directory = try #require(draft.stagingDirectory)
            #expect(draft.files.count == 1)
            return (directory, draft.files)
        }
        let (directory, files) = try await prepareAndReturnOnlyAttachmentPaths()
        defer { try? FileManager.default.removeItem(at: directory) }

        let file = try #require(files.first)
        #expect(try Data(contentsOf: file) == Data(contentsOf: source))
        #expect(try store.batch(id) == batch)
        #expect(try Data(contentsOf: store.ownedFile(batchID: id, itemID: item.id)) == Data(contentsOf: source))
    }

    private var draftReplacementBytes: Data { Data("Separate draft replacement שלום🙂".utf8) }

    private struct PreparedDraftOwnershipFixture {
        let store: HanlinShareInboxStore
        let batchID: UUID
        let source: URL
        let item: HanlinShareItem
        let batch: HanlinShareBatch
        let draft: HanlinSharedDraft
        let directory: URL
        let sidecars: URL
    }

    private func makePreparedDraftOwnershipFixture() async throws -> PreparedDraftOwnershipFixture {
        let (store, id, source, item) = try makeDraftFile(ordinal: 0)
        let sidecars = FileManager.default.temporaryDirectory.appending(path: "share-draft-ownership-" + id.uuidString)
        var prepared: HanlinSharedDraft?
        do {
            try FileManager.default.createDirectory(at: sidecars, withIntermediateDirectories: false)
            let batch = try store.commit(id, items: [item])
            let draft = try await ChavrusaShareInbox.shared.prepareDraft(batchID: id, availableFileSlots: 1)
            prepared = draft
            let directory = try #require(draft.stagingDirectory)
            #expect(draft.files.count == 1)
            let file = try #require(draft.files.first)
            #expect(file.deletingLastPathComponent().lastPathComponent == item.id.uuidString)
            #expect(file.lastPathComponent == "original.txt")
            #expect(try Data(contentsOf: file) == Data(contentsOf: source))
            return PreparedDraftOwnershipFixture(store: store, batchID: id, source: source,
                item: item, batch: batch, draft: draft, directory: directory, sidecars: sidecars)
        } catch {
            if let prepared { await ChavrusaShareInbox.shared.discardPreparedDraft(prepared) }
            removeOwnedBatch(store, id: id, source: source)
            try? FileManager.default.removeItem(at: sidecars)
            throw error
        }
    }

    private func makeDraftReplacement(at directory: URL) throws -> URL {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        let file = directory.appending(path: "replacement.txt")
        try draftReplacementBytes.write(to: file)
        return file
    }

    private func expectDraftSourceUnchanged(_ fixture: PreparedDraftOwnershipFixture) throws {
        #expect(try fixture.store.batch(fixture.batchID) == fixture.batch)
        #expect(try Data(contentsOf: fixture.store.ownedFile(batchID: fixture.batchID, itemID: fixture.item.id))
            == Data(contentsOf: fixture.source))
    }

    private func cleanPreparedDraftOwnershipFixture(_ fixture: PreparedDraftOwnershipFixture) {
        // All paths here are this fixture's exclusive original, replacement or
        // moved copy. Teardown does not rely on the cleanup behavior under test.
        try? FileManager.default.removeItem(at: fixture.directory)
        try? FileManager.default.removeItem(at: fixture.sidecars)
        removeOwnedBatch(fixture.store, id: fixture.batchID, source: fixture.source)
    }
}
