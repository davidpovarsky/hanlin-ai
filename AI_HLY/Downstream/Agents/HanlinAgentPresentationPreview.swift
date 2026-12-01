import HanlinChatUI
import HanlinLocalization
import HanlinPresentationKit
import SwiftUI

/// Resolves only immutable presentation metadata. No conversation or agent is created.
@MainActor
struct HanlinAgentPresentationPreview: View {
    private let resolution: Resolution

    init(presentation: HostPresentationDescriptor, reference: PresentationReference) {
        let previewID = UUID()
        do {
            let resolved = try ProfileResolver.resolve(
                host: presentation, conversationID: previewID,
                assignment: .init(conversationID: previewID, profile: reference)
            )
            if !["hanlin.standard", "hanlin.research"].contains(resolved.shell.id) {
                resolution = .unavailable(
                    HanlinAgentPresentationText.string("This preview does not support the selected chat shell.")
                        + " " + resolved.shell.id
                )
            } else if resolved.profile.themeID != "system" {
                resolution = .unavailable(
                    HanlinAgentPresentationText.string("This preview does not support the selected theme.")
                        + " " + resolved.profile.themeID
                )
            } else if let motion = ChatMotionPreset(rawValue: resolved.profile.motionPresetID) {
                resolution = .ready(resolved, motion)
            } else {
                resolution = .unavailable(
                    HanlinAgentPresentationText.string("This preview does not support the selected animation preset.")
                        + " " + resolved.profile.motionPresetID
                )
            }
        } catch {
            resolution = .unavailable(
                HanlinAgentPresentationText.string("The selected presentation or one of its component libraries is unavailable on this device.")
                    + " " + reference.key
            )
        }
    }

    var body: some View {
        Group {
            switch resolution {
            case .ready(let presentation, let motion):
                HanlinAgentPresentationPreviewContent(presentation: presentation, motion: motion)
                    .hanlinChatMotion(motion)
                    .id(presentation.profile.reference)
            case .unavailable(let description):
                ContentUnavailableView {
                    Label(HanlinAgentPresentationText.string("Preview unavailable"), systemImage: "rectangle.slash")
                } description: {
                    Text(description)
                }
                .accessibilityIdentifier("hanlin-agent-presentation-preview-unavailable")
            }
        }
        .navigationTitle(HanlinAgentPresentationText.string("Preview chat"))
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("hanlin-agent-presentation-preview-screen")
    }

    private enum Resolution {
        case ready(ResolvedPresentationProfile, ChatMotionPreset)
        case unavailable(String)
    }
}

@MainActor
private struct HanlinAgentPresentationPreviewContent: View {
    let presentation: ResolvedPresentationProfile
    let motion: ChatMotionPreset
    @State private var draft = HanlinChatUI.HanlinComposerDraft()
    @State private var submittedText: String?
    @State private var isActivityActive = true
    @State private var isActivityExpanded = true
    @State private var showsSources = false
    @State private var sheet: PreviewSheet?
    @State private var composerHeight: CGFloat = 130
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private enum PreviewSheet: Identifiable {
        case sources
        case source(HanlinSourceReference)

        var id: String {
            switch self {
            case .sources: "sources"
            case .source(let source): source.id
            }
        }
    }

    private var sampleSources: [HanlinSourceReference] {
        // No URL/icon is supplied, so even the canonical source views stay local.
        [.init(id: "hanlin-agent-preview-source",
               title: HanlinAgentPresentationText.string("Sample source"), url: nil)]
    }

