#if canImport(UIKit)
import Foundation
import Synchronization
import Testing
@testable import HanlinA2UI

@Suite("Original rich-media draining transaction capacity", .timeLimit(.minutes(1)))
struct HanlinRichMediaRetiredTransactionTests {
    @Test("Cancelled original work keeps its capacity until the actual operation exits",
          arguments: ["imageFetch", "imageDecode", "documentFetch", "documentParse"])
    func cancelledTransactionsKeepTheirSlotsUntilDrain(stage name: String) async throws {
        let stage = try #require(RetiredMediaStage(rawValue: name))
        let fixture = RetiredMediaFixture(stage: stage)
        let store = fixture.makeStore()
        var tasks: [Task<RetiredMediaOutput, any Error>] = []
        do {
            var originals: [(Task<RetiredMediaOutput, any Error>, Int, URL)] = []
            for index in 0..<4 {
                let url = try retiredMediaSource("held-\(index)")
                let held = try await fixture.startHeld(store, url: url, kind: stage.kind, tasks: &tasks)
                originals.append((held.task, held.token, url))
            }
            for original in originals { original.0.cancel() }
            try await retiredMediaWaitUntil { [originals] in
                originals.allSatisfy { fixture.pending.latest($0.2, kind: stage.kind) == 0 }
            }
            #expect(await fixture.transport.activeCount == 4)
            #expect(try fixture.files().isEmpty)
            try await fixture.expectBusy(store, url: retiredMediaSource("refused"),
                                         kind: stage.kind, tasks: &tasks)

            try await fixture.transport.release(originals[0].1)
            retiredMediaExpectCancellation(await originals[0].0.result)
            let freshURL = try retiredMediaSource("after-one-drained")
            let fresh = try await fixture.startHeld(store, url: freshURL, kind: stage.kind, tasks: &tasks)
            #expect(await fixture.transport.activeCount == 4)
            #expect(await fixture.transport.maximumActiveCount == 4)
            try await fixture.expectBusy(store, url: retiredMediaSource("still-full"),
                                         kind: stage.kind, tasks: &tasks)
            for original in originals.dropFirst() {
                try await fixture.transport.release(original.1)
                retiredMediaExpectCancellation(await original.0.result)
            }
            #expect(try fixture.files().isEmpty)
            try await fixture.transport.release(fresh.token)
            let output = try await fresh.task.value
            try retiredMediaExpectOutput(output, source: freshURL)
            #expect(await fixture.transport.activeCount == 0)
            #expect(await fixture.transport.maximumActiveCount == 4)
        } catch {
            await fixture.finish(tasks)
            throw error
        }
        await fixture.finish(tasks)
    }

    @Test("A late same-URL predecessor cannot release its replacement's capacity",
          arguments: ["imageFetch", "imageDecode", "documentFetch", "documentParse"])
    func sameURLReplacementCannotDoubleReleaseAnOldTask(stage name: String) async throws {
        let stage = try #require(RetiredMediaStage(rawValue: name))
        let fixture = RetiredMediaFixture(stage: stage)
        let store = fixture.makeStore()
        var tasks: [Task<RetiredMediaOutput, any Error>] = []
        do {
            let sharedURL = try retiredMediaSource("same-source")
            let old = try await fixture.startHeld(store, url: sharedURL, kind: stage.kind, tasks: &tasks)
            old.task.cancel()
            try await retiredMediaWaitUntil { fixture.pending.latest(sharedURL, kind: stage.kind) == 0 }
            let replacement = try await fixture.startHeld(store, url: sharedURL, kind: stage.kind, tasks: &tasks)
            let otherA = try await fixture.startHeld(store, url: retiredMediaSource("other-a"),
                                                     kind: stage.kind, tasks: &tasks)
            let otherB = try await fixture.startHeld(store, url: retiredMediaSource("other-b"),
                                                     kind: stage.kind, tasks: &tasks)
            try await fixture.expectBusy(store, url: retiredMediaSource("first-full"),
                                         kind: stage.kind, tasks: &tasks)
            try await fixture.transport.release(old.token)
            retiredMediaExpectCancellation(await old.task.result)
            #expect(fixture.pending.latest(sharedURL, kind: stage.kind) == 1)
            #expect(try fixture.files().isEmpty)

            let fourth = try await fixture.startHeld(store, url: retiredMediaSource("after-old-exit"),
                                                     kind: stage.kind, tasks: &tasks)
            old.task.cancel()
            let joined = fixture.start(store, url: sharedURL, kind: stage.kind)
            tasks.append(joined)
            try await retiredMediaWaitUntil { fixture.pending.latest(sharedURL, kind: stage.kind) == 2 }
            #expect(await fixture.transport.fetchCount(sharedURL, kind: stage.kind) == 2)
            #expect(await fixture.transport.activeCount == 4)
            try await fixture.expectBusy(store, url: retiredMediaSource("second-full"),
                                         kind: stage.kind, tasks: &tasks)

            try await fixture.transport.release(replacement.token)
            let first = try await replacement.task.value
            let second = try await joined.value
            try retiredMediaExpectOutput(first, source: sharedURL)
            retiredMediaExpectSameOutput(first, second)
            for other in [otherA, otherB, fourth] {
                try await fixture.transport.release(other.token)
                _ = try await other.task.value
            }
            #expect(await fixture.transport.maximumActiveCount == 4)
        } catch {
            await fixture.finish(tasks)
            throw error
        }
        await fixture.finish(tasks)
    }

