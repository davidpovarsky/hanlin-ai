#if canImport(Darwin)
import SQLite3
#else
import CSQLite
#endif
import Foundation
import HanlinHostContracts
import HanlinPersistenceAdapters
import Testing

extension HanlinSharedConversationStoreTests {
    private func legacySource(_ fixture: Fixture, id: UUID, title: String = "Original", migrationID: String? = nil) -> HanlinSharedConversationMigration {
        let row = message(fixture.namespace, id: id, text: "retained history")
        return .init(migrationID: migrationID ?? "source/" + id.uuidString, sourceFingerprint: fingerprint("retained"),
                     conversationID: id, origin: fixture.namespace, title: title, createdAt: row.createdAt,
                     updatedAt: row.createdAt, messages: [row], legacyPayload: Data([0, 42, 255]))
    }

    private func executionSource(_ fixture: Fixture, id: UUID, label: String) -> HanlinSharedConversationMigration {
        let row = message(fixture.namespace, text: label)
        let record = HanlinConversationRecord(namespace: fixture.namespace, conversationID: id, revision: 0,
            model: .init(provider: "original", modelID: "model"), draft: label, entries: [])
        return .init(migrationID: label, sourceFingerprint: fingerprint(label), conversationID: id,
            origin: fixture.namespace, title: label, createdAt: row.createdAt, updatedAt: row.createdAt,
            messages: [row], executionRecords: [record])
    }

    @Test func executionAdapterHidesPreparedImportsButPreservesRecovery() async throws {
        let path = directory(); defer { try? FileManager.default.removeItem(at: path) }
        let id = UUID(), owner = try fixture(path, space: id.uuidString)
        let source = executionSource(owner, id: id, label: "prepared execution")
        let permit = try await owner.store.admitLegacyWrite(for: id, origin: owner.namespace)
        let prepared = try await owner.store.prepareLegacyCutover(permit, migrationID: source.migrationID)
        let receipt = try await owner.store.withLegacyCutoverImport(prepared) { try await owner.store.migrate(source) }
        let reopened = try fixture(path, space: id.uuidString)
        let adapter = HanlinSharedExecutionConversationStore(store: reopened.store)
        #expect(try await reopened.store.executionRecords(id) == source.executionRecords)
        await expectError(.denied) { _ = try await reopened.store.loadExecutionRecord(id) }
        await expectError(.denied) { _ = try await adapter.load(id, namespace: reopened.namespace) }
        try await owner.store.finishLegacyCutover(prepared, verified: receipt)
        #expect(try await adapter.load(id, namespace: reopened.namespace) == source.executionRecords[0])
    }

