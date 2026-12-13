import AppIntents
import Foundation
import HanlinPlatformContracts
import HanlinScriptStore
@testable import HanlinScriptExtensions
import Testing
import UniformTypeIdentifiers

@Suite("Original store-backed MiniApp Share request files")
struct HanlinSharedMiniAppRequestFileTests {
    private typealias Fixture = HanlinSharedMiniAppRequestTests.Fixture

    @Test func theOriginalFileSurvivesItsIntentFileAndReopensWithTheSameWire() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let request = try fixture.request(text: "שלום\né e\u{0301}",
            parameters: .object(["exact": .integer(9_007_199_254_740_993), "flag": .bool(false)]))
        let expected = try request.encoded()
        let url = try autoreleasepool {
            let file = try HanlinSharedMiniAppRequestFile.make(
                request, store: fixture.store, now: fixture.now)
            #expect(file.filename == HanlinSharedMiniAppRequest.filename)
            #expect(file.type == .json)
            #expect(!file.removedOnCompletion)
            return try #require(file.fileURL)
        }

        // Observe actual original-store bytes after the IntentFile has left scope.
        let reopened = HanlinScriptExtensionStore(root: fixture.root)
        let bytes = try Data(contentsOf: url)
        #expect(bytes == expected)
        let decoded = try HanlinSharedMiniAppRequest.decode(bytes, store: reopened, now: fixture.now)
        #expect(decoded.invocationID == request.invocationID)
        #expect(try decoded.encoded() == expected)
        let originalURLs = try reopened.materializeResources(
            [HanlinSharedMiniAppRequest.filename: expected], identity: fixture.identity)
        #expect(originalURLs[HanlinSharedMiniAppRequest.filename] == url)
        #expect(try reopened.pendingCommands().isEmpty)
        #expect(try reopened.receipt(for: request.invocationID) == nil)
    }

    @Test func anAlreadyCancelledCallerDoesNotMaterializeOrQueueARequest() async throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let request = try fixture.request(text: "must not persist a cancelled request")
        let store = fixture.store
        let now = fixture.now
        let before = try files(in: fixture.root)
        let previousBytes = try before.map { ($0, try Data(contentsOf: URL(filePath: $0))) }

        await #expect(throws: CancellationError.self) {
            try await withThrowingTaskGroup(of: Void.self) { group in
                group.cancelAll()
                group.addTask {
                    #expect(Task.isCancelled)
                    _ = try HanlinSharedMiniAppRequestFile.make(request, store: store, now: now)
                }
                try await group.waitForAll()
            }
        }

        #expect(try files(in: fixture.root) == before)
        for (path, bytes) in previousBytes {
            #expect(try Data(contentsOf: URL(filePath: path)) == bytes)
        }
        #expect(try store.pendingCommands().isEmpty)
        #expect(try store.receipt(for: request.invocationID) == nil)
    }

    @Test func concurrentInvocationsWithTheSamePublicFilenameKeepSeparateBytes() async throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let first = try fixture.request(id: #require(UUID(uuidString: "11111111-1111-4111-8111-111111111111")),
            text: "first exact input", parameters: .integer(41))
        let second = try fixture.request(id: #require(UUID(uuidString: "22222222-2222-4222-8222-222222222222")),
            text: "second exact input", parameters: .integer(42))
        let store = fixture.store
        let now = fixture.now
        let gate = PeerGate()
        let results = try await withThrowingTaskGroup(of: (UUID, URL).self) { group in
            for request in [first, second] {
                group.addTask {
                    await gate.arrive()
                    let file = try HanlinSharedMiniAppRequestFile.make(request, store: store, now: now)
                    #expect(file.filename == HanlinSharedMiniAppRequest.filename)
                    #expect(file.type == .json && !file.removedOnCompletion)
                    return (request.invocationID, try #require(file.fileURL))
                }
            }
            var values: [UUID: URL] = [:]
            for try await (id, url) in group { values[id] = url }
            return values
        }
        let firstURL = try #require(results[first.invocationID])
        let secondURL = try #require(results[second.invocationID])
        #expect(firstURL != secondURL)
        #expect(firstURL.deletingLastPathComponent() == secondURL.deletingLastPathComponent())
        for request in [first, second] {
            let url = try #require(results[request.invocationID])
            let bytes = try Data(contentsOf: url)
            #expect(bytes == (try request.encoded()))
            #expect(try HanlinSharedMiniAppRequest.decode(bytes, store: store, now: now).invocationID
                    == request.invocationID)
            #expect(try store.receipt(for: request.invocationID) == nil)
        }
        #expect(try store.pendingCommands().isEmpty)
    }

    @Test func repeatedMaterializationKeepsTheOriginalArtifactWithoutQueueAdmission() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let request = try fixture.request(text: "same request")
        let first = try HanlinSharedMiniAppRequestFile.make(request, store: fixture.store, now: fixture.now)
        let before = try files(in: fixture.root)
        let second = try HanlinSharedMiniAppRequestFile.make(request, store: fixture.store, now: fixture.now)
        #expect(try #require(first.fileURL) == #require(second.fileURL))
        #expect(try files(in: fixture.root) == before)
        #expect(try Data(contentsOf: #require(second.fileURL)) == request.encoded())
        #expect(try fixture.store.pendingCommands().isEmpty)
        #expect(try fixture.store.receipt(for: request.invocationID) == nil)
    }

    @Test func aCorruptedExistingRequestArtifactFailsWithoutBeingOverwritten() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let request = try fixture.request()
        let file = try HanlinSharedMiniAppRequestFile.make(request, store: fixture.store, now: fixture.now)
        let url = try #require(file.fileURL)
        let corrupt = Data("forged replacement outside the original store".utf8)
        try corrupt.write(to: url, options: .atomic)

        #expect(throws: HanlinScriptExtensionStoreError.integrityMismatch) {
            try HanlinSharedMiniAppRequestFile.make(request, store: fixture.store, now: fixture.now)
        }
        #expect(try Data(contentsOf: url) == corrupt)
        #expect(try fixture.store.pendingCommands().isEmpty)
        #expect(try fixture.store.receipt(for: request.invocationID) == nil)
    }

    @Test(arguments: ["generation", "disabled", "expired"])
    func unavailableRequestsDoNotMaterializeNewFiles(change: String) throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let request = try fixture.request()
        if change == "generation" { try fixture.publish(generation: 2) }
        if change == "disabled" { try fixture.publish(disabled: true) }
        let before = try files(in: fixture.root)
        switch change {
        case "generation":
            #expect(throws: HanlinSharedMiniAppRequestError.unavailable) {
                try HanlinSharedMiniAppRequestFile.make(request, store: fixture.store, now: fixture.now)
            }
        case "disabled":
            #expect(throws: HanlinNativePresentationError.unavailable) {
                try HanlinSharedMiniAppRequestFile.make(request, store: fixture.store, now: fixture.now)
            }
        case "expired":
            #expect(throws: HanlinSharedMiniAppRequestError.expired) {
                try HanlinSharedMiniAppRequestFile.make(request, store: fixture.store,
                                                        now: fixture.now.addingTimeInterval(600))
            }
        default: Issue.record("Unknown original admission rejection.")
        }
        #expect(try files(in: fixture.root) == before)
        #expect(try fixture.store.pendingCommands().isEmpty)
        #expect(try fixture.store.receipt(for: request.invocationID) == nil)
    }

    @Test func theOriginalPayloadBudgetIsAppliedBeforeMaterializing() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let request = try fixture.request(text: "bounded request")
        let bytes = try request.encoded()
        let maximum = bytes.count - 1
        let before = try files(in: fixture.root)
        do {
            _ = try HanlinSharedMiniAppRequestFile.make(request, store: fixture.store, now: fixture.now,
                                                       limits: .init(maximumPayloadBytes: maximum))
            Issue.record("The original request byte limit was bypassed.")
        } catch HanlinContractError.sizeLimitExceeded(_, let measured, let actualMaximum, _) {
            #expect(measured == bytes.count && actualMaximum == maximum)
        }
        #expect(try files(in: fixture.root) == before)
        #expect(try fixture.store.pendingCommands().isEmpty)
    }

    @Test func theOriginalRetainedInboxAcceptsTheUnchangedLegacyJSONWire() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let request = try fixture.request(text: "retained exact request", parameters: .integer(Int64.max))
        let expected = try request.encoded()
        let legacy = IntentFile(data: expected, filename: HanlinSharedMiniAppRequest.filename, type: .json)
        let file = try HanlinSharedMiniAppRequestFile.make(request, store: fixture.store, now: fixture.now)
        let source = try #require(file.fileURL)
        #expect(file.filename == legacy.filename && file.type == legacy.type)
        #expect(try Data(contentsOf: source) == legacy.data)

        let container = fixture.root.appending(path: "retained-inbox-container", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: container, withIntermediateDirectories: true)
        let inbox = try HanlinShareInboxStore(container: container)
        let id = try inbox.begin()
        let item = try inbox.copyFile(source, batchID: id, ordinal: 0,
                                     typeIdentifier: "public.json", suggestedName: file.filename)
        let batch = try inbox.commit(id, items: [item], createdAt: fixture.now)
        let admitted = try #require(try HanlinSharedMiniAppRequest.fromCommittedBatch(
            batch, inbox: inbox, store: fixture.store, now: fixture.now))
        #expect(admitted.invocationID == request.invocationID)
        #expect(try admitted.encoded() == expected)
        #expect(try Data(contentsOf: inbox.ownedFile(batchID: id, itemID: item.id)) == expected)
        #expect(try Data(contentsOf: source) == expected)
        #expect(try fixture.store.pendingCommands().isEmpty)
        #expect(try fixture.store.receipt(for: request.invocationID) == nil)
    }

    @Test func changedBytesForTheSameUUIDStillFailTheOriginalQueueIdentityCheck() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let id = UUID()
        let first = try fixture.request(id: id, text: "original text")
        let changed = try fixture.request(id: id, text: "changed text")
        let firstFile = try HanlinSharedMiniAppRequestFile.make(first, store: fixture.store, now: fixture.now)
        let changedFile = try HanlinSharedMiniAppRequestFile.make(changed, store: fixture.store, now: fixture.now)
        let firstURL = try #require(firstFile.fileURL)
        let changedURL = try #require(changedFile.fileURL)
        #expect(firstURL != changedURL)
        let original = try HanlinSharedMiniAppRequest.decode(
            Data(contentsOf: firstURL), store: fixture.store, now: fixture.now)
        let replacement = try HanlinSharedMiniAppRequest.decode(
            Data(contentsOf: changedURL), store: fixture.store, now: fixture.now)
        _ = try #require(try fixture.store.enqueueAndClaim(original.command, now: fixture.now))
        #expect(throws: HanlinInvocationQueueError.duplicateIdentity) {
            try fixture.store.enqueueAndClaim(replacement.command, now: fixture.now)
        }
        #expect(try fixture.store.command(for: id)?.invocation.parameters == original.command.invocation.parameters)
        #expect(try fixture.store.receipt(for: id)?.attempt == 1)
        #expect(try Data(contentsOf: firstURL) == first.encoded())
        #expect(try Data(contentsOf: changedURL) == changed.encoded())
    }

    private func files(in root: URL) throws -> Set<String> {
        let enumerator = try #require(FileManager.default.enumerator(
            at: root, includingPropertiesForKeys: [.isRegularFileKey]))
        var result: Set<String> = []
        for case let url as URL in enumerator {
            if try url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true {
                result.insert(url.path)
            }
        }
        return result
    }

    private actor PeerGate {
        private var first: CheckedContinuation<Void, Never>?
        func arrive() async {
            if let first {
                self.first = nil
                first.resume()
            } else {
                await withCheckedContinuation { first = $0 }
            }
        }
    }
}