    @Test("Cancellation before admission starts no transport and consumes no capacity",
          arguments: ["image", "document"])
    func preCancelledCallersDoNotStartOrLeakAdmission(kind name: String) async throws {
        let kind = try #require(RetiredMediaKind(rawValue: name))
        let fixture = RetiredMediaFixture(stage: kind == .image ? .imageDecode : .documentParse)
        let store = fixture.makeStore()
        let gate = RetiredMediaCallerGate()
        let completion = RetiredMediaCompletion()
        let url = try retiredMediaSource("already-cancelled")
        var tasks: [Task<RetiredMediaOutput, any Error>] = []
        do {
            let cancelled = Task {
                defer { completion.finish() }
                await gate.wait()
                return try await fixture.invoke(store, url: url, kind: kind)
            }
            tasks.append(cancelled)
            try await retiredMediaWaitUntil { await gate.isWaiting }
            cancelled.cancel()
            await gate.open()
            try await retiredMediaWaitUntil {
                if completion.finished { return true }
                return await fixture.transport.latestToken(url, kind: kind) != nil
            }
            #expect(completion.finished)
            #expect(await fixture.transport.fetchCount(url, kind: kind) == 0)
            // Preserve a failing implementation's real work and join it before cleanup.
            if let unexpected = await fixture.transport.latestToken(url, kind: kind),
               await fixture.transport.isHeld(unexpected) {
                try await fixture.transport.release(unexpected)
            }
            retiredMediaExpectCancellation(await cancelled.result)

            var live: [(task: Task<RetiredMediaOutput, any Error>, token: Int)] = []
            for index in 0..<4 {
                live.append(try await fixture.startHeld(store, url: retiredMediaSource("after-cancel-\(index)"),
                                                        kind: kind, tasks: &tasks))
            }
            try await fixture.expectBusy(store, url: retiredMediaSource("after-cancel-full"),
                                         kind: kind, tasks: &tasks)
            for held in live {
                try await fixture.transport.release(held.token)
                _ = try await held.task.value
            }
            #expect(await fixture.transport.maximumActiveCount == 4)
        } catch {
            await gate.open()
            await fixture.finish(tasks)
            throw error
        }
        await fixture.finish(tasks)
    }

