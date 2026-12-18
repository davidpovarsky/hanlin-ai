import CryptoKit
import Foundation
import HanlinHostContracts
import SwiftData

/// Immutable export of an original Hanlin conversation. Exporting does not
/// change its writer, share it, restore a grant, or remove the original data.
public struct HanlinLegacyConversationExport: Sendable {
    public struct Attachment: Sendable {
        public let reference: HanlinSharedAttachment
        public let data: Data
    }

    public let migration: HanlinSharedConversationMigration
    public let attachments: [Attachment]

    /// One immutable import operation per original writer generation. Generation zero keeps
    /// the original published ID; later generations may contain newly edited source data.
    public static func migrationID(for conversationID: UUID, generation: Int64) throws -> String {
        guard generation >= 0 else { throw HanlinHostError.invalidArguments }
        let original = "hanlin.swiftdata.v1." + conversationID.uuidString.lowercased()
        return generation == 0 ? original : original + ".generation." + String(generation)
    }

    /// The caller must drain and fence the original writer before importing,
    /// then switch that host to the shared writer only after verified readback.
    /// This method never deletes or mutates the original SwiftData source.
    public func importAndVerify(
        into store: any HanlinSharedConversationMigrationStore
    ) async throws -> HanlinSharedConversationMigrationReceipt {
        guard store.context.namespace == migration.origin else {
            throw HanlinHostError.staleContext
        }
        for attachment in attachments {
            let actual = try await store.importAttachment(
                attachment.data, fileName: attachment.reference.fileName,
                mediaType: attachment.reference.mediaType, id: attachment.reference.id)
            guard actual == attachment.reference else { throw HanlinHostError.invalidRecord }
        }
        let receipt = try await store.migrate(migration)
        guard receipt.conversationID == migration.conversationID,
              receipt.sourceFingerprint == migration.sourceFingerprint,
              receipt.messageCount == migration.messages.count,
              receipt.executionRecordCount == migration.executionRecords.count + migration.historicalChildRecords.count,
              receipt.state == .applied,
              let checkpoint = try await store.migrationCheckpoint(migration.migrationID),
              Self.sha256(checkpoint) == receipt.contentSHA256 else {
            throw HanlinHostError.invalidRecord
        }
        let records = try await store.executionRecords(migration.conversationID)
        guard Set(records) == Set(migration.executionRecords + migration.historicalChildRecords) else {
            throw HanlinHostError.invalidRecord
        }
        var cursor: Int64?
        var actualMessages: [HanlinSharedConversationMessage] = []
        repeat {
            let page = try await store.messages(migration.conversationID, after: cursor, limit: 100)
            actualMessages.append(contentsOf: page.messages)
            guard actualMessages.count <= migration.messages.count else {
                throw HanlinHostError.invalidRecord
            }
            if let next = page.nextCursor, next == cursor { throw HanlinHostError.invalidRecord }
            cursor = page.nextCursor
        } while cursor != nil
        guard actualMessages == migration.messages else { throw HanlinHostError.invalidRecord }
        return receipt
    }

    fileprivate static func sha256(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}

@MainActor
public extension HanlinApplicationContext {
    /// Capture a bounded original history for an explicitly authorized migration.
    /// No implicit account mapping or cross-app identity is manufactured here.
    /// Large histories must be migrated by their owning producer with checkpoints.
    func exportSharedConversation(
        _ conversationID: UUID,
        maximumMessages: Int = 10_000,
        maximumInlineBytes: Int = 64 * 1024 * 1024
    ) async throws -> HanlinLegacyConversationExport {
        try await exportSharedConversation(conversationID,
            migrationID: HanlinLegacyConversationExport.migrationID(for: conversationID, generation: 0),
            maximumMessages: maximumMessages, maximumInlineBytes: maximumInlineBytes)
    }