    @Test(arguments: ["load", "save", "delete"])
    func executionAdapterRejectsReimportAtSameUUIDAndRevision(operation: String) async throws {
        let path = directory(); defer { try? FileManager.default.removeItem(at: path) }
        let id = UUID(), owner = try fixture(path, space: id.uuidString)
        let first = executionSource(owner, id: id, label: "original")
        let changed = executionSource(owner, id: id, label: "replacement")
        let permit = try await owner.store.admitLegacyWrite(for: id, origin: owner.namespace)
        let prepared = try await owner.store.prepareLegacyCutover(permit, migrationID: first.migrationID)
        let applied = try await owner.store.withLegacyCutoverImport(prepared) { try await owner.store.migrate(first) }
        try await owner.store.finishLegacyCutover(prepared, verified: applied)
        // A separate connection models an already admitted Session in another process.
        let receiver = try fixture(path, space: id.uuidString)
        let original = HanlinSharedExecutionConversationStore(store: receiver.store)
        let retainedCopy = original
        #expect(try await original.load(id, namespace: receiver.namespace) == first.executionRecords[0])
        let rolled = try await owner.store.rollbackLegacyCutover(prepared, replacing: 0)
        let state = try await owner.store.legacyCutover(for: id, origin: owner.namespace)
        try await owner.store.resumeLegacyWrites(after: state, rolledBack: rolled, restoredSource: first)
        let nextPermit = try await owner.store.admitLegacyWrite(for: id, origin: owner.namespace)
        let next = try await owner.store.prepareLegacyCutover(nextPermit, migrationID: changed.migrationID)
        let replacement = try await owner.store.withLegacyCutoverImport(next) { try await owner.store.migrate(changed) }
        try await owner.store.finishLegacyCutover(next, verified: replacement)
        #expect(try await receiver.store.conversation(id)?.revision == 0)
        let staleSave = HanlinConversationRecord(namespace: receiver.namespace, conversationID: id, revision: 1,
            model: .init(provider: "original", modelID: "model"), draft: "abandoned session", entries: [])
        await expectError(.storeConflict) {
            switch operation {
            case "load": _ = try await retainedCopy.load(id, namespace: receiver.namespace)
            case "save": try await retainedCopy.save(staleSave, replacing: 0)
            case "delete": try await retainedCopy.delete(id, namespace: receiver.namespace, replacing: 0)
            default: Issue.record("Unexpected test operation")
            }
        }
        #expect(try await receiver.store.loadExecutionRecord(id) == changed.executionRecords[0])
        #expect(try await receiver.store.conversation(id)?.revision == 0)
        // Fresh admission uses the existing SQLite connection but a fresh adapter lifetime.
        let fresh = HanlinSharedExecutionConversationStore(store: receiver.store)
        #expect(try await fresh.load(id, namespace: receiver.namespace) == changed.executionRecords[0])
        let current = HanlinConversationRecord(namespace: receiver.namespace, conversationID: id, revision: 1,
            model: .init(provider: "original", modelID: "model"), draft: "continued replacement", entries: [])
        try await fresh.save(current, replacing: 0)
        #expect(try await fresh.load(id, namespace: receiver.namespace) == current)
        try await fresh.delete(id, namespace: receiver.namespace, replacing: 1)
        #expect(try await fresh.load(id, namespace: receiver.namespace) == nil)
    }

    @Test func executionAdapterRejectsIdenticalUnmanagedReplay() async throws {
        let path = directory(); defer { try? FileManager.default.removeItem(at: path) }
        let id = UUID(), owner = try fixture(path, space: id.uuidString)
        let source = executionSource(owner, id: id, label: "identical checkpoint")
        _ = try await owner.store.migrate(source)
        let retained = HanlinSharedExecutionConversationStore(store: owner.store)
        #expect(try await retained.load(id, namespace: owner.namespace) == source.executionRecords[0])
        _ = try await owner.store.rollbackMigration(source.migrationID, replacing: 0)
        _ = try await owner.store.migrate(source)
        await expectError(.storeConflict) { _ = try await retained.load(id, namespace: owner.namespace) }
        let fresh = HanlinSharedExecutionConversationStore(store: owner.store)
        #expect(try await fresh.load(id, namespace: owner.namespace) == source.executionRecords[0])
    }

    @Test func executionAdapterAllowsOrdinaryRevisionsAndHonorsLeaseRevocation() async throws {
        let path = directory(); defer { try? FileManager.default.removeItem(at: path) }
        let id = UUID(), owner = try fixture(path), peer = try fixture(path)
        _ = try await owner.store.createConversation(id: id, title: "live", createdAt: .now)
        let adapter = HanlinSharedExecutionConversationStore(store: owner.store)
        #expect(try await adapter.load(id, namespace: owner.namespace) == nil)
        _ = try await peer.store.appendMessages([message(peer.namespace)], to: id, replacing: 0,
                                               operationID: UUID(), joinMembership: false)
        let initial = HanlinConversationRecord(namespace: owner.namespace, conversationID: id, revision: 0,
            model: .init(provider: "original", modelID: "model"), draft: "first", entries: [])
        try await adapter.save(initial, replacing: nil)
        let next = HanlinConversationRecord(namespace: owner.namespace, conversationID: id, revision: 1,
            model: initial.model, draft: "peer update", entries: [])
        try await peer.store.saveExecutionRecord(next, replacing: 0)
        #expect(try await adapter.load(id, namespace: owner.namespace) == next)
        await expectError(.storeConflict) { try await adapter.save(next, replacing: 0) }
        owner.access.revoke()
        await expectError(.staleContext) { _ = try await adapter.load(id, namespace: owner.namespace) }
        await expectError(.staleContext) { try await adapter.save(next, replacing: 0) }
        await expectError(.staleContext) { try await adapter.delete(id, namespace: owner.namespace, replacing: 1) }
        #expect(try await peer.store.loadExecutionRecord(id) == next)
    }

