import AppIntents
import UniformTypeIdentifiers

import Foundation
import HanlinPlatformContracts
import HanlinScriptStore
@testable import HanlinScriptExtensions
import Testing

@Suite("Original Share Inbox MiniApp request ingress")
struct HanlinSharedMiniAppIngressTests {
    @Test(arguments: [false, true])
    func aRetainedBatchCannotSelectANewerRequest(asFile: Bool) throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let expected = try fixture.execution.request(text: "specific older request")
        let newer = try fixture.execution.request(text: "newer request must not be selected")
        let olderBatch = try fixture.commit([try payload(expected, asFile: asFile)])
        let newerBatch = try fixture.commit([try payload(newer, asFile: asFile)],
                                            createdAt: fixture.execution.now.addingTimeInterval(1))
        let result = try HanlinSharedMiniAppRequest.fromCommittedBatch(
            olderBatch, inbox: fixture.inbox, store: fixture.execution.store,
            now: fixture.execution.now)
        #expect(result?.invocationID == expected.invocationID)
        #expect(result?.invocationID != newer.invocationID)
        #expect(try fixture.inbox.batch(olderBatch.id) == olderBatch)
        #expect(try fixture.inbox.batch(newerBatch.id) == newerBatch)
        #expect(try fixture.execution.store.pendingCommands().isEmpty)
        #expect(try fixture.execution.store.receipt(for: expected.invocationID) == nil)
        #expect(try fixture.execution.store.receipt(for: newer.invocationID) == nil)
    }

    @Test(arguments: [
        #"{"name":"ordinary JSON"}"#,
        #"[1,true,null]"#,
        #"{"format":"some-other-document"}"#,
        #"{"document":{"format":"hanlin-miniapp-share"}}"#,
        #""hanlin-miniapp-share""#,
    ])
    func ordinaryJSONRemainsInTheInboxWithoutOpeningAnExecutionStore(json: String) throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let bytes = Data(json.utf8)
        let batch = try fixture.commit([.file(bytes, name: "ordinary.json")])
        let item = try #require(batch.items.first)
        let ownedURL = try fixture.inbox.ownedFile(batchID: batch.id, itemID: item.id)
        let result = try HanlinSharedMiniAppRequest.fromCommittedBatch(
            batch, inbox: fixture.inbox, store: unavailableStore(), now: fixture.execution.now)
        #expect(result == nil)
        #expect(try fixture.inbox.batch(batch.id) == batch)
        #expect(try Data(contentsOf: ownedURL) == bytes)
        #expect(try fixture.execution.store.pendingCommands().isEmpty)
    }

    @Test(arguments: [
        #"{"name":"ordinary JSON"}"#,
        #"[1,true,null]"#,
        #"{"format":"some-other-document"}"#,
        #"{"document":{"format":"hanlin-miniapp-share"}}"#,
        #""hanlin-miniapp-share""#,
    ])
    func anExplicitRequestFilenameCannotDowngradeToOrdinarySharing(json: String) throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let bytes = Data(json.utf8)
        let batch = try fixture.commit([.file(bytes, name: HanlinSharedMiniAppRequest.filename)])
        #expect(throws: HanlinSharedMiniAppRequestError.invalidRequest) {
            try HanlinSharedMiniAppRequest.fromCommittedBatch(
                batch, inbox: fixture.inbox, store: unavailableStore(), now: fixture.execution.now)
        }
        #expect(try fixture.inbox.batch(batch.id) == batch)
        let item = try #require(batch.items.first)
        let url = try fixture.inbox.ownedFile(batchID: batch.id, itemID: item.id)
        #expect(try Data(contentsOf: url) == bytes)
        #expect(try fixture.execution.store.pendingCommands().isEmpty)
    }

    @Test(arguments: [false, true])
    func malformedExplicitFilesFailBeforeExecutionStoreInitialization(invalidUTF8: Bool) throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let bytes = invalidUTF8 ? Data([0xff, 0xfe, 0x7b]) :
            Data(#"{"format":"hanlin-miniapp-share","schemaVersion":1,"#.utf8)
        let batch = try fixture.commit([.file(bytes, name: HanlinSharedMiniAppRequest.filename)])
        #expect(throws: HanlinContractError.self) {
            try HanlinSharedMiniAppRequest.fromCommittedBatch(
                batch, inbox: fixture.inbox, store: unavailableStore(), now: fixture.execution.now)
        }
        #expect(try fixture.inbox.batch(batch.id) == batch)
        let item = try #require(batch.items.first)
        let url = try fixture.inbox.ownedFile(batchID: batch.id, itemID: item.id)
        #expect(try Data(contentsOf: url) == bytes)
    }

    @Test func aMalformedLiteralMarkerInTextCannotBecomeOrdinarySharing() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let text = " { \"format\" \n : \t \"hanlin-miniapp-share\","
        let batch = try fixture.commit([.text(text)])
        #expect(throws: HanlinContractError.self) {
            try HanlinSharedMiniAppRequest.fromCommittedBatch(
                batch, inbox: fixture.inbox, store: unavailableStore(), now: fixture.execution.now)
        }
        #expect(try fixture.inbox.batch(batch.id) == batch)
    }

    @Test(arguments: [false, true])
    func twoMarkedRequestsAreAmbiguousEvenWhenTheUUIDMatches(repeatSameRequest: Bool) throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let first = try fixture.execution.request(text: "first")
        let second: HanlinSharedMiniAppRequest
        if repeatSameRequest { second = first }
        else { second = try fixture.execution.request(text: "second") }
        let batch = try fixture.commit([try payload(first, asFile: false),
                                        try payload(second, asFile: true)])
        #expect(throws: HanlinSharedMiniAppRequestError.multipleRequests) {
            try HanlinSharedMiniAppRequest.fromCommittedBatch(
                batch, inbox: fixture.inbox, store: unavailableStore(), now: fixture.execution.now)
        }
        #expect(try fixture.inbox.batch(batch.id) == batch)
        #expect(try fixture.execution.store.pendingCommands().isEmpty)
    }

    @Test(arguments: [false, true])
    func anOversizedDeclaredRequestIsRejectedBeforeOpeningTheStore(asFile: Bool) throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let request = try fixture.execution.request(text: String(repeating: "x", count: 300))
        let bytes = try request.encoded()
        let batch = try fixture.commit([try payload(request, asFile: asFile)])
        let maximum = bytes.count - 1
        do {
            _ = try HanlinSharedMiniAppRequest.fromCommittedBatch(
                batch, inbox: fixture.inbox, store: unavailableStore(),
                now: fixture.execution.now, limits: .init(maximumPayloadBytes: maximum))
            Issue.record("An oversized request was admitted.")
        } catch HanlinContractError.sizeLimitExceeded(_, let measured, let actualMaximum, _) {
            #expect(measured == bytes.count && actualMaximum == maximum)
        }
        #expect(try fixture.inbox.batch(batch.id) == batch)
        #expect(try fixture.execution.store.pendingCommands().isEmpty)
    }

    @Test func aLargeOrdinaryAttachmentIsPreservedWithoutReadingItAsARequest() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let bytes = Data(repeating: 0x41, count: 8_192)
        let batch = try fixture.commit([.file(bytes, name: "user-document.bin")])
        let result = try HanlinSharedMiniAppRequest.fromCommittedBatch(
            batch, inbox: fixture.inbox, store: unavailableStore(),
            now: fixture.execution.now, limits: .init(maximumPayloadBytes: 128))
        #expect(result == nil)
        #expect(try fixture.inbox.batch(batch.id) == batch)
        let item = try #require(batch.items.first)
        let url = try fixture.inbox.ownedFile(batchID: batch.id, itemID: item.id)
        #expect(try Data(contentsOf: url) == bytes)
    }

    @Test func aModifiedOwnedFileFailsTheOriginalInboxIntegrityCheck() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let request = try fixture.execution.request()
        let batch = try fixture.commit([try payload(request, asFile: true)])
        let item = try #require(batch.items.first)
        let url = try fixture.inbox.ownedFile(batchID: batch.id, itemID: item.id)
        let original = try Data(contentsOf: url)
        var modified = original
        modified[modified.startIndex] ^= 1
        try modified.write(to: url)
        #expect(throws: HanlinShareInboxError.integrityMismatch) {
            try HanlinSharedMiniAppRequest.fromCommittedBatch(
                batch, inbox: fixture.inbox, store: unavailableStore(), now: fixture.execution.now)
        }
        #expect(try fixture.inbox.batch(batch.id) == batch)
        #expect(try fixture.execution.store.receipt(for: request.invocationID) == nil)
    }

    @Test func aSuppliedSnapshotCannotSubstituteAnotherBatchsItems() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let ordinary = try fixture.commit([.text("retained original user text")])
        let request = try fixture.execution.request()
        let requestBatch = try fixture.commit([try payload(request, asFile: false)])
        var object = try #require(try JSONSerialization.jsonObject(
            with: JSONEncoder().encode(ordinary)) as? [String: Any])
        let foreign = try #require(try JSONSerialization.jsonObject(
            with: JSONEncoder().encode(requestBatch)) as? [String: Any])
        object["items"] = foreign["items"]
        let forged = try JSONDecoder().decode(HanlinShareBatch.self,
            from: JSONSerialization.data(withJSONObject: object))
        #expect(throws: HanlinShareInboxError.invalidBatch) {
            try HanlinSharedMiniAppRequest.fromCommittedBatch(
                forged, inbox: fixture.inbox, store: unavailableStore(), now: fixture.execution.now)
        }
        #expect(try fixture.inbox.batch(ordinary.id) == ordinary)
        #expect(try fixture.inbox.batch(requestBatch.id) == requestBatch)
    }

    @Test func aURLItemIsNeverFetchedOrReinterpretedAsInlineRequestData() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let request = try fixture.execution.request()
        let text = String(decoding: try request.encoded(), as: UTF8.self)
        let batch = try fixture.commit([.url(text)])
        let result = try HanlinSharedMiniAppRequest.fromCommittedBatch(
            batch, inbox: fixture.inbox, store: unavailableStore(), now: fixture.execution.now)
        #expect(result == nil)
        #expect(try fixture.inbox.batch(batch.id) == batch)
    }

    @Test func ordinaryAttachmentsAlongsideOneRequestAreRetained() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let request = try fixture.execution.request(text: "specific request", parameters: .integer(73))
        let attachment = Data([0, 255, 1, 128])
        let batch = try fixture.commit([
            .text("original user text"),
            .file(attachment, name: "original.bin"),
            try payload(request, asFile: true),
        ])
        let result = try HanlinSharedMiniAppRequest.fromCommittedBatch(
            batch, inbox: fixture.inbox, store: fixture.execution.store, now: fixture.execution.now)
        #expect(result?.invocationID == request.invocationID)
        #expect(try fixture.inbox.batch(batch.id) == batch)
        let item = try #require(batch.items.first(where: { $0.name == "original.bin" }))
        let url = try fixture.inbox.ownedFile(batchID: batch.id, itemID: item.id)
        #expect(try Data(contentsOf: url) == attachment)
        #expect(try fixture.execution.store.pendingCommands().isEmpty)
    }

    @Test(arguments: [false, true])
    func aValidRequestCannotHideAMalformedMarkedCompanion(malformedFirst: Bool) throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let request = try fixture.execution.request()
        let good = try payload(request, asFile: true)
        let bad = Payload.file(Data(#"{"format":"hanlin-miniapp-share","#.utf8),
                               name: HanlinSharedMiniAppRequest.filename)
        let batch = try fixture.commit(malformedFirst ? [bad, good] : [good, bad])
        #expect(throws: HanlinContractError.self) {
            try HanlinSharedMiniAppRequest.fromCommittedBatch(
                batch, inbox: fixture.inbox, store: unavailableStore(), now: fixture.execution.now)
        }
        #expect(try fixture.execution.store.receipt(for: request.invocationID) == nil)
        #expect(try fixture.inbox.batch(batch.id) == batch)
    }

    private enum StoreUnavailable: Error { case expected }
    private func unavailableStore() throws -> HanlinScriptExtensionStore {
        throw StoreUnavailable.expected
    }

    private func payload(_ request: HanlinSharedMiniAppRequest, asFile: Bool) throws -> Payload {
        let bytes = try request.encoded()
        return asFile ? .file(bytes, name: HanlinSharedMiniAppRequest.filename) :
            .text(String(decoding: bytes, as: UTF8.self))
    }

    private enum Payload {
        case text(String)
        case url(String)
        case file(Data, name: String)
    }

    private struct Fixture {
        let execution: HanlinSharedMiniAppRequestTests.Fixture
        let inbox: HanlinShareInboxStore

        init() throws {
            execution = try .init()
            let container = execution.root.appending(path: "retained-share-container",
                                                     directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: container, withIntermediateDirectories: true)
            inbox = try .init(container: container)
        }

        func commit(_ payloads: [Payload], createdAt: Date? = nil) throws -> HanlinShareBatch {
            let id = try inbox.begin()
            var items: [HanlinShareItem] = []
            for (ordinal, payload) in payloads.enumerated() {
                switch payload {
                case .text(let value):
                    items.append(.text(value, ordinal: ordinal, typeIdentifier: "public.utf8-plain-text"))
                case .url(let value):
                    items.append(.text(value, ordinal: ordinal, typeIdentifier: "public.url", isURL: true))
                case .file(let bytes, let name):
                    let provider = execution.root.appending(path: "provider-" + UUID().uuidString)
                    try bytes.write(to: provider)
                    defer { try? FileManager.default.removeItem(at: provider) }
                    items.append(try inbox.copyFile(provider, batchID: id, ordinal: ordinal,
                                                   typeIdentifier: "public.json", suggestedName: name))
                }
            }
            return try inbox.commit(id, items: items, createdAt: createdAt ?? execution.now)
        }

        func remove() { execution.remove() }
    }
}