    /// Supply the prepared operation ID again when re-exporting a restored source for
    /// rollback verification. Only the operation ID changes, never conversation provenance.
    func exportSharedConversation(
        _ conversationID: UUID,
        migrationID: String,
        maximumMessages: Int = 10_000,
        maximumInlineBytes: Int = 64 * 1024 * 1024
    ) async throws -> HanlinLegacyConversationExport {
        let original = try record(conversationID)
        let namespace = try configuration.namespace(conversationID: conversationID, temporary: false)
        return try await HanlinLegacyConversationExporter.export(original, namespace: namespace, migrationID: migrationID,
            maximumMessages: maximumMessages, maximumInlineBytes: maximumInlineBytes)
    }
}

@MainActor
enum HanlinLegacyConversationExporter {
    static func export(_ original: ChatRecords, namespace: HanlinConversationNamespace,
                       migrationID: String? = nil, maximumMessages: Int = 10_000,
                       maximumInlineBytes: Int = 64 * 1024 * 1024) async throws -> HanlinLegacyConversationExport {
        guard (1...100_000).contains(maximumMessages), maximumInlineBytes > 0,
              maximumInlineBytes <= 256 * 1024 * 1024 else {
            throw HanlinHostError.invalidArguments
        }
        guard let conversationID = original.id, let sourceContext = original.modelContext,
              !sourceContext.hasChanges, !original.isDeleted,
              namespace.space == conversationID.uuidString else { throw HanlinHostError.invalidContext }
        let operationID = try migrationID ?? HanlinLegacyConversationExport.migrationID(for: conversationID, generation: 0)
        guard !operationID.isEmpty, operationID.utf8.count <= 256 else { throw HanlinHostError.invalidArguments }
        let originalMessages = original.messages ?? []
        guard originalMessages.count <= maximumMessages else { throw HanlinHostError.storageLimitExceeded }
        let rows = originalMessages.sorted {
            if $0.timestamp != $1.timestamp { return $0.timestamp < $1.timestamp }
            return $0.id.uuidString < $1.id.uuidString
        }
         // Capture only value snapshots on the owning actor. Encoding and hashing
        // operate away from the UI actor and never touch a live ModelContext.
        let messages = try rows.map { row in
            guard row.forkDisplayOnly != true || HanlinConversationForkRequest.isDisplayRole(row.role)
            else { throw HanlinHostError.invalidRecord }
            return HanlinLegacyMessageSource(snapshot: .init(row), originalFields: [
                "forkDisplayOnly": row.forkDisplayOnly == true ? try JSONEncoder().encode(true) : nil,
                "audioData": row.audioData, "routeInfoData": row.routeInfoData,
                "mailMessageData": row.mailMessageData,
                "capabilityAttachmentsData": row.capabilityAttachmentsData,
                "presentationSnapshotData": row.presentationSnapshotData
            ].compactMapValues { $0 }, originalScalars: .init(
                role: row.role, text: row.text, translatedText: row.translatedText,
                imagesText: row.images_text, reasoning: row.reasoning,
                reasoningExpanded: row.reasoningExpanded, toolContentExpanded: row.toolContentExpanded,
                documents: row.documents, audioExpanded: row.audioExpanded, showCanvas: row.showCanvas))
        }
        let metadata = HanlinLegacyConversationMetadata(
            id: conversationID, title: original.name ?? "", originalTitle: original.name,
            originalDraft: original.input, lastEdited: original.lastEdited,
            isPinned: original.isPinned, draft: original.input ?? "",
            selectedModelID: original.selectedModelID, legacyModelIndex: original.useModel,
            temperature: original.temperature, topP: original.topP, maxTokens: original.maxTokens,
            historyLimit: original.maxMessagesNum, systemMessage: original.systemMessage,
            useSystemMessage: original.useSystemMessage, canvas: original.canvas,
            originalRecord: original.agentSDKRecordData,
            originalChildRecords: original.agentChildSDKRecordsData,
            type: original.type, infoDescription: original.infoDescription,
            metadataWasManuallyEdited: original.metadataWasManuallyEdited,
            icon: original.icon, color: original.color,
            capabilityDraftData: original.capabilityDraftData,
            agentCreationDraftData: original.agentCreationDraftData,
            presentationAssignmentData: original.presentationAssignmentData,
            agentChildStorageGeneration: original.agentChildStorageGeneration)
        let task = Task.detached(priority: .utility) {
            try HanlinLegacyExportBuilder.build(metadata: metadata, messages: messages,
                namespace: namespace, migrationID: operationID, maximumInlineBytes: maximumInlineBytes)
        }
        return try await withTaskCancellationHandler {
            try await task.value
        } onCancel: {
            task.cancel()
        }
    }
}

private struct HanlinLegacyConversationMetadata: Codable, Sendable {
    let id: UUID
    let title: String
    let originalTitle: String?
    let originalDraft: String?
    let lastEdited: Date
    let isPinned: Bool
    let draft: String
    let selectedModelID: UUID?
    let legacyModelIndex: Int?
    let temperature: Double
    let topP: Double
    let maxTokens: Int
    let historyLimit: Int
    let systemMessage: String?
    let useSystemMessage: Bool
    let canvas: CanvasData?
    let originalRecord: Data?
    let originalChildRecords: Data?
    let type: String?
    let infoDescription: String?
    let metadataWasManuallyEdited: Bool
    let icon: String?
    let color: String?
    let capabilityDraftData: Data?
    let agentCreationDraftData: Data?
    let presentationAssignmentData: Data?
    let agentChildStorageGeneration: UUID?
}

private struct HanlinLegacyMessageSource: Sendable {
    let snapshot: HanlinConversationMessageSnapshot
    let originalFields: [String: Data]
    let originalScalars: HanlinLegacyMessageOriginalScalars
}

private struct HanlinLegacyMessageOriginalScalars: Codable, Sendable {
    let role: String?
    let text: String?
    let translatedText: String?
    let imagesText: String?
    let reasoning: String?
    let reasoningExpanded: Bool?
    let toolContentExpanded: Bool?
    let documents: [String]?
    let audioExpanded: Bool?
    let showCanvas: Bool?
}

/// The opaque envelope retains unsupported content in the original type
/// encodings. Links and rich blocks remain inert until a host validates them.
private struct HanlinLegacyMessageEnvelope: Encodable {
    let source: HanlinLegacyMessageSource
    func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let s = source.snapshot
        var fields = source.originalFields
        func put<T: Encodable>(_ key: String, _ value: T) throws {
            fields[key] = try encoder.encode(value)
        }
        try put("originalScalars", source.originalScalars)
        try put("role", s.role); try put("text", s.text); try put("reasoning", s.reasoning)
        try put("reasoningTime", s.reasoningTime); try put("toolContent", s.toolContent)
        try put("toolName", s.toolName); try put("resources", s.resources)
        try put("searchEngine", s.searchEngine); try put("images", s.imageData)
        try put("documents", s.documents); try put("documentText", s.documentText)
        try put("prompts", s.prompts); try put("capabilityAttachments", s.capabilityAttachments)
        try put("locations", s.locations); try put("routes", s.routes); try put("events", s.events)
        try put("html", s.html); try put("health", s.health); try put("code", s.code)
        try put("knowledge", s.knowledge); try put("audio", s.audio); try put("canvas", s.canvas)
        try put("nativeUIBlocksJSON", s.nativeUIBlocksJSON); try put("agentRunJSON", s.agentRunJSON)
        try put("presentationSnapshot", s.presentationSnapshot); try put("modelName", s.modelName)
        try put("modelDisplayName", s.modelDisplayName); try put("groupID", s.groupID)
        try put("timestamp", s.timestamp); try put("finishReason", s.finishReason)
        try container.encode(fields)
    }
}