    @Test func cutoverUpgradesVersionTwoWithoutChangingOriginalCheckpoint() async throws {
        let path = directory(); defer { try? FileManager.default.removeItem(at: path) }
        let id = UUID(), f = try fixture(path, space: id.uuidString), source = legacySource(f, id: id)
        let receipt = try await f.store.migrate(source)
        let before = try await f.store.migrationCheckpoint(source.migrationID)
        var db: OpaquePointer?
        guard sqlite3_open_v2(path.appendingPathComponent("conversations.sqlite3").path,
                              &db, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK else { throw HanlinHostError.invalidRecord }
        defer { sqlite3_close_v2(db) }
        guard sqlite3_exec(db, "BEGIN IMMEDIATE; DROP TABLE legacy_cutovers; PRAGMA user_version=2; COMMIT;",
                           nil, nil, nil) == SQLITE_OK else { throw HanlinHostError.invalidRecord }
        let upgraded = try fixture(path, space: id.uuidString)
        #expect(try await upgraded.store.migrationReceipt(source.migrationID) == receipt)
        #expect(try await upgraded.store.migrationCheckpoint(source.migrationID) == before)
        #expect(try await upgraded.store.messages(id, after: nil, limit: 2).messages == source.messages)
        let other = UUID(), original = try fixture(path, space: other.uuidString)
        let permit = try await original.store.admitLegacyWrite(for: other, origin: original.namespace)
        #expect(try await original.store.prepareLegacyCutover(permit, migrationID: "first-after-upgrade").phase == .prepared)
    }

    @Test func cutoverProtectsOriginalSaveAndFailedImportAcrossReopen() async throws {
        let path = directory(); defer { try? FileManager.default.removeItem(at: path) }
        let id = UUID(), f = try fixture(path, space: id.uuidString)
        let source = legacySource(f, id: id)
        let permit = try await f.store.admitLegacyWrite(for: id, origin: f.namespace)
        // Captures mutable MainActor state. The synchronous guard must keep this actor.
        let saves = try await MainActor.run {
            var count = 0
            try f.store.withLegacyWrite(permit) { MainActor.assertIsolated(); count += 1 }
            return count
        }
        let preparation = try await f.store.prepareLegacyCutover(permit, migrationID: source.migrationID)
        #expect(preparation.phase == .prepared)
        let fresh = try fixture(path, space: id.uuidString)
        #expect(try await fresh.store.legacyCutover(for: id, origin: fresh.namespace) == preparation)
        let otherID = UUID(), different = legacySource(f, id: otherID)
        let wrong = HanlinSharedConversationMigration(migrationID: different.migrationID,
            sourceFingerprint: source.sourceFingerprint, conversationID: id, origin: f.namespace,
            title: source.title, createdAt: source.createdAt, updatedAt: source.updatedAt, messages: source.messages)
        await expectError(.storeConflict) { _ = try await fresh.store.migrate(wrong) }
        #expect(throws: HanlinHostError.staleContext) { try f.store.withLegacyWrite(permit) { Issue.record("stale save") } }
        #expect(saves == 1)
        let receipt = try await fresh.store.withLegacyCutoverImport(preparation) { try await fresh.store.migrate(source) }
        await expectError(.storeConflict) { try await fresh.store.cancelUnimportedLegacyCutover(preparation, origin: f.namespace) }
        #expect(try await fresh.store.messages(id, after: nil, limit: 10).messages == source.messages)
        let receiver = try fixture(path, app: "reader", space: id.uuidString)
        await expectError(.denied) {
            _ = try await receiver.store.appendMessages([message(receiver.namespace)], to: id, replacing: 0,
                                                        operationID: UUID(), joinMembership: true)
        }
        try await fresh.store.finishLegacyCutover(preparation, verified: receipt)
        let reopened = try fixture(path, space: id.uuidString)
        #expect(try await reopened.store.legacyCutover(for: id, origin: f.namespace).phase == .canonical)
        await expectError(.staleContext) { _ = try await reopened.store.admitLegacyWrite(for: id, origin: f.namespace) }
        _ = try await receiver.store.appendMessages([message(receiver.namespace)], to: id, replacing: 0,
                                                     operationID: UUID(), joinMembership: true)
        await expectError(.storeConflict) { _ = try await fresh.store.rollbackLegacyCutover(preparation, replacing: 0) }
        #expect(try await reopened.store.messages(id, after: nil, limit: 10).messages.count == 2)
    }

    @Test func cutoverRollbackRequiresCompleteRestoredSourceAndRejectsOldPermits() async throws {
        let path = directory(); defer { try? FileManager.default.removeItem(at: path) }
        let id = UUID(), f = try fixture(path, space: id.uuidString), source = legacySource(f, id: id)
        let permit = try await f.store.admitLegacyWrite(for: id, origin: f.namespace)
        let prepared = try await f.store.prepareLegacyCutover(permit, migrationID: source.migrationID)
        let applied = try await f.store.withLegacyCutoverImport(prepared) { try await f.store.migrate(source) }
        try await f.store.finishLegacyCutover(prepared, verified: applied)
        await expectError(.storeConflict) { _ = try await f.store.rollbackMigration(source.migrationID, replacing: 0) }
        let rolledBack = try await f.store.rollbackLegacyCutover(prepared, replacing: 0)
        let fresh = try fixture(path, space: id.uuidString)
        let state = try await fresh.store.legacyCutover(for: id, origin: fresh.namespace)
        #expect(state.phase == .rolledBack)
        #expect(try await fresh.store.conversation(id) == nil)
        await expectError(.staleContext) { _ = try await fresh.store.admitLegacyWrite(for: id, origin: fresh.namespace) }
        await expectError(.idempotencyConflict) {
            try await fresh.store.resumeLegacyWrites(after: state, rolledBack: rolledBack,
                                                      restoredSource: legacySource(f, id: id, title: "changed"))
        }
        try await fresh.store.resumeLegacyWrites(after: state, rolledBack: rolledBack, restoredSource: source)
        try await fresh.store.resumeLegacyWrites(after: state, rolledBack: rolledBack, restoredSource: source)
        #expect(throws: HanlinHostError.staleContext) { try f.store.withLegacyWrite(permit) { Issue.record("stale write") } }
        await expectError(.storeConflict) { _ = try await fresh.store.migrate(source) }
        let reopened = try fixture(path, space: id.uuidString)
        let newPermit = try await reopened.store.admitLegacyWrite(for: id, origin: reopened.namespace)
        #expect(try reopened.store.withLegacyWrite(newPermit) { 42 } == 42)
        let next = try await reopened.store.prepareLegacyCutover(newPermit, migrationID: source.migrationID)
        await expectError(.storeConflict) { _ = try await reopened.store.rollbackLegacyCutover(next, replacing: 0) }
        await expectError(.storeConflict) {
            _ = try await f.store.withLegacyCutoverImport(prepared) { try await f.store.migrate(source) }
        }
        await expectError(.storeConflict) {
            _ = try await f.store.withLegacyCutoverImport(prepared) {
                try await f.store.importAttachment(Data([1]), fileName: "abandoned", mediaType: "application/octet-stream")
            }
        }
        await expectError(.storeConflict) { _ = try await reopened.store.migrate(source) }
        #expect(try await reopened.store.conversation(id) == nil)
        let reimport = try await reopened.store.withLegacyCutoverImport(next) { try await reopened.store.migrate(source) }
        await expectError(.storeConflict) { try await reopened.store.finishLegacyCutover(prepared, verified: reimport) }
        let second = try await reopened.store.legacyCutover(for: id, origin: reopened.namespace)
        try await reopened.store.finishLegacyCutover(second, verified: reimport)
        await expectError(.storeConflict) { _ = try await reopened.store.rollbackLegacyCutover(prepared, replacing: 0) }
        #expect(try await reopened.store.conversation(id)?.messageCount == source.messages.count)
    }

    @Test func cutoverPreservesOldCheckpointWhenOriginalChangedAfterRollback() async throws {
        let path = directory(); defer { try? FileManager.default.removeItem(at: path) }
        let id = UUID(), f = try fixture(path, space: id.uuidString), original = legacySource(f, id: id)
        let permit = try await f.store.admitLegacyWrite(for: id, origin: f.namespace)
        let first = try await f.store.prepareLegacyCutover(permit, migrationID: original.migrationID)
        _ = try await f.store.withLegacyCutoverImport(first) { try await f.store.migrate(original) }
        let rolled = try await f.store.rollbackLegacyCutover(first, replacing: 0)
        let retained = try await f.store.migrationCheckpoint(original.migrationID)
        let state = try await f.store.legacyCutover(for: id, origin: f.namespace)
        try await f.store.resumeLegacyWrites(after: state, rolledBack: rolled, restoredSource: original)
        let next = try await f.store.admitLegacyWrite(for: id, origin: f.namespace)
        let changed = try f.store.withLegacyWrite(next) {
            legacySource(f, id: id, title: "Edited after rollback", migrationID: original.migrationID + "/2")
        }
        let prepared = try await f.store.prepareLegacyCutover(next, migrationID: changed.migrationID)
        let current = try await f.store.withLegacyCutoverImport(prepared) { try await f.store.migrate(changed) }
        try await f.store.finishLegacyCutover(prepared, verified: current)
        #expect(try await f.store.conversation(id)?.title == changed.title)
        #expect(try await f.store.migrationCheckpoint(original.migrationID) == retained)
        #expect(try await f.store.migrationReceipt(original.migrationID) == rolled)
    }

    @Test func cutoverCanCancelUnimportedPreparationAfterReopenWithoutRevivingQueuedSaves() async throws {
        let path = directory(); defer { try? FileManager.default.removeItem(at: path) }
        let id = UUID(), f = try fixture(path, space: id.uuidString)
        let permit = try await f.store.admitLegacyWrite(for: id, origin: f.namespace)
        let prepared = try await f.store.prepareLegacyCutover(permit, migrationID: "unreadable-source")
        let reopened = try fixture(path, space: id.uuidString)
        try await reopened.store.cancelUnimportedLegacyCutover(prepared, origin: f.namespace)
        try await reopened.store.cancelUnimportedLegacyCutover(prepared, origin: f.namespace)
        #expect(throws: HanlinHostError.staleContext) { try f.store.withLegacyWrite(permit) { Issue.record("stale write") } }
        let fresh = try await reopened.store.admitLegacyWrite(for: id, origin: f.namespace)
        #expect(try reopened.store.withLegacyWrite(fresh) { "original" } == "original")
    }

    private func signalArrived(_ semaphore: DispatchSemaphore, within seconds: Double) async -> Bool {
        await withCheckedContinuation { continuation in
            DispatchQueue.global().async {
                continuation.resume(returning: semaphore.wait(timeout: .now() + seconds) == .success)
            }
        }
    }

    @Test func cutoverUsesExactOriginAndLeaseAndWaitsForOriginalCommit() async throws {
        let path = directory(); defer { try? FileManager.default.removeItem(at: path) }
        let id = UUID(), f = try fixture(path, space: id.uuidString), fresh = try fixture(path, space: id.uuidString)
        let foreign = try fixture(path, account: "foreign", space: id.uuidString)
        await expectError(.staleContext) { _ = try await foreign.store.admitLegacyWrite(for: id, origin: f.namespace) }
        let old = try await f.store.admitLegacyWrite(for: id, origin: f.namespace)
        let next = try await fresh.store.admitLegacyWrite(for: id, origin: fresh.namespace)
        #expect(throws: HanlinHostError.staleContext) { try fresh.store.withLegacyWrite(old) { Issue.record("wrong lease") } }
        let entered = DispatchSemaphore(value: 0), release = DispatchSemaphore(value: 0)
        let startedPrepare = DispatchSemaphore(value: 0), finishedPrepare = DispatchSemaphore(value: 0)
        let originalFile = path.appendingPathComponent("original-writer-test")
        let writer = Task.detached {
            try f.store.withLegacyWrite(old) {
                entered.signal()
                guard release.wait(timeout: .now() + 6) == .success else { throw HanlinHostError.invalidRecord }
                try Data([7]).write(to: originalFile)
            }
        }
        defer { release.signal() }
        let enteredOnTime = await signalArrived(entered, within: 5)
        try #require(enteredOnTime)
        let fence = Task.detached {
            startedPrepare.signal()
            defer { finishedPrepare.signal() }
            return try await fresh.store.prepareLegacyCutover(next, migrationID: "original")
        }
        let startedOnTime = await signalArrived(startedPrepare, within: 5)
        try #require(startedOnTime)
        let closedEarly = await signalArrived(finishedPrepare, within: 0.15)
        #expect(!closedEarly)
        release.signal()
        try await writer.value
        #expect(try await fence.value.phase == .prepared)
        #expect(try Data(contentsOf: originalFile) == Data([7]))
        fresh.access.revoke()
        await expectError(.staleContext) { _ = try await fresh.store.legacyCutover(for: id, origin: fresh.namespace) }
        #expect(throws: HanlinHostError.staleContext) { try f.store.withLegacyWrite(old) { try Data([8]).write(to: originalFile) } }
        #expect(try Data(contentsOf: originalFile) == Data([7]))
    }

    @Test func publishedReadsHidePreparedImportsAcrossReopenAndPagination() async throws {
        let path = directory(); defer { try? FileManager.default.removeItem(at: path) }
        let id = UUID(), owner = try fixture(path, space: id.uuidString)
        let source = legacySource(owner, id: id, title: "A shared result")
        let permit = try await owner.store.admitLegacyWrite(for: id, origin: owner.namespace)
        let prepared = try await owner.store.prepareLegacyCutover(permit, migrationID: source.migrationID)
        let applied = try await owner.store.withLegacyCutoverImport(prepared) { try await owner.store.migrate(source) }
        let reader = try fixture(path, app: "reader", space: "history")
        let second = UUID(), third = UUID()
        for (visibleID, title) in [(second, "B shared result"), (third, "C shared result")] {
            _ = try await owner.store.createConversation(id: visibleID, title: title, createdAt: .now)
        }
        #expect(try await owner.store.messages(id, after: nil, limit: 1).messages == source.messages)
        #expect(try await reader.store.publishedConversation(id) == nil)
        await expectError(.staleContext) {
            _ = try await reader.store.publishedMessages(id, originApp: owner.namespace.app, after: nil, limit: 1)
        }
        let first = try await reader.store.publishedHistory(.init(search: "shared", sort: .title, limit: 1))
        #expect(first.conversations.map(\.id) == [second])
        let next = try #require(first.nextCursor)
        let last = try await reader.store.publishedHistory(.init(search: "shared", sort: .title, limit: 1, cursor: next))
        #expect(last.conversations.map(\.id) == [third] && last.nextCursor == nil)
        await expectError(.invalidArguments) {
            _ = try await reader.store.history(.init(search: "shared", sort: .title, limit: 1, cursor: next))
        }
        try await owner.store.finishLegacyCutover(prepared, verified: applied)
        let fresh = try fixture(path, app: "reader", space: "history")
        #expect(try await fresh.store.publishedHistory(.init(search: "shared", sort: .title))
            .conversations.map(\.id) == [id, second, third])
        #expect(try await fresh.store.publishedConversation(id)?.conversationID == id)
        #expect(try await fresh.store.publishedMessages(id, originApp: owner.namespace.app, after: nil, limit: 1)
            .page.messages == source.messages)
    }

    @Test func publishedTranscriptRejectsReimportAtTheSameUUIDAndRevision() async throws {
        let path = directory(); defer { try? FileManager.default.removeItem(at: path) }
        let id = UUID(), owner = try fixture(path, space: id.uuidString), reader = try fixture(path, app: "reader")
        func source(_ text: String) -> HanlinSharedConversationMigration {
            let rows = [message(owner.namespace, text: "prefix"), message(owner.namespace, text: text)]
            return .init(migrationID: text, sourceFingerprint: fingerprint(text), conversationID: id,
                origin: owner.namespace, title: "Same", createdAt: rows[0].createdAt,
                updatedAt: rows[0].createdAt, messages: rows)
        }
        let first = source("original"), changed = source("edited")
        let permit = try await owner.store.admitLegacyWrite(for: id, origin: owner.namespace)
        let prepared = try await owner.store.prepareLegacyCutover(permit, migrationID: first.migrationID)
        let applied = try await owner.store.withLegacyCutoverImport(prepared) { try await owner.store.migrate(first) }
        try await owner.store.finishLegacyCutover(prepared, verified: applied)
        let old = try await reader.store.publishedMessages(id, originApp: owner.namespace.app, after: nil, limit: 1)
        let ordinal = try #require(old.page.nextCursor)
        #expect(old.page.messages == [first.messages[0]])
        let rolled = try await owner.store.rollbackLegacyCutover(prepared, replacing: 0)
        let state = try await owner.store.legacyCutover(for: id, origin: owner.namespace)
        try await owner.store.resumeLegacyWrites(after: state, rolledBack: rolled, restoredSource: first)
        let nextPermit = try await owner.store.admitLegacyWrite(for: id, origin: owner.namespace)
        let next = try await owner.store.prepareLegacyCutover(nextPermit, migrationID: changed.migrationID)
        let replacement = try await owner.store.withLegacyCutoverImport(next) { try await owner.store.migrate(changed) }
        try await owner.store.finishLegacyCutover(next, verified: replacement)
        await expectError(.storeConflict) {
            _ = try await reader.store.publishedMessages(id, originApp: owner.namespace.app, after: ordinal,
                limit: 1, expecting: old.version)
        }
        await expectError(.storeConflict) { try await reader.store.validatePublishedTranscript(old.version, originApp: owner.namespace.app) }
        let fresh = try await reader.store.publishedMessages(id, originApp: owner.namespace.app, after: nil, limit: 2)
        #expect(fresh.version.revision == 0 && old.version.revision == 0)
        #expect(fresh.page.messages == changed.messages)
    }

    @Test func publishedIdentitySurvivesVersionThreeUpgradeAndDetectsIdenticalUnmanagedReplay() async throws {
        let path = directory(); defer { try? FileManager.default.removeItem(at: path) }
        let id = UUID(), owner = try fixture(path, space: id.uuidString)
        let source = legacySource(owner, id: id)
        _ = try await owner.store.migrate(source)
        // Recreate the exact v3 conversations schema, retaining its populated migration
        // and the original open database connection through the additive upgrade.
        var db: OpaquePointer?
        guard sqlite3_open_v2(path.appendingPathComponent("conversations.sqlite3").path,
                              &db, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK else { throw HanlinHostError.invalidRecord }
        defer { sqlite3_close_v2(db) }
        guard sqlite3_exec(db, """
            BEGIN IMMEDIATE;
            DROP TRIGGER stamp_conversation_publication;
            ALTER TABLE conversations DROP COLUMN publication;
            COMMIT;
            """, nil, nil, nil) == SQLITE_OK else { throw HanlinHostError.invalidRecord }
        let reader = try fixture(path, app: "reader")
        let before = try await reader.store.publishedMessages(id, originApp: owner.namespace.app, after: nil, limit: 1)
        let reopened = try fixture(path, app: "reader")
        try await reopened.store.validatePublishedTranscript(before.version, originApp: owner.namespace.app)
        // migrate uses the original v3 explicit INSERT column list. Replay identical
        // checkpoint bytes and UUID using the connection that predates the upgrade.
        _ = try await owner.store.rollbackMigration(source.migrationID, replacing: 0)
        _ = try await owner.store.migrate(source)
        let after = try await reader.store.publishedMessages(id, originApp: owner.namespace.app, after: nil, limit: 1)
        #expect(after.page.messages == before.page.messages && after.version.revision == before.version.revision)
        await expectError(.storeConflict) { try await reader.store.validatePublishedTranscript(before.version, originApp: owner.namespace.app) }
        _ = try await owner.store.rollbackMigration(source.migrationID, replacing: 0)
        _ = try await owner.store.migrate(source)
        await expectError(.storeConflict) { try await reopened.store.validatePublishedTranscript(after.version, originApp: owner.namespace.app) }
    }
}
