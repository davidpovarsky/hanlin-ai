#if canImport(TranslationUIProvider)
import HanlinChatCore
import HanlinChatUI
import HanlinLocalization
import HanlinPresentationKit
import SwiftUI
import UIKit

@MainActor
struct HanlinTranslationChatTranscript: View {
    @Bindable var session: TranslationProviderSession
    @State private var follow = ChatAutoFollowController()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let bottomID = "hanlin-translation-transcript-bottom"

    var body: some View {
        GeometryReader { viewport in
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        ForEach(session.chatMessages) { message in
                            HanlinTranslationMessageRow(
                                message: message,
                                isStreaming: session.isChatStreaming
                                    && message.id == session.chatMessages.last?.id,
                                containerWidth: max(0, viewport.size.width - 32),
                                onRendered: { requestScroll(proxy) },
                                onSelectionBegan: {
                                    follow.pauseFollowing(reason: "textSelection")
                                }
                            )
                            .id(message.id)
                        }
                        if let error = session.chatError {
                            Label(error, systemImage: "exclamationmark.triangle")
                                .foregroundStyle(.red)
                                .font(HanlinTypography.footnote)
                                .textSelection(.enabled)
                                .accessibilityIdentifier("hanlin-translation-chat-error")
                        }
                        Color.clear.frame(height: 1).id(bottomID)
                    }
                    .padding(16)
                }
                .scrollDismissesKeyboard(.interactively)
                .onScrollGeometryChange(for: ChatAutoFollowPosition.self) { geometry in
                    ChatAutoFollowPosition(
                        layout: ChatAutoFollowLayout(
                            contentHeight: Double(geometry.contentSize.height),
                            viewportHeight: Double(geometry.containerSize.height),
                            topInset: Double(geometry.contentInsets.top),
                            bottomInset: Double(geometry.contentInsets.bottom)
                        ),
                        contentOffsetY: Double(geometry.contentOffset.y)
                    )
                } action: { old, new in
                    follow.updatePosition(new)
                    if old.layout != new.layout { requestScroll(proxy) }
                }
                .onScrollPhaseChange { _, phase in
                    switch phase {
                    case .tracking, .interacting, .decelerating:
                        follow.userInteractionBegan()
                    case .idle:
                        follow.userInteractionEnded()
                    case .animating:
                        break
                    @unknown default:
                        break
                    }
                }
                .onChange(of: session.chatMessages.count) {
                    requestScroll(proxy)
                }
                .onChange(of: session.isChatStreaming) { _, isStreaming in
                    if isStreaming { follow.beginRun() }
                    else if !follow.state.isUserInteracting { follow.runEnded() }
                    requestScroll(proxy)
                }
                .overlay(alignment: .bottomTrailing) {
                    if follow.showsScrollToBottomButton {
                        Button {
                            follow.resumeFollowing()
                            requestScroll(proxy, animated: true, force: true)
                        } label: {
                            Image(systemName: "arrow.down")
                                .padding(12)
                                .background(.regularMaterial, in: Circle())
                        }
                        .accessibilityLabel(String(localized: "Latest message",
                            table: "TranslationChat", bundle: HanlinLocalization.bundle))
                        .accessibilityIdentifier("hanlin-translation-follow-latest")
                        .padding(12)
                    }
                }
                .onDisappear {
                    follow.invalidateLayout()
                }
            }
        }
        .accessibilityIdentifier("hanlin-translation-transcript")
    }

    private func requestScroll(_ proxy: ScrollViewProxy, animated: Bool = false, force: Bool = false) {
        follow.scheduleScroll(animated: animated && !reduceMotion, force: force) { animate in
            if animate {
                withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo(bottomID, anchor: .bottom) }
            } else {
                proxy.scrollTo(bottomID, anchor: .bottom)
            }
        }
    }
}

@MainActor
private struct HanlinTranslationMessageRow: View {
    let message: HanlinChatMessage
    let isStreaming: Bool
    let containerWidth: CGFloat
    let onRendered: @MainActor @Sendable () -> Void
    let onSelectionBegan: @MainActor () -> Void
    private struct SelectionSnapshot: Identifiable {
        let id = UUID()
        let text: String
    }
    @State private var selection: SelectionSnapshot? = nil
    @Environment(\.locale) private var locale
    @Environment(\.layoutDirection) private var direction
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.hanlinHostColors) private var hostColors

    var body: some View {
        Group {
            if message.role == "user" {
                HanlinUserMessageBubble(text: message.content, containerWidth: containerWidth) {
                    HanlinMessageActionMenu(actions: actions)
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
            } else {
                HanlinAssistantMessageBubble(isResponding: isStreaming) {
                    HStack(spacing: 6) {
                        Text("Hanlin").font(HanlinTypography.caption).foregroundStyle(.secondary)
                        if isStreaming {
                            ProgressView().controlSize(.mini)
                                .accessibilityLabel(String(localized: "Responding",
                                    table: "TranslationChat", bundle: HanlinLocalization.bundle))
                        }
                    }
                    .chatMessagePreviewSource(presentPreview)
                    HanlinMessageMarkdownView(
                        text: message.content,
                        imageConfig: .init(enabled: true,
                            allowedImageTypes: [.remote(allowedDomains: [])],
                            fullscreenViewerEnabled: true),
                        onRendered: onRendered,
                        onSelectionActivity: { _, active in
                            if active { onSelectionBegan() }
                        }
                    )
                    .environment(\.chatMessageLongPressPreview, presentPreview)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .sheet(item: $selection) { snapshot in
            HanlinTranslationMessageSelection(text: snapshot.text)
        }
    }

    private var actions: [HanlinMessageAction] {
        let available = HanlinMessageActions(
            copy: { UIPasteboard.general.string = message.content },
            select: {
                onSelectionBegan()
                selection = SelectionSnapshot(text: message.content)
            }
        )
        return message.role == "user"
            ? available.userMenu
            : available.assistantMenu(state: .init(isResponding: isStreaming))
    }

    private func presentPreview(from source: UIView, at point: CGPoint) {
        onSelectionBegan()
        HanlinMessagePreviewPresenter.present(
            from: source, at: point, preferredWidth: containerWidth,
            style: .init(locale: locale, layoutDirection: direction,
                colorScheme: colorScheme, dynamicTypeSize: dynamicTypeSize, hostColors: hostColors),
            actions: actions
        ) {
            HanlinMessageMarkdownView(text: message.content)
        }
    }
}

@MainActor
private struct HanlinTranslationMessageSelection: View {
    let text: String
    @State private var selectAll = false
    @State private var selectedText: String?
    @State private var isCopied = false

    var body: some View {
        HanlinMessageSelectionView(
            text: text, shouldSelectAll: $selectAll, isCopied: isCopied,
            copy: {
                UIPasteboard.general.string = selectedText ?? text
                isCopied = true
            }
        ) {
            HanlinMessageMarkdownView(
                text: text,
                onSelectionChanged: { selection in
                    selectedText = selection.text.isEmpty ? nil : selection.text
                    isCopied = false
                },
                documentSelectionMode: true,
                selectAllRequest: $selectAll
            )
        }
    }
}
#endif
