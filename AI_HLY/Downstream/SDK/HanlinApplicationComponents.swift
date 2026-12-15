import HanlinAgentActivityCore
import HanlinChatUI
import HanlinLocalization
import SwiftData
import SwiftUI

/// Installs the original store and application lifecycle for an embedded
/// component. Repeated views share the context's one bootstrap operation.
@MainActor
private struct HanlinApplicationHostModifier: ViewModifier {
    let context: HanlinApplicationContext
    let sharedConversations: HanlinSharedHistoryInstallationFactory?
    @State private var sharedSceneID = UUID()
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        content
            .modifier(HanlinSharedHistoryInstallationModifier(application: context,
                sceneID: sharedSceneID, factory: sharedConversations))
            .modelContainer(context.modelContainer)
            .task {
                await context.prepareApplication()
                await context.handleScenePhase(scenePhase)
            }
            .onChange(of: scenePhase) { _, phase in
                Task { await context.handleScenePhase(phase) }
            }
    }
}

public extension View {
    /// Attach the original Hanlin model container and runtime lifecycle to a
    /// custom arrangement of SDK components. The public component views apply
    /// this automatically.
    @MainActor
    func hanlinApplicationContext(_ context: HanlinApplicationContext) -> some View {
        modifier(HanlinApplicationHostModifier(context: context, sharedConversations: nil))
    }

    /// Installs shared history with a fresh verified lease for this embedded
    /// component. The host retains responsibility for its identity and renderer.
    @MainActor
    func hanlinApplicationContext(_ context: HanlinApplicationContext,
                                 sharedConversations: HanlinSharedHistoryInstallationFactory?) -> some View {
        modifier(HanlinApplicationHostModifier(context: context,
            sharedConversations: sharedConversations))
    }
}

/// The original application workspace, including chat and personal library.
@MainActor
public struct HanlinWorkspaceView: View {
    private let context: HanlinApplicationContext
    private let sharedConversations: HanlinSharedHistoryInstallationFactory?
    @Binding private var deepLinkTarget: String?

    public init(context: HanlinApplicationContext, deepLinkTarget: Binding<String?> = .constant(nil)) {
        self.context = context
        self.sharedConversations = nil
        self._deepLinkTarget = deepLinkTarget
    }

    public init(context: HanlinApplicationContext,
                sharedConversations: @escaping HanlinSharedHistoryInstallationFactory,
                deepLinkTarget: Binding<String?> = .constant(nil)) {
        self.context = context
        self.sharedConversations = sharedConversations
        self._deepLinkTarget = deepLinkTarget
    }

    public var body: some View {
        MainTabView(deepLinkTarget: $deepLinkTarget)
            .hanlinApplicationContext(context, sharedConversations: sharedConversations)
    }
}

/// The original settings flow and its original editors.
@MainActor
public struct HanlinSettingsView: View {
    private let context: HanlinApplicationContext
    private let onDone: (() -> Void)?
    private let onOpenLibrary: (() -> Void)?
    private let onOpenMiniApps: (() -> Void)?

    public init(context: HanlinApplicationContext, onDone: (() -> Void)? = nil) {
        self.context = context
        self.onDone = onDone
        self.onOpenLibrary = nil
        self.onOpenMiniApps = nil
    }

    /// Adds host-owned destinations without creating another workspace or store.
    /// The original initializer remains available to existing SDK consumers.
    public init(context: HanlinApplicationContext,
                onOpenLibrary: (() -> Void)?,
                onOpenMiniApps: (() -> Void)?,
                onDone: (() -> Void)? = nil) {
        self.context = context
        self.onDone = onDone
        self.onOpenLibrary = onOpenLibrary
        self.onOpenMiniApps = onOpenMiniApps
    }

    public var body: some View {
        SettingsView(onDone: onDone, onOpenLibrary: onOpenLibrary,
            onOpenMiniApps: onOpenMiniApps)
            .hanlinApplicationContext(context)
    }
}

