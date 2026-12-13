import Foundation
import HanlinAgentCore
import HanlinChatCore
import HanlinHostContracts
import HanlinPlatformContracts
import SwiftData

public extension HanlinApplicationContext {
    /// Prepare each matrix row through the registered application's original conversation,
    /// provider credentials, tools and Session owner. Keep the returned report for review.
    /// Evidence descriptions are declarations; they do not certify live/device execution.
    func makeAgentTestHostPreparation(evidence: HanlinAgentTestExecutionEvidence) throws -> HanlinAgentTestHostPreparation {
        let original = try HanlinApplicationAgentTesting.makeHostPreparation(
            modelContext: modelContainer.mainContext, evidence: evidence)
        return .init(namespaceForConversation: { [self] id in
            guard HanlinApplicationContextRegistry.context(for: modelContainer) === self else {
                throw HanlinHostError.staleContext
            }
            return try original.namespaceForConversation(id)
        }, prepare: { [self] request in
            guard HanlinApplicationContextRegistry.context(for: modelContainer) === self else {
                throw HanlinHostError.staleContext
            }
            return try await original.prepare(request)
        })
    }
}

/// Also serves the original editor's already-owned ModelContext. The optional transport
/// seam is the same HanlinChatEngine injection used by APIManager's native URLProtocol tests.
/// It is internal and does not install an alternate Session, dispatcher or persistence layer.
@MainActor
enum HanlinApplicationAgentTesting {
    static func makeHostPreparation(modelContext: ModelContext,
                                    evidence: HanlinAgentTestExecutionEvidence,
                                    chatEngineFactory: (() -> HanlinChatEngine)? = nil) throws -> HanlinAgentTestHostPreparation {
        guard !evidence.sourceRevision.isEmpty, !evidence.environmentDescription.isEmpty,
              evidence.kind == .fixture || !evidence.evidenceReferences.isEmpty else {
            throw HanlinAgentTestingError.mismatchedEvidence
        }
        let storageOwner = modelContext.container
        let configuration = HanlinApplicationContextRegistry.configuration(for: storageOwner)
        return .init(namespaceForConversation: { id in
            try withExtendedLifetime(storageOwner) {
                try configuration.namespace(conversationID: id, temporary: false)
            }
        }, prepare: { request in
            try Task.checkCancellation()
            let profile = request.variant.profile
            try profile.validate()
            let fixtureAttachments = try decodeFixtureAttachments(request.testCase.fixtureInputs)
            let matches = try modelContext.fetch(FetchDescriptor<AllModels>()).filter {
                $0.identity == "model" && !$0.isDeleted && !$0.isHidden &&
                    $0.company == profile.model.provider &&
                    restoreBaseModelName(from: $0.name ?? "") == profile.model.modelID
            }
            guard matches.count == 1, let model = matches.first else {
                throw HanlinHostError.unsupportedProviderCapability
            }
            let conversation = try HanlinConversationCreation.create(in: modelContext,
                title: request.testCase.name, modelID: model.id)
            let allocation = HanlinApplicationAgentTestAllocation(conversation: conversation,
                modelContext: modelContext, storageOwner: storageOwner)
            return try await withTaskCancellationHandler {
                do {
                    try Task.checkCancellation()
                    guard let conversationID = conversation.id else { throw HanlinHostError.invalidRecord }
                    let user = ChatMessages(role: "user", text: request.testCase.prompt, record: conversation)
                    let response = ChatMessages(role: "assistant", text: "", modelName: profile.model.modelID,
                        modelDisplayName: profile.name, record: conversation)
                    allocation.messageIDs = [user.id, response.id]
                    modelContext.insert(user); modelContext.insert(response)
                    conversation.messages = [user, response]
                    try modelContext.save()
                    let originalRequest = HanlinAppAgentSessionOwner.Request(conversation: conversation,
                        conversationID: conversationID, sceneID: UUID(), rowID: response.id,
                        uiRunID: UUID(), temporary: false, interaction: nil)
                    let manager = APIManager(context: modelContext, chatEngineFactory: chatEngineFactory,
                        agentSessionOwner: allocation.owner, expectedAgentProfile: profile)
                    let prepared = try await manager.prepareAgentTestingSession(request: originalRequest,
                        model: model, profile: profile, configurationID: request.variant.configurationID,
                        evidence: evidence, localeIdentifier: request.localeIdentifier,
                        prepareFixtureMessages: { access in
                            try await prepareFixtureMessages(fixtureAttachments, owner: allocation.owner,
                                access: access, uiRunID: originalRequest.uiRunID)
                        })
                    try Task.checkCancellation()
                    allocation.transferred = true
                    return prepared
                } catch {
                    // Caller cancellation cannot suppress cleanup of this factory's own row.
                    let cleanup = Task { @MainActor in try await allocation.abort() }
                    try await cleanup.value
                    throw error
                }
            } onCancel: {
                Task { @MainActor in allocation.cancelPreparation() }
            }
        })
    }

