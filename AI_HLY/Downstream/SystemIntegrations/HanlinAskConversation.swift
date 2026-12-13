import AppIntents
import Foundation
import HanlinLocalization
import HanlinHostContracts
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
    var messages: [Message]
    /// An additive version-1 field. An older value without this field describes
    /// the original saved-conversation behavior.
    var conversationStorage: HanlinAskConversationStorage? = nil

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
    var temporaryLifetime: HanlinAskTemporaryRequestLifetime? = nil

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

    static func prepare(_ files: [IntentFile], ownedDirectory: URL? = nil) throws -> Self {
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
                        if let ownedDirectory {
                            guard ownedDirectory.isFileURL,
                                  try ownedDirectory.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]).isDirectory == true,
                                  try ownedDirectory.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink != true else {
                                throw HanlinAskError.invalidFile
                            }
                            directory = ownedDirectory
                        } else {
                            let support = try manager.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                          appropriateFor: nil, create: true)
                            let owned = support.appendingPathComponent("SharedChatAttachments", isDirectory: true)
                                .appendingPathComponent(UUID().uuidString, isDirectory: true)
                            try manager.createDirectory(at: owned, withIntermediateDirectories: true)
                            directory = owned
                        }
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

/// A host result retains the same controller so a late Finish or cancellation
/// can compare the exact original begin token, including pre-admission sends.
/// This is not a second conversation or execution owner.
@MainActor
final class HanlinAskTemporaryRequestLifetime {
    private let application: HanlinApplicationContext
    private let controller: HanlinConversationController
    private let owner: HanlinTemporaryConversationOwner
    private let requestID: UUID

    init(application: HanlinApplicationContext, controller: HanlinConversationController,
         owner: HanlinTemporaryConversationOwner) throws {
        try owner.requireCurrent(in: application)
        guard controller.application === application, controller.isTemporary,
              controller.conversationID == owner.conversationID,
              controller.sessionOwner === owner.sessionOwner,
              let requestID = controller.lastRequestID,
              owner.lastRequestID == requestID else { throw HanlinHostError.staleContext }
        self.application = application
        self.controller = controller
        self.owner = owner
        self.requestID = requestID
    }

    func requireCurrent() throws {
        try owner.requireCurrent(in: application)
        guard controller.lastRequestID == requestID, owner.lastRequestID == requestID else {
            throw HanlinHostError.staleContext
        }
    }

    func finish() async throws {
        try requireCurrent()
        try await application.closeTemporaryConversation(owner.conversationID)
    }

    func closeAfterFailureIfCurrent() async throws {
        guard controller.lastRequestID == requestID, owner.lastRequestID == requestID else { return }
        try owner.requireCurrent(in: application)
        try await application.closeTemporaryConversation(owner.conversationID)
    }

