#if canImport(UIKit)
import Foundation
import Synchronization
import Testing
@testable import HanlinA2UI

@Suite("Original rich-media metadata transactions", .timeLimit(.minutes(1)))
struct HanlinRichMediaMetadataTransactionTests {
    @Test("Same-URL consumers share the original parser and cached metadata")
    func concurrentConsumersShareOneParsedDocument() async throws {
        let fixture = MetadataTransactionFixture()
        let store = fixture.makeStore()
        let url = try metadataSource("shared")
        var tasks: [Task<HanlinRichMediaStore.LinkMetadata, any Error>] = []
        do {
            let first = Task { try await store.metadata(for: url) }
            tasks.append(first)
            try await metadataWaitUntil { await fixture.transport.parseCount == 1 }
            let second = Task { try await store.metadata(for: url) }
            tasks.append(second)
            try await metadataWaitUntil { fixture.pending.latest(url) == 2 }
            #expect(await fixture.transport.fetchCount(for: url) == 1)
            #expect(await fixture.transport.parseCount == 1)

            await fixture.transport.releaseAll()
            let a = try await first.value
            let b = try await second.value
            #expect(a.source == url)
            #expect(a.title == "Document shared attempt 1")
            #expect(a.siteName == "Actual fixture site")
            #expect(a.summary == "Original parsed description")
            #expect(a.thumbnail == URL(string: "https://media.example.com/preview.jpg"))
            #expect(b.source == a.source)
            #expect(b.title == a.title)
            #expect(b.created == a.created)
            let cached = try await store.metadata(for: url)
            #expect(cached.created == a.created)
            #expect(cached.title == a.title)
            #expect(await fixture.transport.fetchCount(for: url) == 1)
            #expect(await fixture.transport.parseCount == 1)
            #expect(fixture.pending.latest(url) == 0)
        } catch {
            await fixture.finish(tasks)
            throw error
        }
        await fixture.finish(tasks)
    }

    @Test("Cancelling one metadata consumer preserves its parsing sibling")
    func cancellingOneConsumerPreservesSharedParsing() async throws {
        let fixture = MetadataTransactionFixture()
        let store = fixture.makeStore()
        let url = try metadataSource("sibling")
        var tasks: [Task<HanlinRichMediaStore.LinkMetadata, any Error>] = []
        do {
            let first = Task { try await store.metadata(for: url) }
            tasks.append(first)
            try await metadataWaitUntil { await fixture.transport.parseCount == 1 }
            let second = Task { try await store.metadata(for: url) }
            tasks.append(second)
            try await metadataWaitUntil { fixture.pending.latest(url) == 2 }
            first.cancel()
            try await metadataWaitUntil { fixture.pending.latest(url) == 1 }
            await fixture.transport.releaseAll()

            expectMetadataCancellation(await first.result)
            let result = try await second.value
            #expect(result.source == url)
            #expect(result.title == "Document sibling attempt 1")
            #expect(await fixture.transport.fetchCount(for: url) == 1)
            #expect(await fixture.transport.parseCount == 1)
            let cached = try await store.metadata(for: url)
            #expect(cached.created == result.created)
        } catch {
            await fixture.finish(tasks)
            throw error
        }
        await fixture.finish(tasks)
    }

