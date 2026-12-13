import Foundation
@testable import HanlinScriptStore
import Testing
import UniformTypeIdentifiers

@Suite("Original share provider cancellation")
struct HanlinShareItemLoaderCancellationTests {
    private func item(_ text: String) -> HanlinShareItem {
        .text(text, ordinal: 0, typeIdentifier: UTType.plainText.identifier)
    }

    @Test func cancellationBeforeContinuationRegistrationResumesWithoutStarting() async {
        let pending = HanlinShareItemLoadContinuation()
        pending.cancel()
        do {
            _ = try await withCheckedThrowingContinuation { continuation in
                #expect(!pending.begin(continuation))
            } as HanlinShareItem
            Issue.record("Cancellation must not yield an imported item")
        } catch {
            #expect(error is CancellationError)
        }
    }

    @Test func cancellationResumesPendingImportWithoutProviderCompletion() async {
        let pending = HanlinShareItemLoadContinuation()
        let progress = Progress(totalUnitCount: 1)
        let (ready, signal) = AsyncStream<Void>.makeStream()
        let consumer = Task {
            try await withCheckedThrowingContinuation { continuation in
                #expect(pending.begin(continuation))
                pending.install(progress)
                signal.yield(())
                signal.finish()
            } as HanlinShareItem
        }
        for await _ in ready { break }
        pending.cancel()
        do {
            _ = try await consumer.value
            Issue.record("A provider that never calls back must still cancel")
        } catch {
            #expect(error is CancellationError)
        }
        #expect(progress.isCancelled)
    }

    @Test func progressRegisteredAfterCancellationIsCancelledImmediately() async {
        let pending = HanlinShareItemLoadContinuation()
        let progress = Progress(totalUnitCount: 1)
        pending.cancel()
        pending.install(progress)
        #expect(progress.isCancelled)
        do {
            _ = try await withCheckedThrowingContinuation { continuation in
                #expect(!pending.begin(continuation))
            } as HanlinShareItem
            Issue.record("Late progress registration must not revive a cancelled import")
        } catch {
            #expect(error is CancellationError)
        }
    }

    @Test func synchronousCompletionBeforeProgressRegistrationKeepsOriginalItem() async throws {
        let pending = HanlinShareItemLoadContinuation()
        let progress = Progress(totalUnitCount: 1)
        let expected = item("exact שלום🙂")
        let actual = try await withCheckedThrowingContinuation { continuation in
            #expect(pending.begin(continuation))
            pending.complete(expected)
            pending.install(progress)
        } as HanlinShareItem
        #expect(actual == expected)
        #expect(!progress.isCancelled)
    }

    @Test func duplicateProviderCompletionsResumeOnlyTheFirstItem() async throws {
        let pending = HanlinShareItemLoadContinuation()
        let expected = item("first")
        let duplicate = item("late duplicate")
        let actual = try await withCheckedThrowingContinuation { continuation in
            #expect(pending.begin(continuation))
            pending.complete(expected)
            pending.complete(duplicate)
            pending.complete(duplicate)
        } as HanlinShareItem
        #expect(actual == expected)
    }

    @Test func lateCompletionCannotResurrectCancelledImportOrAffectAnotherImport() async throws {
        let cancelled = HanlinShareItemLoadContinuation()
        let next = HanlinShareItemLoadContinuation()
        cancelled.cancel()
        cancelled.complete(item("old provider callback"))
        let expected = item("new independent item")
        let actual = try await withCheckedThrowingContinuation { continuation in
            #expect(next.begin(continuation))
            cancelled.complete(item("another old callback"))
            next.complete(expected)
        } as HanlinShareItem
        #expect(actual == expected)
        do {
            _ = try await withCheckedThrowingContinuation { continuation in
                #expect(!cancelled.begin(continuation))
            } as HanlinShareItem
            Issue.record("Cancelled import must remain cancelled after late callbacks")
        } catch {
            #expect(error is CancellationError)
        }
    }

    @Test func racingCancellationAndCompletionHaveOneTerminalOutcome() async {
        let pending = HanlinShareItemLoadContinuation()
        let expected = item("racing result")
        let (ready, signal) = AsyncStream<Void>.makeStream()
        let consumer = Task {
            try await withCheckedThrowingContinuation { continuation in
                #expect(pending.begin(continuation))
                signal.yield(())
                signal.finish()
            } as HanlinShareItem
        }
        for await _ in ready { break }
        await withTaskGroup(of: Void.self) { group in
            group.addTask { pending.cancel() }
            group.addTask { pending.complete(expected) }
            group.addTask { pending.complete(expected) }
        }
        do {
            #expect(try await consumer.value == expected)
        } catch {
            #expect(error is CancellationError)
        }
    }

    @Test(.timeLimit(.minutes(1))) @MainActor
    func realProviderCancellationDoesNotWaitForMissingCompletion() async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try HanlinShareInboxStore(container: root)
        let batchID = try store.begin()
        defer { try? store.abort(batchID) }

        let progress = Progress(totalUnitCount: 1)
        let (started, startSignal) = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
        let (cancelled, cancelSignal) = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
        defer {
            startSignal.finish()
            cancelSignal.finish()
        }
        progress.cancellationHandler = {
            cancelSignal.yield(())
            cancelSignal.finish()
        }
        let provider = NSItemProvider()
        provider.registerDataRepresentation(
            forTypeIdentifier: UTType.utf8PlainText.identifier, visibility: .all
        ) { _ in
            // This real provider deliberately never invokes its completion.
            startSignal.yield(())
            startSignal.finish()
            return progress
        }
        let consumer = Task { @MainActor in
            try await HanlinShareItemLoader.load(provider, store: store,
                                                batchID: batchID, ordinal: 0)
        }
        defer { consumer.cancel() }
        for await _ in started { break }
        consumer.cancel()
        do {
            _ = try await consumer.value
            Issue.record("Cancelled async loading must not wait for a missing provider completion")
        } catch {
            #expect(error is CancellationError)
        }
        for await _ in cancelled { break }
        #expect(progress.isCancelled)
        #expect(try store.scan().batches.isEmpty)
    }

    @Test @MainActor
    func realItemProviderUsesOriginalLoaderAndAtomicInboxCommit() async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try HanlinShareInboxStore(container: root)
        let batchID = try store.begin()
        let text = "Original shared text שלום🙂"
        let provider = NSItemProvider(object: text as NSString)
        let loaded = try await HanlinShareItemLoader.load(provider, store: store,
                                                        batchID: batchID, ordinal: 0)
        #expect(loaded.content == .text)
        #expect(loaded.text == text)
        #expect(try store.scan().batches.isEmpty)
        let committed = try store.commit(batchID, items: [loaded])
        #expect(try store.scan().batches == [committed])
    }
}