private enum HanlinLegacyExportBuilder {
    static func build(metadata: HanlinLegacyConversationMetadata,
                      messages: [HanlinLegacyMessageSource],
                      namespace: HanlinConversationNamespace, migrationID: String,
                      maximumInlineBytes: Int) throws -> HanlinLegacyConversationExport {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let metadataBytes = try encoder.encode(metadata)
        var byteCount = metadataBytes.count
        guard byteCount <= maximumInlineBytes else { throw HanlinHostError.storageLimitExceeded }
        var blobs: [HanlinLegacyConversationExport.Attachment] = []
        var output: [HanlinSharedConversationMessage] = []
        var executions: [HanlinConversationRecord] = []
        if let original = metadata.originalRecord,
           let decoded = try? JSONDecoder().decode(HanlinConversationRecord.self, from: original) {
            guard decoded.conversationID == metadata.id, decoded.namespace == namespace else {
                throw HanlinHostError.invalidRecord
            }
            if try !hasUnsupportedExecutionSchema(decoded) {
                try decoded.validate()
                executions.append(decoded)
            }
            // Future execution schemas remain exact bytes in the inert source envelope.
        }
        var historicalChildren: [HanlinConversationRecord] = []
        if let original = metadata.originalChildRecords,
           let children = try? JSONDecoder().decode([UUID: HanlinConversationRecord].self, from: original) {
            for (id, record) in children.sorted(by: { $0.key.uuidString < $1.key.uuidString }) {
                guard id == record.conversationID, id != metadata.id,
                      record.namespace.app.utf8.elementsEqual(namespace.app.utf8),
                      record.namespace.account.utf8.elementsEqual(namespace.account.utf8),
                      record.namespace.workspace.utf8.elementsEqual(namespace.workspace.utf8) else {
                    throw HanlinHostError.invalidRecord
                }
                if try !hasUnsupportedExecutionSchema(record) {
                    try record.validate()
                    historicalChildren.append(record)
                }
                // Future child schemas remain exact bytes in originalChildRecords.
            }
        }
        for source in messages {
            try Task.checkCancellation()
            let snapshot = source.snapshot
            let payload = try encoder.encode(HanlinLegacyMessageEnvelope(source: source))
            byteCount += payload.count
            guard byteCount <= maximumInlineBytes else { throw HanlinHostError.storageLimitExceeded }
            var references: [HanlinSharedAttachment] = []
            // Malformed old inline JSON remains in the inert envelope rather
            // than discarding the complete message or inventing replacement data.
            for (index, data) in ((try? snapshot.decodedImageData()) ?? []).enumerated() where !data.isEmpty {
                let reference = attachment(messageID: snapshot.id, kind: "image", index: index,
                    data: data, name: "image-\(index + 1)", mediaType: "application/octet-stream")
                references.append(reference); blobs.append(.init(reference: reference, data: data))
            }
            for (index, audio) in snapshot.audio.enumerated() where !audio.data.isEmpty {
                let reference = attachment(messageID: snapshot.id, kind: "audio", index: index,
                    data: audio.data, name: audio.fileName, mediaType: "application/octet-stream")
                references.append(reference); blobs.append(.init(reference: reference, data: audio.data))
            }
            let role = HanlinSharedMessageRole(rawValue: snapshot.role) ?? .system
            let model = snapshot.modelName.flatMap { name in
                name.isEmpty ? nil : HanlinModelReference(provider: "legacy-unresolved", modelID: name)
            }
            let citations = snapshot.resources.map {
                HanlinSharedCitation(title: $0.title, reference: $0.link, sourceApp: namespace.app)
            }
            output.append(.init(id: snapshot.id, namespace: namespace, role: role,
                createdAt: snapshot.timestamp, text: snapshot.text, reasoning: snapshot.reasoning,
                model: model, attachments: references, citations: citations,
                legacyPayload: payload, legacyMediaType: "application/vnd.hanlin.legacy-message+json;version=1"))
        }
        let stableSource = try encoder.encode(HanlinLegacySourceFingerprint(
            metadata: metadataBytes, messages: output))
        let fingerprint = HanlinLegacyConversationExport.sha256(stableSource)
        let migration = HanlinSharedConversationMigration(
            migrationID: migrationID,
            sourceFingerprint: fingerprint, conversationID: metadata.id, origin: namespace,
            title: metadata.title, createdAt: messages.first?.snapshot.timestamp ?? metadata.lastEdited,
            updatedAt: max(metadata.lastEdited, messages.last?.snapshot.timestamp ?? metadata.lastEdited),
            messages: output, executionRecords: executions,
            historicalChildRecords: historicalChildren, legacyPayload: metadataBytes)
        guard try encoder.encode(migration).count <= maximumInlineBytes else {
            throw HanlinHostError.storageLimitExceeded
        }
        return .init(migration: migration, attachments: blobs)
    }