    /// App-specific inline fixture envelope. Values are data only: no path, URL,
    /// handle, permission or executable field is accepted from the test definition.
    /// The original suite's JSON limits remain authoritative; no new quota is added.
    static func decodeFixtureAttachments(_ input: HanlinJSONValue) throws -> [(data: Data, mediaType: String)] {
        _ = try input.canonicalJSONData()
        if input == .null { return [] }
        guard case .object(let envelope) = input, envelope.count == 2,
              envelope["schemaVersion"] == .integer(1),
              case .array(let attachments)? = envelope["attachments"] else {
            throw HanlinAgentTestingError.invalidDefinition
        }
        return try attachments.map { attachment in
            guard case .object(let fields) = attachment, fields.count == 2,
                  case .string(let mediaType)? = fields["mediaType"] else {
                throw HanlinAgentTestingError.invalidDefinition
            }
            let data: Data
            if case .string(let text)? = fields["text"], fields["dataBase64"] == nil {
                data = Data(text.utf8)
            } else if case .string(let encoded)? = fields["dataBase64"], fields["text"] == nil,
                      let decoded = Data(base64Encoded: encoded),
                      decoded.base64EncodedString() == encoded {
                data = decoded
            } else {
                throw HanlinAgentTestingError.invalidDefinition
            }
            return (data, mediaType)
        }
    }

    /// Called only from the original APIManager's admitted preparation lease.
    /// Registry validation, physical budget and revocation stay with the original
    /// attachment owner. The enclosing allocation aborts on any partial failure.
    static func prepareFixtureMessages(_ attachments: [(data: Data, mediaType: String)],
                                       owner: HanlinAppAgentSessionOwner,
                                       access: HanlinAppAgentSessionOwner.DataAccess,
                                       uiRunID: UUID) async throws -> [HanlinAISDKMessage] {
        try Task.checkCancellation()
        var messages: [HanlinAISDKMessage] = []
        for attachment in attachments {
            try Task.checkCancellation()
            // Keep the typed image part's media type identical to the registry's
            // normalized declaration. The original registry validates the MIME.
            let mediaType = attachment.mediaType.components(separatedBy: ";")[0]
                .trimmingCharacters(in: .whitespaces).lowercased()
            let metadata = try await owner.registerAttachmentData(attachment.data,
                mediaType: mediaType, access: access, uiRunID: uiRunID)
            try Task.checkCancellation()
            let originalMetadata = try HanlinJSONValue.array([.object([
                "handle": .string(metadata.handle),
                "mediaType": .string(metadata.mediaType),
                "byteCount": .integer(Int64(metadata.byteCount))
            ])]).canonicalJSONData()
            var parts: [HanlinAISDKMessagePart] = [.text(
                "[Authorized attachment metadata for this message]\n"
                    + String(decoding: originalMetadata, as: UTF8.self))]
            if metadata.mediaType.hasPrefix("image/") {
                parts.append(.imageData(attachment.data, mediaType: metadata.mediaType))
            }
            messages.append(.init(role: .user, parts: parts))
        }
        return messages
    }

}

/// Exclusive preparation ownership ends when the runner receives the prepared Session.
/// A delayed cancellation callback can never revoke authority transferred to another case.
@MainActor
final class HanlinApplicationAgentTestAllocation {
    let owner = HanlinAppAgentSessionOwner()
    let conversation: ChatRecords
    let modelContext: ModelContext
    let storageOwner: ModelContainer
    var messageIDs = Set<UUID>()
    var transferred = false

    init(conversation: ChatRecords, modelContext: ModelContext, storageOwner: ModelContainer) {
        self.conversation = conversation; self.modelContext = modelContext; self.storageOwner = storageOwner
    }

    func cancelPreparation() {
        guard !transferred else { return }
        owner.cancel()
    }

    func abort() async throws {
        guard !transferred else { return }
        try await owner.invalidateAndDrain()
        // Preserve any independently changed row or actual canonical work. Delete only
        // our fresh empty allocation, never roll back unrelated host edits.
        guard conversation.modelContext === modelContext, !conversation.isDeleted,
              conversation.agentSDKRecordData == nil, conversation.agentChildSDKRecordsData == nil,
              Set((conversation.messages ?? []).map(\.id)) == messageIDs else { return }
        modelContext.delete(conversation)
        try withExtendedLifetime(storageOwner) { try modelContext.save() }
    }
}
