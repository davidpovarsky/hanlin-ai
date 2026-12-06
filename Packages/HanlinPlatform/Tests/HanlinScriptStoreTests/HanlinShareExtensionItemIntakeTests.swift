import CryptoKit
import Foundation
import HanlinScriptStore
import Testing
import UniformTypeIdentifiers

@Suite("Original extension item body and attachment intake")
@MainActor
struct HanlinShareExtensionItemIntakeTests {
    @Test func bodyOnlyPreservesUnicodeWhitespaceAndPublishesOriginalBatch() async throws {
        let root = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try HanlinShareInboxStore(container: root), id = try store.begin()
        let body = " \nשלום🙂 e\u{301}\t "
        let shared = input(body)
        // Preserve the exact body supplied by the native extension boundary,
        // after Foundation stores its attributed content.
        let suppliedBody = try #require(shared.attributedContentText?.string)
        #expect(suppliedBody == body)
        let items = try await HanlinShareItemLoader.load([shared], store: store, batchID: id)
        #expect(items.count == 1)
        let item = try #require(items.first)
        #expect(item.content == .text && item.typeIdentifier == UTType.plainText.identifier)
        #expect(item.text?.utf8.elementsEqual(suppliedBody.utf8) == true)
        #expect(item.ordinal == 0 && item.failure == nil)
        #expect(try store.scan().batches.isEmpty)
        let batch = try store.commit(id, items: items)
        #expect(try HanlinShareInboxStore(container: root).scan().batches == [batch])
    }

