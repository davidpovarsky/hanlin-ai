import AppIntents
import Foundation
import HanlinLocalization
import HanlinPlatformContracts
import UniformTypeIdentifiers

enum HanlinAskError: LocalizedError {
    case unavailableApplication, missingInput, invalidConversation, unavailableModel
    case unsupportedImages, unsupportedSearch, unsupportedKnowledge, unsupportedReasoning, toolsDisabled
    case interactionRequired, invalidFile, incompleteResponse

    var errorDescription: String? {
        switch self {
        case .unavailableApplication:
            String(localized: "Open Hanlin to finish configuring your models, then run this shortcut again.", bundle: HanlinLocalization.bundle)
        case .missingInput:
            String(localized: "Add a question, file, or URL.", bundle: HanlinLocalization.bundle)
        case .invalidConversation:
            String(localized: "Choose an existing conversation ID or start a new conversation.", bundle: HanlinLocalization.bundle)
        case .unavailableModel:
            String(localized: "The selected model is no longer available. Choose a model in Hanlin.", bundle: HanlinLocalization.bundle)
        case .unsupportedImages:
            String(localized: "The selected model does not accept images.", bundle: HanlinLocalization.bundle)
        case .unsupportedSearch:
            String(localized: "The selected model does not support search.", bundle: HanlinLocalization.bundle)
        case .unsupportedKnowledge:
            String(localized: "The selected model does not support knowledge retrieval.", bundle: HanlinLocalization.bundle)
        case .unsupportedReasoning:
            String(localized: "The selected model does not support reasoning.", bundle: HanlinLocalization.bundle)
        case .toolsDisabled:
            String(localized: "Enable tools to attach capabilities.", bundle: HanlinLocalization.bundle)
        case .interactionRequired:
            String(localized: "This tool needs your existing approval. Run Ask Hanlin with Show Response to review it.", bundle: HanlinLocalization.bundle)
        case .invalidFile:
            String(localized: "The selected attachment is not a readable file.", bundle: HanlinLocalization.bundle)
        case .incompleteResponse:
            String(localized: "Hanlin did not complete this response.", bundle: HanlinLocalization.bundle)
        }
    }
}

/// A versioned value returned to Shortcuts. These are the actual admitted IDs and
/// final assistant rows, never an enqueued request or a fabricated answer.
struct HanlinAskResultEnvelope: Codable, Equatable, Sendable {
    enum Status: String, Codable, Sendable { case success, finish }
    struct Message: Codable, Equatable, Sendable {
        let id: UUID
        let text: String
        let documents: [URL]
        let nativeUIBlocksJSON: String?
        let presentationSnapshot: Data?
    }
    let schemaVersion: Int
    var status: Status
    let response: String
    let conversationID: UUID
    let modelID: String
    let modelRecordID: UUID
    let agentID: UUID?
    let messages: [Message]

    /// Select the admitted turn only. Earlier conversation answers, tool output
    /// and reasoning are not promoted to the model's visible answer.
    static func completed(conversationID: UUID, responseRowID: UUID,
                          modelRecordID: UUID, agentID: UUID?,
                          state: HanlinConversationControllerState,
                          rows: [HanlinConversationMessageSnapshot]) throws -> Self {
        guard state == .completed,
              let admitted = rows.first(where: { $0.id == responseRowID && $0.role == "assistant" }),
              let modelID = admitted.modelName, !modelID.isEmpty else {
            throw HanlinAskError.incompleteResponse
        }
        let answerRows = rows.filter { $0.role == "assistant" && $0.groupID == admitted.groupID }
            .sorted { $0.timestamp < $1.timestamp }
        return .init(schemaVersion: 1, status: .success,
            response: answerRows.map(\.text).filter { !$0.isEmpty }.joined(separator: "\n\n"),
            conversationID: conversationID, modelID: modelID, modelRecordID: modelRecordID,
            agentID: agentID, messages: answerRows.map {
                .init(id: $0.id, text: $0.text, documents: $0.documents,
                      nativeUIBlocksJSON: $0.nativeUIBlocksJSON,
                      presentationSnapshot: $0.presentationSnapshot)
            })
    }

    func jsonData() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(self)
    }
}

/// Keeps the original admitted message snapshots for the system's response view.
/// Only the versioned public value is returned to following Shortcut actions.
struct HanlinAskCompletedResponse: Sendable {
    var output: HanlinAskResultEnvelope
    let messages: [HanlinConversationMessageSnapshot]

