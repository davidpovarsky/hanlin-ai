#if canImport(TranslationUIProvider)
import HanlinLocalization
// TranslationProviderSession.swift
// ChavrusaChatTranslationProvider

import Foundation
import HanlinPlatformContracts
import HanlinScriptExtensions
import Observation
import SwiftUI
@preconcurrency import TranslationUIProvider

@MainActor
@Observable
public final class TranslationProviderSession {
    public let context: any TranslationUIProviderContext
    private var explicitSourceText: String?
    public var path: [TranslationRoute] = []
    public var translatedText: String = ""
    public var isTranslating: Bool = false
    @ObservationIgnored private var translationID: UUID?
    public var quickQuery: String = ""

    // Mini Chat State
    public private(set) var chatMessages: [HanlinCompactChatMessage] = []
    public private(set) var isChatStreaming: Bool = false
    public private(set) var chatError: String? = nil
    /// Identity of the current original producer, nil after its UI lifetime ends.
    public private(set) var chatRunID: UUID?
    public private(set) var chatTokenUsage: HanlinChatTokenUsage?
    public private(set) var chatFinishReason: String?
    public private(set) var chatResponseMetadata: HanlinChatResponseMetadata?

    /// Observed original events for the active run only. A host can consume
    /// supported fields without a second event store or fabricated capabilities.
    @ObservationIgnored public var onChatEvent: (@MainActor @Sendable (UUID, HanlinChatStreamEvent) -> Void)?
    @ObservationIgnored private var chatTask: Task<Void, Never>?
    @ObservationIgnored private var activeChatRun: HanlinCompactAgentRun?

    public let services: HanlinTranslationHostServices
    private var agentClient: HanlinCompactAgentClient { services.agentClient }

    public var sourceText: String {
        get {
            if let explicit = explicitSourceText {
                return explicit
            }
            let live = context.inputText.map { String($0.characters) } ?? ""
            if !live.isEmpty {
                return live
            }
            return ""
        }
        set {
            let previous = sourceText
            explicitSourceText = newValue
            if !previous.utf8.elementsEqual(sourceText.utf8) {
                cancelTranslation()
                translatedText = ""
            }
        }
    }

    public func updateSourceTextIfNeeded(_ text: String) {
        // An empty selection also retires the previous translation and its Replace action.
        guard explicitSourceText?.utf8.elementsEqual(text.utf8) != true else { return }
        sourceText = text
    }

    func translateSelection(_ input: String, using translate: @MainActor (String) async throws -> String) async {
        guard !Task.isCancelled, !input.isEmpty, input.utf8.elementsEqual(sourceText.utf8) else { return }
        let id = UUID()
        translationID = id
        isTranslating = true
        defer {
            if translationID == id { cancelTranslation() }
        }

        guard let result = try? await translate(input),
              !Task.isCancelled, translationID == id, input.utf8.elementsEqual(sourceText.utf8) else { return }
        translatedText = result
    }

    func cancelTranslation() {
        translationID = nil
        isTranslating = false
    }

    public init(context: any TranslationUIProviderContext, services: HanlinTranslationHostServices) {
        self.context = context
        self.services = services
        let initial = context.inputText.map { String($0.characters) } ?? ""
        if !initial.isEmpty {
            self.explicitSourceText = initial
        }
    }

    public var sessionContext: HanlinTranslationSessionContext {
        .init(
            sourceText: sourceText,
            origin: .translationUI,
            presentation: "modal"
        )
    }

    public func finish(with text: String? = nil) {
        cancelTranslation()
        cancelChat()
        let textToUse = text ?? translatedText
        let finalAttributed = textToUse.isEmpty ? nil : AttributedString(textToUse)
        context.finish(translation: finalAttributed)
    }

    public func sendChatMessage(_ prompt: String) {
        let trimmed = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isChatStreaming else { return }

        chatMessages.append(.init(role: "user", content: trimmed))
        let messagesToSend = chatMessages
        let assistant = HanlinCompactChatMessage(role: "assistant", content: "")
        chatMessages.append(assistant)

        let runID = UUID()
        chatRunID = runID
        isChatStreaming = true
        chatError = nil
        chatTokenUsage = nil
        chatFinishReason = nil
        chatResponseMetadata = nil
        let contextText = sourceText
        let client = agentClient

        // Weak ownership across suspension permits closing the extension to
        // release this session. Every publication is correlated to this run.
        chatTask = Task { [weak self] in
            do {
                let run = try await client.start(messages: messagesToSend,
                    systemContext: contextText, runID: runID)
                guard self?.chatRunID == runID, !Task.isCancelled else {
                    await run.cancelAndWait()
                    return
                }
                self?.activeChatRun = run
                for try await event in run.events {
                    try Task.checkCancellation()
                    guard self?.chatRunID == runID else {
                        run.cancel()
                        break
                    }
                    self?.receiveChatEvent(event, runID: runID, assistantID: assistant.id)
                }
                try Task.checkCancellation()
                self?.completeChat(runID: runID, assistantID: assistant.id, error: nil)
            } catch {
                self?.completeChat(runID: runID, assistantID: assistant.id, error: error)
            }
        }
    }

    /// Stops the current invocation without erasing already received text.
    /// A new turn can start immediately; late events cannot mutate that turn.
    public func cancelChat() {
        guard chatRunID != nil else { return }
        chatRunID = nil
        isChatStreaming = false
        let task = chatTask
        let run = activeChatRun
        chatTask = nil
        activeChatRun = nil
        task?.cancel()
        run?.cancel()
    }

    private func receiveChatEvent(_ event: HanlinChatStreamEvent, runID: UUID, assistantID: UUID) {
        guard chatRunID == runID,
              let index = chatMessages.firstIndex(where: { $0.id == assistantID }) else { return }
        if let text = event.content { chatMessages[index].content += text }
        if let usage = event.tokenUsage { chatTokenUsage = usage }
        if let reason = event.finishReason { chatFinishReason = reason }
        if let metadata = event.responseMetadata { chatResponseMetadata = metadata }
        onChatEvent?(runID, event)
    }

    private func completeChat(runID: UUID, assistantID: UUID, error: (any Error)?) {
        guard chatRunID == runID else { return }
        if let error, !Self.isChatCancellation(error) {
            chatError = error.localizedDescription
            if let index = chatMessages.firstIndex(where: { $0.id == assistantID }),
               chatMessages[index].content.isEmpty {
                chatMessages[index].content = "Unable to complete request: \(error.localizedDescription)"
            }
        }
        chatRunID = nil
        isChatStreaming = false
        chatTask = nil
        activeChatRun = nil
    }

    private static func isChatCancellation(_ error: any Error) -> Bool {
        if error is CancellationError { return true }
        if let compact = error as? HanlinCompactAgentError, case .cancelled = compact { return true }
        if let chat = error as? HanlinChatError, case .cancelled = chat { return true }
        return (error as? URLError)?.code == .cancelled
    }

    deinit {
        chatTask?.cancel()
        activeChatRun?.cancel()
    }
}

#endif