    @Test("Image and document drains share the original bound and a failed drain releases only itself")
    func mixedKindsAndFailedDrainKeepOneOriginalCapacity() async throws {
        let fixture = RetiredMediaFixture(stage: .imageDecode)
        let store = fixture.makeStore()
        var tasks: [Task<RetiredMediaOutput, any Error>] = []
        do {
            let kinds: [RetiredMediaKind] = [.image, .document, .image, .document]
            var originals: [(Task<RetiredMediaOutput, any Error>, Int, URL, RetiredMediaKind)] = []
            for (index, kind) in kinds.enumerated() {
                let url = try retiredMediaSource("mixed-\(index)")
                let held = try await fixture.startHeld(store, url: url, kind: kind, tasks: &tasks)
                originals.append((held.task, held.token, url, kind))
            }
            for original in originals { original.0.cancel() }
            try await retiredMediaWaitUntil { [originals] in
                originals.allSatisfy { fixture.pending.latest($0.2, kind: $0.3) == 0 }
            }
            try await fixture.expectBusy(store, url: retiredMediaSource("mixed-image-full"),
                                         kind: .image, tasks: &tasks)
            try await fixture.expectBusy(store, url: retiredMediaSource("mixed-document-full"),
                                         kind: .document, tasks: &tasks)
            try await fixture.transport.release(originals[0].1, failing: true)
            switch await originals[0].0.result {
            case .failure(RetiredMediaFailure.injected): break
            case .failure(let error): Issue.record("Original operation error was replaced: \(error)")
            case .success: Issue.record("The failed original operation returned success")
            }
            let newImageURL = try retiredMediaSource("mixed-new-image")
            let newImage = try await fixture.startHeld(store, url: newImageURL, kind: .image, tasks: &tasks)
            try await fixture.expectBusy(store, url: retiredMediaSource("no-double-release"),
                                         kind: .document, tasks: &tasks)

            try await fixture.transport.release(originals[1].1)
            retiredMediaExpectCancellation(await originals[1].0.result)
            let newDocumentURL = try retiredMediaSource("mixed-new-document")
            let newDocument = try await fixture.startHeld(store, url: newDocumentURL, kind: .document, tasks: &tasks)
            try await fixture.expectBusy(store, url: retiredMediaSource("mixed-full-again"),
                                         kind: .image, tasks: &tasks)
            for original in originals.dropFirst(2) {
                try await fixture.transport.release(original.1)
                retiredMediaExpectCancellation(await original.0.result)
            }
            #expect(try fixture.files().isEmpty)
            try await fixture.transport.release(newImage.token)
            try await fixture.transport.release(newDocument.token)
            let image = try await newImage.task.value
            let document = try await newDocument.task.value
            try retiredMediaExpectOutput(image, source: newImageURL)
            try retiredMediaExpectOutput(document, source: newDocumentURL)
            #expect(try fixture.files().count == 1)
            #expect(await fixture.transport.activeCount == 0)
            #expect(await fixture.transport.maximumActiveCount == 4)
        } catch {
            await fixture.finish(tasks)
            throw error
        }
        await fixture.finish(tasks)
    }
}

private enum RetiredMediaKind: String, Sendable { case image, document }
private enum RetiredMediaStage: String, Sendable {
    case imageFetch, imageDecode, documentFetch, documentParse
    var kind: RetiredMediaKind {
        switch self {
        case .imageFetch, .imageDecode: .image
        case .documentFetch, .documentParse: .document
        }
    }
}
private enum RetiredMediaOutput: Sendable {
    case image(HanlinRichMediaStore.ImageFile)
    case document(HanlinRichMediaStore.LinkMetadata)
}
private enum RetiredMediaFailure: Error { case timeout, missingOperation, invalidFixture, injected }

private func retiredMediaSource(_ path: String) throws -> URL {
    try #require(URL(string: "https://media.example.com/\(path)"))
}

private func retiredMediaWaitUntil(_ predicate: @escaping @Sendable () async -> Bool) async throws {
    let clock = ContinuousClock()
    let deadline = clock.now.advanced(by: .seconds(3))
    while !(await predicate()) {
        guard clock.now < deadline else { throw RetiredMediaFailure.timeout }
        try await Task.sleep(for: .milliseconds(5))
    }
}

private func retiredMediaExpectCancellation(_ result: Result<RetiredMediaOutput, any Error>) {
    switch result {
    case .failure(is CancellationError): break
    case .failure(let error): Issue.record("Expected original cancellation, got \(error)")
    case .success: Issue.record("Cancelled original work published a result")
    }
}

private func retiredMediaExpectOutput(_ value: RetiredMediaOutput, source: URL) throws {
    switch value {
    case .image(let file):
        #expect(try Data(contentsOf: file.url) == RetiredMediaTransport.imageOutput(source))
        #expect(file.bytes == RetiredMediaTransport.imageOutput(source).count)
    case .document(let metadata):
        #expect(metadata.source == source)
        #expect(metadata.title == "Original \(source.lastPathComponent)")
        #expect(metadata.summary == "Original parser after controlled suspension")
    }
}