    static func completed(conversationID: UUID, responseRowID: UUID,
                          modelRecordID: UUID, agentID: UUID?,
                          state: HanlinConversationControllerState,
                          rows: [HanlinConversationMessageSnapshot]) throws -> Self {
        let output = try HanlinAskResultEnvelope.completed(conversationID: conversationID,
            responseRowID: responseRowID, modelRecordID: modelRecordID,
            agentID: agentID, state: state, rows: rows)
        let admittedIDs = Set(output.messages.map(\.id))
        let messages = rows.filter { $0.role == "assistant" && admittedIDs.contains($0.id) }
            .sorted { $0.timestamp < $1.timestamp }
        return .init(output: output, messages: messages)
    }

    static func citations(for message: HanlinConversationMessageSnapshot) -> HanlinMessageCitations {
        let run = message.agentRunJSON.flatMap { $0.data(using: .utf8) }
            .flatMap { try? JSONDecoder().decode(AgentRun.self, from: $0) }
        return .init(messageID: message.id, evidence: run?.evidenceItems ?? [],
                     transcript: run?.transcriptItems ?? [], resources: message.resources,
                     isComplete: true)
    }
}

/// The OS owns IntentFile input URLs. Retain documents using the original chat
/// attachment location so the original controller/history can read them after
/// Shortcuts releases its temporary files. Parsing stays in the original engine.
struct HanlinAskPreparedFiles {
    let images: [Data]
    let documents: [URL]
    let directory: URL?

    static func prepare(_ files: [IntentFile]) throws -> Self {
        var images: [Data] = []
        var documents: [URL] = []
        let manager = FileManager.default
        var directory: URL?
        do {
            for file in files {
                try Task.checkCancellation()
                let type = file.type ?? UTType(filenameExtension: URL(fileURLWithPath: file.filename).pathExtension)
                let scoped = file.fileURL?.startAccessingSecurityScopedResource() ?? false
                defer {
                    if scoped { file.fileURL?.stopAccessingSecurityScopedResource() }
                }
                if let url = file.fileURL {
                    guard url.isFileURL,
                          try url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else {
                        throw HanlinAskError.invalidFile
                    }
                }
                if type?.conforms(to: .image) == true {
                    images.append(try file.fileURL.map { try Data(contentsOf: $0) } ?? file.data)
                } else {
                    if directory == nil {
                        let support = try manager.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                      appropriateFor: nil, create: true)
                        let owned = support.appendingPathComponent("SharedChatAttachments", isDirectory: true)
                            .appendingPathComponent(UUID().uuidString, isDirectory: true)
                        try manager.createDirectory(at: owned, withIntermediateDirectories: true)
                        directory = owned
                    }
                    // Use only the last component of an OS-supplied filename.
                    let filename = URL(fileURLWithPath: file.filename).lastPathComponent
                    guard !filename.isEmpty, filename != ".", filename != ".." else { throw HanlinAskError.invalidFile }
                    let ownedFileDirectory = directory!.appendingPathComponent(UUID().uuidString, isDirectory: true)
                    try manager.createDirectory(at: ownedFileDirectory, withIntermediateDirectories: false)
                    let destination = ownedFileDirectory.appendingPathComponent(filename)
                    if let source = file.fileURL {
                        var coordinationError: NSError?
                        var copyError: Error?
                        NSFileCoordinator().coordinate(readingItemAt: source, options: .withoutChanges,
                                                       error: &coordinationError) { readable in
                            do { try manager.copyItem(at: readable, to: destination) }
                            catch { copyError = error }
                        }
                        if let coordinationError { throw coordinationError }
                        if let copyError { throw copyError }
                    } else {
                        try file.data.write(to: destination, options: .atomic)
                    }
                    documents.append(destination)
                }
            }
            try Task.checkCancellation()
            return .init(images: images, documents: documents, directory: directory)
        } catch {
            if let directory { try? manager.removeItem(at: directory) }
            throw error
        }
    }

    func discardUnadmitted() {
        if let directory { try? FileManager.default.removeItem(at: directory) }
    }
}

@MainActor
enum HanlinAskConversation {
    static func application() throws -> HanlinApplicationContext {
        guard let application = HanlinApplicationContextRegistry.soleContext() else {
            throw HanlinAskError.unavailableApplication
        }
        return application
    }

    static func models() throws -> [HanlinApplicationModel] {
        try application().models().filter { !$0.isHidden && !$0.modelID.isEmpty }
    }

    static func capabilities() -> [HanlinComposerCapabilityDescriptor] {
        HanlinComposerCapabilities.catalog()
    }

