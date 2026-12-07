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