private func retiredMediaExpectSameOutput(_ first: RetiredMediaOutput, _ second: RetiredMediaOutput) {
    switch (first, second) {
    case (.image(let a), .image(let b)): #expect(a.url == b.url)
    case (.document(let a), .document(let b)):
        #expect(a.source == b.source)
        #expect(a.title == b.title)
        #expect(a.created == b.created)
    default: Issue.record("Coalesced consumers received different original payload kinds")
    }
}

private struct RetiredMediaFixture: Sendable {
    let directory = FileManager.default.temporaryDirectory
        .appending(path: "HanlinMediaRetiredTests-\(UUID().uuidString)", directoryHint: .isDirectory)
    let transport: RetiredMediaTransport
    let pending = RetiredMediaPending()

    init(stage: RetiredMediaStage) { transport = RetiredMediaTransport(stage: stage) }

    func makeStore() -> HanlinRichMediaStore {
        HanlinRichMediaStore(cacheDirectory: directory,
            imageData: { try await transport.image($0) },
            documentData: { try await transport.document($0) },
            thumbnailData: { try await transport.thumbnail($0) },
            metadataFromData: { try await transport.parse($0, source: $1) },
            pendingConsumersDidChange: { pending.record($0, kind: $1 ? .image : .document, consumers: $2) })
    }

    func invoke(_ store: HanlinRichMediaStore, url: URL, kind: RetiredMediaKind) async throws -> RetiredMediaOutput {
        switch kind {
        case .image: return .image(try await store.image(for: url))
        case .document: return .document(try await store.metadata(for: url))
        }
    }

    func start(_ store: HanlinRichMediaStore, url: URL, kind: RetiredMediaKind,
               completion: RetiredMediaCompletion? = nil) -> Task<RetiredMediaOutput, any Error> {
        Task {
            defer { completion?.finish() }
            return try await invoke(store, url: url, kind: kind)
        }
    }

    func startHeld(_ store: HanlinRichMediaStore, url: URL, kind: RetiredMediaKind,
                   tasks: inout [Task<RetiredMediaOutput, any Error>]) async throws
        -> (task: Task<RetiredMediaOutput, any Error>, token: Int) {
        let previous = await transport.latestToken(url, kind: kind)
        let task = start(store, url: url, kind: kind)
        tasks.append(task)
        try await retiredMediaWaitUntil {
            guard let current = await transport.latestToken(url, kind: kind) else { return false }
            return current != previous
        }
        let token = try #require(await transport.latestToken(url, kind: kind))
        return (task, token)
    }

    func expectBusy(_ store: HanlinRichMediaStore, url: URL, kind: RetiredMediaKind,
                    tasks: inout [Task<RetiredMediaOutput, any Error>]) async throws {
        let previousFetches = await transport.fetchCount(url, kind: kind)
        let completion = RetiredMediaCompletion()
        let task = start(store, url: url, kind: kind, completion: completion)
        tasks.append(task)
        try await retiredMediaWaitUntil {
            if completion.finished { return true }
            return await transport.latestToken(url, kind: kind) != nil
        }
        #expect(completion.finished)
        #expect(await transport.fetchCount(url, kind: kind) == previousFetches)
        // A regression is still drained through the real Store before cleanup.
        if let token = await transport.latestToken(url, kind: kind), await transport.isHeld(token) {
            try await transport.release(token)
        }
        switch await task.result {
        case .failure(let error):
            guard let failure = error as? HanlinRichMediaStore.Failure, case .busy = failure else {
                Issue.record("Expected the original four-transaction busy result, got \(error)")
                return
            }
        case .success: Issue.record("A fifth undrained original transaction was admitted")
        }
    }

    func files() throws -> [URL] {
        guard FileManager.default.fileExists(atPath: directory.path) else { return [] }
        return try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
    }

    func finish(_ tasks: [Task<RetiredMediaOutput, any Error>]) async {
        for task in tasks { task.cancel() }
        await transport.releaseAll()
        for task in tasks { _ = await task.result }
        guard FileManager.default.fileExists(atPath: directory.path) else { return }
        do { try FileManager.default.removeItem(at: directory) }
        catch { Issue.record("Joined fixture directory cleanup failed: \(error)") }
    }
}

