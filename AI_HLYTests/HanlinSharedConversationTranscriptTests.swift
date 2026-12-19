import Foundation
import HanlinHostContracts
import HanlinPersistenceAdapters
import SwiftData
import SwiftUI
import Testing
@testable import AI_Hanlin

@MainActor
@Suite(.serialized)
struct HanlinSharedConversationTranscriptTests {
    @MainActor
    private struct Host {
        let store: HanlinSQLiteConversationStore
        let installation: HanlinSharedHistoryInstallation

        init(_ directory: URL, app: String = "hanlin", account: String = "test-account",
             space: String = "history", limits: HanlinSharedConversationLimits = .init()) throws {
            let namespace = try HanlinConversationNamespace(app: app, account: account,
                workspace: "test-workspace", space: space)
            let access = try HanlinSharedConversationAccess(verifiedContext: .init(namespace: namespace,
                sceneID: UUID(), generation: UUID()), isTemporary: false, isPrivate: false)
            store = try .init(directory: directory, access: access, limits: limits)
            installation = try .init(store: store, access: access, applications: [],
                conversationView: { _ in AnyView(EmptyView()) })
        }

        func append(_ messages: [HanlinSharedConversationMessage], to summary: HanlinSharedConversationSummary)
            async throws -> HanlinSharedConversationSummary {
            try await store.appendMessages(messages, to: summary.id, replacing: summary.revision,
                operationID: UUID(), joinMembership: false)
        }
    }

    @Test func forkDisplayRowsSurviveReopenAndExportButNeverEnterTheNextRequest() async throws {
        typealias Store = HanlinLocalConversationForkStore
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        func open() throws -> ModelContainer {
            let schema = Schema([ChatRecords.self, ChatMessages.self, HanlinLocalForkReceipt.self])
            return try ModelContainer(for: schema, configurations: ModelConfiguration(
                url: root.appending(path: "local.store"), cloudKitDatabase: .none))
        }
        let sourceID = UUID(), roles = ["user", "search", "error", "information", "assistant"]
        let config = HanlinApplicationConfiguration.hanlin
        let scope = try config.namespace(conversationID: sourceID, temporary: false)
        let targetID: UUID
        do {
            let db = try open()
            let source = ChatRecords(id: sourceID, name: "Original", type: "chat")
            let rows = roles.enumerated().map { index, role in
                ChatMessages(role: role, text: "ראיה " + role, searchEngine: role == "search" ? "provider-name" : nil,
                    timestamp: Date(timeIntervalSince1970: Double(index + 1)))
            }
            rows[1].agentRunJSON = "never replay"
            source.messages = rows
            db.mainContext.insert(source)
            try db.mainContext.save()
            func fork(_ id: UUID, _ revision: UInt64) throws -> UUID {
                let request = HanlinConversationForkRequest(namespace: scope, sourceID: sourceID,
                    sourceRevision: revision, messageID: id, requestID: UUID())
                return try Store.commit(request, in: db, configuration: config,
                    readDocument: { _ in throw HanlinHostError.denied }, validate: {}).targetID
            }
            let initial = try Store.history(sourceID, in: db.mainContext).revision
            for row in rows[1...3] {
                do {
                    _ = try fork(row.id, initial)
                    Issue.record("A display row was selected as the fork boundary")
                } catch HanlinConversationForkError.invalidUserMessage {}
            }
            for edit in 0..<2 {
                let revision = try Store.history(sourceID, in: db.mainContext).revision
                if edit == 0 { rows[1].searchEngine = "updated" } else { rows[1].text = "updated search" }
                try db.mainContext.save()
                do {
                    _ = try fork(rows[4].id, revision)
                    Issue.record("A display edit bypassed source revision validation")
                } catch HanlinConversationForkError.staleSource {}
            }
            targetID = try fork(rows[4].id, Store.history(sourceID, in: db.mainContext).revision)
            #expect(rows.allSatisfy { $0.forkDisplayOnly == nil })
            #expect(HanlinConversationStreamProjection.requestMessages(from: rows, limit: 5).map(\.role) == roles)
        }
        let db = try open()
        let target = try Store.history(targetID, in: db.mainContext)
        #expect(target.rows.compactMap(\.role) == roles)
        #expect(target.rows.map { $0.forkDisplayOnly == true } == [false, true, true, true, false])
        #expect(target.rows[1].searchEngine == "updated" && target.rows[1].agentRunJSON == nil)
        let input = HanlinConversationStreamProjection.requestMessages(from: target.rows, limit: 2)
        #expect(input.map(\.role) == ["user", "assistant"])
        var visible = target.rows
        let retried = ChatTurnStateOperations.cleanupTurnForRetry(targetMessage: target.rows[2], chatTemps: &visible)
        #expect(!retried && visible.count == roles.count)
        let shared = root.appending(path: "shared")
        let host = try Host(shared, space: targetID.uuidString)
        let exported = try await HanlinLegacyConversationExporter.export(target.source, namespace: host.store.context.namespace)
        _ = try await exported.importAndVerify(into: host.store)
        let receiver = try Host(shared)
        let page = try await receiver.installation.transcriptPage(conversationID: targetID, originApp: "hanlin")
        #expect(page.rows.map { $0.snapshot.role } == roles)
        #expect(page.rows.map { $0.snapshot.text } == target.rows.compactMap(\.text))
        #expect(page.rows[1].snapshot.searchEngine == "updated")
        #expect(page.rows.allSatisfy { $0.snapshot.agentRunJSON == nil && $0.message.executionReferences.isEmpty })
    }

