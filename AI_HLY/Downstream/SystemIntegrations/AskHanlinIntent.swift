import AppIntents
import Foundation
import HanlinChatUI
import HanlinLocalization
import SwiftUI

public struct AskHanlinIntent: AppIntent {
    public static let title = LocalizedStringResource("Ask Hanlin", table: "HanlinAppIntents")
    public static let description = IntentDescription(LocalizedStringResource(
        "Send a question and attachments through your Hanlin model or agent and return its response.",
        table: "HanlinAppIntents"))
    public static let openAppWhenRun = false

    @Parameter(title: LocalizedStringResource("Question", table: "HanlinAppIntents"))
    public var prompt: String?
    @Parameter(title: LocalizedStringResource("Files", table: "HanlinAppIntents"))
    public var files: [IntentFile]?
    @Parameter(title: LocalizedStringResource("URLs", table: "HanlinAppIntents"))
    public var urls: [URL]?
    @Parameter(title: LocalizedStringResource("Model or Agent", table: "HanlinAppIntents"))
    public var model: HanlinAskModelEntity?
    @Parameter(title: LocalizedStringResource("Conversation ID", table: "HanlinAppIntents"),
               description: LocalizedStringResource("Leave empty to start a new conversation. Use a previous response's Conversation ID to continue.", table: "HanlinAppIntents"))
    public var conversationID: String?
    @Parameter(title: LocalizedStringResource("Conversation Storage", table: "HanlinAppIntents"),
               description: LocalizedStringResource("Temporary conversations stay in memory while Hanlin is running. Reuse their ID with Temporary Conversation. Finish closes them.", table: "HanlinAppIntents"), default: .saved)
    public var conversationStorage: HanlinAskConversationStorage
    @Parameter(title: LocalizedStringResource("Response Mode", table: "HanlinAppIntents"), default: .returnOnly)
    public var responseMode: HanlinAskResponseMode
    @Parameter(title: LocalizedStringResource("Tool Mode", table: "HanlinAppIntents"), default: .appDefaults)
    public var toolMode: HanlinAskToolMode
    public var useTools: Bool {
        get { toolMode != .off }
        set { toolMode = newValue ? .appDefaults : .off }
    }
    @Parameter(title: LocalizedStringResource("Attached Capabilities", table: "HanlinAppIntents"),
               description: LocalizedStringResource("Attach available tools, skills, MiniApps, or MCP servers using the same selection as chat.", table: "HanlinAppIntents"))
    public var capabilities: [HanlinAskCapabilityEntity]?
    @Parameter(title: LocalizedStringResource("Use Search", table: "HanlinAppIntents"), default: false)
    public var search: Bool
    @Parameter(title: LocalizedStringResource("Use Knowledge", table: "HanlinAppIntents"), default: false)
    public var knowledge: Bool
    @Parameter(title: LocalizedStringResource("Use Reasoning", table: "HanlinAppIntents"), default: false)
    public var reasoning: Bool
    @Parameter(title: LocalizedStringResource("Thinking Length", table: "HanlinAppIntents"), default: 0)
    public var thinkingLength: Int
    @Parameter(title: LocalizedStringResource("Temperature", table: "HanlinAppIntents"))
    public var temperature: Double?
    @Parameter(title: LocalizedStringResource("Top P", table: "HanlinAppIntents"))
    public var topP: Double?
    @Parameter(title: LocalizedStringResource("Maximum Output Tokens", table: "HanlinAppIntents"))
    public var maxTokens: Int?
    @Parameter(title: LocalizedStringResource("System Message", table: "HanlinAppIntents"))
    public var systemMessage: String?

    public init() {}

    public static var parameterSummary: some ParameterSummary {
        Summary("Ask \(\.$prompt)") {
            \.$files
            \.$urls
            \.$model
            \.$conversationID
            \.$conversationStorage
            \.$responseMode
            \.$toolMode
            \.$capabilities
            \.$search
            \.$knowledge
            \.$reasoning
            \.$thinkingLength
            \.$temperature
            \.$topP
            \.$maxTokens
            \.$systemMessage
        }
    }

    @MainActor
    public func perform() async throws -> some IntentResult & ReturnsValue<HanlinAskResponseEntity> {
        var answer = try await HanlinAskConversation.run(
            prompt: prompt, files: files ?? [], urls: urls ?? [],
            conversationID: conversationID, modelID: model?.id, tools: useTools,
            capabilities: capabilities ?? [], search: search, knowledge: knowledge, reasoning: reasoning,
            thinkingLength: thinkingLength, temperature: temperature, topP: topP,
            maxTokens: maxTokens, systemMessage: systemMessage,
            selectedOnly: toolMode == .selectedOnly, storage: conversationStorage
        ) { approval in
            guard responseMode == .showResponse else { throw HanlinAskError.interactionRequired }
            let allow = IntentChoiceOption(title: LocalizedStringResource("Allow", table: "HanlinAppIntents"))
            let decline = IntentChoiceOption(title: LocalizedStringResource("Decline", table: "HanlinAppIntents"))
            let chosen = try await requestChoice(between: [allow, decline],
                dialog: IntentDialog(stringLiteral: approval.toolName),
                view: Text(verbatim: approval.reviewText))
            return chosen == allow
        }
        var returnedCopies: HanlinAskPreparedFiles?
        var returned = false
        defer { if !returned { returnedCopies?.discardUnadmitted() } }
        do {
            try Task.checkCancellation()
            if responseMode == .showResponse {
                let askMore = IntentChoiceOption(title: LocalizedStringResource("Ask More", table: "HanlinAppIntents"))
                // Finish is a successful user choice. Apple's actual dismissal is
                // allowed to throw cancellation; never convert it into a result.
                let finish = IntentChoiceOption(title: LocalizedStringResource("Finish", table: "HanlinAppIntents"))
                let chosen = try await requestChoice(between: [askMore, finish],
                    view: HanlinAskResponseView(messages: answer.messages))
                answer.output.status = chosen == finish ? .finish : .success
            }
            try Task.checkCancellation()
            if let lifetime = answer.temporaryLifetime {
                let prepared = try lifetime.prepareReturnedDocuments(answer.output)
                answer.output = prepared.output
                returnedCopies = prepared.copies
            }
            let value = try HanlinAskResponseEntity(answer.output)
            if answer.output.status == .finish { try await answer.temporaryLifetime?.finish() }
            try Task.checkCancellation()
            returned = true
            return .result(value: value)
        } catch {
            // A system dismissal remains its original thrown cancellation.
            // The exact request ticket cannot retire another caller's later turn.
            try? await answer.temporaryLifetime?.closeAfterFailureIfCurrent()
            throw error
        }
    }
}

private struct HanlinAskResponseView: View {
    let messages: [HanlinConversationMessageSnapshot]
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image("applogo", bundle: HanlinLocalization.bundle)
                    .resizable().scaledToFit().frame(width: 28, height: 28)
                    .accessibilityHidden(true)
                Text(verbatim: "Hanlin").font(.headline)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(messages) { message in
                        ChatMarkdownView(text: message.text, allowsRemoteImages: false)
                            .environment(\.hanlinMessageCitations,
                                         HanlinAskCompletedResponse.citations(for: message))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        }
        .padding()
    }
}
