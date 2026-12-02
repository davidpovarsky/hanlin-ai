import Foundation
import CryptoKit
import HanlinHostContracts
import HanlinPlatformContracts
import HanlinPersistenceAdapters
import Testing

@Suite(.serialized)
struct HanlinSharedConversationStoreTests {
    struct Fixture {
        let store: HanlinSQLiteConversationStore
        let access: HanlinSharedConversationAccess
        let namespace: HanlinConversationNamespace
    }
    func directory() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("HanlinSharedStore-" + UUID().uuidString)
    }
    func fixture(_ directory: URL, app: String = "otzaria", account: String = "account",
                 workspace: String = "workspace", space: String = "space",
                 limits: HanlinSharedConversationLimits = .init()) throws -> Fixture {
        let namespace = try HanlinConversationNamespace(app: app, account: account, workspace: workspace, space: space)
        let context = HanlinHostContext(namespace: namespace, sceneID: UUID(), generation: UUID())
        let access = try HanlinSharedConversationAccess(verifiedContext: context, isTemporary: false, isPrivate: false)
        return .init(store: try HanlinSQLiteConversationStore(directory: directory, access: access, limits: limits),
                     access: access, namespace: namespace)
    }
    func message(_ namespace: HanlinConversationNamespace, id: UUID = UUID(),
                 role: HanlinSharedMessageRole = .user, text: String = "שלום") -> HanlinSharedConversationMessage {
        .init(id: id, namespace: namespace, role: role, createdAt: Date(timeIntervalSince1970: 1_700_000_000), text: text)
    }
    func fingerprint(_ text: String) -> String {
        SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }
    func expectError(_ expected: HanlinHostError,
                     _ operation: () async throws -> Void) async {
        do { try await operation(); Issue.record("Expected \(expected), operation unexpectedly succeeded") }
        catch { #expect(error as? HanlinHostError == expected) }
    }

    @Test func migrationTwiceReadbackRollbackAndRetryPreserveExactIDs() async throws {
        let path = directory(); defer { try? FileManager.default.removeItem(at: path) }
        let f = try fixture(path), id = UUID(), run = UUID()
        let original = message(f.namespace, text: "מקור\nOriginal")
        let record = HanlinConversationRecord(namespace: f.namespace, conversationID: id, revision: 7,
            model: .init(provider: "original", modelID: "model"), draft: "draft",
            entries: [.init(runID: run, step: 0, sequence: 0, timestamp: original.createdAt, payload: .text("assistant"))])
        let source = HanlinSharedConversationMigration(migrationID: "legacy/v1/" + id.uuidString,
            sourceFingerprint: fingerprint("source-file"), conversationID: id, origin: f.namespace, title: "כותרת",
            createdAt: original.createdAt, updatedAt: original.createdAt, messages: [original],
            executionRecords: [record], legacyPayload: Data([0, 255, 42]))
        let first = try await f.store.migrate(source)
        let second = try await f.store.migrate(source)
        #expect(first == second)
        #expect(first.messageCount == 1 && first.executionRecordCount == 1)
        let checkpoint = try #require(await f.store.migrationCheckpoint(source.migrationID))
        #expect(fingerprintData(checkpoint) == first.contentSHA256)
        #expect(try JSONDecoder().decode(HanlinSharedConversationMigration.self, from: checkpoint) == source)
        #expect(try await f.store.messages(id, after: nil, limit: 20).messages == [original])
        #expect(try await f.store.executionRecords(id) == [record])
        let rollback = try await f.store.rollbackMigration(source.migrationID, replacing: 0)
        #expect(rollback.state == .rolledBack)
        #expect(try await f.store.conversation(id) == nil)
        #expect(try await f.store.migrationCheckpoint(source.migrationID) == checkpoint)
        #expect(try await f.store.rollbackMigration(source.migrationID, replacing: 0) == rollback)
        let retry = try await f.store.migrate(source)
        #expect(retry == first)
        #expect(try await f.store.messages(id, after: nil, limit: 20).messages.first?.id == original.id)
    }

    func fingerprintData(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    @Test func migrationConflictAndRollbackAfterEditPreserveNewContent() async throws {
        let path = directory(); defer { try? FileManager.default.removeItem(at: path) }
        let f = try fixture(path), id = UUID(), timestamp = Date(timeIntervalSince1970: 1_700_000_000)
        let source = HanlinSharedConversationMigration(migrationID: "source", sourceFingerprint: fingerprint("one"),
            conversationID: id, origin: f.namespace, title: "Original", createdAt: timestamp, updatedAt: timestamp,
            messages: [message(f.namespace)])
        _ = try await f.store.migrate(source)
        let changed = HanlinSharedConversationMigration(migrationID: "source", sourceFingerprint: fingerprint("two"),
            conversationID: id, origin: f.namespace, title: "Changed", createdAt: timestamp, updatedAt: timestamp,
            messages: source.messages)
        await expectError(.idempotencyConflict) { _ = try await f.store.migrate(changed) }
        let fresh = message(f.namespace, role: .assistant, text: "new")
        _ = try await f.store.appendMessages([fresh], to: id, replacing: 0, operationID: UUID(), joinMembership: false)
        await expectError(.storeConflict) { _ = try await f.store.rollbackMigration("source", replacing: 0) }
        #expect(try await f.store.messages(id, after: nil, limit: 20).messages == source.messages + [fresh])
    }

    @Test func accountWorkspaceAndByteExactIdentityAreIsolated() async throws {
        let path = directory(); defer { try? FileManager.default.removeItem(at: path) }
        let f = try fixture(path, account: "é"), id = UUID()
        _ = try await f.store.createConversation(id: id, title: "private account data", createdAt: .now)
        for other in [
            try fixture(path, account: "e\u{301}"), try fixture(path, account: "other"),
            try fixture(path, account: "é", workspace: "other")
        ] {
            #expect(try await other.store.conversation(id) == nil)
            #expect(try await other.store.history(.init()).conversations.isEmpty)
            await expectError(.denied) { _ = try await other.store.continueConversation(id, replacing: 0, operationID: UUID()) }
        }
    }

    @Test func temporaryPrivateAndRevokedAccountLeaseAreRejected() async throws {
        let path = directory(); defer { try? FileManager.default.removeItem(at: path) }
        let f = try fixture(path), id = UUID()
        for values in [(true, false), (false, true), (true, true)] {
            do {
                _ = try HanlinSharedConversationAccess(verifiedContext: f.store.context,
                    isTemporary: values.0, isPrivate: values.1)
                Issue.record("Private/temporary conversation obtained shared access")
            } catch { #expect(error as? HanlinHostError == .denied) }
        }
        _ = try await f.store.createConversation(id: id, title: "test", createdAt: .now)
        f.access.revoke()
        await expectError(.staleContext) { _ = try await f.store.conversation(id) }
        await expectError(.staleContext) { _ = try await f.store.history(.init()) }
        await expectError(.staleContext) {
            _ = try await f.store.appendMessages([message(f.namespace)], to: id, replacing: 0, operationID: UUID(), joinMembership: false)
        }
    }

    @Test func readDoesNotJoinExplicitContinuationKeepsOneCanonicalUUID() async throws {
        let path = directory(); defer { try? FileManager.default.removeItem(at: path) }
        let origin = try fixture(path), hanlin = try fixture(path, app: "hanlin"), id = UUID()
        _ = try await origin.store.createConversation(id: id, title: "Shared", createdAt: .now)
        let read = try #require(await hanlin.store.conversation(id))
        #expect(read.origin == origin.namespace && read.memberships.count == 1 && read.revision == 0)
        #expect(try await hanlin.store.history(.init(memberApp: "hanlin")).conversations.isEmpty)
        let freshSpace = try fixture(path, app: "hanlin", space: "fresh-scene-space")
        #expect(try await freshSpace.store.conversation(id)?.conversationID == id)
        #expect(try await freshSpace.store.conversation(id)?.memberships.count == 1)
        let operation = UUID()
        let continued = try await hanlin.store.continueConversation(id, replacing: 0, operationID: operation)
        #expect(continued.conversationID == id && continued.origin == origin.namespace && continued.revision == 1)
        #expect(continued.memberships.count == 2)
        let sameHost = try await freshSpace.store.continueConversation(id, replacing: continued.revision, operationID: UUID())
        #expect(sameHost.memberships.count == 2 && sameHost.revision == continued.revision)
        #expect(try await hanlin.store.continueConversation(id, replacing: 0, operationID: operation) == continued)
        let reloaded = try fixture(path, app: "hanlin")
        #expect(try await reloaded.store.history(.init(memberApp: "hanlin")).conversations.map(\.id) == [id])
        #expect(try await origin.store.history(.init(originApp: "otzaria")).conversations.map(\.id) == [id])
    }

    @Test func firstUserSendJoinsAtomicallyAndConflictRollsBackMembership() async throws {
        let path = directory(); defer { try? FileManager.default.removeItem(at: path) }
        let origin = try fixture(path), hanlin = try fixture(path, app: "hanlin"), id = UUID()
        _ = try await origin.store.createConversation(id: id, title: "", createdAt: .now)
        await expectError(.invalidContext) {
            _ = try await hanlin.store.appendMessages([message(origin.namespace)], to: id,
                replacing: 0, operationID: UUID(), joinMembership: true)
        }
        #expect(try await origin.store.conversation(id)?.memberships.count == 1)
        let sent = message(hanlin.namespace)
        let result = try await hanlin.store.appendMessages([sent], to: id, replacing: 0, operationID: UUID(), joinMembership: true)
        #expect(result.messageCount == 1 && result.memberships.count == 2 && result.revision == 1)
        #expect(try await origin.store.messages(id, after: nil, limit: 20).messages == [sent])
    }

    @Test func staleCASAndChangedIdempotencyPayloadCannotLoseOrDuplicateMessages() async throws {
        let path = directory(); defer { try? FileManager.default.removeItem(at: path) }
        let f = try fixture(path), id = UUID(), operation = UUID(), one = message(f.namespace)
        _ = try await f.store.createConversation(id: id, title: "", createdAt: .now)
        let first = try await f.store.appendMessages([one], to: id, replacing: 0, operationID: operation, joinMembership: false)
        #expect(try await f.store.appendMessages([one], to: id, replacing: 0, operationID: operation, joinMembership: false) == first)
        let changed = message(f.namespace, id: one.id, text: "changed content")
        await expectError(.idempotencyConflict) {
            _ = try await f.store.appendMessages([changed], to: id, replacing: 0, operationID: operation, joinMembership: false)
        }
        await expectError(.storeConflict) {
            _ = try await f.store.appendMessages([message(f.namespace)], to: id, replacing: 0, operationID: UUID(), joinMembership: false)
        }
        await expectError(.idempotencyConflict) {
            _ = try await f.store.appendMessages([changed], to: id, replacing: 1, operationID: UUID(), joinMembership: false)
        }
        #expect(try await f.store.messages(id, after: nil, limit: 20).messages == [one])
    }

    @Test func originalExecutionContextsAndUnfinishedAssistantSurviveReopen() async throws {
        let path = directory(); defer { try? FileManager.default.removeItem(at: path) }
        let original = try fixture(path), hanlin = try fixture(path, app: "hanlin"), id = UUID(), run = UUID(), messageID = UUID()
        _ = try await original.store.createConversation(id: id, title: "", createdAt: .now)
        let json = Data(#"{"surfaceUpdate":{"surfaceId":"original","components":[]}}"#.utf8)
        let part = try HanlinChatStructuredPart(messageID: messageID, partID: UUID(), sequence: 0,
            payload: .a2uiMessage(protocolVersion: "0.8", json: json))
        let record = HanlinConversationRecord(namespace: original.namespace, conversationID: id, revision: 0,
            entries: [
                .init(runID: run, step: 0, sequence: 0, payload: .text("unfinished")),
                .init(runID: run, step: 0, sequence: 1, payload: .structuredPart(part, context: original.store.context)),
                .init(runID: run, step: 0, sequence: 2, payload: .toolCall(providerCallID: "saved", alias: "inert", arguments: .object([:])))
            ])
        let adapter = HanlinSharedExecutionConversationStore(store: original.store)
        try await adapter.save(record, replacing: nil)
        let reopened = try fixture(path, app: "hanlin")
        #expect(try await reopened.store.executionRecords(id) == [record])
        #expect(try await reopened.store.messages(id, after: nil, limit: 10).messages.isEmpty)
        _ = try await hanlin.store.continueConversation(id, replacing: 1, operationID: UUID())
        let newRecord = HanlinConversationRecord(namespace: hanlin.namespace, conversationID: id, revision: 0,
            entries: [.init(runID: UUID(), step: 0, sequence: 0, payload: .text("new host"))])
        try await HanlinSharedExecutionConversationStore(store: hanlin.store).save(newRecord, replacing: nil)
        let all = try await hanlin.store.executionRecords(id)
        #expect(all.count == 2 && all.contains(record) && all.contains(newRecord))
        #expect(try await original.store.conversation(id)?.origin == original.namespace)
        await expectError(.staleContext) { _ = try await adapter.load(id, namespace: hanlin.namespace) }
        let rewritten = HanlinConversationRecord(namespace: original.namespace, conversationID: id, revision: 1,
            entries: [.init(runID: run, step: 0, sequence: 0, payload: .text("rewritten"))])
        await expectError(.invalidRecord) { try await adapter.save(rewritten, replacing: 0) }
        #expect(try await adapter.load(id, namespace: original.namespace) == record)
    }

    @Test func removalRevocationAndGlobalDeletionHaveDistinctSemantics() async throws {
        let path = directory(); defer { try? FileManager.default.removeItem(at: path) }
        let origin = try fixture(path), hanlin = try fixture(path, app: "hanlin"), id = UUID()
        _ = try await origin.store.createConversation(id: id, title: "", createdAt: .now)
        _ = try await hanlin.store.continueConversation(id, replacing: 0, operationID: UUID())
        let removed = try await hanlin.store.removeMembership(id, replacing: 1, operationID: UUID())
        #expect(removed.revision == 2)
        #expect(try await hanlin.store.history(.init(memberApp: "hanlin")).conversations.isEmpty)
        #expect(try await origin.store.conversation(id) != nil)
        #expect(try await hanlin.store.conversation(id) != nil)
        try await origin.store.revokeMembership(id, namespace: hanlin.namespace, replacing: 2)
        await expectError(.denied) { _ = try await hanlin.store.conversation(id) }
        await expectError(.denied) { _ = try await hanlin.store.continueConversation(id, replacing: 3, operationID: UUID()) }
        let changedSpace = try fixture(path, app: "hanlin", space: "cannot-bypass-revocation")
        await expectError(.denied) { _ = try await changedSpace.store.conversation(id) }
        await expectError(.denied) { _ = try await changedSpace.store.continueConversation(id, replacing: 3, operationID: UUID()) }
        #expect(try await changedSpace.store.history(.init()).conversations.isEmpty)
        #expect(try await hanlin.store.history(.init(originApp: "otzaria")).conversations.isEmpty)
        let operation = UUID()
        try await origin.store.deleteConversation(id, replacing: 3, operationID: operation)
        try await origin.store.deleteConversation(id, replacing: 3, operationID: operation)
        #expect(try await origin.store.conversation(id) == nil)
        await expectError(.storeConflict) { _ = try await origin.store.createConversation(id: id, title: "", createdAt: .now) }
    }

    @Test func attachmentHashQuotaScopedReadAndInertFallbackRoundTrip() async throws {
        let path = directory(); defer { try? FileManager.default.removeItem(at: path) }
        let f = try fixture(path), id = UUID(), bytes = Data([0, 1, 2, 255])
        _ = try await f.store.createConversation(id: id, title: "", createdAt: .now)
        let attachment = try await f.store.importAttachment(bytes, fileName: "source.bin", mediaType: "application/octet-stream")
        #expect(attachment.sha256 == fingerprintData(bytes))
        let original = HanlinSharedConversationMessage(id: UUID(), namespace: f.namespace, role: .assistant,
            createdAt: .now, text: "Readable fallback", attachments: [attachment],
            citations: [.init(title: "Host document", reference: "host-only://document", sourceApp: "otzaria")],
            legacyPayload: Data([255, 0, 42]), legacyMediaType: "application/x-original")
        _ = try await f.store.appendMessages([original], to: id, replacing: 0, operationID: UUID(), joinMembership: false)
        #expect(try await f.store.attachment(attachment, in: id) == bytes)
        #expect(try await f.store.messages(id, after: nil, limit: 20).messages == [original])
        let other = try fixture(path, account: "other")
        await expectError(.invalidRecord) { _ = try await other.store.attachment(attachment, in: id) }
        let tightPath = directory(); defer { try? FileManager.default.removeItem(at: tightPath) }
        let tight = try fixture(tightPath, limits: .init(maximumScopeBytes: 1_024))
        await expectError(.storageLimitExceeded) {
            _ = try await tight.store.importAttachment(Data(repeating: 7, count: 2_048), fileName: "large", mediaType: "x/test")
        }
        let retained = try await tight.store.importAttachment(bytes, fileName: "small", mediaType: "x/test")
        #expect(retained.sha256 == attachment.sha256)
    }

    @Test func paginationSortSearchAndCursorScopeAreBounded() async throws {
        let path = directory(); defer { try? FileManager.default.removeItem(at: path) }
        let f = try fixture(path)
        for (index, title) in ["Zulu", "alpha", "שלום"].enumerated() {
            _ = try await f.store.createConversation(id: UUID(), title: title,
                createdAt: Date(timeIntervalSince1970: Double(1_700_000_000 + index)))
        }
        let first = try await f.store.history(.init(sort: .oldest, limit: 2))
        #expect(first.conversations.map(\.title) == ["Zulu", "alpha"])
        let cursor = try #require(first.nextCursor)
        let second = try await f.store.history(.init(sort: .oldest, limit: 2, cursor: cursor))
        #expect(second.conversations.map(\.title) == ["שלום"] && second.nextCursor == nil)
        #expect(try await f.store.history(.init(sort: .title)).conversations.map(\.title) == ["alpha", "Zulu", "שלום"])
        #expect(try await f.store.history(.init(search: "ALP")).conversations.map(\.title) == ["alpha"])
        await expectError(.invalidArguments) { _ = try await f.store.history(.init(sort: .recent, cursor: cursor)) }
        let other = try fixture(path, account: "other")
        await expectError(.invalidArguments) { _ = try await other.store.history(.init(sort: .oldest, cursor: cursor)) }
        await expectError(.invalidArguments) { _ = try await f.store.history(.init(limit: 201)) }
    }

    @Test func separateConnectionsUseExactCASAndDoNotLoseMessages() async throws {
        let path = directory(); defer { try? FileManager.default.removeItem(at: path) }
        let one = try fixture(path), two = try fixture(path), id = UUID()
        _ = try await one.store.createConversation(id: id, title: "", createdAt: .now)
        let first = message(one.namespace, text: "first"), second = message(two.namespace, text: "second")
        _ = try await one.store.appendMessages([first], to: id, replacing: 0, operationID: UUID(), joinMembership: false)
        await expectError(.storeConflict) {
            _ = try await two.store.appendMessages([second], to: id, replacing: 0, operationID: UUID(), joinMembership: false)
        }
        _ = try await two.store.appendMessages([second], to: id, replacing: 1, operationID: UUID(), joinMembership: false)
        #expect(try await one.store.messages(id, after: nil, limit: 20).messages == [first, second])
    }

    @Test func symbolicLinkRootIsRejectedBeforeDatabaseCreation() throws {
        let path = directory(); defer { try? FileManager.default.removeItem(at: path) }
        let real = path.appendingPathComponent("real"), linked = path.appendingPathComponent("link")
        try FileManager.default.createDirectory(at: real, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: linked, withDestinationURL: real)
        do { _ = try fixture(linked); Issue.record("Linked shared store root accepted") }
        catch { #expect(error as? HanlinHostError == .invalidRecord) }
        #expect(!FileManager.default.fileExists(atPath: real.appendingPathComponent("conversations.sqlite3").path))
    }
    @Test func historicalChildrenRetainTheirOwnUUIDAndSpaceWithoutLiveAuthority() async throws {
        let path = directory(); defer { try? FileManager.default.removeItem(at: path) }
        let f = try fixture(path), parentID = UUID(), childID = UUID(), date = Date(timeIntervalSince1970: 1_700_000_000)
        let childNamespace = try HanlinConversationNamespace(app: "otzaria", account: "account", workspace: "workspace", space: "original-child-space")
        let child = HanlinConversationRecord(namespace: childNamespace, conversationID: childID, revision: 4,
            entries: [.init(runID: UUID(), step: 0, sequence: 0, payload: .text("Original child history"))])
        let source = HanlinSharedConversationMigration(migrationID: "parent-with-child", sourceFingerprint: fingerprint("child-source"),
            conversationID: parentID, origin: f.namespace, title: "Team", createdAt: date, updatedAt: date,
            messages: [], historicalChildRecords: [child])
        let receipt = try await f.store.migrate(source)
        #expect(receipt.executionRecordCount == 1)
        #expect(try await f.store.executionRecords(parentID) == [child])
        #expect(try await f.store.conversation(childID) == nil)
        await expectError(.invalidRecord) { _ = try await f.store.loadExecutionRecord(childID) }
        let invalid = HanlinSharedConversationMigration(migrationID: "duplicate-child", sourceFingerprint: fingerprint("bad"),
            conversationID: UUID(), origin: f.namespace, title: "", createdAt: date, updatedAt: date,
            messages: [], historicalChildRecords: [child, child])
        await expectError(.invalidRecord) { _ = try await f.store.migrate(invalid) }
        #expect(try await f.store.conversation(invalid.conversationID) == nil)
    }

    @Test func messageByteBudgetPaginatesWithoutSkippingLargeMessages() async throws {
        let path = directory(); defer { try? FileManager.default.removeItem(at: path) }
        let limits = HanlinSharedConversationLimits(maximumMessageBytes: 1_048_576, maximumPageBytes: 1_048_576)
        let f = try fixture(path, limits: limits), id = UUID()
        _ = try await f.store.createConversation(id: id, title: "Large messages", createdAt: .now)
        let source = (0..<3).map { index in
            message(f.namespace, text: String(index) + String(repeating: "x", count: 600 * 1_024))
        }
        _ = try await f.store.appendMessages(source, to: id, replacing: 0, operationID: UUID(), joinMembership: false)
        var cursor: Int64?, actual: [HanlinSharedConversationMessage] = []
        for index in source.indices {
            let page = try await f.store.messages(id, after: cursor, limit: 200)
            #expect(page.messages == [source[index]])
            #expect(page.conversationRevision == 1)
            #expect(page.nextCursor == (index == source.count - 1 ? nil : Int64(index)))
            actual += page.messages; cursor = page.nextCursor
        }
        #expect(actual == source && Set(actual.map(\.id)).count == source.count)
        #expect(try await f.store.messages(id, after: 2, limit: 200).messages.isEmpty)
        let expandedDefault = HanlinSharedConversationLimits(maximumMessageBytes: 16 * 1_048_576)
        #expect(expandedDefault.maximumPageBytes >= expandedDefault.maximumMessageBytes)
    }

    @Test func oversizedAppendBatchIsRejectedBeforeMutation() async throws {
        let path = directory(); defer { try? FileManager.default.removeItem(at: path) }
        let f = try fixture(path, limits: .init(maximumMessageBytes: 8_192, maximumMigrationBytes: 10_240))
        let id = UUID()
        _ = try await f.store.createConversation(id: id, title: "", createdAt: .now)
        let source = (0..<5).map { index in message(f.namespace, text: String(index) + String(repeating: "x", count: 4_096)) }
        await expectError(.storageLimitExceeded) {
            _ = try await f.store.appendMessages(source, to: id, replacing: 0, operationID: UUID(), joinMembership: false)
        }
        #expect(try await f.store.conversation(id)?.revision == 0)
        #expect(try await f.store.messages(id, after: nil, limit: 200).messages.isEmpty)
        _ = try await f.store.appendMessages(Array(source.prefix(2)), to: id, replacing: 0, operationID: UUID(), joinMembership: false)
        #expect(try await f.store.messages(id, after: nil, limit: 200).messages == Array(source.prefix(2)))
    }

    func expectMigrationOwnerDenied(_ other: Fixture, source: HanlinSharedConversationMigration) async {
        await expectError(.denied) { _ = try await other.store.migrationReceipt(source.migrationID) }
        await expectError(.denied) { _ = try await other.store.migrationCheckpoint(source.migrationID) }
        await expectError(.denied) { _ = try await other.store.rollbackMigration(source.migrationID, replacing: 0) }
        await expectError(.denied) { _ = try await other.store.migrate(source) }
        let forged = HanlinSharedConversationMigration(migrationID: source.migrationID,
            sourceFingerprint: source.sourceFingerprint, conversationID: source.conversationID,
            origin: other.namespace, title: source.title, createdAt: source.createdAt, updatedAt: source.updatedAt,
            messages: source.messages)
        await expectError(.denied) { _ = try await other.store.migrate(forged) }
    }

    @Test func onlyOriginalProducerCanAdministerMigrationAcrossMembershipAndRollback() async throws {
        let path = directory(); defer { try? FileManager.default.removeItem(at: path) }
        let origin = try fixture(path), other = try fixture(path, app: "hanlin")
        let date = Date(timeIntervalSince1970: 1_700_000_000), id = UUID()
        let source = HanlinSharedConversationMigration(migrationID: "owner-bound",
            sourceFingerprint: fingerprint("owner-source"), conversationID: id, origin: origin.namespace,
            title: "Original", createdAt: date, updatedAt: date, messages: [message(origin.namespace)])
        let receipt = try await origin.store.migrate(source)
        // Even a readable conversation and a known migration ID confer no producer authority.
        #expect(try await other.store.messages(id, after: nil, limit: 10).messages == source.messages)
        await expectMigrationOwnerDenied(other, source: source)
        #expect(try await origin.store.conversation(id)?.revision == 0)
        _ = try await other.store.continueConversation(id, replacing: 0, operationID: UUID())
        await expectMigrationOwnerDenied(other, source: source)
        _ = try await other.store.removeMembership(id, replacing: 1, operationID: UUID())
        await expectMigrationOwnerDenied(other, source: source)
        try await origin.store.revokeMembership(id, namespace: other.namespace, replacing: 2)
        let newSpace = try fixture(path, app: "hanlin", space: "fresh-space")
        await expectError(.denied) { _ = try await newSpace.store.messages(id, after: nil, limit: 10) }
        await expectMigrationOwnerDenied(newSpace, source: source)
        #expect(try await origin.store.migrationReceipt(source.migrationID) == receipt)
        await expectError(.storeConflict) { _ = try await origin.store.rollbackMigration(source.migrationID, replacing: 0) }
        try await origin.store.deleteConversation(id, replacing: 3, operationID: UUID())
        #expect(try await origin.store.migrationReceipt(source.migrationID) == receipt)
        await expectMigrationOwnerDenied(other, source: source)

        let untouched = HanlinSharedConversationMigration(migrationID: "rolled-back-owner",
            sourceFingerprint: fingerprint("rollback-source"), conversationID: UUID(), origin: origin.namespace,
            title: "", createdAt: date, updatedAt: date, messages: [])
        _ = try await origin.store.migrate(untouched)
        let rollback = try await origin.store.rollbackMigration(untouched.migrationID, replacing: 0)
        let checkpoint = try #require(await origin.store.migrationCheckpoint(untouched.migrationID))
        await expectMigrationOwnerDenied(other, source: untouched)
        let freshOriginSpace = try fixture(path, space: "new-original-scene")
        #expect(try await freshOriginSpace.store.migrationReceipt(untouched.migrationID) == rollback)
        #expect(try await freshOriginSpace.store.migrationCheckpoint(untouched.migrationID) == checkpoint)
        #expect(try await freshOriginSpace.store.rollbackMigration(untouched.migrationID, replacing: 0) == rollback)
        #expect(try await freshOriginSpace.store.migrate(untouched).state == .applied)
    }

}
