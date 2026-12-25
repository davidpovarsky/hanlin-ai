// HanlinChatUIComponents.swift
// HanlinScriptUI
//
// Shared, extension-safe SwiftUI chat presentation components.
// Reused across main app and Translation Provider compact chat.

import HanlinChatCore
import HanlinPlatformContracts
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

private extension Color {
    static var chatSystemGray4: Color {
        #if canImport(UIKit)
        Color(uiColor: .systemGray4)
        #else
        Color.gray.opacity(0.3)
        #endif
    }

    static var chatSecondaryBackground: Color {
        #if canImport(UIKit)
        Color(uiColor: .secondarySystemBackground)
        #else
        Color.secondary.opacity(0.15)
        #endif
    }

    static var chatSystemBackground: Color {
        #if canImport(UIKit)
        Color(uiColor: .systemBackground)
        #else
        Color.primary.opacity(0.05)
        #endif
    }
}

public enum HanlinChatPresentationMode: Sendable {
    case full
    case compact
}

// MARK: - Shared Send Control

public struct HanlinChatSendButton: View {
    /// One arrow in every presentation mode: the triangle read as "play", not as "send".
    static let symbolName = "arrow.up.circle.fill"

    public let canSend: Bool
    public let isStreaming: Bool
    /// Public API that callers pass. It chose between two send icons and no longer changes the look.
    public let presentationMode: HanlinChatPresentationMode
    public let tint: Color
    public let size: CGFloat
    public let action: () -> Void

    public init(
        canSend: Bool,
        isStreaming: Bool,
        presentationMode: HanlinChatPresentationMode,
        tint: Color = .accentColor,
        size: CGFloat = 32,
        action: @escaping () -> Void
    ) {
        self.canSend = canSend
        self.isStreaming = isStreaming
        self.presentationMode = presentationMode
        self.tint = tint
        self.size = size
        self.action = action
    }

    /// A tint chosen by the caller stays; only the default follows the host.
    private var sendStyle: HanlinHostStyle { tint == .accentColor ? .accent(or: tint) : .original(tint) }

    public var body: some View {
        Button {
            if canSend && !isStreaming { action() }
        } label: {
            Image(systemName: Self.symbolName)
                .resizable()
                .frame(width: size, height: size)
                .foregroundStyle(canSend && !isStreaming ? sendStyle : .original(.chatSystemGray4))
        }
        .disabled(!canSend || isStreaming)
        .accessibilityLabel("Send")
    }
}

// MARK: - Message Bubble

public struct HanlinChatMessageBubble: View {
    public let message: HanlinChatMessage
    public let isStreaming: Bool
    public let presentationMode: HanlinChatPresentationMode

    public init(
        message: HanlinChatMessage,
        isStreaming: Bool = false,
        presentationMode: HanlinChatPresentationMode = .compact
    ) {
        self.message = message
        self.isStreaming = isStreaming
        self.presentationMode = presentationMode
    }

    public var body: some View {
        HStack(alignment: .bottom, spacing: presentationMode == .compact ? 8 : 12) {
            if message.role == "assistant" {
                assistantAvatar
                assistantContent
                Spacer(minLength: presentationMode == .compact ? 32 : 48)
            } else {
                Spacer(minLength: presentationMode == .compact ? 32 : 48)
                userContent
            }
        }
    }

    private var assistantAvatar: some View {
        Image(systemName: "sparkles")
            .font(.caption)
            .foregroundStyle(HanlinHostStyle.accentForeground(or: .white))
            .padding(6)
            .background(HanlinHostStyle.accent(or: .accentColor), in: Circle())
    }

