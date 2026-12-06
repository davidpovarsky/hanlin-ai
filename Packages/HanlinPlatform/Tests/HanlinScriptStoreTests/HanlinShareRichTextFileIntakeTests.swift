import CryptoKit
import Foundation
import HanlinScriptStore
import Testing
import UniformTypeIdentifiers

@Suite("Original rich textual file representation intake")
@MainActor
struct HanlinShareRichTextFileIntakeTests {
    @Test func rtfFileOnlyPreservesOriginalOwnedBytesAndMetadata() async throws {
        let root = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try HanlinShareInboxStore(container: root), id = try store.begin()
        let source = root.appending(path: "provider.rtf")
        let bytes = Data(#"{\rtf1\ansi A \b shared\b0 document}"#.utf8)
        try bytes.write(to: source)
        let calls = ShareRichFileCalls()
        let provider = fileProvider(source, type: .rtf, name: "original-rich.rtf", calls: calls)
        #expect(provider.registeredTypeIdentifiers == [UTType.rtf.identifier])
        #expect(!provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier))
        let item = try await HanlinShareItemLoader.load(provider, store: store, batchID: id, ordinal: 0)
        #expect(calls.value == 1)
        #expect(item.content == .file && item.typeIdentifier == UTType.rtf.identifier)
        #expect(item.name == "original-rich.rtf" && item.bytes == Int64(bytes.count))
        #expect(item.sha256 == SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined())
        #expect(item.file == item.id.uuidString.lowercased() && item.failure == nil)
        try FileManager.default.removeItem(at: source)
        #expect(try store.scan().batches.isEmpty)
        let batch = try store.commit(id, items: [item])
        let reopened = try HanlinShareInboxStore(container: root)
        #expect(try reopened.batch(id) == batch)
        #expect(try Data(contentsOf: reopened.ownedFile(batchID: id, itemID: item.id)) == bytes)
    }

    @Test func htmlFileOnlyKeepsBodyAndFileAsDistinctItems() async throws {
        let root = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try HanlinShareInboxStore(container: root), id = try store.begin()
        let html = "<html><body><strong>שלום🙂</strong></body></html>"
        let bytes = Data(html.utf8), source = root.appending(path: "provider.html")
        try bytes.write(to: source)
        let calls = ShareRichFileCalls()
        let provider = fileProvider(source, type: .html, name: "original-page.html", calls: calls)
        #expect(provider.registeredTypeIdentifiers == [UTType.html.identifier])
        #expect(!provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier))
        let input = NSExtensionItem()
        input.attributedContentText = NSAttributedString(string: html)
        input.attachments = [provider]
        let items = try await HanlinShareItemLoader.load([input], store: store, batchID: id)
        #expect(calls.value == 1)
        #expect(items.map(\.content) == [.text, .file] && items.map(\.ordinal) == [0, 1])
        #expect(items[0].text?.utf8.elementsEqual(html.utf8) == true)
        let item = items[1]
        #expect(item.typeIdentifier == UTType.html.identifier && item.name == "original-page.html")
        #expect(item.bytes == Int64(bytes.count) && item.failure == nil)
        #expect(item.sha256 == SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined())
        try FileManager.default.removeItem(at: source)
        let batch = try store.commit(id, items: items)
        let reopened = try HanlinShareInboxStore(container: root)
        #expect(try reopened.batch(id) == batch)
        #expect(try Data(contentsOf: reopened.ownedFile(batchID: id, itemID: item.id)) == bytes)
    }

    @Test func plainTextRepresentationKeepsPriorityAndOriginalBodyDeduplication() async throws {
        let root = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try HanlinShareInboxStore(container: root), id = try store.begin()
        defer { try? store.abort(id) }
        let source = root.appending(path: "alternate.rtf")
        try Data(#"{\rtf1\ansi alternate}"#.utf8).write(to: source)
        let calls = ShareRichFileCalls()
        let provider = fileProvider(source, type: .rtf, name: "alternate.rtf", calls: calls)
        provider.registerDataRepresentation(forTypeIdentifier: UTType.utf8PlainText.identifier, visibility: .all) { done in
            done(Data("original plain text".utf8), nil)
            return nil
        }
        #expect(provider.registeredTypeIdentifiers.first == UTType.rtf.identifier)
        let input = NSExtensionItem()
        input.attributedContentText = NSAttributedString(string: "original plain text")
        input.attachments = [provider]
        let items = try await HanlinShareItemLoader.load([input], store: store, batchID: id)
        #expect(items.count == 1)
        let item = try #require(items.first)
        #expect(item.content == .text && item.text == "original plain text")
        #expect(item.typeIdentifier == UTType.plainText.identifier && item.failure == nil)
        #expect(calls.value == 0)
        #expect(try stagingFiles(store, id: id).isEmpty)
    }

    @Test func urlRepresentationKeepsPriorityOverRichDocumentAndText() async throws {
        let root = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try HanlinShareInboxStore(container: root), id = try store.begin()
        defer { try? store.abort(id) }
        let url = try #require(URL(string: "https://example.org/shared/document?item=1"))
        let source = root.appending(path: "alternate.html")
        try Data("<p>alternate</p>".utf8).write(to: source)
        let provider = NSItemProvider(object: url as NSURL)
        let fileCalls = ShareRichFileCalls(), textCalls = ShareRichFileCalls()
        provider.registerFileRepresentation(forTypeIdentifier: UTType.html.identifier, visibility: .all) { done in
            fileCalls.increment()
            done(source, false, nil)
            return nil
        }
        provider.registerDataRepresentation(forTypeIdentifier: UTType.utf8PlainText.identifier, visibility: .all) { done in
            textCalls.increment()
            done(Data("alternate text".utf8), nil)
            return nil
        }
        let item = try await HanlinShareItemLoader.load(provider, store: store, batchID: id, ordinal: 0)
        #expect(item.content == .url && item.text == url.absoluteString)
        #expect(item.typeIdentifier == UTType.url.identifier && item.failure == nil)
        #expect(fileCalls.value == 0 && textCalls.value == 0)
        #expect(try stagingFiles(store, id: id).isEmpty)
    }

    @Test func failedPlainTextRepresentationDoesNotFallThroughToRichDocument() async throws {
        let root = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try HanlinShareInboxStore(container: root), id = try store.begin()
        defer { try? store.abort(id) }
        let source = root.appending(path: "alternate.rtf")
        try Data(#"{\rtf1\ansi alternate}"#.utf8).write(to: source)
        let fileCalls = ShareRichFileCalls(), textCalls = ShareRichFileCalls()
        let provider = fileProvider(source, type: .rtf, name: "alternate.rtf", calls: fileCalls)
        provider.registerDataRepresentation(forTypeIdentifier: UTType.utf8PlainText.identifier, visibility: .all) { done in
            textCalls.increment()
            done(nil, CocoaError(.fileReadUnknown))
            return nil
        }
        let item = try await HanlinShareItemLoader.load(provider, store: store, batchID: id, ordinal: 0)
        #expect(textCalls.value == 1 && fileCalls.value == 0)
        #expect(item.content == .rejected && item.failure == .providerFailed)
        #expect(item.typeIdentifier == UTType.plainText.identifier)
        #expect(try stagingFiles(store, id: id).isEmpty)
    }

    @Test func richFileProviderFailureRetainsOriginalRejection() async throws {
        let root = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try HanlinShareInboxStore(container: root), id = try store.begin()
        defer { try? store.abort(id) }
        let provider = NSItemProvider(), calls = ShareRichFileCalls()
        provider.registerFileRepresentation(forTypeIdentifier: UTType.rtf.identifier, visibility: .all) { done in
            calls.increment()
            done(nil, false, CocoaError(.fileReadUnknown))
            return nil
        }
        let item = try await HanlinShareItemLoader.load(provider, store: store, batchID: id, ordinal: 0)
        #expect(calls.value == 1)
        #expect(item.content == .rejected && item.failure == .providerFailed)
        #expect(item.typeIdentifier == UTType.rtf.identifier && item.file == nil)
        #expect(try stagingFiles(store, id: id).isEmpty)
        #expect(try store.scan().batches.isEmpty)
    }

    @Test func richFileDirectoryDoesNotCreateAnOwnedFile() async throws {
        let root = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try HanlinShareInboxStore(container: root), id = try store.begin()
        defer { try? store.abort(id) }
        let source = root.appending(path: "not-a-regular-file.rtf", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: false)
        let child = source.appending(path: "retained.txt"), bytes = Data("original directory member".utf8)
        try bytes.write(to: child)
        let calls = ShareRichFileCalls()
        let provider = fileProvider(source, type: .rtf, name: "not-a-regular-file.rtf", calls: calls)
        let item = try await HanlinShareItemLoader.load(provider, store: store, batchID: id, ordinal: 0)
        #expect(calls.value == 1)
        #expect(item.content == .rejected && item.file == nil)
        // Foundation may reject the representation before the original store
        // rejects a non-regular file; neither boundary may publish a file.
        #expect(item.failure == .providerFailed || item.failure == .copyFailed)
        #expect(item.typeIdentifier == UTType.rtf.identifier)
        #expect(try stagingFiles(store, id: id).isEmpty)
        #expect(try store.scan().batches.isEmpty)
        #expect(try Data(contentsOf: child) == bytes)
    }

    @Test func rtfdPackageStaysUnsupported() async throws {
        let root = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try HanlinShareInboxStore(container: root), id = try store.begin()
        defer { try? store.abort(id) }
        let source = root.appending(path: "document.rtfd", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: false)
        let child = source.appending(path: "TXT.rtf"), bytes = Data(#"{\rtf1\ansi retained}"#.utf8)
        try bytes.write(to: child)
        #expect(UTType.rtfd.conforms(to: .package))
        let calls = ShareRichFileCalls()
        let provider = fileProvider(source, type: .rtfd, name: "document.rtfd", calls: calls)
        let item = try await HanlinShareItemLoader.load(provider, store: store, batchID: id, ordinal: 0)
        #expect(item.content == .rejected && item.failure == .unsupportedType)
        #expect(item.typeIdentifier == UTType.rtfd.identifier && item.file == nil)
        #expect(calls.value == 0)
        #expect(try stagingFiles(store, id: id).isEmpty)
        #expect(try Data(contentsOf: child) == bytes)
    }

    @Test(.timeLimit(.minutes(1)))
    func cancellationCancelsRichFileProgressWithoutPublishing() async throws {
        let root = try fixture()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try HanlinShareInboxStore(container: root), id = try store.begin()
        defer { try? store.abort(id) }
        let progress = Progress(totalUnitCount: 1)
        let (started, signal) = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
        let (cancelled, cancelSignal) = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
        defer { signal.finish(); cancelSignal.finish() }
        progress.cancellationHandler = { cancelSignal.yield(()); cancelSignal.finish() }
        let provider = NSItemProvider()
        provider.registerFileRepresentation(forTypeIdentifier: UTType.rtf.identifier, visibility: .all) { _ in
            signal.yield(())
            signal.finish()
            return progress
        }
        let consumer = Task { @MainActor in
            try await HanlinShareItemLoader.load(provider, store: store, batchID: id, ordinal: 0)
        }
        defer { consumer.cancel() }
        for await _ in started { break }
        consumer.cancel()
        do {
            _ = try await consumer.value
            Issue.record("A cancelled rich file provider must not produce an item")
        } catch {
            #expect(error is CancellationError)
        }
        for await _ in cancelled { break }
        #expect(progress.isCancelled)
        #expect(try stagingFiles(store, id: id).isEmpty)
        #expect(try store.scan().batches.isEmpty)
        try store.abort(id)
        let staging = store.directory.appending(path: "Staging").appending(path: id.uuidString.lowercased())
        #expect(!FileManager.default.fileExists(atPath: staging.path))
    }

    private func fixture() throws -> URL {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        return root
    }

    private func fileProvider(_ source: URL, type: UTType, name: String,
                              calls: ShareRichFileCalls) -> NSItemProvider {
        let provider = NSItemProvider()
        provider.suggestedName = name
        provider.registerFileRepresentation(forTypeIdentifier: type.identifier, visibility: .all) { done in
            calls.increment()
            done(source, false, nil)
            return nil
        }
        return provider
    }

    private func stagingFiles(_ store: HanlinShareInboxStore, id: UUID) throws -> [URL] {
        try FileManager.default.contentsOfDirectory(
            at: store.directory.appending(path: "Staging").appending(path: id.uuidString.lowercased()).appending(path: "Files"),
            includingPropertiesForKeys: nil
        )
    }
}

private final class ShareRichFileCalls: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0

    var value: Int { lock.withLock { count } }

    func increment() {
        lock.withLock { count += 1 }
    }
}