    /// Classify only typed version fields. Unsupported snapshots are opaque data;
    /// supported snapshots must still pass every original validation rule.
    private static func hasUnsupportedExecutionSchema(_ record: HanlinConversationRecord) throws -> Bool {
        if !(1...HanlinConversationRecord.currentFormat).contains(record.formatVersion) { return true }
        var pending = Array(record.agentProfileSnapshots?.values ?? Dictionary<UUID, HanlinAgentProfile>().values)
        if let run = record.workflowRun {
            guard run.id == record.conversationID,
                  run.parentSession.context.namespace == record.namespace else {
                throw HanlinHostError.invalidRecord
            }
            // The original workflow validator supports schema 1.
            if run.definition.schemaVersion != 1 { return true }
            pending.append(run.profile)
        }
        while let profile = pending.popLast() {
            try Task.checkCancellation()
            if profile.schemaVersion != HanlinAgentProfile.currentSchemaVersion { return true }
            if profile.workflows.contains(where: { $0.schemaVersion != 1 }) { return true }
            for team in profile.teams {
                if team.schemaVersion != HanlinAgentTeamDefinition.currentSchemaVersion { return true }
                pending.append(contentsOf: team.members.compactMap(\.dynamicProfile))
            }
        }
        return false
    }

    private static func attachment(messageID: UUID, kind: String, index: Int, data: Data,
                                   name: String, mediaType: String) -> HanlinSharedAttachment {
        let identity = Data("\(messageID.uuidString)|\(kind)|\(index)".utf8)
        var bytes = Array(SHA256.hash(data: identity).prefix(16))
        bytes[6] = (bytes[6] & 0x0f) | 0x50
        bytes[8] = (bytes[8] & 0x3f) | 0x80
        let id = UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5],
            bytes[6], bytes[7], bytes[8], bytes[9], bytes[10], bytes[11],
            bytes[12], bytes[13], bytes[14], bytes[15]))
        return .init(id: id, sha256: HanlinLegacyConversationExport.sha256(data),
            byteCount: data.count, fileName: name, mediaType: mediaType)
    }
}

private struct HanlinLegacySourceFingerprint: Encodable {
    let metadata: Data
    let messages: [HanlinSharedConversationMessage]
}