    @Test("A cancelled parser cannot publish stale metadata or retire its replacement")
    func cancelledParserCannotPublishOrReleaseNewRequest() async throws {
        let fixture = MetadataTransactionFixture()
        let store = fixture.makeStore()
        let url = try metadataSource("replacement")
        var tasks: [Task<HanlinRichMediaStore.LinkMetadata, any Error>] = []
        do {
            let old = Task { try await store.metadata(for: url) }
            tasks.append(old)
            try await metadataWaitUntil { await fixture.transport.parseCount == 1 }
            old.cancel()
            try await metadataWaitUntil { fixture.pending.latest(url) == 0 }

            let replacement = Task { try await store.metadata(for: url) }
            tasks.append(replacement)
            try await metadataWaitUntil { await fixture.transport.parseCount == 2 }
            // This barrier deliberately ignores cancellation and then invokes
            // the original HTML parser. The Store must reject its late result.
            try await fixture.transport.release(1)
            expectMetadataCancellation(await old.result)
            #expect(fixture.pending.latest(url) == 1)

            let joined = Task { try await store.metadata(for: url) }
            tasks.append(joined)
            // A stale cache publication would return attempt 1 instead of
            // admitting this caller to the still-suspended current request.
            try await metadataWaitUntil { fixture.pending.latest(url) == 2 }
            #expect(await fixture.transport.fetchCount(for: url) == 2)
            #expect(await fixture.transport.parseCount == 2)
            try await fixture.transport.release(2)
            let a = try await replacement.value
            let b = try await joined.value
            #expect(a.title == "Document replacement attempt 2")
            #expect(b.title == a.title)
            #expect(b.created == a.created)
            let cached = try await store.metadata(for: url)
            #expect(cached.title == a.title)
            #expect(cached.created == a.created)
            #expect(await fixture.transport.fetchCount(for: url) == 2)
        } catch {
            await fixture.finish(tasks)
            throw error
        }
        await fixture.finish(tasks)
    }

    @Test("The original four-request bound covers suspended metadata parsing")
    func parsingRemainsInsideOriginalAdmissionLimit() async throws {
        let fixture = MetadataTransactionFixture()
        let store = fixture.makeStore()
        let urls = try (0..<5).map { try metadataSource("capacity-\($0)") }
        var tasks: [Task<HanlinRichMediaStore.LinkMetadata, any Error>] = []
        do {
            for url in urls.prefix(4) {
                tasks.append(Task { try await store.metadata(for: url) })
            }
            try await metadataWaitUntil { await fixture.transport.parseCount == 4 }
            let completion = MetadataCompletionWitness()
            let fifth = Task {
                defer { completion.finish() }
                return try await store.metadata(for: urls[4])
            }
            tasks.append(fifth)
            // Both refusal and accidental fifth admission unblock cleanup;
            // no held parser is left behind when an assertion fails.
            try await metadataWaitUntil {
                if completion.finished { return true }
                return await fixture.transport.parseCount > 4
            }
            #expect(completion.finished)
            #expect(await fixture.transport.fetchCount(for: urls[4]) == 0)
            await fixture.transport.releaseAll()
            for task in tasks.prefix(4) { _ = try await task.value }
            switch await fifth.result {
            case .failure(let error):
                if let failure = error as? HanlinRichMediaStore.Failure, case .busy = failure {
                    break
                }
                Issue.record("Expected original busy failure, got \(error)")
            case .success:
                Issue.record("A fifth metadata transaction bypassed the original limit")
            }
            let retry = try await store.metadata(for: urls[4])
            #expect(retry.source == urls[4])
            #expect(retry.title == "Document capacity-4 attempt 1")
            #expect(await fixture.transport.fetchCount(for: urls[4]) == 1)
            #expect(await fixture.transport.parseCount == 5)
        } catch {
            await fixture.finish(tasks)
            throw error
        }
        await fixture.finish(tasks)
    }

    @Test("A parser failure does not cache a result or leave a stuck transaction")
    func parserFailureReleasesTransactionForRetry() async throws {
        let fixture = MetadataTransactionFixture()
        let store = fixture.makeStore()
        let url = try metadataSource("parse-failure")
        await fixture.transport.failNextParse()
        do {
            do {
                _ = try await store.metadata(for: url)
                Issue.record("The injected parser failure must be returned")
            } catch MetadataTransactionFailure.parse {}
            #expect(fixture.pending.latest(url) == 0)
            await fixture.transport.releaseAll()
            let result = try await store.metadata(for: url)
            #expect(result.source == url)
            #expect(result.title == "Document parse-failure attempt 2")
            #expect(await fixture.transport.fetchCount(for: url) == 2)
            #expect(await fixture.transport.parseCount == 2)
            let cached = try await store.metadata(for: url)
            #expect(cached.created == result.created)
            #expect(await fixture.transport.fetchCount(for: url) == 2)
        } catch {
            await fixture.finish([])
            throw error
        }
        await fixture.finish([])
    }
}

private enum MetadataTransactionFailure: Error {
    case timeout, missingParser, parse, unexpectedImage
}

