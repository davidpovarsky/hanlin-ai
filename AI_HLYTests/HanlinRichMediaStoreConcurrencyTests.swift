#if canImport(UIKit)
import Foundation
import Synchronization
import Testing
@testable import HanlinA2UI

@Suite("Original rich-media image transactions", .timeLimit(.minutes(1)))
struct HanlinRichMediaStoreConcurrencyTests {
    @Test("Same-URL consumers share fetch, decode and one actual file")
    func concurrentConsumersShareOnePublishedImage() async throws {
        let fixture = MediaTransactionFixture()
        let store = fixture.makeStore()
        let url = try source("shared")
        var tasks: [Task<HanlinRichMediaStore.ImageFile, any Error>] = []
        do {
            let first = Task { try await store.image(for: url) }
            tasks.append(first)
            try await waitUntil { await fixture.transport.thumbnailCount == 1 }
            let second = Task { try await store.image(for: url) }
            tasks.append(second)
            try await waitUntil { fixture.pending.latest(url, image: true) == 2 }
            #expect(await fixture.transport.imageFetchCount(for: url) == 1)
            #expect(await fixture.transport.thumbnailCount == 1)
            #expect(try fixture.files().isEmpty)

            await fixture.transport.releaseAll()
            let a = try await first.value
            let b = try await second.value
            #expect(a.url == b.url)
            #expect(a.bytes == b.bytes)
            #expect(try Data(contentsOf: a.url) == MediaTransactionTransport.output(for: url))
            #expect(try fixture.files() == [a.url])
            let cached = try await store.image(for: url)
            #expect(cached.url == a.url)
            #expect(await fixture.transport.imageFetchCount(for: url) == 1)
            #expect(await fixture.transport.thumbnailCount == 1)
        } catch {
            await fixture.finish(tasks)
            throw error
        }
        await fixture.finish(tasks)
    }

    @Test("Document and image requests for the same URL remain separate")
    func documentAndImageKindsDoNotSharePayloads() async throws {
        let fixture = MediaTransactionFixture()
        let store = fixture.makeStore()
        let url = try source("same-document-and-image")
        let image = Task { try await store.image(for: url) }
        do {
            try await waitUntil { await fixture.transport.thumbnailCount == 1 }
            let metadata = try await store.metadata(for: url)
            #expect(metadata.source == url)
            #expect(metadata.title == "Actual fixture document")
            #expect(metadata.siteName == "Fixture site")
            #expect(await fixture.transport.documentFetchCount(for: url) == 1)
            #expect(await fixture.transport.imageFetchCount(for: url) == 1)
            #expect(fixture.pending.latest(url, image: true) == 1)
            #expect(fixture.pending.latest(url, image: false) == 0)
            #expect(try fixture.files().isEmpty)

            await fixture.transport.releaseAll()
            let result = try await image.value
            #expect(try Data(contentsOf: result.url) == MediaTransactionTransport.output(for: url))
            #expect(try fixture.files() == [result.url])
        } catch {
            await fixture.finish([image])
            throw error
        }
        await fixture.finish([image])
    }

    @Test("Cancelling one consumer preserves the remaining decode transaction")
    func cancellingOneConsumerDoesNotCancelAnother() async throws {
        let fixture = MediaTransactionFixture()
        let store = fixture.makeStore()
        let url = try source("one-cancelled")
        var tasks: [Task<HanlinRichMediaStore.ImageFile, any Error>] = []
        do {
            let first = Task { try await store.image(for: url) }
            tasks.append(first)
            try await waitUntil { await fixture.transport.thumbnailCount == 1 }
            let second = Task { try await store.image(for: url) }
            tasks.append(second)
            try await waitUntil { fixture.pending.latest(url, image: true) == 2 }
            first.cancel()
            try await waitUntil { fixture.pending.latest(url, image: true) == 1 }
            await fixture.transport.releaseAll()

            expectCancellation(await first.result)
            let result = try await second.value
            #expect(try fixture.files() == [result.url])
            #expect(await fixture.transport.imageFetchCount(for: url) == 1)
            #expect(await fixture.transport.thumbnailCount == 1)
        } catch {
            await fixture.finish(tasks)
            throw error
        }
        await fixture.finish(tasks)
    }

