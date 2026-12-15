#if canImport(UIKit)
import Foundation
import HanlinScriptExtensions
import HanlinScriptStore
import Testing
import UniformTypeIdentifiers

@MainActor
@Suite("Original Share provider file URL request names", .serialized)
struct HanlinMiniAppShareProviderTests {
    @Test(arguments: [false, true])
    func fileURLProviderPreservesItsSuggestedNameBeforeRequestClassification(declaredRequest: Bool) async throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let name = declaredRequest ? HanlinSharedMiniAppRequest.filename : "המסמך המקורי.json"
        let provider = NSItemProvider(object: fixture.providerURL as NSURL)
        provider.suggestedName = name
        let input = NSExtensionItem()
        input.attachments = [provider]
        let staging = try fixture.inbox.begin()
        let loaded = try await HanlinShareItemLoader.load(
            [input], store: fixture.inbox, batchID: staging)
        #expect(loaded.count == 1, "One provider must not become two MiniApp requests.")
        let item = try #require(loaded.first)
        #expect(item.content == .file && item.typeIdentifier == UTType.fileURL.identifier)
        #expect(item.name == name, "The provider's request declaration must survive its temporary file URL.")
        let batch = try fixture.inbox.commit(staging, items: loaded)
        let owned = try fixture.inbox.ownedFile(batchID: batch.id, itemID: item.id)
        #expect(try Data(contentsOf: owned) == fixture.bytes)
        #expect(owned != fixture.providerURL)

        if declaredRequest {
            #expect(throws: HanlinSharedMiniAppRequestError.invalidRequest) {
                try HanlinSharedMiniAppRequest.fromCommittedBatch(
                    batch, inbox: fixture.inbox, store: unavailableStore())
            }
        } else {
            let request = try HanlinSharedMiniAppRequest.fromCommittedBatch(
                batch, inbox: fixture.inbox, store: unavailableStore())
            #expect(request == nil)
        }
        #expect(try fixture.inbox.batch(batch.id) == batch)
        #expect(try Data(contentsOf: owned) == fixture.bytes)
        #expect(try Data(contentsOf: fixture.providerURL) == fixture.bytes)
    }

    @Test func fileURLWithoutSuggestedNameKeepsTheOriginalFilenameFallback() async throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let provider = NSItemProvider(object: fixture.providerURL as NSURL)
        provider.suggestedName = nil
        let staging = try fixture.inbox.begin()
        let item = try await HanlinShareItemLoader.load(
            provider, store: fixture.inbox, batchID: staging, ordinal: 0)
        #expect(item.content == .file)
        #expect(item.name == fixture.providerURL.lastPathComponent)
        let batch = try fixture.inbox.commit(staging, items: [item])
        let owned = try fixture.inbox.ownedFile(batchID: batch.id, itemID: item.id)
        #expect(try Data(contentsOf: owned) == fixture.bytes)
        #expect(try fixture.inbox.batch(batch.id) == batch)
    }

    private enum StoreUnavailable: Error { case expected }
    private func unavailableStore() throws -> HanlinScriptExtensionStore {
        throw StoreUnavailable.expected
    }

    private struct Fixture {
        let root: URL
        let inbox: HanlinShareInboxStore
        let providerURL: URL
        let bytes = Data(#"{"content":"user data without a MiniApp format marker"}"#.utf8)

        init() throws {
            root = FileManager.default.temporaryDirectory
                .appending(path: "hanlin-share-provider-" + UUID().uuidString)
                .resolvingSymlinksInPath()
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            inbox = try .init(container: root)
            // The provider's temporary storage name intentionally differs from
            // the original file's user-facing and request-declaring name.
            providerURL = root.appending(path: "temporary-provider-" + UUID().uuidString)
            try bytes.write(to: providerURL)
        }

        func remove() { try? FileManager.default.removeItem(at: root) }
    }
}
#endif