    @Test func actualSwiftDataExportProjectsDisplayAndRetainsOriginalContent() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let id = UUID(), group = UUID(), date = Date(timeIntervalSince1970: 1_700_000_000)
        let host = try Host(directory, space: id.uuidString)
        let container = try ModelContainer(for: ChatRecords.self, ChatMessages.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let context = container.mainContext
        let conversation = ChatRecords(id: id, name: "Original", type: "chat")
        context.insert(conversation)
        let message = ChatMessages(role: "assistant", text: "Original answer", groupID: group,
            timestamp: date, record: conversation)
        message.reasoning = "Original reasoning"
        message.reasoningTime = "1.25"
        message.modelName = "saved-model"
        message.modelDisplayName = "Original model"
        message.modelFinishReason = "stop"
        message.document_text = "Original excerpt"
        message.images = try JSONEncoder().encode([Data([3, 4, 5])])
        message.resources = [.init(icon: "book", title: "Origin", link: "host-only://source/opaque")]
        message.documents = ["file:///host-only/source.pdf"]
        message.htmlContent = "<a href='host-only://action'>old action</a>"
        message.nativeUIBlocksJSON = #"{"action":"historical"}"#
        message.toolContent = #"{"tool":"old command"}"#
        message.agentRunJSON = #"{"approval":"historical"}"#
        context.insert(message)
        conversation.messages = [message]
        try context.save()

        let export = try await HanlinLegacyConversationExporter.export(conversation, namespace: host.store.context.namespace)
        _ = try await export.importAndVerify(into: host.store)
        // A receiving scene uses its own space while the original export retains the UUID space.
        let receiving = try Host(directory)
        let page = try await receiving.installation.transcriptPage(conversationID: id, originApp: "hanlin")
        let row = try #require(page.rows.first)
        #expect(page.rows.count == 1 && page.nextCursor == nil)
        #expect(row.message == export.migration.messages.first)
        #expect(row.message.attachments == export.attachments.map(\.reference))
        #expect(row.message.citations.first?.reference == "host-only://source/opaque")
        let snapshot = row.snapshot
        #expect(snapshot.id == message.id && snapshot.groupID == group && snapshot.timestamp == date)
        #expect(snapshot.role == "assistant" && snapshot.text == "Original answer" && snapshot.reasoning == "Original reasoning")
        #expect(snapshot.reasoningTime == "1.25" && snapshot.modelDisplayName == "Original model")
        #expect(snapshot.modelName == "saved-model" && snapshot.finishReason == "stop")
        #expect(snapshot.documentText == "Original excerpt")
        #expect(try snapshot.decodedImageData() == [Data([3, 4, 5])])
        #expect(snapshot.resources.isEmpty && snapshot.documents.isEmpty && snapshot.capabilityAttachments.isEmpty)
        #expect(snapshot.html == nil && snapshot.nativeUIBlocksJSON == nil && snapshot.agentRunJSON == nil && snapshot.toolContent == nil)

        let foreign = try Host(directory, app: "other")
        let foreignPage = try await foreign.installation.transcriptPage(conversationID: id, originApp: "hanlin")
        let foreignRow = try #require(foreignPage.rows.first)
        #expect(foreignRow.message == row.message && foreignRow.snapshot.text == snapshot.text)
        #expect(foreignRow.snapshot.groupID == message.id && foreignRow.snapshot.imageData == nil)
        #expect(foreignRow.snapshot.modelDisplayName == nil && foreignRow.snapshot.reasoningTime == nil)
        let summary = try #require(await host.store.conversation(id))
        #expect(summary.memberships.count == 1 && !context.hasChanges)

        // A valid v1 body under a future version, or with a conflicting canonical
        // timestamp, must not promote even one of its otherwise readable rich fields.
        let body = try #require(row.message.legacyPayload)
        var malformedImageFields = try JSONDecoder().decode([String: Data].self, from: body)
        malformedImageFields["images"] = try JSONEncoder().encode(Data([0xff, 0x00]))
        let malformedImages = try JSONEncoder().encode(malformedImageFields)
        let inputs = [("2", date, body), ("1", date.addingTimeInterval(10), body), ("1", date, malformedImages)]
        let variants = inputs.map { version, timestamp, payload in
            HanlinSharedConversationMessage(id: UUID(), namespace: host.store.context.namespace, role: .assistant,
                createdAt: timestamp, text: row.message.text, reasoning: row.message.reasoning,
                legacyPayload: payload, legacyMediaType: "application/vnd.hanlin.legacy-message+json;version=" + version)
        }
        let updated = try await host.append(variants, to: summary)
        let updatedPage = try await receiving.installation.transcriptPage(conversationID: id, originApp: "hanlin",
            expectedRevision: updated.revision)
        let appended = updatedPage.rows.dropFirst()
        #expect(appended.map(\.message) == variants)
        for fallback in appended {
            #expect(fallback.snapshot.groupID == fallback.message.id && fallback.snapshot.timestamp == fallback.message.createdAt)
            #expect(fallback.snapshot.modelDisplayName == nil && fallback.snapshot.imageData == nil)
        }
    }

