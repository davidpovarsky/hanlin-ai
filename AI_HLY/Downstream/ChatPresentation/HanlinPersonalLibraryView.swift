import HanlinLocalization
import HanlinPresentationKit
import SwiftData
import SwiftUI
import UIKit

/// A transient navigation request; the original SwiftData record remains the owner.
struct HanlinConversationSelection: Identifiable {
    let id = UUID()
    let conversationID: UUID
    var source: ChatSourceDestination?
    var messageID: UUID?
}

/// The same compact sidebar controls in narrow and wide workspaces.
struct HanlinSidebarActions: View {
    let onOpenSettings: () -> Void
    @Environment(\.locale) private var locale
    @ScaledMetric(relativeTo: .title2) private var symbolPointSize: CGFloat = 22

    var body: some View {
        HStack {
            Spacer(minLength: 12)
            HanlinNativeSidebarAction(
                title: String(localized: "Settings", bundle: HanlinLocalization.bundle, locale: locale),
                systemImage: "person.crop.circle.fill", symbolPointSize: min(symbolPointSize + 6, 42),
                identifier: "hanlin-settings-tab", action: onOpenSettings)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("hanlin-sidebar-actions")
    }
}

/// UIKit owns the visible button and its accessibility hit geometry together.
private struct HanlinNativeSidebarAction: UIViewRepresentable {
    let title: String
    let systemImage: String
    let symbolPointSize: CGFloat
    let identifier: String
    let action: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(action: action) }

    func makeUIView(context: Context) -> UIButton {
        let button = UIButton(type: .system)
        button.addTarget(context.coordinator, action: #selector(Coordinator.activate),
                         for: .primaryActionTriggered)
        #if targetEnvironment(simulator)
        if HanlinHistoryRevealReadback.isEnabled {
            button.addSubview(HanlinHistoryFooterWindowReadback(identifier: identifier))
        }
        #endif
        return button
    }

    func updateUIView(_ button: UIButton, context: Context) {
        let coordinator = context.coordinator
        coordinator.action = action
        // Keep the native glass configuration mounted across equivalent updates.
        // A different symbol or Dynamic Type size needs a new configuration.
        if coordinator.configuredAppearance?.symbol != systemImage
            || coordinator.configuredAppearance?.size != symbolPointSize {
            var configuration = UIButton.Configuration.glass()
            configuration.image = UIImage(
                systemName: systemImage,
                withConfiguration: UIImage.SymbolConfiguration(pointSize: symbolPointSize, weight: .regular))
            configuration.baseForegroundColor = .label
            configuration.cornerStyle = .capsule
            configuration.contentInsets = NSDirectionalEdgeInsets(top: 7, leading: 7, bottom: 7, trailing: 7)
            coordinator.configuredAppearance = (symbol: systemImage, size: symbolPointSize)
            button.configuration = configuration
        }
        if button.accessibilityLabel != title { button.accessibilityLabel = title }
        if button.accessibilityIdentifier != identifier { button.accessibilityIdentifier = identifier }
        if !button.isAccessibilityElement { button.isAccessibilityElement = true }
        let enabled = context.environment.isEnabled
        if button.isEnabled != enabled { button.isEnabled = enabled }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UIButton, context: Context) -> CGSize? {
        let imageSize = uiView.configuration?.image?.size ?? .zero
        let diameter = max(44, max(imageSize.width, imageSize.height)) + 14
        return CGSize(width: diameter, height: diameter)
    }

    @MainActor
    final class Coordinator: NSObject {
        var action: () -> Void
        var configuredAppearance: (symbol: String, size: CGFloat)?

        init(action: @escaping () -> Void) { self.action = action }

        @objc func activate() { action() }
    }
}

#if targetEnvironment(simulator)
private final class HanlinHistoryFooterWindowReadback: UIView {
    private let identifier: String

    init(identifier: String) {
        self.identifier = identifier
        super.init(frame: .zero)
        isHidden = true
        isUserInteractionEnabled = false
        accessibilityElementsHidden = true
    }

    required init?(coder: NSCoder) { return nil }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard let window, let button = superview as? UIButton, button.window === window else { return }
        HanlinHistoryRevealReadback.recordFooterAttachment(identifier: identifier)
    }
}
#endif

struct HanlinPersonalLibraryView: View {
    let onOpenProfile: () -> Void
    let onOpenMiniApps: () -> Void
    let onOpenVision: () -> Void
    let onOpenConversation: (HanlinConversationSelection) -> Void
    var onDone: (@MainActor @Sendable () -> Void)? = nil
    var isEmbeddedInNavigationStack: Bool = false

    @Query private var knowledgeRecords: [KnowledgeRecords]
    @Query private var memories: [MemoryArchive]
    @Query private var prompts: [PromptRepo]
    @Query private var conversations: [ChatRecords]
    @Query private var savedExcerpts: [ChatSavedExcerpt]

    private var canvasCount: Int {
        conversations.filter { $0.id != nil && !($0.canvas?.content.isEmpty ?? true) }.count
    }

    var body: some View {
        if isEmbeddedInNavigationStack {
            libraryContent
        } else {
            NavigationStack {
                libraryContent
            }
        }
    }

