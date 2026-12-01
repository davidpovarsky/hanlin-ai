#if canImport(TranslationUIProvider)
import HanlinChatUI
import HanlinLocalization
import HanlinPresentationKit
import SwiftUI

@MainActor
struct HanlinTranslationChatComposer: View {
    @Bindable var draft: HanlinComposerDraft
    let isStreaming: Bool
    let sourceText: String
    let availableHeight: CGFloat
    let onSend: () -> Void
    let onStop: (() -> Void)?
    let onHome: () -> Void
    let onApps: () -> Void
    @State private var isExpanded = false
    @State private var page: Page? = nil
    @State private var editorHeight = HanlinMorphStyle.editorMinimumHeight
    @State private var toolbarHeight: CGFloat = 44
    @State private var isEditorExpanded = false
    @FocusState private var editorFocused: Bool
    @Environment(\.hanlinChatAppearance) private var appearance
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private enum Page: Hashable { case source }

    private var canSend: Bool {
        !isStreaming && !draft.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var layout: HanlinMorphGeometry.Layout {
        HanlinMorphGeometry.layout(
            availableHeight: availableHeight, accessoryNaturalHeight: 0,
            capabilitiesHeight: 0, naturalEditorHeight: editorHeight,
            toolbarHeight: toolbarHeight, isPanelExpanded: isExpanded,
            isEditorExpanded: isEditorExpanded
        )
    }

    var body: some View {
        HanlinMorphComposer(
            isExpanded: $isExpanded, activePage: $page,
            availableHeight: availableHeight,
            accessoryHeight: layout.hostOverhead, inputHeight: layout.inputHeight,
            title: { page in
                page == .source
                    ? String(localized: "Selected source", table: "TranslationChat", bundle: HanlinLocalization.bundle)
                    : String(localized: "Action Center", bundle: HanlinLocalization.bundle)
            },
            subtitle: { _ in "" },
            backIdentifier: { _ in "hanlin-translation-action-back" },
            onOpen: { editorFocused = false },
            onBackgroundTap: {},
            onToolbarHeightChange: { height in
                if height.isFinite, height > 1, abs(height - toolbarHeight) > 1 {
                    toolbarHeight = height
                }
            },
            home: {
                VStack(alignment: .leading, spacing: 12) {
                    Button(action: onHome) {
                        Label(String(localized: "Translation home", table: "TranslationChat",
                            bundle: HanlinLocalization.bundle), systemImage: "character.book.closed")
                    }
                    .accessibilityIdentifier("hanlin-translation-chat-home")
                    Button(action: onApps) {
                        Label(String(localized: "Apps", bundle: HanlinLocalization.bundle),
                            systemImage: "square.grid.2x2")
                    }
                    .accessibilityIdentifier("hanlin-translation-chat-apps")
                    if !sourceText.isEmpty {
                        Button { page = .source } label: {
                            Label(String(localized: "Selected source", table: "TranslationChat",
                                bundle: HanlinLocalization.bundle), systemImage: "text.quote")
                        }
                        .accessibilityIdentifier("hanlin-translation-chat-source")
                    }
                }
                .font(HanlinTypography.body)
                .frame(maxWidth: .infinity, alignment: .leading)
                .buttonStyle(.plain)
            },
            detail: { _ in
                Text(sourceText)
                    .font(HanlinTypography.body)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("hanlin-translation-source-text")
            },
            input: { editor }
        )
        .onChange(of: draft.text) { _, text in
            if text.isEmpty { isEditorExpanded = false }
        }
    }

    private var editor: some View {
        VStack(spacing: HanlinMorphStyle.inputControlsSpacing) {
            NativeMultilineTextEditor(
                text: $draft.text, textHeight: $editorHeight,
                placeholderText: String(localized: "Message", bundle: HanlinLocalization.bundle),
                minHeight: isEditorExpanded ? layout.editorHeight : HanlinMorphStyle.editorMinimumHeight,
                maxHeight: isEditorExpanded ? layout.editorHeight : layout.editorMaximumHeight,
                usesAutomaticLineLimits: !isEditorExpanded,
                onSendMessage: { if canSend { onSend() } },
                readCurrentTextState: { draft.snapshot }
            )
            .frame(height: layout.editorHeight)
            .focused($editorFocused)
            .accessibilityIdentifier("hanlin-chat-input")
            .padding(.trailing, draft.text.isEmpty ? 0 : HanlinMorphStyle.inputControlHitSize)
            .padding(.horizontal, 11)
            .padding(.top, HanlinMorphStyle.inputTopInset)
            .overlay(alignment: .topTrailing) {
                if !draft.text.isEmpty {
                    Button {
                        withAnimation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.86)) {
                            isEditorExpanded.toggle()
                        }
                    } label: {
                        Image(systemName: isEditorExpanded
                            ? "arrow.down.right.and.arrow.up.left"
                            : "arrow.up.left.and.arrow.down.right")
                            .font(HanlinTypography.subheadline)
                            .foregroundStyle(.secondary)
                            .frame(width: HanlinMorphStyle.inputControlHitSize,
                                height: HanlinMorphStyle.inputControlHitSize)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(isEditorExpanded
                        ? String(localized: "Collapse", bundle: HanlinLocalization.bundle)
                        : String(localized: "Expand Long Text Editor", bundle: HanlinLocalization.bundle))
                    .accessibilityIdentifier("hanlin-composer-expand-editor")
                    .padding(.trailing, 3)
                    .padding(.top, 2)
                }
            }

            HStack {
                Spacer(minLength: 0)
                if isStreaming {
                    if let onStop {
                        Button(action: onStop) {
                            Image(systemName: "stop.fill")
                                .font(HanlinTypography.fixed(size: 12, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: HanlinMorphStyle.sendButtonSize,
                                    height: HanlinMorphStyle.sendButtonSize)
                                .background(Color.red, in: Circle())
                        }
                        .accessibilityLabel(String(localized: "Stop response",
                            table: "TranslationChat", bundle: HanlinLocalization.bundle))
                        .accessibilityIdentifier("hanlin-chat-stop")
                    } else {
                        ProgressView()
                            .accessibilityLabel(String(localized: "Responding",
                                table: "TranslationChat", bundle: HanlinLocalization.bundle))
                    }
                } else {
                    Button(action: onSend) {
                        Image(systemName: "arrow.up")
                            .font(HanlinTypography.fixed(size: 15, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: HanlinMorphStyle.sendButtonSize,
                                height: HanlinMorphStyle.sendButtonSize)
                            .background(appearance.composerAccent ?? .accentColor, in: Circle())
                    }
                    .disabled(!canSend)
                    .opacity(canSend ? 1 : 0.42)
                    .accessibilityLabel(String(localized: "Send message",
                        table: "TranslationChat", bundle: HanlinLocalization.bundle))
                    .accessibilityIdentifier("hanlin-chat-send")
                }
            }
            .buttonStyle(.plain)
            .frame(height: HanlinMorphStyle.inputControlHitSize)
            .padding(.horizontal, HanlinMorphStyle.inputControlsInset)
            .padding(.bottom, HanlinMorphStyle.inputControlsInset)
        }
        .frame(minHeight: HanlinMorphStyle.launcherSize)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("hanlin-composer-surface")
    }
}
#endif
