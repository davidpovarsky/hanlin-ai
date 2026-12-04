import Foundation
import CryptoKit
import HanlinHostContracts
import HanlinPlatformContracts
@testable import HanlinPersistenceAdapters
import Testing

@Suite(.serialized)
struct HanlinMigrationMetadataTests {
    private struct Fixture {
        let store: HanlinSQLiteConversationStore
        let access: HanlinSharedConversationAccess
        let namespace: HanlinConversationNamespace
    }
    private let date = Date(timeIntervalSince1970: 1_700_000_000)

    private func fixture(_ path: URL) throws -> Fixture {
        let namespace = try HanlinConversationNamespace(app: "original-metadata-fixture", account: "fixture-account",
            workspace: "fixture-workspace", space: "fixture-space")
        let context = HanlinHostContext(namespace: namespace, sceneID: UUID(), generation: UUID())
        let access = try HanlinSharedConversationAccess(verifiedContext: context, isTemporary: false, isPrivate: false)
        return .init(store: try HanlinSQLiteConversationStore(directory: path, access: access),
            access: access, namespace: namespace)
    }
    private func digest(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
    private func source(_ f: Fixture, id: UUID, records: [HanlinConversationRecord],
                        children: [HanlinConversationRecord] = []) -> HanlinSharedConversationMigration {
        .init(migrationID: "metadata/" + id.uuidString, sourceFingerprint: digest(Data("unchanged original input".utf8)),
            conversationID: id, origin: f.namespace, title: "מקור 🙂", createdAt: date, updatedAt: date,
            messages: [], executionRecords: records, historicalChildRecords: children, legacyPayload: Data([0, 254, 19]))
    }
    private func home(_ id: UUID, scene: UUID, value: String) -> HanlinAgentHomeState {
        .init(key: .init(profileID: UUID(uuidString: "10000000-0000-4000-8000-000000000001")!,
                        profileRevision: 4, conversationID: id, sceneID: scene),
              value: .object(["form": .string(value)]))
    }
    private func attempt(candidate: UUID, model: String = "primary") -> HanlinModelAttemptEvent {
        .init(sequence: 1, candidateID: candidate, selection: .primary, step: 0, acquisitionIndex: 1,
            phase: .admitted, providerKind: "fixture", modelID: model, timestamp: date)
    }

    @Test(arguments: [0, 1, 2, 3])
    func migrationRetryRejectsMetadataOnlyChanges(mode: Int) async throws {
        let path = FileManager.default.temporaryDirectory.appendingPathComponent("HanlinMigrationMetadata-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: path) }
        let f = try fixture(path), id = UUID(), childID = UUID(), run = UUID(), candidate = UUID()
        let sceneA = UUID(), sceneB = UUID(), childScene = UUID()
        let states = [home(id, scene: sceneA, value: "original"), home(id, scene: sceneB, value: "second")]
        let record = HanlinConversationRecord(namespace: f.namespace, conversationID: id, revision: 7,
            draft: "retained", modelAttempts: [run: [attempt(candidate: candidate)]], agentHomeStates: states)
        let child = HanlinConversationRecord(namespace: f.namespace, conversationID: childID, revision: 2,
            agentHomeStates: [home(childID, scene: childScene, value: "child")])
        let original = source(f, id: id, records: [record], children: [child])
        let receipt = try await f.store.migrate(original)
        let checkpoint = try #require(await f.store.migrationCheckpoint(original.migrationID))
        let changed = HanlinConversationRecord(namespace: f.namespace, conversationID: id, revision: 7,
            draft: "retained", modelAttempts: [run: [attempt(candidate: candidate, model: mode == 1 ? "changed" : "primary")]],
            agentHomeStates: mode == 0 ? [home(id, scene: sceneA, value: "changed"), states[1]] :
                mode == 2 ? Array(states.reversed()) : states)
        let changedChild = HanlinConversationRecord(namespace: f.namespace, conversationID: childID, revision: 2,
            agentHomeStates: [home(childID, scene: childScene, value: mode == 3 ? "changed child" : "child")])
        do {
            _ = try await f.store.migrate(source(f, id: id, records: [changed], children: [changedChild]))
            Issue.record("A metadata-only changed migration retry returned an earlier receipt")
        } catch { #expect(error as? HanlinHostError == .idempotencyConflict) }
        #expect(try await f.store.migrationReceipt(original.migrationID) == receipt)
        #expect(try await f.store.migrationCheckpoint(original.migrationID) == checkpoint)
        #expect(try await f.store.executionRecords(id).first { $0.conversationID == id } == record)
        #expect(try JSONDecoder().decode(HanlinSharedConversationMigration.self, from: checkpoint) == original)
    }

    @Test func migrationRetrySortsAttemptRunMapWithoutRewritingCheckpoint() async throws {
        let path = FileManager.default.temporaryDirectory.appendingPathComponent("HanlinMigrationOrdering-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: path) }
        let f = try fixture(path), id = UUID(), runs = (0..<8).map { _ in UUID() }
        var forward: [UUID: [HanlinModelAttemptEvent]] = [:], backward: [UUID: [HanlinModelAttemptEvent]] = [:]
        for run in runs { forward[run] = [attempt(candidate: UUID())] }
        for run in runs.reversed() { backward[run] = forward[run] }
        let states = [home(id, scene: UUID(), value: "unchanged")]
        let original = source(f, id: id, records: [.init(namespace: f.namespace, conversationID: id,
            revision: 0, modelAttempts: forward, agentHomeStates: states)])
        let reordered = source(f, id: id, records: [.init(namespace: f.namespace, conversationID: id,
            revision: 0, modelAttempts: backward, agentHomeStates: states)])
        let first = try await f.store.migrate(original)
        let checkpoint = try #require(await f.store.migrationCheckpoint(original.migrationID))
        #expect(try await f.store.migrationReplayDigest(original) == f.store.migrationReplayDigest(reordered))
        #expect(try await f.store.migrate(reordered) == first)
        #expect(try await f.store.migrationCheckpoint(original.migrationID) == checkpoint)
        let reopened = try HanlinSQLiteConversationStore(directory: path, access: f.access)
        #expect(try await reopened.migrate(reordered) == first)
        #expect(try await reopened.executionRecords(id).first?.modelAttempts == forward)
    }

    @Test(arguments: [1, 2])
    func legacyNilMetadataReplayDigestAndCheckpointKeepOriginalBytes(formatVersion: Int) async throws {
        let path = FileManager.default.temporaryDirectory.appendingPathComponent("HanlinMigrationLegacy-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: path) }
        let f = try fixture(path), id = UUID(), run = UUID()
        let record = HanlinConversationRecord(formatVersion: formatVersion, namespace: f.namespace,
            conversationID: id, revision: 3, draft: "legacy אבג", entries: [
                .init(runID: run, step: 0, sequence: 0, timestamp: date, payload: .text("unchanged"))])
        let original = source(f, id: id, records: [record])
        let originalBytes = try HanlinSQLiteConversationStore.encode(original)
        #expect(try await f.store.migrationReplayDigest(original) == digest(originalBytes))
        let receipt = try await f.store.migrate(original)
        #expect(receipt.contentSHA256 == digest(originalBytes))
        #expect(try await f.store.migrationCheckpoint(original.migrationID) == originalBytes)
        #expect(try await f.store.migrate(original) == receipt)
        #expect(try await f.store.executionRecords(id) == [record])
    }
}
