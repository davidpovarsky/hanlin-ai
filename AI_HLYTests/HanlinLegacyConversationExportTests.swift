import Foundation
import HanlinHostContracts
import HanlinPersistenceAdapters
import SwiftData
import Testing
@testable import AI_Hanlin

/// These fixtures use the original SwiftData models and the actual canonical SQLite store.
/// They deliberately avoid constructing AppContext or starting any Session/tool execution.
@MainActor
@Suite("Original SwiftData shared-history export", .serialized)
struct HanlinLegacyConversationExportTests {
    private struct Fixture {
        let container: ModelContainer
        let original: ChatRecords
        let namespace: HanlinConversationNamespace
        let rows: [ChatMessages]
    }

    private func fixture(messageCount: Int = 2, rich: Bool = false) throws -> Fixture {
        let container = try ModelContainer(for: ChatRecords.self, ChatMessages.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let context = container.mainContext
        context.autosaveEnabled = false
        let id = UUID(), date = Date(timeIntervalSince1970: 1_700_000_000)
        let namespace = try HanlinConversationNamespace(app: "hanlin", account: "fixture-account",
            workspace: "fixture-workspace", space: id.uuidString)
        let original = ChatRecords(id: id, name: "שיחה מקורית e\u{301}", type: "chat",
            description: "Original metadata", lastEdited: date.addingTimeInterval(-60),
            isPinned: true, input: "Draft kept at origin", temperature: 0.4, topP: 0.8,
            maxTokens: 2_048, maxMessagesNum: 37, systemMessage: "Original system text")
        original.selectedModelID = UUID()
        original.metadataWasManuallyEdited = true
        original.capabilityDraftData = Data([0, 255, 17])
        original.agentCreationDraftData = Data(#"{"futureAgentDraft":42}"#.utf8)
        original.presentationAssignmentData = Data(#"{"unknownPresentationVersion":999}"#.utf8)
        original.agentChildStorageGeneration = UUID()
        context.insert(original)
        var rows: [ChatMessages] = []
        for index in 0..<messageCount {
            let row = ChatMessages(role: index == 0 ? "user" : "assistant",
                text: "Original message \(index)", groupID: UUID(),
                timestamp: date.addingTimeInterval(Double(index)), record: original)
            context.insert(row); rows.append(row)
        }
        original.messages = rows
        if rich, let row = rows.last {
            row.translatedText = "Original translated text"
            row.reasoning = "Original visible reasoning"
            row.reasoningTime = "1.25"
            row.reasoningExpanded = nil
            row.toolContent = #"{"originalToolResult":"inert"}"#
            row.toolName = "original-host-tool"
            row.toolContentExpanded = true
            // Assign these actual persisted properties; the legacy initializer does not set both.
            row.images_text = "Original image OCR"
            row.document_text = "Original extracted document"
            row.documents = ["file:///original-host-only/private-document.pdf"]
            row.resources = [.init(icon: "doc", title: "Original citation", link: "host-only://original/document")]
            row.searchEngine = "original-engine"
            row.images = try JSONEncoder().encode([Data([137, 80, 78, 71, 0, 255])])
            row.audioData = try JSONEncoder().encode([AudioAsset(data: Data([1, 2, 3, 254]),
                fileName: "original.m4a", fileType: "m4a", modelName: "original-voice", duration: 1.5)])
            row.routeInfoData = Data([255, 0, 7])
            row.mailMessageData = Data(#"{"opaqueMail":"kept"}"#.utf8)
            row.capabilityAttachmentsData = Data(#"{"futureAttachments":999}"#.utf8)
            row.presentationSnapshotData = Data([4, 0, 255])
            row.nativeUIBlocksJSON = #"{"unknownUIVersion":999,"action":"inert"}"#
            row.agentRunJSON = #"{"unknownRunVersion":999,"grant":"never-restored"}"#
            row.modelName = "original-model:provider"
            row.modelDisplayName = "Original model"
            row.modelFinishReason = "stop"
            row.htmlContent = "<p>Original HTML</p>"
            row.codeBlockData = [CodeBlock(codeType: "python", code: "1 + 1", output: "2")]
            row.events = [EventItem(type: "calendar", title: "Original event")]
            row.audioExpanded = nil
            row.showCanvas = true
            original.canvas = .init(title: "Original canvas", content: "Keep this text", type: "note")
            let record = HanlinConversationRecord(namespace: namespace, conversationID: id, revision: 7,
                model: .init(provider: "original-provider", modelID: "original-model"), draft: "SDK draft",
                entries: [.init(runID: UUID(), step: 0, sequence: 0, timestamp: date,
                    payload: .text("Original durable assistant"))])
            original.agentSDKRecordData = try JSONEncoder().encode(record)
            let childID = UUID()
            let childNamespace = try HanlinConversationNamespace(app: namespace.app, account: namespace.account,
                workspace: namespace.workspace, space: "original-child-" + childID.uuidString)
            let child = HanlinConversationRecord(namespace: childNamespace, conversationID: childID, revision: 3,
                entries: [.init(runID: UUID(), step: 0, sequence: 0, timestamp: date,
                    payload: .text("Original team child"))])
            original.agentChildSDKRecordsData = try JSONEncoder().encode([childID: child])
        }
        try context.save()
        #expect(!context.hasChanges)
        return .init(container: container, original: original, namespace: namespace, rows: rows)
    }

    private func directory() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("HanlinLegacyExport-" + UUID().uuidString)
    }

    private func store(_ path: URL, namespace: HanlinConversationNamespace) throws -> HanlinSQLiteConversationStore {
        let context = HanlinHostContext(namespace: namespace, sceneID: UUID(), generation: UUID())
        let access = try HanlinSharedConversationAccess(verifiedContext: context, isTemporary: false, isPrivate: false)
        return try HanlinSQLiteConversationStore(directory: path, access: access)
    }

    private func object(_ data: Data) throws -> [String: Any] {
        try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    private func metadata(_ value: HanlinLegacyConversationExport) throws -> [String: Any] {
        try object(#require(value.migration.legacyPayload))
    }

    private func envelope(_ message: HanlinSharedConversationMessage) throws -> [String: Data] {
        try JSONDecoder().decode([String: Data].self, from: #require(message.legacyPayload))
    }

    private func data(_ object: [String: Any], _ key: String) -> Data? {
        guard let value = object[key] as? String else { return nil }
        return Data(base64Encoded: value)
    }

    private func expectFailure(_ expected: HanlinHostError,
                               _ operation: @MainActor () async throws -> Void) async {
        do { try await operation(); Issue.record("Expected \(expected), operation unexpectedly succeeded") }
        catch { #expect(error as? HanlinHostError == expected) }
    }

    @Test
    func richOriginalRowsPreserveRawBytesIDsTimestampsAndHistoricalChildren() async throws {
        let f = try fixture(rich: true), id = try #require(f.original.id)
        let value = try await HanlinLegacyConversationExporter.export(f.original, namespace: f.namespace)
        let second = try await HanlinLegacyConversationExporter.export(f.original, namespace: f.namespace)
        let migration = value.migration
        #expect(migration.conversationID == id && migration.origin == f.namespace)
        #expect(migration.messages.map(\.id) == f.rows.map(\.id))
        #expect(migration.messages.map(\.createdAt) == f.rows.map(\.timestamp))
        #expect(migration.createdAt == f.rows[0].timestamp)
        #expect(migration.updatedAt == f.rows[1].timestamp)
        #expect(migration.sourceFingerprint == second.migration.sourceFingerprint)
        #expect(migration == second.migration)
        #expect(value.attachments.map(\.reference) == second.attachments.map(\.reference))
        #expect(value.attachments.count == 2)
        #expect(value.attachments.map(\.data) == [Data([137, 80, 78, 71, 0, 255]), Data([1, 2, 3, 254])])

        let row = f.rows[1], exported = migration.messages[1]
        #expect(exported.text == row.text && exported.reasoning == row.reasoning)
        #expect(exported.citations.first?.reference == "host-only://original/document")
        #expect(exported.attachments == value.attachments.map(\.reference))
        #expect(exported.model?.provider == "legacy-unresolved")
        let fields = try envelope(exported), scalars = try object(#require(fields["originalScalars"]))
        #expect(fields["audioData"] == row.audioData)
        #expect(fields["routeInfoData"] == row.routeInfoData)
        #expect(fields["mailMessageData"] == row.mailMessageData)
        #expect(fields["capabilityAttachmentsData"] == row.capabilityAttachmentsData)
        #expect(fields["presentationSnapshotData"] == row.presentationSnapshotData)
        #expect(try JSONDecoder().decode(Data?.self, from: #require(fields["images"])) == row.images)
        #expect(scalars["translatedText"] as? String == row.translatedText)
        #expect(scalars["imagesText"] as? String == row.images_text)
        #expect(scalars["documents"] as? [String] == row.documents)
        #expect(scalars["reasoningExpanded"] == nil && scalars["audioExpanded"] == nil)
        #expect(try JSONDecoder().decode(String?.self, from: #require(fields["nativeUIBlocksJSON"])) == row.nativeUIBlocksJSON)
        #expect(try JSONDecoder().decode(String?.self, from: #require(fields["agentRunJSON"])) == row.agentRunJSON)
        #expect(try JSONDecoder().decode(String?.self, from: #require(fields["documentText"])) == row.document_text)

        let original = try metadata(value)
        #expect(original["isPinned"] as? Bool == true)
        #expect(original["draft"] as? String == f.original.input)
        #expect(original["lastEdited"] as? Double == f.original.lastEdited.timeIntervalSinceReferenceDate)
        #expect(data(original, "originalRecord") == f.original.agentSDKRecordData)
        #expect(data(original, "originalChildRecords") == f.original.agentChildSDKRecordsData)
        #expect(data(original, "presentationAssignmentData") == f.original.presentationAssignmentData)
        #expect(data(original, "agentCreationDraftData") == f.original.agentCreationDraftData)
        let root = try JSONDecoder().decode(HanlinConversationRecord.self, from: #require(f.original.agentSDKRecordData))
        let children = try JSONDecoder().decode([UUID: HanlinConversationRecord].self,
            from: #require(f.original.agentChildSDKRecordsData))
        #expect(migration.executionRecords == [root])
        #expect(Set(migration.historicalChildRecords) == Set(children.values))
        #expect(migration.historicalChildRecords.first?.conversationID != id)
        #expect(migration.historicalChildRecords.first?.namespace.space != f.namespace.space)
        #expect(!f.container.mainContext.hasChanges)
    }

    @Test
    func repeatedImportReadbackAndRollbackKeepTheActualSwiftDataSource() async throws {
        let f = try fixture(rich: true), path = directory()
        defer { try? FileManager.default.removeItem(at: path) }
        let source = try await HanlinLegacyConversationExporter.export(f.original, namespace: f.namespace)
        let shared = try store(path, namespace: f.namespace)
        let first = try await source.importAndVerify(into: shared)
        let second = try await source.importAndVerify(into: shared)
        #expect(first == second && first.messageCount == f.rows.count)
        #expect(first.executionRecordCount == 2)
        #expect(try await shared.messages(source.migration.conversationID, after: nil, limit: 100).messages == source.migration.messages)
        for attachment in source.attachments {
            #expect(try await shared.attachment(attachment.reference, in: source.migration.conversationID) == attachment.data)
        }
        let checkpoint = try #require(await shared.migrationCheckpoint(source.migration.migrationID))
        #expect(try JSONDecoder().decode(HanlinSharedConversationMigration.self, from: checkpoint) == source.migration)
        let rollback = try await shared.rollbackMigration(source.migration.migrationID, replacing: 0)
        #expect(rollback.state == .rolledBack)
        #expect(try await shared.conversation(source.migration.conversationID) == nil)
        #expect(try await shared.migrationCheckpoint(source.migration.migrationID) == checkpoint)
        #expect(try await source.importAndVerify(into: shared) == first)
        let verification = ModelContext(f.container)
        let stored = try verification.fetch(FetchDescriptor<ChatRecords>())
        let messages = try verification.fetch(FetchDescriptor<ChatMessages>())
        #expect(stored.count == 1 && stored[0].id == f.original.id)
        #expect(Set(messages.map(\.id)) == Set(f.rows.map(\.id)))
        #expect(stored[0].agentSDKRecordData == f.original.agentSDKRecordData)
        #expect(stored[0].agentChildSDKRecordsData == f.original.agentChildSDKRecordsData)
        #expect(stored[0].input == "Draft kept at origin")
        #expect(!f.container.mainContext.hasChanges)
    }

    @Test
    func changedSavedSourceConflictsWithoutReplacingImportedHistory() async throws {
        let f = try fixture(), path = directory()
        defer { try? FileManager.default.removeItem(at: path) }
        let first = try await HanlinLegacyConversationExporter.export(f.original, namespace: f.namespace)
        let shared = try store(path, namespace: f.namespace)
        _ = try await first.importAndVerify(into: shared)
        f.rows[0].text = "Explicitly edited original source"
        try f.container.mainContext.save()
        let changed = try await HanlinLegacyConversationExporter.export(f.original, namespace: f.namespace)
        #expect(changed.migration.migrationID == first.migration.migrationID)
        #expect(changed.migration.sourceFingerprint != first.migration.sourceFingerprint)
        await expectFailure(.idempotencyConflict) { _ = try await changed.importAndVerify(into: shared) }
        #expect(try await shared.messages(first.migration.conversationID, after: nil, limit: 100).messages == first.migration.messages)
        #expect(f.rows[0].text == "Explicitly edited original source")
        #expect(!f.container.mainContext.hasChanges)
    }

    @Test
    func unsavedDirtyMissingIdentityAndTemporarySourcesAreRejectedWithoutSaving() async throws {
        let f = try fixture(messageCount: 0), id = try #require(f.original.id)
        let detached = ChatRecords(id: id, name: "Detached", type: "chat")
        await expectFailure(.invalidContext) {
            _ = try await HanlinLegacyConversationExporter.export(detached, namespace: f.namespace)
        }
        let unsaved = ChatRecords(id: id, name: "Inserted but unsaved", type: "chat")
        f.container.mainContext.insert(unsaved)
        await expectFailure(.invalidContext) {
            _ = try await HanlinLegacyConversationExporter.export(unsaved, namespace: f.namespace)
        }
        #expect(f.container.mainContext.hasChanges)
        f.container.mainContext.delete(unsaved)
        try f.container.mainContext.save()

        f.original.input = "Dirty draft must not be implicitly saved"
        await expectFailure(.invalidContext) {
            _ = try await HanlinLegacyConversationExporter.export(f.original, namespace: f.namespace)
        }
        #expect(f.container.mainContext.hasChanges)
        #expect(f.original.input == "Dirty draft must not be implicitly saved")
        try f.container.mainContext.save()
        let temporary = try HanlinConversationNamespace(app: f.namespace.app, account: f.namespace.account,
            workspace: f.namespace.workspace, space: "temporary-" + id.uuidString)
        await expectFailure(.invalidContext) {
            _ = try await HanlinLegacyConversationExporter.export(f.original, namespace: temporary)
        }
        f.original.id = nil
        try f.container.mainContext.save()
        await expectFailure(.invalidContext) {
            _ = try await HanlinLegacyConversationExporter.export(f.original, namespace: f.namespace)
        }
        #expect(f.original.id == nil && !f.container.mainContext.hasChanges)
    }

    @Test
    func countAndByteLimitsIncludeEmptyHistoryAndTheCompleteMigrationEnvelope() async throws {
        let empty = try fixture(messageCount: 0)
        empty.original.input = String(repeating: "x", count: 4_096)
        try empty.container.mainContext.save()
        await expectFailure(.storageLimitExceeded) {
            _ = try await HanlinLegacyConversationExporter.export(empty.original, namespace: empty.namespace, maximumInlineBytes: 1_024)
        }
        #expect(empty.original.input?.utf8.count == 4_096 && !empty.container.mainContext.hasChanges)
        let f = try fixture()
        let complete = try await HanlinLegacyConversationExporter.export(f.original, namespace: f.namespace)
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        let encodedBytes = try encoder.encode(complete.migration).count
        await expectFailure(.storageLimitExceeded) {
            _ = try await HanlinLegacyConversationExporter.export(f.original, namespace: f.namespace,
                maximumInlineBytes: encodedBytes - 1)
        }
        await expectFailure(.storageLimitExceeded) {
            _ = try await HanlinLegacyConversationExporter.export(f.original, namespace: f.namespace, maximumMessages: 1)
        }
        await expectFailure(.invalidArguments) {
            _ = try await HanlinLegacyConversationExporter.export(f.original, namespace: f.namespace, maximumMessages: 0)
        }
        #expect(f.original.messages?.count == 2 && !f.container.mainContext.hasChanges)
    }

    @Test
    func malformedOpaquePayloadsRemainReadableAndRetainExactOriginalBytes() async throws {
        let f = try fixture(messageCount: 1), row = f.rows[0], path = directory()
        defer { try? FileManager.default.removeItem(at: path) }
        let malformed = Data([255, 0, 42]), malformedJSON = Data("{ unfinished".utf8)
        f.original.agentSDKRecordData = malformedJSON
        f.original.agentChildSDKRecordsData = malformed
        row.role = "unknown-future-role"
        row.text = "Readable original fallback"
        row.images = malformedJSON
        row.audioData = malformed
        row.routeInfoData = malformedJSON
        row.capabilityAttachmentsData = malformed
        row.presentationSnapshotData = malformed
        row.nativeUIBlocksJSON = "{ future-native-UI"
        row.agentRunJSON = "{ future-run"
        try f.container.mainContext.save()
        let value = try await HanlinLegacyConversationExporter.export(f.original, namespace: f.namespace)
        #expect(value.migration.executionRecords.isEmpty && value.migration.historicalChildRecords.isEmpty)
        #expect(value.attachments.isEmpty)
        let message = try #require(value.migration.messages.first)
        #expect(message.id == row.id && message.role == .system && message.text == "Readable original fallback")
        let fields = try envelope(message), scalars = try object(#require(fields["originalScalars"]))
        #expect(scalars["role"] as? String == "unknown-future-role")
        #expect(fields["audioData"] == malformed && fields["routeInfoData"] == malformedJSON)
        #expect(try JSONDecoder().decode(Data?.self, from: #require(fields["images"])) == malformedJSON)
        #expect(data(try metadata(value), "originalRecord") == malformedJSON)
        #expect(data(try metadata(value), "originalChildRecords") == malformed)
        let shared = try store(path, namespace: f.namespace)
        _ = try await value.importAndVerify(into: shared)
        #expect(try await shared.messages(value.migration.conversationID, after: nil, limit: 10).messages == value.migration.messages)
        #expect(try await shared.executionRecords(value.migration.conversationID).isEmpty)
        #expect(row.audioData == malformed && !f.container.mainContext.hasChanges)
    }

    @Test
    func futureRecordVersionsStayInertButCannotBypassOriginalIdentity() async throws {
        let f = try fixture(messageCount: 1), id = try #require(f.original.id)
        let root = HanlinConversationRecord(formatVersion: 999, namespace: f.namespace,
            conversationID: id, revision: 2, draft: "Future root")
        let childID = UUID()
        let childNamespace = try HanlinConversationNamespace(app: f.namespace.app, account: f.namespace.account,
            workspace: f.namespace.workspace, space: "future-child-" + childID.uuidString)
        let child = HanlinConversationRecord(formatVersion: 999, namespace: childNamespace,
            conversationID: childID, revision: 1, draft: "Future child")
        let rootBytes = try JSONEncoder().encode(root), childBytes = try JSONEncoder().encode([childID: child])
        f.original.agentSDKRecordData = rootBytes
        f.original.agentChildSDKRecordsData = childBytes
        try f.container.mainContext.save()
        let value = try await HanlinLegacyConversationExporter.export(f.original, namespace: f.namespace)
        #expect(value.migration.executionRecords.isEmpty && value.migration.historicalChildRecords.isEmpty)
        #expect(data(try metadata(value), "originalRecord") == rootBytes)
        #expect(data(try metadata(value), "originalChildRecords") == childBytes)
        #expect(value.migration.messages.first?.text == f.rows[0].text)


        // A supported outer record can also contain a future profile schema. Its original
        // identity is still checked, while unsupported execution metadata remains inert.
        var futureProfile = HanlinAgentProfile(name: "Future profile",
            model: .init(provider: "fixture", modelID: "model"))
        futureProfile.schemaVersion = 999
        let profiledRoot = HanlinConversationRecord(namespace: f.namespace, conversationID: id, revision: 2,
            agentProfileSnapshots: [futureProfile.id: futureProfile])
        let profiledChild = HanlinConversationRecord(namespace: childNamespace, conversationID: childID, revision: 1,
            agentProfileSnapshots: [futureProfile.id: futureProfile])
        let profiledRootBytes = try JSONEncoder().encode(profiledRoot)
        let profiledChildBytes = try JSONEncoder().encode([childID: profiledChild])
        f.original.agentSDKRecordData = profiledRootBytes
        f.original.agentChildSDKRecordsData = profiledChildBytes
        try f.container.mainContext.save()
        let profiled = try await HanlinLegacyConversationExporter.export(f.original, namespace: f.namespace)
        #expect(profiled.migration.executionRecords.isEmpty && profiled.migration.historicalChildRecords.isEmpty)
        #expect(data(try metadata(profiled), "originalRecord") == profiledRootBytes)
        #expect(data(try metadata(profiled), "originalChildRecords") == profiledChildBytes)
        #expect(profiled.migration.messages.first?.text == f.rows[0].text)

        var futureWorkflow = HanlinAgentWorkflowDefinition(title: "Future workflow")
        futureWorkflow.schemaVersion = 999
        let currentProfile = HanlinAgentProfile(name: "Current parent",
            model: .init(provider: "fixture", modelID: "model"))
        let knownChild = HanlinAgentProfile(name: "Known child",
            model: .init(provider: "fixture", modelID: "model"))
        var futureTeam = HanlinAgentTeamDefinition(title: "Future team", goal: "Retained source",
            members: [.init(title: "Child", task: .literal(.string("task")), dynamicProfile: knownChild)])
        futureTeam.schemaVersion = 999
        var nestedTeam = futureTeam
        nestedTeam.schemaVersion = HanlinAgentTeamDefinition.currentSchemaVersion
        nestedTeam.members[0].dynamicProfile = futureProfile
        var workflowProfile = currentProfile; workflowProfile.workflows = [futureWorkflow]
        var teamProfile = currentProfile; teamProfile.teams = [futureTeam]
        var nestedProfile = currentProfile; nestedProfile.teams = [nestedTeam]
        let workflowContext = HanlinHostContext(namespace: f.namespace, sceneID: UUID(), generation: UUID())
        let workflow = HanlinAgentWorkflowRun(id: id, definition: futureWorkflow, profile: currentProfile,
            parentSession: .init(conversationID: id, context: workflowContext), parentRunID: UUID(), inputs: .object([:]))
        var unsupportedRecords = [workflowProfile, teamProfile, nestedProfile].map { profile in
            HanlinConversationRecord(namespace: f.namespace, conversationID: id, revision: 2,
                agentProfileSnapshots: [profile.id: profile])
        }
        unsupportedRecords.append(.init(namespace: f.namespace, conversationID: id, revision: 2, workflowRun: workflow))
        for unsupported in unsupportedRecords {
            let bytes = try JSONEncoder().encode(unsupported)
            f.original.agentSDKRecordData = bytes
            try f.container.mainContext.save()
            let result = try await HanlinLegacyConversationExporter.export(f.original, namespace: f.namespace)
            #expect(result.migration.executionRecords.isEmpty && result.migration.historicalChildRecords.isEmpty)
            #expect(data(try metadata(result), "originalRecord") == bytes)
            #expect(result.migration.messages.first?.text == f.rows[0].text)
        }
        var foreignWorkflow = workflow; foreignWorkflow.id = UUID()
        f.original.agentSDKRecordData = try JSONEncoder().encode(HanlinConversationRecord(
            namespace: f.namespace, conversationID: id, revision: 2, workflowRun: foreignWorkflow))
        try f.container.mainContext.save()
        await expectFailure(.invalidRecord) {
            _ = try await HanlinLegacyConversationExporter.export(f.original, namespace: f.namespace)
        }

        let foreignProfiled = HanlinConversationRecord(namespace: f.namespace, conversationID: UUID(), revision: 2,
            agentProfileSnapshots: [futureProfile.id: futureProfile])
        f.original.agentSDKRecordData = try JSONEncoder().encode(foreignProfiled)
        try f.container.mainContext.save()
        await expectFailure(.invalidRecord) {
            _ = try await HanlinLegacyConversationExporter.export(f.original, namespace: f.namespace)
        }
        var invalidProfile = futureProfile
        invalidProfile.schemaVersion = HanlinAgentProfile.currentSchemaVersion
        invalidProfile.name = ""
        let invalidProfiled = HanlinConversationRecord(namespace: f.namespace, conversationID: id, revision: 2,
            agentProfileSnapshots: [invalidProfile.id: invalidProfile])
        f.original.agentSDKRecordData = try JSONEncoder().encode(invalidProfiled)
        try f.container.mainContext.save()
        do {
            _ = try await HanlinLegacyConversationExporter.export(f.original, namespace: f.namespace)
            Issue.record("Ordinary current-schema profile validation was swallowed as unsupported")
        } catch HanlinAgentProfileError.invalid(_) {
            // A known invalid profile is not an unsupported future schema.
        } catch {
            Issue.record("Unexpected current-schema validation error: \(error)")
        }

        let foreign = HanlinConversationRecord(formatVersion: 999, namespace: f.namespace,
            conversationID: UUID(), revision: 0)
        let foreignBytes = try JSONEncoder().encode(foreign)
        f.original.agentSDKRecordData = foreignBytes
        try f.container.mainContext.save()
        await expectFailure(.invalidRecord) {
            _ = try await HanlinLegacyConversationExporter.export(f.original, namespace: f.namespace)
        }
        #expect(f.original.agentSDKRecordData == foreignBytes && !f.container.mainContext.hasChanges)
    }
    @Test
    func emptyInlineMediaAndNullableMetadataKeepExactInertSource() async throws {
        let f = try fixture(messageCount: 1), row = f.rows[0], path = directory()
        defer { try? FileManager.default.removeItem(at: path) }
        f.original.name = nil
        f.original.input = nil
        let images = try JSONEncoder().encode([Data()])
        let audio = try JSONEncoder().encode([AudioAsset(data: Data(), fileName: "empty.m4a",
            fileType: "m4a", modelName: "original-voice", duration: nil)])
        row.images = images; row.audioData = audio
        try f.container.mainContext.save()
        let value = try await HanlinLegacyConversationExporter.export(f.original, namespace: f.namespace)
        #expect(value.attachments.isEmpty && value.migration.messages[0].attachments.isEmpty)
        #expect(value.migration.title.isEmpty)
        let original = try metadata(value), fields = try envelope(value.migration.messages[0])
        #expect(original["title"] as? String == "" && original["draft"] as? String == "")
        #expect(original["originalTitle"] == nil && original["originalDraft"] == nil)
        #expect(try JSONDecoder().decode(Data?.self, from: #require(fields["images"])) == images)
        #expect(fields["audioData"] == audio)
        let shared = try store(path, namespace: f.namespace)
        _ = try await value.importAndVerify(into: shared)
        #expect(try await shared.messages(value.migration.conversationID, after: nil, limit: 10).messages == value.migration.messages)
        #expect(f.original.name == nil && f.original.input == nil && !f.container.mainContext.hasChanges)

        f.original.name = ""; f.original.input = ""
        try f.container.mainContext.save()
        let explicitEmpty = try await HanlinLegacyConversationExporter.export(f.original, namespace: f.namespace)
        let emptyMetadata = try metadata(explicitEmpty)
        #expect(emptyMetadata["originalTitle"] as? String == "")
        #expect(emptyMetadata["originalDraft"] as? String == "")
        #expect(explicitEmpty.migration.title == value.migration.title)
        #expect(explicitEmpty.migration.sourceFingerprint != value.migration.sourceFingerprint)
        #expect(!f.container.mainContext.hasChanges)
    }

}