    var body: some View {
        GeometryReader { geometry in
            shell(availableHeight: geometry.size.height, width: geometry.size.width)
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(action: openSources) {
                    Label(HanlinAgentPresentationText.string("Sample sources"), systemImage: "sidebar.trailing")
                }
                .accessibilityIdentifier("hanlin-agent-preview-sources")
            }
        }
        .sheet(item: $sheet) { selection in
            switch selection {
            case .sources:
                sources
            case .source(let source):
                HanlinAgentPreviewSourceDetail(source: source)
            }
        }
        .onChange(of: isActivityActive) { _, active in
            isActivityExpanded = active
        }
        .transaction { transaction in
            if reduceMotion || motion == .none {
                transaction.animation = nil
                transaction.disablesAnimations = true
            }
        }
    }

    @ViewBuilder
    private func shell(availableHeight: CGFloat, width: CGFloat) -> some View {
        if presentation.shell.usesSourcesSidebar {
            HanlinChatUI.HanlinResearchShell(showsSources: $showsSources) {
                workspace(availableHeight: availableHeight, width: width)
            } sources: {
                sources
            }
            .accessibilityIdentifier("hanlin-agent-preview-research-shell")
        } else {
            workspace(availableHeight: availableHeight, width: width)
                .accessibilityIdentifier("hanlin-agent-preview-standard-shell")
        }
    }

    private func workspace(availableHeight: CGFloat, width: CGFloat) -> some View {
        HanlinChatUI.HanlinChatView(shell: presentation.shell) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(HanlinAgentPresentationText.string("Interactive preview. Messages and controls stay on this screen."))
                        .font(HanlinTypography.footnote)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("hanlin-agent-preview-notice")

                    HanlinChatUI.HanlinUserMessageBubble(
                        text: HanlinAgentPresentationText.string("How will this conversation look?"),
                        containerWidth: max(0, width - 32)
                    )
                    .frame(maxWidth: .infinity, alignment: .trailing)

                    HanlinChatUI.HanlinAssistantMessageBubble(isResponding: isActivityActive) {
                        activity
                        HanlinChatUI.HanlinMessageMarkdownView(
                            text: HanlinAgentPresentationText.string("**Sample reply**\n\nThis is the selected chat presentation. Try the composer, expand the sample activity, or open the sample source.")
                        )
                        HanlinChatUI.HanlinSourcesButton(
                            sources: sampleSources, title: HanlinAgentPresentationText.string("Sample sources"),
                            action: openSources
                        )
                    }

                    if let submittedText {
                        HanlinChatUI.HanlinUserMessageBubble(
                            text: submittedText, containerWidth: max(0, width - 32)
                        )
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .accessibilityIdentifier("hanlin-agent-preview-local-message")
                        Text(HanlinAgentPresentationText.string("Your message was added only to this preview."))
                            .font(HanlinTypography.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(16)
                .padding(.bottom, composerHeight + 6)
            }
            .scrollDismissesKeyboard(.interactively)
            .accessibilityIdentifier("hanlin-agent-preview-transcript")
        } composer: {
            HanlinAgentPreviewComposer(
                draft: draft, presentation: presentation, motion: motion,
                availableHeight: availableHeight, isActivityActive: $isActivityActive,
                onAddMessage: addMessage, onReset: reset
            )
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                guard height.isFinite, height > 0, abs(height - composerHeight) > 1 else { return }
                composerHeight = height
            }
        }
    }

    private var activity: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                isActivityExpanded.toggle()
            } label: {
                HanlinChatUI.HanlinToolActivityHeader(
                    title: HanlinAgentPresentationText.string("Sample activity"),
                    status: isActivityActive
                        ? HanlinAgentPresentationText.string("Preview running")
                        : HanlinAgentPresentationText.string("Preview complete"),
                    symbol: "text.magnifyingglass", family: .sourceSearch,
                    isActive: isActivityActive, isExpanded: isActivityExpanded
                )
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isActivityExpanded
                ? HanlinAgentPresentationText.string("Collapse sample activity")
                : HanlinAgentPresentationText.string("Expand sample activity"))
            .accessibilityIdentifier("hanlin-agent-preview-activity")
            if isActivityExpanded {
                Text(HanlinAgentPresentationText.string("Use Preview controls to switch between active and completed sample activity."))
                    .font(HanlinTypography.footnote)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("hanlin-agent-preview-activity-detail")
            }
        }
    }

    private var sources: some View {
        HanlinChatUI.HanlinSourcesList(
            sources: sampleSources, title: HanlinAgentPresentationText.string("Sample sources")
        ) { source in
            sheet = .source(source)
        }
    }

    private func openSources() {
        if presentation.shell.usesSourcesSidebar { showsSources.toggle() }
        else { sheet = .sources }
    }

    private func addMessage() {
        let text = draft.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        submittedText = text
        draft.text = ""
    }

    private func reset() {
        draft.text = ""
        submittedText = nil
        isActivityActive = true
        isActivityExpanded = true
    }
}

@MainActor
private struct HanlinAgentPreviewComposer: View {
    @Bindable var draft: HanlinChatUI.HanlinComposerDraft
    let presentation: ResolvedPresentationProfile
    let motion: ChatMotionPreset
    let availableHeight: CGFloat
    @Binding var isActivityActive: Bool
    let onAddMessage: () -> Void
    let onReset: () -> Void
    @State private var isExpanded = false
    @State private var page: Page?
    @State private var editorHeight = HanlinMorphStyle.editorMinimumHeight
    @State private var toolbarHeight: CGFloat = 44
    @FocusState private var editorFocused: Bool
    @Environment(\.hanlinChatAppearance) private var appearance

    private enum Page: Hashable { case appearance }

    private var layout: HanlinMorphGeometry.Layout {
        HanlinMorphGeometry.layout(
            availableHeight: availableHeight, accessoryNaturalHeight: 0,
            capabilitiesHeight: 0, naturalEditorHeight: editorHeight,
            toolbarHeight: toolbarHeight, isPanelExpanded: isExpanded,
            isEditorExpanded: false
        )
    }

