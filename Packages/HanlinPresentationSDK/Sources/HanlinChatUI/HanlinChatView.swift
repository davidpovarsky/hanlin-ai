#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import UIKit
import HanlinPresentationKit

/// The canonical Hanlin workspace layout, extracted from ChatView. The existing
/// host supplies its transcript/auto-follow and composer; this package owns no
/// models, SwiftData context, engine, provider, or global conversation selection.
public struct HanlinChatView<Transcript: View, Composer: View>: View {
    public let shell: ShellDescriptor
    public let showsComposerBackdrop: Bool
    private let transcript: Transcript
    private let composer: Composer
    @Environment(\.hanlinChatAppearance) private var appearance

    public init(shell: ShellDescriptor,
                showsComposerBackdrop: Bool = true,
                @ViewBuilder transcript: () -> Transcript,
                @ViewBuilder composer: () -> Composer) {
        self.shell = shell; self.showsComposerBackdrop = showsComposerBackdrop
        self.transcript = transcript(); self.composer = composer()
    }

    public var body: some View {
        VStack {
            ZStack(alignment: .bottom) {
                transcript
                // A host with a persistent sibling composer already gives the
                // transcript its own viewport; no overlay obscures its last rows.
                if showsComposerBackdrop {
                    LinearGradient(
                        colors: [(appearance.conversationBackground ?? Color(uiColor: .systemBackground)).opacity(0),
                                 appearance.conversationBackground ?? Color(uiColor: .systemBackground)],
                        startPoint: .top, endPoint: .center
                    )
                    .frame(height: 120)
                    .allowsHitTesting(false)
                    .zIndex(0)
                }
                composer
                    .transformEnvironment(\.font) { font in
                        if let composerFont = appearance.composerFont { font = composerFont }
                    }
            }
        }
        .environment(\.hanlinPresentationShell, shell)
        .transformEnvironment(\.font) { font in
            if let bodyFont = appearance.bodyFont { font = bodyFont }
        }
        .background { appearance.conversationBackground }
    }
}

/// A new identity restarts the dismissal interval even when the same action repeats.
public struct HanlinToast: Identifiable, Sendable {
    public let id = UUID()
    public let title: String
    public let symbol: String
    public let duration: Duration

    public init(_ title: String, symbol: String = "checkmark.circle.fill", duration: Duration = .seconds(2)) {
        self.title = title
        self.symbol = symbol
        self.duration = duration
    }
}

public extension View {
    func hanlinToast(_ toast: Binding<HanlinToast?>) -> some View {
        overlay(alignment: .top) { HanlinToastPresenter(toast: toast) }
    }
}

private struct HanlinToastPresenter: View {
    @Binding var toast: HanlinToast?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.chatMotion) private var motion
    @Environment(\.hanlinChatAppearance) private var appearance
    @Environment(\.hanlinHostSurface) private var host

    var body: some View {
        ZStack {
            if let item = toast {
                HStack(spacing: 9) {
                    Image(systemName: item.symbol)
                        .foregroundStyle(appearance.resolvedComposerControlAccent(hostAccent: host.accent))
                    Text(item.title).font(.subheadline.weight(.medium))
                }
                .padding(.horizontal, 17).padding(.vertical, 11)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .shadow(color: .black.opacity(0.13), radius: 10, y: 4)
                .padding(.top, 10)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("hanlin-toast")
                .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: -9)))
            }
        }
        .allowsHitTesting(false)
        .animation(motion.isAnimated ? .easeInOut(duration: 0.23) : nil, value: toast?.id)
        .task(id: toast?.id) {
            guard let item = toast else { return }
            UIAccessibility.post(notification: .announcement, argument: item.title)
            do { try await Task.sleep(for: item.duration) } catch { return }
            if toast?.id == item.id { toast = nil }
        }
    }
}

private struct PresentationShellKey: EnvironmentKey {
    static let defaultValue = ShellDescriptor(id: "hanlin.standard", title: "Hanlin")
}

public extension EnvironmentValues {
    var hanlinPresentationShell: ShellDescriptor {
        get { self[PresentationShellKey.self] }
        set { self[PresentationShellKey.self] = newValue }
    }
}

/// Research sources use the native inspector; the host retains source/navigation
/// authority and supplies its existing source view through this slot.
public struct HanlinResearchShell<Content: View, Sources: View>: View {
    @Binding private var showsSources: Bool
    private let content: Content
    private let sources: Sources
    public init(showsSources: Binding<Bool>, @ViewBuilder content: () -> Content,
                @ViewBuilder sources: () -> Sources) {
        _showsSources = showsSources; self.content = content(); self.sources = sources()
    }
    public var body: some View {
        content
            .inspector(isPresented: $showsSources) { sources.inspectorColumnWidth(min: 240, ideal: 300, max: 420) }
    }
}
#endif