    private var libraryContent: some View {
        List {
                Section(hanlin: "Personal library") {
                    NavigationLink {
                        KnowledgeListView(isPresentedInSheet: false)
                    } label: {
                        libraryRow(
                            title: String(localized: "Knowledge", bundle: HanlinLocalization.bundle),
                            symbol: "books.vertical.fill",
                            palette: .oceanBlue,
                            count: knowledgeRecords.count
                        )
                    }
                    .accessibilityIdentifier("hanlin-library-knowledge")

                    NavigationLink {
                        MemoryArchiveView()
                    } label: {
                        libraryRow(
                            title: String(localized: "Memory", bundle: HanlinLocalization.bundle),
                            symbol: "brain.head.profile.fill",
                            palette: .royalPurple,
                            count: memories.count
                        )
                    }
                    .accessibilityIdentifier("hanlin-library-memory")

                    NavigationLink {
                        PromptRepoView()
                    } label: {
                        libraryRow(
                            title: String(localized: "Prompts", bundle: HanlinLocalization.bundle),
                            symbol: "text.bubble.fill",
                            palette: .azureSky,
                            count: prompts.count
                        )
                    }
                    .accessibilityIdentifier("hanlin-library-prompts")

                    NavigationLink {
                        HanlinCanvasLibraryView(onOpenConversation: onOpenConversation)
                    } label: {
                        libraryRow(
                            title: String(localized: "Canvas", bundle: HanlinLocalization.bundle),
                            symbol: "doc.richtext.fill",
                            palette: .cobalt,
                            count: canvasCount
                        )
                    }
                    .accessibilityIdentifier("hanlin-library-canvas")

                    NavigationLink {
                        ChatSavedExcerptsView(isPresentedInSheet: false)
                            .environment(\.chatOpenSavedSource, { record, source in
                                guard let id = record.id else { return }
                                onOpenConversation(.init(conversationID: id, source: source, messageID: source.messageID))
                            })
                    } label: {
                        libraryRow(
                            title: String(localized: "Saved messages", bundle: HanlinLocalization.bundle),
                            symbol: "bookmark.fill",
                            palette: .amber,
                            count: savedExcerpts.count
                        )
                    }
                    .accessibilityIdentifier("hanlin-library-saved")
                }
            }
            .listStyle(.insetGrouped)
            .hanlinReadableSettingsLayout()
            .navigationTitle(Text("Library", bundle: HanlinLocalization.bundle))
            .accessibilityIdentifier("hanlin-personal-library")
            .toolbar {
                if !isEmbeddedInNavigationStack, let onDone {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(hanlin: "Done", action: onDone)
                            .accessibilityIdentifier("hanlin-library-done")
                    }
                }
            }
    }

    private func libraryRow(title: String, symbol: String, palette: HanlinBadgePalette, count: Int) -> some View {
        LabeledContent {
            if count > 0 {
                Text("\(count)")
                    .foregroundStyle(.secondary)
            }
        } label: {
            Label {
                Text(title)
                    .foregroundStyle(.primary)
            } icon: {
                HanlinLivelyIconBadge(symbol: symbol, palette: palette, size: 32)
            }
        }
    }
}

private struct HanlinCanvasLibraryView: View {
    @Query(sort: \ChatRecords.lastEdited, order: .reverse) private var conversations: [ChatRecords]
    let onOpenConversation: (HanlinConversationSelection) -> Void
    @State private var query = ""

    private var records: [ChatRecords] {
        conversations.filter { record in
            guard record.id != nil, let canvas = record.canvas, !canvas.content.isEmpty else { return false }
            return query.isEmpty || canvas.title.localizedStandardContains(query)
                || canvas.content.localizedStandardContains(query)
                || (record.name ?? "").localizedStandardContains(query)
        }
    }

    var body: some View {
        List(records, id: \.id) { record in
            Button {
                guard let id = record.id else { return }
                let message = record.messages?.filter { $0.showCanvas == true }
                    .max(by: { $0.timestamp < $1.timestamp })
                onOpenConversation(.init(conversationID: id, messageID: message?.id))
            } label: {
                HStack(spacing: 12) {
                    HanlinLivelyIconBadge(symbol: "doc.richtext.fill", palette: .cobalt, size: 34)
                    VStack(alignment: .leading, spacing: 3) {
                        Text((record.canvas?.title.isEmpty == false ? record.canvas?.title : nil) ?? String(localized: "Canvas", bundle: HanlinLocalization.bundle))
                            .font(HanlinTypography.body.weight(.medium))
                            .foregroundStyle(.primary)
                        Text(record.name ?? String(localized: "Chat", bundle: HanlinLocalization.bundle))
                            .font(HanlinTypography.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.forward")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                .padding(.vertical, 2)
            }
            .buttonStyle(.plain)
            .accessibilityHint(Text("Open in conversation", bundle: HanlinLocalization.bundle))
            .accessibilityIdentifier("hanlin-library-canvas-\(record.id?.uuidString ?? "unavailable")")
        }
        .listStyle(.insetGrouped)
        .hanlinReadableSettingsLayout()
        .navigationTitle(Text("Canvas", bundle: HanlinLocalization.bundle))
        .accessibilityIdentifier("hanlin-canvas-library")
        .searchable(text: $query)
        .overlay {
            if records.isEmpty {
                ContentUnavailableView {
                    VStack(spacing: 12) {
                        HanlinLivelyIconBadge(symbol: "doc.richtext.fill", palette: .cobalt, size: 52)
                        Text("No canvases", bundle: HanlinLocalization.bundle)
                    }
                }
            }
        }
    }
}