    @Test("Last-consumer cancellation cannot publish late data or retire its successor")
    func cancelledDecoderCannotPublishOrReleaseNewRequest() async throws {
        let fixture = MediaTransactionFixture()
        let store = fixture.makeStore()
        let url = try source("cancel-and-replace")
        var tasks: [Task<HanlinRichMediaStore.ImageFile, any Error>] = []
        do {
            let old = Task { try await store.image(for: url) }
            tasks.append(old)
            try await waitUntil { await fixture.transport.thumbnailCount == 1 }
            old.cancel()
            try await waitUntil { fixture.pending.latest(url, image: true) == 0 }

            let replacement = Task { try await store.image(for: url) }
            tasks.append(replacement)
            try await waitUntil { await fixture.transport.thumbnailCount == 2 }
            // The injected decoder deliberately ignores cancellation. The Store
            // must reject its late result before touching the real filesystem.
            try await fixture.transport.release(1)
            expectCancellation(await old.result)
            #expect(try fixture.files().isEmpty)
            #expect(fixture.pending.latest(url, image: true) == 1)

            let joined = Task { try await store.image(for: url) }
            tasks.append(joined)
            try await waitUntil { fixture.pending.latest(url, image: true) == 2 }
            #expect(await fixture.transport.imageFetchCount(for: url) == 2)
            #expect(await fixture.transport.thumbnailCount == 2)
            try await fixture.transport.release(2)
            let a = try await replacement.value
            let b = try await joined.value
            #expect(a.url == b.url)
            #expect(try fixture.files() == [a.url])
        } catch {
            await fixture.finish(tasks)
            throw error
        }
        await fixture.finish(tasks)
    }

    @Test("The original four-request bound covers suspended decoding")
    func decodingRemainsInsideOriginalAdmissionLimit() async throws {
        let fixture = MediaTransactionFixture()
        let store = fixture.makeStore()
        let urls = try (0..<5).map { try source("capacity-\($0)") }
        var tasks: [Task<HanlinRichMediaStore.ImageFile, any Error>] = []
        do {
            for url in urls.prefix(4) {
                tasks.append(Task { try await store.image(for: url) })
            }
            try await waitUntil { await fixture.transport.thumbnailCount == 4 }
            let completed = MediaCompletionWitness()
            let fifth = Task {
                defer { completed.finish() }
                return try await store.image(for: urls[4])
            }
            tasks.append(fifth)
            // Either an admission refusal completes, or a regression reaches a
            // fifth decoder. Both paths release the fixture and join every task.
            try await waitUntil {
                if completed.finished { return true }
                return await fixture.transport.thumbnailCount > 4
            }
            #expect(completed.finished)
            #expect(await fixture.transport.imageFetchCount(for: urls[4]) == 0)
            #expect(try fixture.files().isEmpty)
            await fixture.transport.releaseAll()

            for task in tasks.prefix(4) { _ = try await task.value }
            switch await fifth.result {
            case .failure(let error):
                if let failure = error as? HanlinRichMediaStore.Failure, case .busy = failure {
                    break
                }
                Issue.record("Expected original busy failure, got \(error)")
            case .success: Issue.record("A fifth image transaction bypassed the original limit")
            }
            let retry = try await store.image(for: urls[4])
            #expect(try Data(contentsOf: retry.url) == MediaTransactionTransport.output(for: urls[4]))
            #expect(await fixture.transport.imageFetchCount(for: urls[4]) == 1)
            #expect(await fixture.transport.thumbnailCount == 5)
            #expect(try fixture.files().count == 5)
        } catch {
            await fixture.finish(tasks)
            throw error
        }
        await fixture.finish(tasks)
    }

    @Test("A failed decoder leaves no file or stuck pending entry")
    func decoderFailureReleasesTransactionForRetry() async throws {
        let fixture = MediaTransactionFixture()
        let store = fixture.makeStore()
        let url = try source("decode-failure")
        await fixture.transport.failNextDecode()
        do {
            do {
                _ = try await store.image(for: url)
                Issue.record("The injected original decode failure must be returned")
            } catch MediaTransactionFailure.decode {}
            #expect(try fixture.files().isEmpty)
            #expect(fixture.pending.latest(url, image: true) == 0)
            await fixture.transport.releaseAll()
            let result = try await store.image(for: url)
            #expect(try fixture.files() == [result.url])
            #expect(await fixture.transport.imageFetchCount(for: url) == 2)
            #expect(await fixture.transport.thumbnailCount == 2)
        } catch {
            await fixture.finish([])
            throw error
        }
        await fixture.finish([])
    }
}

private enum MediaTransactionFailure: Error { case timeout, missingDecode, decode }

private func source(_ path: String) throws -> URL {
    try #require(URL(string: "https://media.example.com/\(path)"))
}