    static func run(prompt: String?, files: [IntentFile], urls: [URL],
                    conversationID: String?, modelID: UUID?, tools: Bool,
                    capabilities: [HanlinAskCapabilityEntity], search: Bool, knowledge: Bool,
                    reasoning: Bool, thinkingLength: Int, temperature: Double?,
                    topP: Double?, maxTokens: Int?, systemMessage: String?, selectedOnly: Bool = false,
                    onApproval: @escaping @MainActor (HanlinConversationApproval) async throws -> Bool)
        async throws -> HanlinAskCompletedResponse {
        try Task.checkCancellation()
        let text = prompt ?? ""
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !files.isEmpty || !urls.isEmpty else {
            throw HanlinAskError.missingInput
        }
        guard tools || capabilities.isEmpty else { throw HanlinAskError.toolsDisabled }
        let application = try application()
        await application.prepareApplication()
        try Task.checkCancellation()
        let id: UUID
        if let supplied = conversationID, !supplied.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            guard let existingID = UUID(uuidString: supplied.trimmingCharacters(in: .whitespacesAndNewlines)) else {
                throw HanlinAskError.invalidConversation
            }
            _ = try application.conversation(existingID)
            id = existingID
        } else {
            id = try application.createConversation(modelID: modelID)
        }
        let selected: HanlinApplicationModel
        if let modelID {
            guard let model = try models().first(where: { $0.id == modelID }) else {
                throw HanlinAskError.unavailableModel
            }
            selected = model
        } else {
            guard let model = try application.selectedModel(forConversation: id) else {
                throw HanlinAskError.unavailableModel
            }
            selected = model
        }
        if search && !selected.supportsSearch { throw HanlinAskError.unsupportedSearch }
        if knowledge && !selected.supportsSearch { throw HanlinAskError.unsupportedKnowledge }
        if reasoning && !selected.supportsReasoning { throw HanlinAskError.unsupportedReasoning }
        let catalog = self.capabilities()
        let attachments = try capabilities.map { entity in
            guard let descriptor = catalog.first(where: { $0.id == entity.reference.id }) else {
                throw HanlinComposerCapabilityError.unavailable(entity.name)
            }
            // A stored Shortcut selection must still identify the same original
            // catalog revision; a title is never execution authority.
            guard descriptor.reference == entity.reference else {
                throw HanlinComposerCapabilityError.unavailable(entity.name)
            }
            return descriptor.makeAttachment()
        }
        try HanlinComposerCapabilities.validate(attachments, catalog: catalog)
        let prepared = try HanlinAskPreparedFiles.prepare(files)
        var admitted: HanlinConversationRunAdmission?
        var requestAccepted = false
        defer {
            // The original controller can persist an error row before admission.
            // Transfer attachment ownership when it accepts the request, not
            // when provider dispatch begins; never break that retained history.
            if !requestAccepted { prepared.discardUnadmitted() }
        }
        if !prepared.images.isEmpty && !selected.supportsImageInput { throw HanlinAskError.unsupportedImages }
        let controller = try application.conversationController(id)
        let request = HanlinConversationRequest(text: text, modelRecordID: selected.id,
            images: prepared.images, documents: prepared.documents, urls: urls,
            search: search, knowledge: knowledge, tools: tools, reasoning: reasoning,
            thinkingLength: thinkingLength, temperature: temperature, topP: topP, maxTokens: maxTokens,
            systemMessage: systemMessage, capabilityAttachments: attachments,
            capabilityRestriction: tools ? (selectedOnly ? attachments : nil) : [])
        let stream = try controller.send(request) { admitted = $0 }
        requestAccepted = true
        do {
            for try await update in stream {
                try Task.checkCancellation()
                if case .approval(let approval?) = update {
                    let allowed = try await onApproval(approval)
                    try Task.checkCancellation()
                    try controller.answerApproval(id: approval.id, allowed: allowed)
                }
            }
        } catch {
            // A host approval failure must close this original run. Check its
            // admitted identity synchronously on MainActor so an unrelated later
            // send on the same controller cannot be cancelled by stale cleanup.
            if let admitted, controller.lastAdmission?.uiRunID == admitted.uiRunID,
               controller.state == .streaming {
                controller.stop()
            }
            throw error
        }
        try Task.checkCancellation()
        guard let admitted, admitted.conversationID == id else { throw HanlinAskError.incompleteResponse }
        return try .completed(conversationID: id, responseRowID: admitted.responseRowID,
                              modelRecordID: selected.id, agentID: admitted.profileID,
                              state: controller.state, rows: controller.messages)
    }
}