    /// Only explicit returned documents that point into this owner's input
    /// copies move to the original retained-file location. Other tool outputs
    /// are not adopted, deleted, or rewritten by temporary-input cleanup.
    func prepareReturnedDocuments(_ original: HanlinAskResultEnvelope)
        throws -> (output: HanlinAskResultEnvelope, copies: HanlinAskPreparedFiles?) {
        try requireCurrent()
        guard controller.state == .completed,
              let admission = controller.lastAdmission,
              admission.conversationID == owner.conversationID,
              original.conversationID == owner.conversationID else { throw HanlinHostError.staleContext }
        var current = try HanlinAskResultEnvelope.completed(conversationID: owner.conversationID,
            responseRowID: admission.responseRowID, modelRecordID: original.modelRecordID,
            agentID: original.agentID, state: controller.state, rows: controller.messages)
        current.status = original.status
        current.conversationStorage = original.conversationStorage
        guard original == current else { throw HanlinHostError.staleContext }
        var sources: [URL] = []
        var originalSources: [URL: URL] = [:]
        for document in original.messages.flatMap(\.documents) {
            let url = document.standardizedFileURL
            if try owner.ownsAttachment(url) {
                let physical = url.resolvingSymlinksInPath().standardizedFileURL
                originalSources[url] = physical
                if !sources.contains(physical) { sources.append(physical) }
            }
        }
        guard !sources.isEmpty else { return (original, nil) }
        let copies = try HanlinAskPreparedFiles.prepare(sources.map { IntentFile(fileURL: $0, type: .data) })
        do {
            try requireCurrent()
            guard copies.documents.count == sources.count else { throw HanlinAskError.invalidFile }
            for (url, physical) in originalSources {
                guard url.resolvingSymlinksInPath().standardizedFileURL == physical,
                      try owner.ownsAttachment(physical) else { throw HanlinHostError.staleContext }
            }
            let replacements = Dictionary(uniqueKeysWithValues: zip(sources, copies.documents))
            var output = original
            output.messages = original.messages.map {
                .init(id: $0.id, text: $0.text,
                    documents: $0.documents.map { document in
                        originalSources[document.standardizedFileURL].flatMap { replacements[$0] } ?? document
                    },
                    nativeUIBlocksJSON: $0.nativeUIBlocksJSON, presentationSnapshot: $0.presentationSnapshot)
            }
            return (output, copies)
        } catch {
            copies.discardUnadmitted()
            throw error
        }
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
                    storage: HanlinAskConversationStorage = .saved,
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
        let created: Bool
        if let supplied = conversationID, !supplied.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            guard let existingID = UUID(uuidString: supplied.trimmingCharacters(in: .whitespacesAndNewlines)) else {
                throw HanlinAskError.invalidConversation
            }
            if storage == .temporary { _ = try application.temporaryConversation(existingID) }
            else { _ = try application.conversation(existingID) }
            id = existingID
            created = false
        } else {
            id = try storage == .temporary
                ? application.createTemporaryConversation(modelID: modelID)
                : application.createConversation(modelID: modelID)
            created = true
        }
        let temporaryOwner = try storage == .temporary ? application.temporaryConversationOwner(id) : nil
        var lifetime: HanlinAskTemporaryRequestLifetime?
        var reservedDirectory: URL?
        var requestAccepted = false
        do {
            let selected: HanlinApplicationModel
            if let modelID {
                guard let model = try models().first(where: { $0.id == modelID }) else {
                    throw HanlinAskError.unavailableModel
                }
                selected = model
            } else {
                let originalSelection = try storage == .temporary
                    ? application.selectedModel(forTemporaryConversation: id)
                    : application.selectedModel(forConversation: id)
                guard let model = originalSelection else {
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
            if let temporaryOwner, !files.isEmpty {
                reservedDirectory = try temporaryOwner.reserveAttachmentDirectory()
            }
            let prepared = try HanlinAskPreparedFiles.prepare(files, ownedDirectory: reservedDirectory)
            var admitted: HanlinConversationRunAdmission?
            defer {
                // The original controller can persist an error row before admission.
                // Transfer attachment ownership when it accepts the request, not
                // when provider dispatch begins; never break that retained history.
                if !requestAccepted && temporaryOwner == nil { prepared.discardUnadmitted() }
            }
            if !prepared.images.isEmpty && !selected.supportsImageInput { throw HanlinAskError.unsupportedImages }
            let controller = try storage == .temporary
                ? application.temporaryConversationController(id) : application.conversationController(id)
            let request = HanlinConversationRequest(text: text, modelRecordID: selected.id,
                images: prepared.images, documents: prepared.documents, urls: urls,
                search: search, knowledge: knowledge, tools: tools, reasoning: reasoning,
                thinkingLength: thinkingLength, temperature: temperature, topP: topP, maxTokens: maxTokens,
                systemMessage: systemMessage, capabilityAttachments: attachments,
                capabilityRestriction: tools ? (selectedOnly ? attachments : nil) : [])
            let stream = try controller.send(request) { admitted = $0 }
            requestAccepted = true
            if let temporaryOwner {
                lifetime = try .init(application: application, controller: controller, owner: temporaryOwner)
            }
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
            var result = try HanlinAskCompletedResponse.completed(conversationID: id, responseRowID: admitted.responseRowID,
                modelRecordID: selected.id, agentID: admitted.profileID,
                state: controller.state, rows: controller.messages)
            try lifetime?.requireCurrent()
            result.output.conversationStorage = storage
            result.temporaryLifetime = lifetime
            return result
        } catch {
            // Preserve the genuine provider/approval/cancellation error. A failed
            // owner retirement remains recorded on that owner; it is never a
            // successful result. A stale ticket cannot close a newer request.
            if let lifetime { try? await lifetime.closeAfterFailureIfCurrent() }
            else if created && temporaryOwner != nil { try? await application.closeTemporaryConversation(id) }
            else if let temporaryOwner, let reservedDirectory, !requestAccepted {
                try? temporaryOwner.discardUnadmittedAttachmentDirectory(reservedDirectory)
            }
            throw error
        }
    }
}
