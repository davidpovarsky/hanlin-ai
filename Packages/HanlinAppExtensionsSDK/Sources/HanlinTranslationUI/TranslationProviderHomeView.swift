#if canImport(TranslationUIProvider)
import HanlinLocalization
// TranslationProviderHomeView.swift
// ChavrusaChatTranslationProvider

import Foundation
import HanlinPlatformContracts
import HanlinScriptExtensions
import SwiftUI
@preconcurrency import Translation
@preconcurrency import TranslationUIProvider

public struct TranslationProviderHomeView: View {
    @Bindable public var session: TranslationProviderSession
    @State private var configuration = TranslationSession.Configuration(source: nil, target: nil)

    public init(session: TranslationProviderSession) {
        self.session = session
    }

    public var body: some View {
        let input = session.sourceText
        Form {
            Section(hanlin: "Selected text") {
                Text(session.sourceText.isEmpty ? String(localized: "No text selected", bundle: HanlinLocalization.bundle) : session.sourceText)
                    .accessibilityIdentifier("hanlin-translation-home-source")
            }

            Section(hanlin: "Translation") {
                if session.translatedText.isEmpty {
                    ContentUnavailableView(hanlin: "Ready to translate", systemImage: "translate")
                } else {
                    Text(session.translatedText)
                        .textSelection(.enabled)
                }
            }

            Section(hanlin: "Ask Hanlin") {
                Button {
                    session.path.append(.chat)
                } label: {
                    Label(String(localized: "Open chat", table: "TranslationChat",
                        bundle: HanlinLocalization.bundle), systemImage: "bubble.left.and.bubble.right")
                }
                .accessibilityIdentifier("hanlin-translation-open-chat")
                HStack(spacing: 8) {
                    TextField(hanlin: "Ask about this text...", text: $session.quickQuery)
                        .onSubmit {
                            submitQuickQuery()
                        }

                    Button {
                        submitQuickQuery()
                    } label: {
                        Image(systemName: "arrow.up.circle.fill")
                            .font(.title2)
                    }
                    .disabled(session.quickQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || session.isChatStreaming)
                }
            }
        }
        .navigationTitle(Text("ChavrusaChat", bundle: HanlinLocalization.bundle))
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button {
                    session.path.append(.apps)
                } label: {
                    Label(hanlin: "Apps", systemImage: "square.grid.2x2")
                }
                .accessibilityLabel(Text("Mini Apps", bundle: HanlinLocalization.bundle))
            }

            ToolbarItem(placement: .confirmationAction) {
                Button(session.context.allowsReplacement ? String(localized: "Replace", bundle: HanlinLocalization.bundle) : String(localized: "Done", bundle: HanlinLocalization.bundle)) {
                    session.finish()
                }
                .disabled(session.translatedText.isEmpty)
            }
        }
        .onChange(of: Data(input.utf8)) { configuration.invalidate() }
        .onDisappear { session.cancelTranslation() }
        .translationTask(configuration) { @MainActor translationSession in
            await session.translateSelection(input) {
                try await translationSession.translate($0).targetText
            }
        }
    }

    private func submitQuickQuery() {
        let q = session.quickQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty, !session.isChatStreaming else { return }
        session.quickQuery = ""
        session.path.append(.chat)
        session.sendChatMessage(q)
    }
}

#endif