    private var canAddMessage: Bool {
        !draft.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        HanlinChatUI.HanlinMorphComposer(
            isExpanded: $isExpanded, activePage: $page,
            availableHeight: availableHeight,
            accessoryHeight: layout.hostOverhead, inputHeight: layout.inputHeight,
            title: { page in
                page == .appearance
                    ? HanlinAgentPresentationText.string("Chat appearance")
                    : HanlinAgentPresentationText.string("Preview controls")
            },
            subtitle: { _ in "" },
            backIdentifier: { _ in "hanlin-agent-preview-controls-back" },
            onOpen: { editorFocused = false },
            onBackgroundTap: {},
            onToolbarHeightChange: { height in
                if height.isFinite, height > 1, abs(height - toolbarHeight) > 1 {
                    toolbarHeight = height
                }
            },
            home: {
                VStack(alignment: .leading, spacing: 12) {
                    Toggle(HanlinAgentPresentationText.string("Show active sample activity"), isOn: $isActivityActive)
                        .accessibilityIdentifier("hanlin-agent-preview-activity-toggle")
                    Button {
                        page = .appearance
                    } label: {
                        Label(HanlinAgentPresentationText.string("Chat appearance"), systemImage: "paintpalette")
                    }
                    .accessibilityIdentifier("hanlin-agent-preview-appearance")
                    Button(action: onReset) {
                        Label(HanlinAgentPresentationText.string("Reset preview"), systemImage: "arrow.counterclockwise")
                    }
                    .accessibilityIdentifier("hanlin-agent-preview-reset")
                }
                .font(HanlinTypography.body)
                .buttonStyle(.plain)
            },
            detail: { _ in
                VStack(alignment: .leading, spacing: 12) {
                    LabeledContent(HanlinAgentPresentationText.string("Chat presentation"), value: presentation.shell.title)
                    LabeledContent(HanlinAgentPresentationText.string("Theme"), value: HanlinAgentPresentationText.string("System"))
                    LabeledContent(HanlinAgentPresentationText.string("Animations"), value: motionTitle)
                    ForEach(presentation.profile.catalogIDs) { catalog in
                        LabeledContent(HanlinAgentPresentationText.string("Component library"), value: catalog.key)
                    }
                }
                .font(HanlinTypography.body)
            },
            input: { editor }
        )
    }

    private var editor: some View {
        VStack(spacing: HanlinMorphStyle.inputControlsSpacing) {
            HanlinChatUI.NativeMultilineTextEditor(
                text: $draft.text, textHeight: $editorHeight,
                placeholderText: HanlinAgentPresentationText.string("Type a preview message"),
                minHeight: HanlinMorphStyle.editorMinimumHeight,
                maxHeight: layout.editorMaximumHeight, usesAutomaticLineLimits: true,
                onSendMessage: onAddMessage,
                readCurrentTextState: { draft.snapshot }
            )
            .frame(height: layout.editorHeight)
            .focused($editorFocused)
            .accessibilityIdentifier("hanlin-agent-preview-input")
            .padding(.horizontal, 11)
            .padding(.top, HanlinMorphStyle.inputTopInset)

            HStack {
                Spacer(minLength: 0)
                Button(action: onAddMessage) {
                    Image(systemName: "arrow.up")
                        .font(HanlinTypography.fixed(size: 15, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: HanlinMorphStyle.sendButtonSize, height: HanlinMorphStyle.sendButtonSize)
                        .background(appearance.composerAccent ?? .accentColor, in: Circle())
                }
                .disabled(!canAddMessage)
                .opacity(canAddMessage ? 1 : 0.42)
                .accessibilityLabel(HanlinAgentPresentationText.string("Add to preview"))
                .accessibilityIdentifier("hanlin-agent-preview-add-message")
            }
            .buttonStyle(.plain)
            .frame(height: HanlinMorphStyle.inputControlHitSize)
            .padding(.horizontal, HanlinMorphStyle.inputControlsInset)
            .padding(.bottom, HanlinMorphStyle.inputControlsInset)
        }
        .frame(minHeight: HanlinMorphStyle.launcherSize)
    }

    private var motionTitle: String {
        switch motion {
        case .relaxed: String(localized: "Smooth and relaxed", bundle: HanlinLocalization.bundle)
        case .heightReveal: String(localized: "Height reveal", bundle: HanlinLocalization.bundle)
        case .gentleSqueeze: String(localized: "Gentle squeeze", bundle: HanlinLocalization.bundle)
        case .quietFade: String(localized: "Quiet fade", bundle: HanlinLocalization.bundle)
        case .none: String(localized: "No animations", bundle: HanlinLocalization.bundle)
        }
    }
}

@MainActor
private struct HanlinAgentPreviewSourceDetail: View {
    let source: HanlinSourceReference
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                Text(HanlinAgentPresentationText.string("This sample source content stays within the preview."))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
                    .textSelection(.enabled)
            }
            .navigationTitle(source.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "Done", bundle: HanlinLocalization.bundle)) { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .accessibilityIdentifier("hanlin-agent-preview-source-detail")
    }
}