    @Test func malformedAndFuturePayloadsRetainCanonicalBytesReferencesAndIdentity() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let host = try Host(directory)
        let id = UUID(), run = UUID(), date = Date(timeIntervalSince1970: 1_710_000_000)
        let namespace = host.store.context.namespace
        _ = try await host.store.createConversation(id: id, title: "Canonical", createdAt: date)
        let record = HanlinConversationRecord(namespace: namespace, conversationID: id, revision: 0,
            entries: [.init(runID: run, step: 0, sequence: 0, timestamp: date, payload: .text("Receipt"))])
        try await host.store.saveExecutionRecord(record, replacing: nil)
        let summary = try #require(await host.store.conversation(id))
        let reference = HanlinSharedExecutionReference(runID: run, sequence: 0)
        let messages = [("1", Data([0xff, 0, 1])), ("2", Data(#"{"future":"ignored"}"#.utf8))].map { version, bytes in
            HanlinSharedConversationMessage(id: UUID(), namespace: namespace, role: .tool, createdAt: date,
                text: "Canonical result", reasoning: "Canonical reasoning", citations: [.init(title: "Citation", reference: "host-only://open")],
                executionReferences: [reference], legacyPayload: bytes,
                legacyMediaType: "application/vnd.hanlin.legacy-message+json;version=" + version)
        }
        _ = try await host.append(messages, to: summary)
        let page = try await host.installation.transcriptPage(conversationID: id, originApp: "hanlin")
        #expect(page.rows.map(\.message) == messages)
        for row in page.rows {
            #expect(row.snapshot.id == row.message.id && row.snapshot.groupID == row.message.id)
            #expect(row.snapshot.timestamp == date && row.snapshot.role == "tool")
            #expect(row.snapshot.text == "Canonical result" && row.snapshot.reasoning == "Canonical reasoning")
            #expect(row.snapshot.resources.isEmpty && row.snapshot.agentRunJSON == nil && row.snapshot.toolContent == nil)
        }
    }

    @Test func cursorsCannotCrossConversationInstallationOrRevision() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let host = try Host(directory), otherScene = try Host(directory)
        let id = UUID(), otherID = UUID()
        let summary = try await host.store.createConversation(id: id, title: "Stable order", createdAt: .now)
        _ = try await host.store.createConversation(id: otherID, title: "Other", createdAt: .now)
        let messages = ["First", "Second", "Third"].map {
            HanlinSharedConversationMessage(id: UUID(), namespace: host.store.context.namespace,
                role: .user, createdAt: .now, text: $0)
        }
        let saved = try await host.append(Array(messages.prefix(2)), to: summary)
        let first = try await host.installation.transcriptPage(conversationID: id, originApp: "hanlin",
            expectedRevision: saved.revision, limit: 1)
        let cursor = try #require(first.nextCursor)
        let second = try await host.installation.transcriptPage(conversationID: id, originApp: "hanlin", after: cursor)
        #expect((first.rows + second.rows).map(\.id) == messages.prefix(2).map(\.id))
        #expect(second.nextCursor == nil)
        await #expect(throws: HanlinHostError.staleContext) {
            _ = try await host.installation.transcriptPage(conversationID: otherID, originApp: "hanlin", after: cursor)
        }
        await #expect(throws: HanlinHostError.staleContext) {
            _ = try await otherScene.installation.transcriptPage(conversationID: id, originApp: "hanlin", after: cursor)
        }
        _ = try await host.append([messages[2]], to: saved)
        await #expect(throws: HanlinHostError.storeConflict) {
            _ = try await host.installation.transcriptPage(conversationID: id, originApp: "hanlin", after: cursor)
        }
        await #expect(throws: HanlinHostError.storeConflict) {
            _ = try await host.installation.transcriptPage(conversationID: id, originApp: "hanlin", expectedRevision: saved.revision)
        }
        let fresh = try await host.installation.transcriptPage(conversationID: id, originApp: "hanlin")
        #expect(fresh.rows.map(\.id) == messages.map(\.id))
    }

    @Test func transcriptCursorRejectsRepublishedConversationAtTheSameRevision() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let id = UUID(), owner = try Host(directory, space: id.uuidString), reader = try Host(directory, app: "reader")
        let store = owner.store, origin = store.context.namespace
        let container = try ModelContainer(for: ChatRecords.self, ChatMessages.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let context = container.mainContext, start = Date(timeIntervalSince1970: 1_700_000_000)
        let original = ChatRecords(id: id, name: "Published", type: "chat")
        context.insert(original)
        let first = ChatMessages(role: "user", text: "First", groupID: UUID(), timestamp: start, record: original)
        let second = ChatMessages(role: "assistant", text: "Second", groupID: UUID(),
            timestamp: start.addingTimeInterval(1), record: original)
        context.insert(first)
        context.insert(second)
        original.messages = [first, second]
        try context.save()
        let export = try await HanlinLegacyConversationExporter.export(original, namespace: origin)
        let permit = try await store.admitLegacyWrite(for: id, origin: origin)
        let prepared = try await store.prepareLegacyCutover(permit, migrationID: export.migration.migrationID)
        let receipt = try await store.withLegacyCutoverImport(prepared) { try await export.importAndVerify(into: store) }
        let hidden = try await reader.installation.coordinator.history(.init(search: "Published"))
        #expect(hidden.conversations.isEmpty)
        await #expect(throws: HanlinHostError.staleContext) {
            _ = try await reader.installation.transcriptPage(conversationID: id, originApp: origin.app)
        }
        try await store.finishLegacyCutover(prepared, verified: receipt)
        let page = try await reader.installation.transcriptPage(conversationID: id, originApp: origin.app, limit: 1)
        #expect(page.rows.map(\.id) == [first.id])
        let cursor = try #require(page.nextCursor)

        let rolled = try await store.rollbackLegacyCutover(prepared, replacing: page.revision)
        let state = try await store.legacyCutover(for: id, origin: origin)
        let restored = try await HanlinLegacyConversationExporter.export(original, namespace: origin)
        try await store.resumeLegacyWrites(after: state, rolledBack: rolled, restoredSource: restored.migration)
        let next = try await store.admitLegacyWrite(for: id, origin: origin)
        try store.withLegacyWrite(next) {
            second.text = "Edited after rollback"
            try context.save()
        }
        let resumed = try await store.legacyCutover(for: id, origin: origin)
        let operation = try HanlinLegacyConversationExport.migrationID(for: id, generation: resumed.generation)
        let edited = try await HanlinLegacyConversationExporter.export(original, namespace: origin, migrationID: operation)
        let preparedAgain = try await store.prepareLegacyCutover(next, migrationID: operation)
        let verified = try await store.withLegacyCutoverImport(preparedAgain) { try await edited.importAndVerify(into: store) }
        try await store.finishLegacyCutover(preparedAgain, verified: verified)
        let visible = try await reader.installation.coordinator.history(.init(search: "Published"))
        #expect(visible.conversations.map(\.id) == [id])
        await #expect(throws: HanlinHostError.storeConflict) {
            _ = try await reader.installation.transcriptPage(conversationID: id, originApp: origin.app, after: cursor)
        }
        let fresh = try await reader.installation.transcriptPage(conversationID: id, originApp: origin.app)
        #expect(page.revision == 0 && fresh.revision == 0)
        #expect(fresh.rows.map(\.message) == edited.migration.messages)
        #expect(fresh.rows.last?.snapshot.text == "Edited after rollback")
    }

    @Test func authorizedReaderHonorsOriginAccountMembershipAndLeaseRevocation() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let owner = try Host(directory), reader = try Host(directory, app: "reader")
        let otherAccount = try Host(directory, account: "different")
        let id = UUID()
        let summary = try await owner.store.createConversation(id: id, title: "Scoped", createdAt: .now)
        let saved = try await owner.append([.init(id: UUID(), namespace: owner.store.context.namespace, role: .user,
            createdAt: .now, text: "Scoped content")], to: summary)
        let page = try await reader.installation.transcriptPage(conversationID: id, originApp: "hanlin")
        #expect(page.rows.first?.snapshot.text == "Scoped content")
        await #expect(throws: HanlinHostError.staleContext) {
            _ = try await reader.installation.transcriptPage(conversationID: id, originApp: "reader")
        }
        await #expect(throws: HanlinHostError.staleContext) {
            _ = try await otherAccount.installation.transcriptPage(conversationID: id, originApp: "hanlin")
        }
        try await owner.store.revokeMembership(id, namespace: reader.store.context.namespace, replacing: saved.revision)
        await #expect(throws: HanlinHostError.denied) {
            _ = try await reader.installation.transcriptPage(conversationID: id, originApp: "hanlin")
        }
        owner.installation.invalidate()
        await #expect(throws: HanlinHostError.staleContext) {
            _ = try await owner.installation.transcriptPage(conversationID: id, originApp: "hanlin")
        }
    }

    @Test func sqliteByteBudgetTruncationAdvancesOverExactlyTheReturnedRows() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let host = try Host(directory, limits: .init(maximumMessageBytes: 2_048, maximumPageBytes: 2_048))
        let id = UUID()
        let summary = try await host.store.createConversation(id: id, title: "Bounded", createdAt: .now)
        let messages = (0..<3).map { index in
            HanlinSharedConversationMessage(id: UUID(), namespace: host.store.context.namespace, role: .user,
                createdAt: .now, text: String(repeating: "x", count: 1_100) + String(index))
        }
        _ = try await host.append(messages, to: summary)
        var cursor: HanlinSharedTranscriptCursor?
        for message in messages {
            let page = try await host.installation.transcriptPage(conversationID: id, originApp: "hanlin",
                after: cursor, limit: 200)
            #expect(page.rows.map(\.id) == [message.id])
            cursor = page.nextCursor
        }
        #expect(cursor == nil)
        await #expect(throws: HanlinHostError.invalidArguments) {
            _ = try await host.installation.transcriptPage(conversationID: id, originApp: "hanlin", limit: 201)
        }
    }
}
