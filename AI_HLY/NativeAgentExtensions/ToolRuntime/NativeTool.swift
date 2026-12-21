//
//  NativeTool.swift
//  AI_HLY
//
//  Swift host boundary for native tools and selected MiniApp assistant adapters.
//  Modern MiniApp adapters invoke their original runtime only during execution.
//

import Foundation
import SwiftData
import HanlinPlatformContracts
import HanlinHostContracts

@MainActor
protocol NativeTool {
    var name: String { get }
    var catalogEntry: NativeToolCatalogEntry { get }

    /// OpenAI-compatible schema object:
    /// ["type": "function", "function": ["name": ..., "description": ..., "parameters": ...]]
    func openAIToolSchema() -> [String: Any]

    func execute(argumentsJSON: String, context: NativeToolExecutionContext) async -> NativeToolResult
}

struct NativeToolExecutionContext {
    var localeIdentifier: String
    var modelContext: ModelContext?
    var toolCallID: String?
    /// Original ephemeral Host correlation, not a grant to execute or present UI.
    let originalHostInvocation: HanlinHostInvocation?
    var chatID: String?
    var isTemporaryChat: Bool
    var requestID: String?
    var capabilitySession: AssistantCapabilitySession?
    /// Immutable user settings selected before sending; distinct from model arguments.
    var composerConfiguration: HanlinJSONValue?
    var attachmentResolver: (@Sendable (String) async throws -> Data)?
    /// Issued by the actual root or child Session owner; never reconstructed from JSON.
    var attachmentFileResolver: (@Sendable (String) async throws -> AuthorizedAttachmentRegistry.FileAccess)?
    /// The original call's activity sink; absent for callers without a live UI.
    var progressHandler: (@MainActor @Sendable (String) -> Void)?

    init(
        localeIdentifier: String,
        modelContext: ModelContext? = nil,
        toolCallID: String? = nil,
        chatID: String? = nil,
        isTemporaryChat: Bool = false,
        requestID: String? = nil,
        capabilitySession: AssistantCapabilitySession? = nil,
        composerConfiguration: HanlinJSONValue? = nil,
        attachmentResolver: (@Sendable (String) async throws -> Data)? = nil,
        attachmentFileResolver: (@Sendable (String) async throws -> AuthorizedAttachmentRegistry.FileAccess)? = nil,
        progressHandler: (@MainActor @Sendable (String) -> Void)? = nil,
        originalHostInvocation: HanlinHostInvocation? = nil
    ) {
        self.localeIdentifier = localeIdentifier
        self.modelContext = modelContext
        self.toolCallID = toolCallID
        self.originalHostInvocation = originalHostInvocation
        self.chatID = chatID
        self.isTemporaryChat = isTemporaryChat
        self.requestID = requestID
        self.capabilitySession = capabilitySession
        self.composerConfiguration = composerConfiguration
        self.attachmentResolver = attachmentResolver
        self.attachmentFileResolver = attachmentFileResolver
        self.progressHandler = progressHandler
    }

    var effectiveChatID: String? {
        guard let chatID, !chatID.isEmpty, chatID != "default_chat" else { return nil }
        return chatID
    }

    var effectiveRequestID: String? {
        guard let req = requestID ?? toolCallID, !req.isEmpty, req != "default_request" else { return nil }
        return req
    }

    func resolveAttachment(handle: String) async throws -> Data {
        guard let validChatID = effectiveChatID else {
            throw HanlinHostServiceError.capabilityNotGranted("Access denied: Attachment resolution requires an authentic, non-default chat scope.")
        }
        if let resolver = attachmentResolver {
            return try await resolver(handle)
        }
        return try await AuthorizedAttachmentRegistry.shared.resolve(
            handle: handle,
            chatID: validChatID,
            requestID: effectiveRequestID
        )
    }

    func resolveAttachmentFile(handle: String) async throws -> AuthorizedAttachmentRegistry.FileAccess? {
        guard effectiveChatID != nil else {
            throw HanlinHostServiceError.capabilityNotGranted("Attachment resolution requires the original chat scope.")
        }
        // An unavailable file resolver retains compatibility with the original byte
        // route. A rejected lease never falls back to a broader legacy lookup.
        guard let attachmentFileResolver else { return nil }
        return try await attachmentFileResolver(handle)
    }

    var isHebrew: Bool { localeIdentifier.hasPrefix("he") }
    var isChinese: Bool { localeIdentifier.hasPrefix("zh") }
}
