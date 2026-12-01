#if canImport(TranslationUIProvider)
import HanlinChatUI
import HanlinLocalization
import SwiftUI

/// Compact host for the same message, document and composer components used by Hanlin.
@MainActor
public struct TranslationProviderMiniChatView: View {
    @Bindable public var session: TranslationProviderSession
    @State private var draft: HanlinComposerDraft
    @Environment(\.hanlinChatAppearance) private var appearance

    public init(session: TranslationProviderSession) {
        self.session = session
        _draft = State(initialValue: HanlinComposerDraft())
    }

    init(session: TranslationProviderSession, draft: HanlinComposerDraft) {
        self.session = session
        _draft = State(initialValue: draft)
    }

    public var body: some View {
        GeometryReader { geometry in
            HanlinTranslationChatTranscript(session: session)
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    HanlinTranslationChatComposer(
                        draft: draft,
                        isStreaming: session.isChatStreaming,
                        sourceText: session.sourceText,
                        availableHeight: geometry.size.height,
                        onSend: send,
                        onStop: session.cancelChat,
                        onHome: { session.path = [] },
                        onApps: { session.path.append(.apps) }
                    )
                }
        }
        .hanlinChatAppearance(compactAppearance)
        .navigationTitle(Text("Ask Hanlin", bundle: HanlinLocalization.bundle))
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("hanlin-translation-chat")
    }

    /// Honor a host's explicit overrides and otherwise retain its semantic tint.
    /// TranslationUIProvider does not promise another app's brand color.
    private var compactAppearance: HanlinChatAppearance {
        var result = appearance
        result.composerAccent = result.composerAccent ?? .accentColor
        result.composerHighlight = result.composerHighlight ?? .accentColor
        result.userMessageBackground = result.userMessageBackground ?? .accentColor
        result.capabilityAccent = result.capabilityAccent ?? .accentColor
        return result
    }

    private func send() {
        let prompt = draft.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !prompt.isEmpty, !session.isChatStreaming else { return }
        session.sendChatMessage(prompt)
        draft.text = ""
    }
}
#endif