extension HanlinSharedMiniAppIngressTests {
    @MainActor
    @Test(.timeLimit(.minutes(1)), arguments: [false, true])
    func preparedProvidersKeepTheCommittedRequestAndExactResultIdentity(asFileURL: Bool) async throws {
        let fixture = try HanlinSharedMiniAppRequestTests.Fixture(now: .now)
        defer { fixture.remove() }
        let container = fixture.root.appending(path: "provider-inbox", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: container, withIntermediateDirectories: true)
        let inbox = try HanlinShareInboxStore(container: container)
        let selected = try fixture.request(text: "selected שלום\né e\u{0301}",
                                          parameters: .integer(41))
        let newer = try fixture.request(text: "newer request must not replace the selected invocation",
                                       parameters: .integer(99))
        var batches: [HanlinShareBatch] = []
        var sources: [URL] = []
        for request in [selected, newer] {
            let expected = try request.encoded()
            // Retain the genuine original artifact after its IntentFile leaves scope.
            let source = try autoreleasepool {
                let file = try HanlinSharedMiniAppRequestFile.make(
                    request, store: fixture.store, now: fixture.now)
                #expect(file.filename == HanlinSharedMiniAppRequest.filename)
                #expect(file.type == .json && !file.removedOnCompletion)
                return try #require(file.fileURL)
            }
            sources.append(source)
            let provider: NSItemProvider
            if asFileURL {
                provider = NSItemProvider(object: source as NSURL)
            } else {
                provider = NSItemProvider()
                provider.registerFileRepresentation(
                    forTypeIdentifier: UTType.json.identifier, visibility: .all
                ) { completion in
                    completion(source, false, nil)
                    return nil
                }
                #expect(provider.registeredTypeIdentifiers == [UTType.json.identifier])
            }
            provider.suggestedName = HanlinSharedMiniAppRequest.filename
            let input = NSExtensionItem()
            input.attachments = [provider]
            let batchID = try inbox.begin()
            let items = try await HanlinShareItemLoader.load(
                [input], store: inbox, batchID: batchID)
            #expect(items.count == 1, "One provider must remain one request.")
            let item = try #require(items.first)
            #expect(item.content == .file && item.failure == nil)
            #expect(item.typeIdentifier == (asFileURL ? UTType.fileURL.identifier : UTType.json.identifier))
            #expect(item.name == HanlinSharedMiniAppRequest.filename)
            #expect(item.ordinal == 0 && item.bytes == Int64(expected.count))
            let batch = try inbox.commit(batchID, items: items, createdAt: fixture.now)
            let owned = try inbox.ownedFile(batchID: batch.id, itemID: item.id)
            #expect(owned != source)
            #expect(try Data(contentsOf: owned) == expected)
            #expect(try Data(contentsOf: source) == expected)
            #expect(try fixture.store.receipt(for: request.invocationID) == nil)
            batches.append(batch)
        }
        #expect(sources[0] != sources[1])
        #expect(try fixture.store.pendingCommands().isEmpty)

        // Reopen both original stores, then select the older retained batch.
        let reopenedInbox = try HanlinShareInboxStore(container: container)
        let reopenedStore = HanlinScriptExtensionStore(root: fixture.root)
        let admitted = try #require(try HanlinSharedMiniAppRequest.fromCommittedBatch(
            batches[0], inbox: reopenedInbox, store: reopenedStore))
        let admittedNewer = try #require(try HanlinSharedMiniAppRequest.fromCommittedBatch(
            batches[1], inbox: reopenedInbox, store: reopenedStore))
        #expect(admitted.invocationID == selected.invocationID)
        #expect(admittedNewer.invocationID == newer.invocationID)
        #expect(admitted.invocationID != admittedNewer.invocationID)
        #expect(try admitted.encoded() == selected.encoded())
        #expect(try admittedNewer.encoded() == newer.encoded())
        #expect(try reopenedStore.pendingCommands().isEmpty)
        #expect(try reopenedStore.receipt(for: selected.invocationID) == nil)
        #expect(try reopenedStore.receipt(for: newer.invocationID) == nil)

        let selectedValue: HanlinValue = .object(["count": .integer(2), "source": .string("selected")])
        let newerValue: HanlinValue = .object(["count": .integer(99), "source": .string("newer")])
        let executor = HanlinInvocationExecutor(store: reopenedStore)
        var receipts: [UUID: HanlinInvocationReceipt] = [:]
        // Explicit fixture handlers exercise the original executor and receipt path.
        // This does not render a MiniApp or acknowledge its native input.
        for (request, value) in [(admitted, selectedValue), (admittedNewer, newerValue)] {
            let receipt = try #require(try await executor.execute(request.command) { command in
                #expect(command.id == request.invocationID)
                #expect(command.invocation.parameters == request.command.invocation.parameters)
                return value
            })
            #expect(receipt.invocationID == request.invocationID)
            #expect(receipt.status == .succeeded && receipt.attempt == 1)
            #expect(receipt.value == value)
            receipts[request.invocationID] = receipt
        }

        // The newer invocation completed last; the Get reader must still use its
        // supplied UUID. Configured-host AppIntent.perform routing is a separate gate.
        let cold = HanlinScriptExtensionStore(root: fixture.root)
        for (request, value) in [(selected, selectedValue), (newer, newerValue)] {
            let intent = HanlinGetInvocationResultIntent(invocationID: request.invocationID)
            let id = try HanlinInvocationResultFile.invocationID(from: intent.invocationID)
            #expect(id == request.invocationID)
            let result = try HanlinInvocationResultFile.read(id, from: cold)
            #expect(result.filename == "MiniApp Result.json" && result.type == .json)
            #expect(try HanlinShortcutValueCodec.decode(
                String(decoding: result.data, as: UTF8.self), as: .json) == value)
            #expect(try cold.receipt(for: id) == receipts[id])
        }
        #expect(throws: HanlinGetInvocationResultError.missing) {
            try HanlinInvocationResultFile.read(UUID(), from: cold)
        }
        let repeated = try await executor.execute(admitted.command) { _ in
            Issue.record("Repeated provider delivery must not execute a completed invocation again.")
            return .string("MUST_NOT_RUN")
        }
        #expect(repeated == receipts[selected.invocationID])
        #expect(try cold.receipt(for: newer.invocationID) == receipts[newer.invocationID])
        #expect(try cold.pendingCommands().isEmpty)
        for (index, request) in [selected, newer].enumerated() {
            let batch = batches[index]
            #expect(try reopenedInbox.batch(batch.id) == batch)
            let item = try #require(batch.items.first)
            let owned = try reopenedInbox.ownedFile(batchID: batch.id, itemID: item.id)
            #expect(try Data(contentsOf: owned) == request.encoded())
            #expect(try Data(contentsOf: sources[index]) == request.encoded())
        }
    }
}