    private var assistantContent: some View {
        VStack(alignment: .leading, spacing: 4) {
            if message.content.isEmpty && isStreaming {
                HStack(spacing: 6) {
                    ProgressView()
                        .controlSize(.small)
                    Text("Thinking...")
                        .font(presentationMode == .compact ? .subheadline : .body)
                        .hanlinSecondaryForeground()
                }
                .padding(presentationMode == .compact ? 12 : 14)
            } else {
                Text(message.content)
                    .font(presentationMode == .compact ? .subheadline : .body)
                    .foregroundStyle(HanlinHostStyle.foreground(or: .primary))
                    .textSelection(.enabled)
                    .padding(presentationMode == .compact ? 12 : 14)
            }
        }
        .background(HanlinHostStyle.surface(or: .chatSecondaryBackground), in: RoundedRectangle(cornerRadius: 16))
    }

    private var userContent: some View {
        Text(message.content)
            .font(presentationMode == .compact ? .subheadline : .body)
            .foregroundStyle(HanlinHostStyle.accentForeground(or: .white))
            .textSelection(.enabled)
            .padding(presentationMode == .compact ? 12 : 14)
            .background(HanlinHostStyle.accent(or: .accentColor), in: RoundedRectangle(cornerRadius: 16))
    }
}

// MARK: - Chat Composer

public struct HanlinChatComposer: View {
    @Binding public var text: String
    public let canSend: Bool
    public let isStreaming: Bool
    public let presentationMode: HanlinChatPresentationMode
    public let placeholder: String
    public let isStopping: Bool
    public let stopLabel: String
    public let stoppingLabel: String
    public let onStop: (() -> Void)?
    public let onSend: () -> Void

    @FocusState private var isInputFocused: Bool

    public init(
        text: Binding<String>,
        canSend: Bool,
        isStreaming: Bool = false,
        presentationMode: HanlinChatPresentationMode = .compact,
        placeholder: String = "Ask Hanlin...",
        isStopping: Bool = false,
        stopLabel: String = "Stop",
        stoppingLabel: String = "Stopping...",
        onStop: (() -> Void)? = nil,
        onSend: @escaping () -> Void
    ) {
        self._text = text
        self.canSend = canSend
        self.isStreaming = isStreaming
        self.presentationMode = presentationMode
        self.placeholder = placeholder
        self.isStopping = isStopping
        self.stopLabel = stopLabel
        self.stoppingLabel = stoppingLabel
        self.onStop = onStop
        self.onSend = onSend
    }

    public var body: some View {
        HStack(spacing: 8) {
            TextField(placeholder, text: $text, axis: .vertical)
                .textFieldStyle(.plain)
                .lineLimit(1...4)
                .font(presentationMode == .compact ? .subheadline : .body)
                .padding(10)
                .background(HanlinHostStyle.surface(or: .chatSecondaryBackground), in: RoundedRectangle(cornerRadius: 18))
                .focused($isInputFocused)
                .onSubmit {
                    if canSend && !isStreaming {
                        onSend()
                    }
                }

            if (isStreaming || isStopping), let onStop {
                Button(action: onStop) {
                    Group {
                        if isStopping { ProgressView().controlSize(.small) }
                        else { Image(systemName: "stop.circle.fill").resizable() }
                    }
                    .frame(width: 32, height: 32)
                }
                .disabled(isStopping)
                .accessibilityLabel(isStopping ? stoppingLabel : stopLabel)
                .accessibilityIdentifier("hanlin-chat-stop")
            } else {
                HanlinChatSendButton(
                    canSend: canSend,
                    isStreaming: isStreaming,
                    presentationMode: presentationMode,
                    action: onSend
                )
            }
        }
        .padding(.horizontal, presentationMode == .compact ? 12 : 16)
        .padding(.vertical, 8)
        .background(HanlinHostStyle.background(or: .chatSystemBackground))
    }
}

// MARK: - Error Banner

public struct HanlinChatErrorBanner: View {
    public let errorMessage: String

    public init(errorMessage: String) {
        self.errorMessage = errorMessage
    }

    public var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.red)
            Text(errorMessage)
                .font(.caption)
                .foregroundStyle(.red)
        }
        .padding(8)
        .background(Color.red.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
        .padding(.horizontal, 16)
    }
}