private final class RetiredMediaPending: Sendable {
    private struct Key: Hashable, Sendable { let url: URL; let kind: RetiredMediaKind }
    private let values = Mutex<[Key: Int]>([:])
    func record(_ url: URL, kind: RetiredMediaKind, consumers: Int) {
        values.withLock { $0[Key(url: url, kind: kind)] = consumers }
    }
    func latest(_ url: URL, kind: RetiredMediaKind) -> Int? {
        values.withLock { $0[Key(url: url, kind: kind)] }
    }
}

private final class RetiredMediaCompletion: Sendable {
    private let value = Mutex(false)
    var finished: Bool { value.withLock { $0 } }
    func finish() { value.withLock { $0 = true } }
}

private actor RetiredMediaCallerGate {
    private var continuation: CheckedContinuation<Void, Never>?
    private var opened = false
    var isWaiting: Bool { continuation != nil }
    func wait() async {
        guard !opened else { return }
        await withCheckedContinuation { continuation = $0 }
    }
    func open() {
        opened = true
        continuation?.resume()
        continuation = nil
    }
}

private actor RetiredMediaTransport {
    private struct Key: Hashable { let url: URL; let kind: RetiredMediaKind }
    private let stage: RetiredMediaStage
    private var fetches: [Key: Int] = [:]
    private var latest: [Key: Int] = [:]
    private var held: [Int: CheckedContinuation<Void, any Error>] = [:]
    private var issued = 0
    private var allowFuture = false
    private(set) var maximumActiveCount = 0

    init(stage: RetiredMediaStage) { self.stage = stage }
    var activeCount: Int { held.count }
    func isHeld(_ token: Int) -> Bool { held[token] != nil }
    func latestToken(_ url: URL, kind: RetiredMediaKind) -> Int? { latest[Key(url: url, kind: kind)] }
    func fetchCount(_ url: URL, kind: RetiredMediaKind) -> Int { fetches[Key(url: url, kind: kind), default: 0] }

    func image(_ url: URL) async throws -> Data {
        fetches[Key(url: url, kind: .image), default: 0] += 1
        if stage == .imageFetch { try await suspend(url, kind: .image) }
        return Data(url.absoluteString.utf8)
    }

    func thumbnail(_ data: Data) async throws -> Data {
        guard let url = URL(string: String(decoding: data, as: UTF8.self)) else {
            throw RetiredMediaFailure.invalidFixture
        }
        if stage != .imageFetch { try await suspend(url, kind: .image) }
        return Self.imageOutput(url)
    }

    func document(_ url: URL) async throws -> Data {
        fetches[Key(url: url, kind: .document), default: 0] += 1
        if stage == .documentFetch { try await suspend(url, kind: .document) }
        return Data("""
            <html><head><title>Original \(url.lastPathComponent)</title>
            <meta name="description" content="Original parser after controlled suspension">
            </head></html>
            """.utf8)
    }

    func parse(_ data: Data, source: URL) async throws -> HanlinRichMediaStore.LinkMetadata {
        if stage != .documentFetch { try await suspend(source, kind: .document) }
        return try await HanlinRichMediaStore.parseMetadata(data, source: source)
    }

    private func suspend(_ url: URL, kind: RetiredMediaKind) async throws {
        guard !allowFuture else { return }
        issued += 1
        let token = issued
        latest[Key(url: url, kind: kind)] = token
        // Deliberately uncooperative, like an already executing synchronous
        // decoder/parser. The real Store must keep this operation accounted for.
        try await withCheckedThrowingContinuation { continuation in
            held[token] = continuation
            maximumActiveCount = max(maximumActiveCount, held.count)
        }
    }

    func release(_ token: Int, failing: Bool = false) throws {
        guard let continuation = held.removeValue(forKey: token) else {
            throw RetiredMediaFailure.missingOperation
        }
        if failing { continuation.resume(throwing: RetiredMediaFailure.injected) }
        else { continuation.resume(returning: ()) }
    }

    func releaseAll() {
        allowFuture = true
        let continuations = held.values
        held.removeAll()
        for continuation in continuations { continuation.resume(returning: ()) }
    }

    nonisolated static func imageOutput(_ url: URL) -> Data { Data("original-file:\(url.absoluteString)".utf8) }
}
#endif