private func metadataSource(_ path: String) throws -> URL {
    try #require(URL(string: "https://media.example.com/\(path)"))
}

private func metadataWaitUntil(_ predicate: @escaping @Sendable () async -> Bool) async throws {
    let clock = ContinuousClock()
    let deadline = clock.now.advanced(by: .seconds(3))
    while !(await predicate()) {
        guard clock.now < deadline else { throw MetadataTransactionFailure.timeout }
        try await Task.sleep(for: .milliseconds(5))
    }
}

private func expectMetadataCancellation(
    _ result: Result<HanlinRichMediaStore.LinkMetadata, any Error>
) {
    switch result {
    case .failure(is CancellationError): break
    case .failure(let error): Issue.record("Expected cancellation, got \(error)")
    case .success: Issue.record("A cancelled consumer received published metadata")
    }
}

private struct MetadataTransactionFixture: Sendable {
    let directory = FileManager.default.temporaryDirectory
        .appending(path: "HanlinMetadataTransactionTests-\(UUID().uuidString)", directoryHint: .isDirectory)
    let transport = MetadataTransactionTransport()
    let pending = MetadataPendingWitness()

    func makeStore() -> HanlinRichMediaStore {
        HanlinRichMediaStore(cacheDirectory: directory,
            imageData: { _ in throw MetadataTransactionFailure.unexpectedImage },
            documentData: { await transport.document($0) },
            thumbnailData: { _ in throw MetadataTransactionFailure.unexpectedImage },
            metadataFromData: { try await transport.parse($0, source: $1) },
            pendingConsumersDidChange: { url, image, consumers in
                if !image { pending.record(url, consumers: consumers) }
            })
    }

    func finish(_ tasks: [Task<HanlinRichMediaStore.LinkMetadata, any Error>]) async {
        for task in tasks { task.cancel() }
        await transport.releaseAll()
        for task in tasks { _ = await task.result }
        // Every held parser and consumer is joined before fixture cleanup.
        try? FileManager.default.removeItem(at: directory)
    }
}

private final class MetadataPendingWitness: Sendable {
    private let counts = Mutex<[URL: Int]>([:])
    func record(_ url: URL, consumers: Int) { counts.withLock { $0[url] = consumers } }
    func latest(_ url: URL) -> Int? { counts.withLock { $0[url] } }
}

private final class MetadataCompletionWitness: Sendable {
    private let value = Mutex(false)
    var finished: Bool { value.withLock { $0 } }
    func finish() { value.withLock { $0 = true } }
}

private actor MetadataTransactionTransport {
    private var documents: [URL: Int] = [:]
    private var suspended: [Int: CheckedContinuation<Void, any Error>] = [:]
    private var releaseFuture = false
    private var failParse = false
    private(set) var parseCount = 0

    func document(_ url: URL) -> Data {
        documents[url, default: 0] += 1
        let title = "Document \(url.lastPathComponent) attempt \(documents[url, default: 0])"
        return Data("""
            <html><head><title>\(title)</title>
            <meta property="og:site_name" content="Actual fixture site">
            <meta property="og:description" content="Original parsed description">
            <meta property="og:image" content="/preview.jpg">
            </head></html>
            """.utf8)
    }

    func fetchCount(for url: URL) -> Int { documents[url, default: 0] }
    func failNextParse() { failParse = true }

    func parse(_ data: Data, source: URL) async throws -> HanlinRichMediaStore.LinkMetadata {
        parseCount += 1
        let index = parseCount
        if failParse {
            failParse = false
            throw MetadataTransactionFailure.parse
        }
        if !releaseFuture {
            try await withCheckedThrowingContinuation { continuation in
                suspended[index] = continuation
            }
        }
        // Real production parsing after a controlled suspension, with no
        // network fetch or replacement projection in this transaction fixture.
        return try await HanlinRichMediaStore.parseMetadata(data, source: source)
    }

    func release(_ index: Int) throws {
        guard let held = suspended.removeValue(forKey: index)
        else { throw MetadataTransactionFailure.missingParser }
        held.resume(returning: ())
    }

    func releaseAll() {
        releaseFuture = true
        let held = suspended
        suspended.removeAll()
        for continuation in held.values { continuation.resume(returning: ()) }
    }
}
#endif