/// The original library with navigation supplied by the embedding host.
@MainActor
public struct HanlinLibraryView: View {
    private let context: HanlinApplicationContext
    private let onOpenConversation: (HanlinConversationDestination) -> Void
    private let onOpenProfile: () -> Void
    private let onOpenMiniApps: () -> Void
    private let onOpenVision: () -> Void

    public init(context: HanlinApplicationContext,
                onOpenConversation: @escaping (HanlinConversationDestination) -> Void,
                onOpenProfile: @escaping () -> Void,
                onOpenMiniApps: @escaping () -> Void,
                onOpenVision: @escaping () -> Void) {
        self.context = context
        self.onOpenConversation = onOpenConversation
        self.onOpenProfile = onOpenProfile
        self.onOpenMiniApps = onOpenMiniApps
        self.onOpenVision = onOpenVision
    }

    public var body: some View {
        HanlinPersonalLibraryView(onOpenProfile: onOpenProfile,
            onOpenMiniApps: onOpenMiniApps, onOpenVision: onOpenVision,
            onOpenConversation: { onOpenConversation(.init($0)) })
            .hanlinApplicationContext(context)
    }
}

/// Embeds an original native app launch in a presentation owned by the host.
/// The original registry, module factory, session and application context are
/// shared with Hanlin's full application. The host chooses the presentation and
/// can handle its Close action without creating another app session.
/// Rendering this view alone does not acknowledge a tool mount or result.
/// Supply the original observer to report actual module/window attachment;
/// the host still owns exact request binding, live authority and completion.
@MainActor
public struct HanlinNativeAppView: View {
    private let context: HanlinApplicationContext
    private let request: HanlinAgentActivityCore.NativeAppLaunchRequest
    private let mountObserver: HanlinHostNativeUIMountObserver?
    private let onClose: (() -> Void)?

    public init(context: HanlinApplicationContext,
                request: HanlinAgentActivityCore.NativeAppLaunchRequest,
                mountObserver: HanlinHostNativeUIMountObserver? = nil,
                onClose: (() -> Void)? = nil) {
        self.context = context
        self.request = request
        self.mountObserver = mountObserver
        self.onClose = onClose
    }

    public var body: some View {
        NativeAppSessionContainerView(request: request, mountObserver: mountObserver,
                                      onClose: onClose)
            .id(request.id)
            .hanlinApplicationContext(context)
            .id(ObjectIdentifier(context))
    }
}

/// Independently embeddable original management surfaces. Navigation containers
/// remain under host control; surfaces that already own one retain it.
public enum HanlinApplicationPanel: String, CaseIterable, Sendable {
    case models, providers, skills, mcp, runtimes, miniApps
    case prompts, memory, translations, knowledge, diagnostics, toolPermissions
    case guide, costs, support, shareInbox
}

@MainActor
public struct HanlinApplicationPanelView: View {
    private let context: HanlinApplicationContext
    private let panel: HanlinApplicationPanel

    public init(context: HanlinApplicationContext, panel: HanlinApplicationPanel) {
        self.context = context
        self.panel = panel
    }

    public var body: some View {
        panelContent.hanlinApplicationContext(context)
    }

    @ViewBuilder private var panelContent: some View {
        switch panel {
        case .models: ModelsView()
        case .providers: APIKeysView()
        case .skills: SkillCenterView()
        case .mcp: MCPServersSettingsView()
        case .runtimes: RuntimeCenterView()
        case .miniApps: NativeAppsHubView()
        case .prompts: PromptRepoView()
        case .memory: MemoryArchiveView()
        case .translations: TranslationDicView()
        case .knowledge: KnowledgeListView()
        case .diagnostics: AgentDiagnosticsView()
        case .toolPermissions: HanlinToolPermissionsView()
        case .guide: HanlinHelpView(topic: .guide, showsDone: false)
        case .costs: HanlinHelpView(topic: .costs, showsDone: false)
        case .support: HanlinSupportView()
        case .shareInbox: ChavrusaShareInboxView(platform: .shared)
        }
    }
}

/// The original camera and visual analysis workspace. The host controls where
/// it is presented and handles the original workspace's return action.
@MainActor
public struct HanlinVisionView: View {
    private let context: HanlinApplicationContext
    private let onClose: () -> Void