    @Test func bodiesAndAttachmentsKeepInputOrderAndRepeatedItems() async throws {
        let root = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try HanlinShareInboxStore(container: root), id = try store.begin()
        let inputs = [
            input("first body", [textProvider("first attachment")]),
            input(nil, [textProvider("attachment without body")]),
            input("first body", [textProvider("last attachment")])
        ]
        let items = try await HanlinShareItemLoader.load(inputs, store: store, batchID: id)
        #expect(items.map(\.text) == [
            "first body", "first attachment", "attachment without body", "first body", "last attachment"
        ])
        #expect(items.map(\.ordinal) == Array(0..<5))
        #expect(Set(items.map(\.id)).count == 5)
        let batch = try store.commit(id, items: items)
        #expect(try store.scan().batches == [batch])
    }

    @Test func onlyExactPlainTextBodyDuplicatesAreSuppressed() async throws {
        let root = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try HanlinShareInboxStore(container: root), id = try store.begin()
        let composed = "\u{e9}", decomposed = "e\u{301}"
        let url = try #require(URL(string: "https://example.org/share?q=1"))
        let inputs = [
            input("same שלום", [textProvider("same שלום")]),
            input(composed, [textProvider(decomposed)]),
            input(url.absoluteString, [NSItemProvider(object: url as NSURL)])
        ]
        let items = try await HanlinShareItemLoader.load(inputs, store: store, batchID: id)
        #expect(items.count == 5)
        #expect(items.map(\.ordinal) == Array(0..<5))
        #expect(items.map(\.content) == [.text, .text, .text, .text, .url])
        #expect(items[0].text == "same שלום")
        #expect(items[1].text?.utf8.elementsEqual(composed.utf8) == true)
        #expect(items[2].text?.utf8.elementsEqual(decomposed.utf8) == true)
        #expect(items[3].text == url.absoluteString && items[4].text == url.absoluteString)
        _ = try store.commit(id, items: items)
    }

    @Test func bodyInsertionPreservesOwnedFileIdentityAndMetadata() async throws {
        let root = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try HanlinShareInboxStore(container: root), id = try store.begin()
        let source = root.appending(path: "provider.pdf")
        let bytes = Data("%PDF shared body שלום🙂".utf8)
        try bytes.write(to: source)
        let provider = fileProvider(source, name: "original.pdf")
        let items = try await HanlinShareItemLoader.load([
            input("first body", [provider, textProvider("after file")]),
            input("last body")
        ], store: store, batchID: id)
        try FileManager.default.removeItem(at: source)
        #expect(items.map(\.ordinal) == Array(0..<4))
        #expect(items.map(\.content) == [.text, .file, .text, .text])
        let file = items[1]
        #expect(file.file == file.id.uuidString.lowercased())
        #expect(file.name == "original.pdf" && file.bytes == Int64(bytes.count))
        #expect(file.sha256 == SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined())
        #expect(file.failure == nil && file.typeIdentifier == UTType.pdf.identifier)
        #expect(try store.scan().batches.isEmpty)
        let batch = try store.commit(id, items: items)
        let reopened = try HanlinShareInboxStore(container: root)
        #expect(try reopened.batch(id) == batch)
        #expect(try Data(contentsOf: reopened.ownedFile(batchID: id, itemID: file.id)) == bytes)
    }

    @Test func providerErrorsRemainVisibleBesideTheBodyAndFollowingItems() async throws {
        let root = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try HanlinShareInboxStore(container: root), id = try store.begin()
        let failed = NSItemProvider()
        failed.registerFileRepresentation(forTypeIdentifier: UTType.pdf.identifier, visibility: .all) { done in
            done(nil, false, CocoaError(.fileReadUnknown))
            return nil
        }
        let items = try await HanlinShareItemLoader.load([
            input("body survives", [failed, NSItemProvider()]),
            input("following")
        ], store: store, batchID: id)
        #expect(items.map(\.ordinal) == Array(0..<4))
        #expect(items.map(\.content) == [.text, .rejected, .rejected, .text])
        #expect(items[0].text == "body survives" && items[3].text == "following")
        #expect(items[1].failure == .providerFailed && items[2].failure == .unsupportedType)
        #expect(items[1].typeIdentifier == UTType.pdf.identifier)
        let batch = try store.commit(id, items: items)
        #expect(try store.scan().batches == [batch])
    }

    @Test func emptyExtensionItemsDoNotFabricateAnImport() async throws {
        let root = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try HanlinShareInboxStore(container: root), id = try store.begin()
        defer { try? store.abort(id) }
        let items = try await HanlinShareItemLoader.load([input(nil), input("")], store: store, batchID: id)
        #expect(items.isEmpty)
        #expect(throws: HanlinShareInboxError.invalidBatch) { _ = try store.commit(id, items: items) }
        #expect(try store.scan().batches.isEmpty)
    }

    @Test(.timeLimit(.minutes(1)))
    func allBodiesAndProviderMembershipAreSnapshottedBeforeTheFirstAwait() async throws {
        let root = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try HanlinShareInboxStore(container: root), id = try store.begin()
        let pending = ShareIntakeDataCompletion()
        let (started, signal) = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
        defer { signal.finish() }
        let provider = NSItemProvider()
        provider.registerDataRepresentation(forTypeIdentifier: UTType.utf8PlainText.identifier, visibility: .all) { done in
            pending.install(done)
            signal.yield(())
            signal.finish()
            return nil
        }
        let first = input("original first body", [provider])
        let second = input("original second body", [textProvider("original second attachment")])
        let consumer = Task { @MainActor in
            try await HanlinShareItemLoader.load([first, second], store: store, batchID: id)
        }
        defer { consumer.cancel() }
        for await _ in started { break }
        first.attributedContentText = NSAttributedString(string: "replaced first")
        first.attachments = [textProvider("replacement attachment")]
        second.attributedContentText = NSAttributedString(string: "replaced second")
        second.attachments = []
        #expect(pending.complete(Data("original first attachment".utf8)))
        let items = try await consumer.value
        #expect(items.map(\.text) == [
            "original first body", "original first attachment",
            "original second body", "original second attachment"
        ])
        #expect(items.map(\.ordinal) == Array(0..<4))
        _ = try store.commit(id, items: items)
    }

    @Test(.timeLimit(.minutes(1)))
    func cancellationAfterAnOwnedFileDoesNotPublishAPartialBatch() async throws {
        let root = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try HanlinShareInboxStore(container: root), id = try store.begin()
        defer { try? store.abort(id) }
        let source = root.appending(path: "first.pdf")
        try Data("%PDF already copied".utf8).write(to: source)
        let progress = Progress(totalUnitCount: 1)
        let (started, signal) = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
        let (cancelled, cancelSignal) = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
        defer { signal.finish(); cancelSignal.finish() }
        progress.cancellationHandler = { cancelSignal.yield(()); cancelSignal.finish() }
        let pending = NSItemProvider()
        pending.registerDataRepresentation(forTypeIdentifier: UTType.utf8PlainText.identifier, visibility: .all) { _ in
            signal.yield(())
            signal.finish()
            return progress
        }
        let inputs = [input("body", [fileProvider(source, name: "first.pdf"), pending])]
        let consumer = Task { @MainActor in
            try await HanlinShareItemLoader.load(inputs, store: store, batchID: id)
        }
        defer { consumer.cancel() }
        for await _ in started { break }
        let staging = store.directory.appending(path: "Staging").appending(path: id.uuidString.lowercased())
        #expect(try FileManager.default.contentsOfDirectory(
            at: staging.appending(path: "Files"), includingPropertiesForKeys: nil
        ).count == 1)
        consumer.cancel()
        do {
            _ = try await consumer.value
            Issue.record("A cancelled mixed batch must not return partial items")
        } catch {
            #expect(error is CancellationError)
        }
        for await _ in cancelled { break }
        #expect(progress.isCancelled)
        #expect(try store.scan().batches.isEmpty)
        try store.abort(id)
        #expect(!FileManager.default.fileExists(atPath: staging.path))
        #expect(FileManager.default.fileExists(atPath: source.path))
    }

    private func fixture() throws -> URL {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        return root
    }

    private func input(_ body: String?, _ attachments: [NSItemProvider] = []) -> NSExtensionItem {
        let item = NSExtensionItem()
        item.attributedContentText = body.map { NSAttributedString(string: $0) }
        item.attachments = attachments
        return item
    }

    private func textProvider(_ text: String) -> NSItemProvider {
        NSItemProvider(object: text as NSString)
    }

    private func fileProvider(_ source: URL, name: String) -> NSItemProvider {
        let provider = NSItemProvider()
        provider.suggestedName = name
        provider.registerFileRepresentation(forTypeIdentifier: UTType.pdf.identifier, visibility: .all) { done in
            done(source, false, nil)
            return nil
        }
        return provider
    }
}

/// Synchronizes the completion of a real registered provider, without replacing
/// its loading, decoding, cancellation or file-ownership implementation.
private final class ShareIntakeDataCompletion: @unchecked Sendable {
    private let lock = NSLock()
    private var completion: ((Data?, Error?) -> Void)?

    func install(_ completion: @escaping (Data?, Error?) -> Void) {
        lock.withLock { self.completion = completion }
    }

    func complete(_ data: Data) -> Bool {
        let owned = lock.withLock {
            defer { completion = nil }
            return completion
        }
        guard let owned else { return false }
        owned(data, nil)
        return true
    }
}
