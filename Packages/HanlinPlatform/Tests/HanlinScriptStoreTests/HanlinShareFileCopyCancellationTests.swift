import CryptoKit
import Foundation
@testable import HanlinScriptStore
import Testing
import UniformTypeIdentifiers

@Suite("Original owned share file copy cancellation", .serialized)
struct HanlinShareFileCopyCancellationTests {
    @Test func cancelledCopyDoesNotCreateAnOwnedOutput() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let pending = HanlinShareItemLoadContinuation()
        pending.cancel()
        do {
            _ = try fixture.store.copyFile(
                fixture.source, batchID: fixture.batchID, ordinal: 0,
                typeIdentifier: UTType.data.identifier, suggestedName: "original.bin",
                checkingCancellation: { try pending.checkCancellation() }
            )
            Issue.record("A cancelled original request must not start an owned copy")
        } catch {
            #expect(error is CancellationError)
        }
        #expect(try fixture.files().isEmpty)
        #expect(try fixture.store.scan().batches.isEmpty)
        #expect(try Data(contentsOf: fixture.source) == fixture.payload)
    }

    @Test func cancellationAfterARealPartialWriteStopsCopyAndRejectsItsLateCompletion() async throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let otherID = try fixture.store.begin()
        let other = try fixture.store.commit(otherID, items: [
            .text("independent batch", ordinal: 0, typeIdentifier: UTType.plainText.identifier)
        ])
        let pending = HanlinShareItemLoadContinuation()
        let progress = Progress(totalUnitCount: 1)
        let observation = PartialCopyObservation()
        let (ready, signal) = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
        let consumer = Task {
            try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { continuation in
                    #expect(pending.begin(continuation))
                    pending.install(progress)
                    signal.yield(())
                    signal.finish()
                } as HanlinShareItem
            } onCancel: {
                pending.cancel()
            }
        }
        defer { consumer.cancel(); signal.finish() }
        for await _ in ready { break }
        let copyWorker = Task.detached {
            do {
                let item = try fixture.store.copyFile(
                    fixture.source, batchID: fixture.batchID, ordinal: 0,
                    typeIdentifier: UTType.data.identifier, suggestedName: "original.bin",
                    checkingCancellation: {
                        try observation.cancelAfterObservedWrite(
                            in: fixture.filesDirectory, sourceBytes: fixture.payload.count,
                            cancel: { consumer.cancel() }
                        )
                        try pending.checkCancellation()
                    }
                )
                pending.complete(item)
            } catch {
                observation.recordCopyFailure(error)
                // The real provider completion path still reports its copy failure.
                // It must not replace the already resolved task cancellation.
                pending.complete(.rejected(
                    ordinal: 0, typeIdentifier: UTType.data.identifier, failure: .copyFailed
                ))
            }
        }
        await copyWorker.value
        do {
            _ = try await consumer.value
            Issue.record("A late copy completion must not revive the cancelled request")
        } catch {
            #expect(error is CancellationError)
        }
        let copiedBeforeCancellation = try #require(observation.bytesAtCancellation)
        #expect(copiedBeforeCancellation > 0)
        #expect(copiedBeforeCancellation < fixture.payload.count)
        #expect(observation.copyThrewCancellation)
        #expect(progress.isCancelled)
        #expect(try fixture.files().isEmpty)
        #expect(try fixture.store.scan().batches == [other])
        #expect(try Data(contentsOf: fixture.source) == fixture.payload)
    }

    @Test func completedOriginalCopyKeepsItsSnapshotWhenCancellationArrivesLater() async throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let pending = HanlinShareItemLoadContinuation()
        let progress = Progress(totalUnitCount: 1)
        let item = try await withCheckedThrowingContinuation { continuation in
            #expect(pending.begin(continuation))
            pending.install(progress)
            do {
                let copied = try fixture.store.copyFile(
                    fixture.source, batchID: fixture.batchID, ordinal: 0,
                    typeIdentifier: UTType.data.identifier, suggestedName: "original.bin",
                    checkingCancellation: { try pending.checkCancellation() }
                )
                pending.complete(copied)
                pending.cancel()
            } catch {
                pending.complete(.rejected(
                    ordinal: 0, typeIdentifier: UTType.data.identifier, failure: .copyFailed
                ))
            }
        } as HanlinShareItem
        #expect(!progress.isCancelled)
        try pending.checkCancellation()
        try fixture.verifyAndCommit(item, name: "original.bin")
    }

    @Test(.timeLimit(.minutes(1))) @MainActor
    func originalAsyncFileProviderRetainsItsCompleteOwnedSnapshot() async throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let provider = NSItemProvider()
        provider.suggestedName = "provider.bin"
        let originalSource = fixture.source
        provider.registerFileRepresentation(
            forTypeIdentifier: UTType.data.identifier, fileOptions: [], visibility: .all
        ) { completion in
            completion(originalSource, false, nil)
            return Progress(totalUnitCount: 1)
        }
        let item = try await HanlinShareItemLoader.load(
            provider, store: fixture.store, batchID: fixture.batchID, ordinal: 0
        )
        try FileManager.default.removeItem(at: fixture.source)
        try fixture.verifyAndCommit(item, name: "provider.bin")
    }

    private struct Fixture: Sendable {
        let root: URL
        let store: HanlinShareInboxStore
        let batchID: UUID
        let source: URL
        let payload: Data

        init() throws {
            root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
            let container = root.appending(path: "owned")
            try FileManager.default.createDirectory(at: container, withIntermediateDirectories: false)
            store = try HanlinShareInboxStore(container: container)
            batchID = try store.begin()
            source = root.appending(path: "original.bin")
            payload = Data(repeating: 0xA5, count: 3 * 1024 * 1024 + 17)
            try payload.write(to: source)
        }

        var filesDirectory: URL {
            store.directory.appending(path: "Staging", directoryHint: .isDirectory)
                .appending(path: batchID.uuidString.lowercased(), directoryHint: .isDirectory)
                .appending(path: "Files", directoryHint: .isDirectory)
        }

        func files() throws -> [URL] {
            try FileManager.default.contentsOfDirectory(
                at: filesDirectory, includingPropertiesForKeys: nil
            )
        }

        func verifyAndCommit(_ item: HanlinShareItem, name: String) throws {
            #expect(item.content == .file && item.typeIdentifier == UTType.data.identifier)
            #expect(item.ordinal == 0 && item.name == name)
            #expect(item.bytes == Int64(payload.count))
            let expectedHash = SHA256.hash(data: payload).map { String(format: "%02x", $0) }.joined()
            #expect(item.sha256 == expectedHash)
            #expect(try store.scan().batches.isEmpty)
            let batch = try store.commit(batchID, items: [item])
            #expect(try store.scan().batches == [batch])
            #expect(try Data(contentsOf: store.ownedFile(batchID: batch.id, itemID: item.id)) == payload)
        }

        func remove() { try? FileManager.default.removeItem(at: root) }
    }

    /// Observes a real partially written owned file, not a fabricated copy result.
    /// Cancellation is issued at that existing synchronous copy checkpoint.
    private final class PartialCopyObservation: @unchecked Sendable {
        private let lock = NSLock()
        private var cancelledAt: Int?
        private var cancellationFailure = false

        var bytesAtCancellation: Int? { lock.withLock { cancelledAt } }
        var copyThrewCancellation: Bool { lock.withLock { cancellationFailure } }

        func cancelAfterObservedWrite(in directory: URL, sourceBytes: Int,
                                      cancel: @Sendable () -> Void) throws {
            let files = try FileManager.default.contentsOfDirectory(
                at: directory, includingPropertiesForKeys: [.fileSizeKey]
            )
            guard let file = files.first,
                  let bytes = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize,
                  bytes > 0, bytes < sourceBytes else { return }
            let shouldCancel = lock.withLock {
                guard cancelledAt == nil else { return false }
                cancelledAt = bytes
                return true
            }
            if shouldCancel { cancel() }
        }

        func recordCopyFailure(_ error: Error) {
            lock.withLock { cancellationFailure = error is CancellationError }
        }
    }
}