    public init(context: HanlinApplicationContext, onClose: @escaping () -> Void) {
        self.context = context
        self.onClose = onClose
    }

    public var body: some View {
        VisionView(selectedTab: Binding(get: { 1 }, set: { destination in
            if destination != 1 { onClose() }
        })).hanlinApplicationContext(context)
    }
}


/// The original Share Inbox, including previews, integrity checks and action receipts.
@MainActor
public struct HanlinShareInboxView: View {
    private let context: HanlinApplicationContext
    private let useInChat: ((UUID) async throws -> Void)?

    public init(context: HanlinApplicationContext,
                useInChat: ((UUID) async throws -> Void)? = nil) {
        self.context = context
        self.useInChat = useInChat
    }

    public var body: some View {
        ChavrusaShareInboxView(platform: .shared, useInChat: useInChat)
            .hanlinApplicationContext(context)
    }
}

public extension HanlinApplicationContext {
    /// Uses the same verified, cancellation-aware file copies as Hanlin's Composer.
    func prepareSharedDraft(batchID: UUID, availableFileSlots: Int) async throws -> HanlinSharedDraft {
        try await ChavrusaShareInbox.shared.prepareDraft(
            batchID: batchID, availableFileSlots: availableFileSlots)
    }

    /// Discard only an unaccepted prepared copy; original source batches are retained.
    func discardPreparedSharedDraft(_ draft: HanlinSharedDraft) async {
        await ChavrusaShareInbox.shared.discardPreparedDraft(draft)
    }
}

/// The original Hanlin model picker, including its compact selection and full
/// searchable provider catalog. The host owns presentation and a stable UUID
/// binding; rows, icons, capability badges and selection UI are shared unchanged.
@MainActor
public struct HanlinModelPickerView: View {
    private let context: HanlinApplicationContext
    @Binding private var selection: UUID?
    private let onSelect: (HanlinApplicationModel) -> Void

    public init(context: HanlinApplicationContext, selection: Binding<UUID?>,
                onSelect: @escaping (HanlinApplicationModel) -> Void = { _ in }) {
        self.context = context
        self._selection = selection
        self.onSelect = onSelect
    }

    public var body: some View {
        HanlinApplicationModelPickerContent(selection: $selection, onSelect: onSelect)
            .hanlinApplicationContext(context)
    }
}

@MainActor
private struct HanlinApplicationModelPickerContent: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \AllModels.position, order: .forward) private var models: [AllModels]
    @Binding var selection: UUID?
    let onSelect: (HanlinApplicationModel) -> Void
    @State private var coordinator = HanlinComposerPopupCoordinator()
    @State private var selectionError: String?

    private var selectedIndex: Binding<Int> {
        Binding(get: {
            guard let selection else { return -1 }
            return models.firstIndex(where: { $0.id == selection }) ?? -1
        }, set: { _ in
            // The original picker commits through onSelectModel, after validation.
        })
    }

    var body: some View {
        HanlinModelPickerPopover(coordinator: coordinator, models: models,
            selectedModelIndex: selectedIndex, onSelectModel: { index in
                guard models.indices.contains(index) else { return }
                do {
                    let access = HanlinApplicationModelAccess(context: modelContext)
                    let selected = try access.model(models[index].id)
                    try access.requireSelectable(selected)
                    selection = selected.id
                    onSelect(.init(selected))
                } catch { selectionError = error.localizedDescription }
            }, temporaryRecord: false, ifToolUse: true, ifThink: false, ifAudio: false,
            nativePopoverPresentation: false)
            .onAppear { coordinator.open(.model) }
            .alert(String(localized: "Error", bundle: HanlinLocalization.bundle),
                isPresented: Binding(get: { selectionError != nil }, set: { if !$0 { selectionError = nil } })) {
                Button(String(localized: "OK", bundle: HanlinLocalization.bundle), role: .cancel) {
                    selectionError = nil
                }
            } message: {
                Text(selectionError ?? "")
            }
    }
}
