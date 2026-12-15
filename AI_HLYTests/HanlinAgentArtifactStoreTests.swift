import Foundation
import CryptoKit
import Testing
import HanlinAgentActivityCore
import HanlinHostContracts
import HanlinPlatformContracts
@testable import AI_Hanlin

@MainActor
struct HanlinAgentArtifactStoreTests {
    func context(account: String = UUID().uuidString) throws -> HanlinHostCallContext {
        let identity = HanlinHostSession(conversationID: UUID(), context: .init(
            namespace: try .init(app: "artifact-tests", account: account, workspace: "temporary", space: UUID().uuidString),
            sceneID: UUID(), generation: UUID()))
        return .forAgent(session: identity, profileID: UUID(), temporary: true)
    }

    @Test func versionsAndMetadataCASUseTheOriginalIndexAcrossInstances() throws {
        let context = try self.context(), owner = try #require(context.agentWorkspace)
        let first = ToolResultStore(workspace: owner), stale = ToolResultStore(workspace: owner)
        defer { try? FileManager.default.removeItem(at: first.directory) }
        let original = try first.storeArtifact(Data("first bytes".utf8), title: "First", mimeType: "text/plain")
        let next = try stale.storeArtifact(Data("next bytes".utf8), title: "Second", mimeType: "text/plain",
            artifactID: original.id, expectedLatestVersion: 1, dependencies: [original.versionReference])
        #expect(next.id == original.id && next.version == 2 && next.referenceID != original.referenceID)
        #expect(next.dependencies == [original.versionReference])
        #expect(try first.artifacts().count == 2)
        #expect(first.fullPayload(for: original.referenceID) == "first bytes")
        #expect(stale.fullPayload(for: next.referenceID) == "next bytes")
        #expect(throws: HanlinHostError.storeConflict) {
            _ = try first.storeArtifact(Data("stale overwrite".utf8), title: "Wrong", mimeType: "text/plain",
                artifactID: original.id, expectedLatestVersion: 1)
        }
        let renamed = try stale.updateArtifact(reference: original.referenceID,
            expectedMetadataRevision: 1, title: "Renamed only")
        #expect(renamed.metadataRevision == 2 && renamed.version == 1 && renamed.sha256 == original.sha256)
        #expect(throws: HanlinHostError.storeConflict) {
            _ = try first.updateArtifact(reference: original.referenceID, expectedMetadataRevision: 1, title: "Stale")
        }
        let reopened = ToolResultStore(workspace: owner)
        #expect(try reopened.artifact(reference: original.referenceID) == renamed)
        #expect(try reopened.artifacts(includeAllVersions: false).map(\.version) == [2])
    }

    @Test func forgottenVersionsRemainMonotonicAndOptionalBudgetsNeverEvictDurableArtifacts() throws {
        let context = try self.context(), owner = try #require(context.agentWorkspace)
        let store = ToolResultStore(workspace: owner)
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let first = try store.storeArtifact(Data("first".utf8), title: "First", mimeType: "text/plain")
        let second = try store.storeArtifact(Data("second".utf8), title: "Second", mimeType: "text/plain",
            artifactID: first.id, expectedLatestVersion: 1)
        try store.removeArtifact(reference: second.referenceID, expectedMetadataRevision: 1)
        let reopened = ToolResultStore(workspace: owner)
        let retired = try reopened.artifact(reference: second.referenceID)
        let tombstone = try #require(retired)
        #expect(tombstone.removedAt != nil && tombstone.version == 2 && tombstone.sha256 == second.sha256)
        #expect(try reopened.artifacts().map(\.version) == [1])
        #expect(try reopened.artifacts(includeRemoved: true).map(\.version).sorted() == [1, 2])
        let third = try reopened.storeArtifact(Data("third".utf8), title: "Third", mimeType: "text/plain",
            artifactID: first.id, expectedLatestVersion: 2, dependencies: [second.versionReference])
        #expect(third.version == 3 && third.dependencies == [second.versionReference])

        let budgeted = ToolResultStore(workspace: owner, maxEntries: 2)
        #expect(throws: HanlinHostError.storageLimitExceeded) {
            _ = try budgeted.storeArtifact(Data("cannot displace durable".utf8), title: "Rejected", mimeType: "text/plain")
        }
        #expect(budgeted.fullPayload(for: first.referenceID) == "first")
        #expect(budgeted.fullPayload(for: third.referenceID) == "third")
        #expect(try budgeted.artifacts().count == 2)
    }

    @Test func concurrentVersionWritersDoNotOverwriteEachOther() async throws {
        let context = try self.context(), owner = try #require(context.agentWorkspace)
        let first = ToolResultStore(workspace: owner), second = ToolResultStore(workspace: owner)
        defer { try? FileManager.default.removeItem(at: first.directory) }
        let original = try first.storeArtifact(Data("base".utf8), title: "Base", mimeType: "text/plain")
        let outcomes = await withTaskGroup(of: String.self, returning: [String].self) { group in
            for store in [first, second] {
                group.addTask {
                    do {
                        _ = try store.storeArtifact(Data(UUID().uuidString.utf8), title: "Concurrent", mimeType: "text/plain",
                            artifactID: original.id, expectedLatestVersion: 1)
                        return "committed"
                    } catch HanlinHostError.storeConflict { return "conflict" }
                    catch { return "unexpected: " + error.localizedDescription }
                }
            }
            var values: [String] = []
            for await value in group { values.append(value) }
            return values
        }
        #expect(outcomes.sorted() == ["committed", "conflict"])
        #expect(try first.artifacts().map(\.version).sorted() == [1, 2])
    }

    @Test func nativeFileRegistrationVerifiesOriginalBytesWithoutPayloadCopy() async throws {
        let context = try self.context(), owner = try #require(context.agentWorkspace)
        let store = ToolResultStore(workspace: owner)
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let data = Data((0..<90_000).map { UInt8($0 % 251) })
        let path = "AppleOutputs/" + UUID().uuidString.lowercased() + "/fixture.bin"
        try await HanlinHostServicesBroker.shared.writeFile(virtualPath: path, area: .documents, data: data, context: context)
        let url = try await HanlinFileService.physicalURL(for: path, area: .documents, scope: .agent, context: context)
        let ownDirectory = url.deletingLastPathComponent()
        defer { try? FileManager.default.removeItem(at: ownDirectory) }
        let reference = NativeUIFileReference(virtualPath: path, fileName: "fixture.bin",
            mimeType: "application/octet-stream", byteCount: data.count,
            sha256: SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined(), agentWorkspace: owner)
        let registered = try await store.registerRetainedFile(reference, context: context)
        let duplicate = try await store.registerRetainedFile(reference, context: context)
        #expect(registered == duplicate)
        #expect(try store.artifacts().count == 1)
        let files = try FileManager.default.contentsOfDirectory(at: store.directory, includingPropertiesForKeys: nil)
        #expect(files.filter { $0.pathExtension == "payload" }.isEmpty)
        #expect(store.currentTotalBytes == 0)
        let chunk = try await store.readArtifact(reference: registered.referenceID, offset: 17, limit: 29, context: context)
        #expect(chunk.data == data.subdata(in: 17..<46) && chunk.nextOffset == 46 && chunk.hasMore)
        let stream = try await store.streamArtifact(reference: registered.referenceID, chunkSize: 7_000, context: context)
        var reconstructed = Data()
        for try await bytes in stream { reconstructed.append(bytes) }
        #expect(reconstructed == data)

        let wrong = try self.context()
        await #expect(throws: HanlinHostError.denied) {
            _ = try await store.readArtifact(reference: registered.referenceID, context: wrong)
        }
        try await HanlinHostServicesBroker.shared.writeFile(virtualPath: path, area: .documents,
            data: Data("changed bytes".utf8), context: context)
        await #expect(throws: HanlinHostError.resultMismatch) {
            _ = try await store.readArtifact(reference: registered.referenceID, context: context)
        }
        #expect(try store.artifact(reference: registered.referenceID) == registered)
        try store.removeArtifact(reference: registered.referenceID, expectedMetadataRevision: 1)
        #expect(try Data(contentsOf: url) == Data("changed bytes".utf8))
    }

    @Test func cleanupRequiresExplicitCacheExpiryAndKeepsMissingVersionMetadata() throws {
        let context = try self.context(), owner = try #require(context.agentWorkspace)
        let store = ToolResultStore(workspace: owner)
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let durable = try store.storeArtifact(Data("durable".utf8), title: "Keep", mimeType: "text/plain")
        let expired = try store.storeArtifact(Data("cache".utf8), title: "Expired", mimeType: "text/plain",
            retention: .init(kind: .cache, expiresAt: .distantPast))
        let manualCache = try store.storeArtifact(Data("manual cache".utf8), title: "Manual", mimeType: "text/plain",
            retention: .init(kind: .cache))
        #expect(try store.cleanUpExpiredCache() == [expired.referenceID])
        #expect(store.fullPayload(for: durable.referenceID) == "durable")
        #expect(store.fullPayload(for: manualCache.referenceID) == "manual cache")
        try FileManager.default.removeItem(at: store.directory.appending(path: durable.referenceID + ".payload"))
        let reopened = ToolResultStore(workspace: owner)
        #expect(try reopened.artifact(reference: durable.referenceID) == durable)
        #expect(reopened.fullPayload(for: durable.referenceID) == nil)
    }

    @Test func cleanupRetriesRetainedPayloadsOfExpiredCacheTombstonesAfterReopen() throws {
        let context = try self.context(), owner = try #require(context.agentWorkspace)
        let store = ToolResultStore(workspace: owner)
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let now = Date(timeIntervalSince1970: 2_000_000_000)
        let payload = Data("retained original payload".utf8)
        let expired = try store.storeArtifact(payload, title: "Expired", mimeType: "text/plain",
            retention: .init(kind: .cache, expiresAt: now.addingTimeInterval(-1)))
        let future = try store.storeArtifact(payload, title: "Future", mimeType: "text/plain",
            retention: .init(kind: .cache, expiresAt: now.addingTimeInterval(1)))
        let undated = try store.storeArtifact(payload, title: "Manual cache", mimeType: "text/plain",
            retention: .init(kind: .cache))
        let durable = try store.storeArtifact(payload, title: "Durable", mimeType: "text/plain")
        let interrupted = [expired, future, undated, durable]
        var tombstoneBytes: [String: Data] = [:]
        for artifact in interrupted {
            try store.removeArtifact(reference: artifact.referenceID, expectedMetadataRevision: artifact.metadataRevision)
            let metadataURL = store.directory.appending(path: artifact.referenceID + ".json")
            tombstoneBytes[artifact.referenceID] = try Data(contentsOf: metadataURL)
            // Model interruption after the original tombstone was persisted but before
            // its owned payload was removed; do not add a production failure hook.
            try payload.write(to: store.directory.appending(path: artifact.referenceID + ".payload"), options: .atomic)
        }

        let reopened = ToolResultStore(workspace: owner)
        #expect(reopened.lastStorageError == nil)
        let retained = try reopened.artifact(reference: expired.referenceID)
        let tombstone = try #require(retained)
        #expect(tombstone.removedAt != nil)
        let expiredPayload = reopened.directory.appending(path: expired.referenceID + ".payload")
        #expect(try Data(contentsOf: expiredPayload) == payload)
        #expect(reopened.fullPayload(for: expired.referenceID) == nil)
        let newlyExpired = try reopened.storeArtifact(Data("ordinary cleanup".utf8),
            title: "Newly expired", mimeType: "text/plain",
            retention: .init(kind: .cache, expiresAt: now.addingTimeInterval(-1)))

        #expect(try reopened.cleanUpExpiredCache(at: now) == [newlyExpired.referenceID])
        #expect(!FileManager.default.fileExists(atPath: expiredPayload.path))
        #expect(!FileManager.default.fileExists(
            atPath: reopened.directory.appending(path: newlyExpired.referenceID + ".payload").path))
        for artifact in [future, undated, durable] {
            let payloadURL = reopened.directory.appending(path: artifact.referenceID + ".payload")
            #expect(try Data(contentsOf: payloadURL) == payload)
        }
        for artifact in interrupted {
            let expectedBytes = try #require(tombstoneBytes[artifact.referenceID])
            let metadataURL = reopened.directory.appending(path: artifact.referenceID + ".json")
            #expect(try Data(contentsOf: metadataURL) == expectedBytes)
        }
        #expect(try reopened.artifact(reference: expired.referenceID) == tombstone)
        #expect(reopened.currentTotalBytes == 0)
        #expect(try reopened.cleanUpExpiredCache(at: now).isEmpty)
    }

    @Test func cleanupKeepsNonregularExpiredCachePayloads() throws {
        let context = try self.context(), owner = try #require(context.agentWorkspace)
        let store = ToolResultStore(workspace: owner)
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let now = Date(timeIntervalSince1970: 2_000_000_000)
        let data = Data("fixture marker".utf8)
        let expired = try store.storeArtifact(data, title: "Expired", mimeType: "text/plain",
            retention: .init(kind: .cache, expiresAt: now.addingTimeInterval(-1)))
        try store.removeArtifact(reference: expired.referenceID, expectedMetadataRevision: expired.metadataRevision)
        let metadataURL = store.directory.appending(path: expired.referenceID + ".json")
        let metadata = try Data(contentsOf: metadataURL)

        let invalidPayload = store.directory.appending(path: expired.referenceID + ".payload", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: invalidPayload, withIntermediateDirectories: false)
        let marker = invalidPayload.appending(path: "untouched")
        try data.write(to: marker, options: .atomic)

        let reopened = ToolResultStore(workspace: owner)
        #expect(try reopened.cleanUpExpiredCache(at: now).isEmpty)
        #expect(FileManager.default.fileExists(atPath: marker.path))
        #expect(try Data(contentsOf: metadataURL) == metadata)
    }

    @Test func copiedForeignIndexRecordIsRejectedBeforeReadingPayload() throws {
        let firstContext = try self.context(), secondContext = try self.context()
        let firstOwner = try #require(firstContext.agentWorkspace), secondOwner = try #require(secondContext.agentWorkspace)
        let a = ToolResultStore(workspace: firstOwner), b = ToolResultStore(workspace: secondOwner)
        defer {
            try? FileManager.default.removeItem(at: a.directory)
            try? FileManager.default.removeItem(at: b.directory)
        }
        let artifact = try a.storeArtifact(Data("owner A".utf8), title: "Owned", mimeType: "text/plain")
        for suffix in [".json", ".payload"] {
            try FileManager.default.copyItem(at: a.directory.appending(path: artifact.referenceID + suffix),
                to: b.directory.appending(path: artifact.referenceID + suffix))
        }
        #expect(throws: HanlinHostError.invalidRecord) { _ = try b.artifacts() }
        #expect(b.fullPayload(for: artifact.referenceID) == nil)
        #expect(a.fullPayload(for: artifact.referenceID) == "owner A")
    }
}