private func waitUntil(_ predicate: @escaping @Sendable () async -> Bool) async throws {
    let clock = ContinuousClock()
    let deadline = clock.now.advanced(by: .seconds(3))
    while !(await predicate()) {
        guard clock.now < deadline else { throw MediaTransactionFailure.timeout }
        try await Task.sleep(for: .milliseconds(5))
    }
}

private func expectCancellation(_ result: Result<HanlinRichMediaStore.ImageFile, any Error>) {
    switch result {
    case .failure(is CancellationError): break
    case .failure(let error): Issue.record("Expected cancellation, got \(error)")
    case .success: Issue.record("A cancelled consumer received a published image")
    }
}

private struct MediaTransactionFixture: Sendable {
    let directory = FileManager.default.temporaryDirectory
        .appending(path: "HanlinMediaTransactionTests-\(UUID().uuidString)", directoryHint: .isDirectory)
    let transport = MediaTransactionTransport()
    let pending = MediaPendingWitness()

    func makeStore() -> HanlinRichMediaStore {
        HanlinRichMediaStore(cacheDirectory: directory,
            imageData: { try await transport.image($0) },
            documentData: { await transport.document($0) },
            thumbnailData: { try await transport.thumbnail($0) },
            pendingConsumersDidChange: { pending.record($0, image: $1, consumers: $2) })
    }

    func files() throws -> [URL] {
        guard FileManager.default.fileExists(atPath: directory.path) else { return [] }
        return try FileManager.default.contentsOfDirectory(at: directory,
            includingPropertiesForKeys: nil).sorted { $0.path < $1.path }
    }

    func finish(_ tasks: [Task<HanlinRichMediaStore.ImageFile, any Error>]) async {
        for task in tasks { task.cancel() }
        await transport.releaseAll()
        for task in tasks { _ = await task.result }
        // Every operation is joined before removing this unique test directory.
        try? FileManager.default.removeItem(at: directory)
    }
}

private final class MediaPendingWitness: Sendable {
    private struct Key: Hashable, Sendable { let url: URL; let image: Bool }
    private let counts = Mutex<[Key: Int]>([:])

    func record(_ url: URL, image: Bool, consumers: Int) {
        counts.withLock { $0[Key(url: url, image: image)] = consumers }
    }

    func latest(_ url: URL, image: Bool) -> Int? {
        counts.withLock { $0[Key(url: url, image: image)] }
    }
}

private final class MediaCompletionWitness: Sendable {
    private let value = Mutex(false)
    var finished: Bool { value.withLock { $0 } }
    func finish() { value.withLock { $0 = true } }
}

private actor MediaTransactionTransport {
    private struct Suspended {
        let output: Data
        let continuation: CheckedContinuation<Data, any Error>
    }

    private var images: [URL: Int] = [:]
    private var documents: [URL: Int] = [:]
    private var suspended: [Int: Suspended] = [:]
    private var releaseFuture = false
    private var failDecode = false
    private(set) var thumbnailCount = 0

    func image(_ url: URL) async throws -> Data {
        images[url, default: 0] += 1
        return Data(url.absoluteString.utf8)
    }

    func document(_ url: URL) -> Data {
        documents[url, default: 0] += 1
        return Data(#"<html><head><title>Actual fixture document</title><meta property="og:site_name" content="Fixture site"></head></html>"#.utf8)
    }

    func imageFetchCount(for url: URL) -> Int { images[url, default: 0] }
    func documentFetchCount(for url: URL) -> Int { documents[url, default: 0] }
    func failNextDecode() { failDecode = true }

    func thumbnail(_ encoded: Data) async throws -> Data {
        thumbnailCount += 1
        let index = thumbnailCount
        if failDecode {
            failDecode = false
            throw MediaTransactionFailure.decode
        }
        // Synthetic transformed bytes isolate transaction/file ownership. This
        // fixture is not a network or ImageIO format/decode acceptance test.
        let output = Data("transformed:".utf8) + encoded
        if releaseFuture { return output }
        return try await withCheckedThrowingContinuation { continuation in
            suspended[index] = Suspended(output: output, continuation: continuation)
        }
    }

    func release(_ index: Int) throws {
        guard let held = suspended.removeValue(forKey: index)
        else { throw MediaTransactionFailure.missingDecode }
        held.continuation.resume(returning: held.output)
    }

    func releaseAll() {
        releaseFuture = true
        let held = suspended
        suspended.removeAll()
        for value in held.values { value.continuation.resume(returning: value.output) }
    }

    nonisolated static func output(for url: URL) -> Data {
        Data("transformed:\(url.absoluteString)".utf8)
    }
}
#endif
