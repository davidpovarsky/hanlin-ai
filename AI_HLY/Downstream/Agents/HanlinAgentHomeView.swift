import HanlinChatUI
import SwiftUI
import SwiftData
import UIKit
import Observation
import HanlinHostContracts
import HanlinPlatformContracts
import HanlinPresentationKit
import HanlinRichUI
import HanlinMiniAppCore
import HanlinScriptStore
import HanlinLocalization

/// An empty-conversation surface composed from the original OpenUI renderer and
/// MiniApp host. It creates no message rows; the original Owner supplies any
/// live tool authority through its single Home facade.
@MainActor
struct HanlinAgentHomeView: View {
    enum Mode: Hashable { case live, preview }

    /// Actual Chat context only. Compact drafts and previews do not manufacture
    /// a conversation, Session owner or API manager to make Home executable.
    struct LiveContext {
        let owner: HanlinAppAgentSessionOwner
        let conversation: ChatRecords
        let conversationID: UUID
        let sceneID: UUID
        let temporary: Bool
        let modelContext: ModelContext
        var selectionID: UUID? = nil
        let requireCurrentProfile: @MainActor () throws -> Void

        struct Identity: Hashable {
            let owner: ObjectIdentifier
            let conversation: ObjectIdentifier
            let modelContext: ObjectIdentifier
            let conversationID: UUID
            let sceneID: UUID
            let temporary: Bool
            let selectionID: UUID?
        }

        var identity: Identity {
            .init(owner: ObjectIdentifier(owner), conversation: ObjectIdentifier(conversation),
                  modelContext: ObjectIdentifier(modelContext), conversationID: conversationID,
                  sceneID: sceneID, temporary: temporary, selectionID: selectionID)
        }
    }

    let profile: HanlinAgentProfile
    var conversationID: UUID?
    let mode: Mode
    private let liveContext: LiveContext?
    private let onInputCommit: ((HanlinComposerInputCommitRegistration) -> Void)?
    let onDraft: (String) -> Void
    var onSend: ((String) -> Void)?
    @Environment(\.modelContext) private var modelContext
    @Environment(\.openURL) private var openURL
    @Environment(\.locale) private var locale
    @State private var openUI: HomeOpenUI?
    @State private var miniApp: AnyView?
    @State private var provider: HanlinMiniAppsProvider?
    @State private var launchTask: Task<Void, Never>?
    @State private var ownedApplicationID: HanlinInstalledPackageID?
    @State private var error: String?
    @State private var launching = false
    @State private var lifetime = MountLifetime()
    @State private var preparing = false
    @State private var saving = false
    @State private var stopping = false
    @State private var saved = false
    @State private var preparationAttempt: UUID?
    @State private var mountToken: UUID?
    @State private var retryToken = UUID()
    @State private var retiringHome: HanlinApplicationAgentHome?
    @State private var retirementTask: Task<Void, Error>?
    @State private var pendingReplacement: PreparationID?
    @State private var confirmedReplacement: PreparationID?
    @State private var showsReplacementConfirmation = false
    @State private var showsReloadConfirmation = false
    @State private var needsPreparationRetry = false

    init(profile: HanlinAgentProfile, conversationID: UUID? = nil, mode: Mode = .live,
         onDraft: @escaping (String) -> Void, onSend: ((String) -> Void)? = nil) {
        self.init(profile: profile, conversationID: conversationID, mode: mode,
                  liveContext: nil, onDraft: onDraft, onSend: onSend)
    }

    init(profile: HanlinAgentProfile, conversationID: UUID? = nil, mode: Mode = .live,
         liveContext: LiveContext?, onDraft: @escaping (String) -> Void,
         onSend: ((String) -> Void)? = nil) {
        self.init(profile: profile, conversationID: conversationID, mode: mode,
                  liveContext: liveContext, onInputCommit: nil, onDraft: onDraft, onSend: onSend)
    }

    init(profile: HanlinAgentProfile, conversationID: UUID? = nil, mode: Mode = .live,
         liveContext: LiveContext?,
         onInputCommit: ((HanlinComposerInputCommitRegistration) -> Void)?,
         onDraft: @escaping (String) -> Void, onSend: ((String) -> Void)? = nil) {
        self.profile = profile
        self.conversationID = conversationID
        self.mode = mode
        self.liveContext = liveContext
        self.onInputCommit = onInputCommit
        self.onDraft = onDraft
        self.onSend = onSend
    }

    fileprivate struct PreparationID: Hashable {
        let profile: HanlinAgentProfile
        let conversationID: UUID?
        let mode: Mode
        let context: LiveContext.Identity?
    }

    private struct PreparationTaskID: Hashable {
        let preparation: PreparationID
        let retry: UUID
    }

    /// View membership only; original facade/Owner remain the sole authority.
    /// The Owner's freshness callback holds this weakly, never the whole view.
    @MainActor @Observable
    fileprivate final class MountLifetime {
        var isVisible = false
        var preparation: PreparationID?
    }

    private var isVisible: Bool {
        get { lifetime.isVisible }
        nonmutating set { lifetime.isVisible = newValue }
    }

    private var activePreparation: PreparationID? {
        get { lifetime.preparation }
        nonmutating set { lifetime.preparation = newValue }
    }

    private struct LivePresentation {
        let home: HanlinApplicationAgentHome
        let scope: OpenUICommitScope
        let context: LiveContext
        let preparation: PreparationID
        let token: UUID
        let departure = Departure()
        /// Retire through the same recipient that received this lifetime.
        var inputCommitRecipient: ((HanlinComposerInputCommitRegistration) -> Void)? = nil
    }

    /// Progress of this original mount's exit only. The facade and its existing
    /// release task retain all execution authority and draining responsibility.
    @MainActor
    private final class Departure {
        var preparing = false
        var retired = false
        var released = false
        var completed = false
    }

    private enum HomeOpenUI {
        case local(MessageOpenUIStateStore, MessageRichPart)
        case live(LivePresentation)

        @MainActor var state: MessageOpenUIStateStore {
            switch self {
            case .local(let state, _): state
            case .live(let live): live.home.state
            }
        }

        var part: MessageRichPart {
            switch self {
            case .local(_, let part): part
            case .live(let live): live.home.part
            }
        }
    }

    private var preparationID: PreparationID {
        .init(profile: profile, conversationID: conversationID, mode: mode, context: liveContext?.identity)
    }

    /// View preservation only: execution still requires the original current
    /// context. A different conversation/profile must not display this Home.
    private static func isWithdrawnContext(_ displayed: PreparationID?, from original: PreparationID) -> Bool {
        guard let displayed else { return false }
        return original.mode == .live && displayed.mode == .live && original.context != nil &&
            displayed.context == nil && displayed.profile == original.profile &&
            displayed.conversationID == original.conversationID
    }

    private var displayedProfile: HanlinAgentProfile {
        if case .live(let live) = openUI,
           live.preparation.context?.conversationID == preparationID.context?.conversationID {
            return live.home.profile
        }
        return profile
    }
    private func text(_ key: String) -> String { HanlinAgentEditorText.string(key) }
    private func liveText(_ key: String) -> String {
        NSLocalizedString(key, tableName: "AgentHomeLive", bundle: HanlinLocalization.bundle, comment: "")
    }
    private var previewNotice: String {
        String(localized: "External actions are unavailable in preview.",
               table: "AgentHomePreview", bundle: HanlinLocalization.bundle)
    }
    private var rendererConfiguration: OpenUIRendererConfiguration {
        let base: OpenUIRendererConfiguration = mode == .preview || liveContext == nil
            ? .init(policy: .localPreview, onPreviewAction: performPreviewAction)
            : .bundled
        return HanlinAppRichPresentation.rendererConfiguration(messageText: displayedProfile.summary, base: base)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label {
                Text(displayedProfile.name).font(.title2.weight(.semibold))
            } icon: {
                HanlinToolIdentityIcon(key: HanlinToolIdentityKey.agent(displayedProfile.id.uuidString.lowercased()),
                                       symbol: displayedProfile.icon.isEmpty ? "person.crop.circle" : displayedProfile.icon)
            }
            .accessibilityAddTraits(.isHeader)
            if !displayedProfile.summary.isEmpty { Text(displayedProfile.summary).foregroundStyle(.secondary) }
            if mode == .preview {
                Label(previewNotice, systemImage: "info.circle")
                    .font(.callout).foregroundStyle(.secondary)
                    .accessibilityIdentifier("hanlin-agent-home-preview-notice")
            }
            if mode == .live, profile.home.kind == .openUI, liveContext == nil {
                Label(liveText("Home actions are available in an open conversation."), systemImage: "info.circle")
                    .font(.callout).foregroundStyle(.secondary)
                    .accessibilityIdentifier("hanlin-agent-home-unavailable")
            }
            if preparing {
                ProgressView(liveText("Preparing home…"))
                    .accessibilityIdentifier("hanlin-agent-home-preparing")
            }
            if let openUI {
                homeContent(openUI)
            }
            if pendingReplacement != nil {
                Label(liveText("This form has unsaved changes."), systemImage: "exclamationmark.circle")
                    .font(.callout).foregroundStyle(.secondary)
                Button(liveText("Switch home…")) { showsReplacementConfirmation = true }
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("hanlin-agent-home-switch")
            }
            if profile.home.kind == .miniApp {
                if mode == .live, let miniApp {
                    miniApp.frame(minHeight: 320)
                } else {
                    Button {
                        launchMiniApp()
                    } label: {
                        Label(text("Open app"), systemImage: "app.badge")
                            .frame(minHeight: 44)
                    }
                    .buttonStyle(.glass)
                    .disabled(mode == .preview || launching)
                    .accessibilityIdentifier("hanlin-agent-home-launch")
                    if mode == .live && launching { ProgressView() }
                }
            }
            ForEach(Array(profile.suggestedStarters.enumerated()), id: \.offset) { index, starter in
                Button { onDraft(starter) } label: {
                    HStack {
                        Text(starter).multilineTextAlignment(.leading)
                        Spacer(minLength: 8)
                        Image(systemName: "arrow.up.left")
                            .flipsForRightToLeftLayoutDirection(true)
                            .accessibilityHidden(true)
                    }
                    .frame(minHeight: 44)
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("hanlin-agent-starter-\(index)")
            }
            if !profile.workflows.isEmpty {
                NavigationLink {
                    if mode == .live {
                        HanlinAgentWorkflowRunsView(profileID: profile.id, conversationID: conversationID)
                    }
                } label: {
                    Label(HanlinWorkflowRunText.value("workflow.run.savedDefinitions"), systemImage: "play.circle")
                        .frame(minHeight: 44)
                }
                .buttonStyle(.bordered)
                .disabled(mode == .preview)
                .accessibilityIdentifier("hanlin-agent-home-workflows")
            }
            if let error {
                Label(error, systemImage: "exclamationmark.circle")
                    .font(.callout).foregroundStyle(.secondary)
                    .accessibilityIdentifier("hanlin-agent-home-error")
                if needsPreparationRetry, !preparing {
                    Button(liveText("Try again")) { retryToken = UUID() }
                        .frame(minHeight: 44)
                        .accessibilityIdentifier("hanlin-agent-home-retry")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("hanlin-agent-home")
        .onAppear { isVisible = true }
        .task(id: PreparationTaskID(preparation: preparationID, retry: retryToken)) { await prepareOpenUI() }
        .onDisappear {
            isVisible = false
            preparationAttempt = nil
            mountToken = nil
            closeMiniApp()
            if case .live(let live) = openUI {
                invalidate(live)
                // This cleanup owns the exact facade until original release has
                // cancelled and joined; it never adopts a replacement binding.
                Task { @MainActor in
                    do { try await retire(live) }
                    catch { self.error = error.localizedDescription }
                }
            }
        }
        .confirmationDialog(liveText("Discard changes and switch home?"), isPresented: $showsReplacementConfirmation,
                            titleVisibility: .visible) {
            Button(liveText("Discard and switch"), role: .destructive) {
                confirmedReplacement = preparationID
                retryToken = UUID()
            }
            Button(text("Cancel"), role: .cancel) { }
        } message: {
            Text(liveText("Your unsaved changes are kept until you choose to discard them."))
        }
        .confirmationDialog(liveText("agent_home_reload_confirmation_title"), isPresented: $showsReloadConfirmation,
                            titleVisibility: .visible) {
            Button(liveText("Discard changes and reload"), role: .destructive) { reload(discardingChanges: true) }
            Button(text("Cancel"), role: .cancel) { }
        } message: {
            Text(liveText("Unsaved form changes will be replaced by the saved version."))
        }
    }

    @ViewBuilder
    private func homeContent(_ content: HomeOpenUI) -> some View {
        switch content {
        case .local(let state, let part):
            OpenUIBlock(part: part, state: state, configuration: rendererConfiguration, perform: perform)
                // Local Markdown links use the environment, not the callback.
                .environment(\.openURL, OpenURLAction { _ in .discarded })
        case .live(let live):
            let state = live.home.state
            if live.preparation.context?.conversationID == preparationID.context?.conversationID ||
                Self.isWithdrawnContext(preparationID, from: live.preparation) {
                OpenUIBlock(part: live.home.part, state: state,
                    configuration: HanlinAppRichPresentation.rendererConfiguration(messageText: live.home.profile.summary),
                    commitScope: live.scope,
                    onRendererLifecycle: { event in
                        switch event {
                        case .mounted:
                            guard isCurrent(live) else { return }
                        case .invalidated: break
                        @unknown default: break
                        }
                        live.home.rendererLifecycle(event)
                    },
                    onActionCompleted: { action, renderer in
                        complete(action, for: live, renderer: renderer)
                    },
                    validateState: { snapshot in
                        try requireCurrent(live, state: state)
                        guard snapshot.identity == state.identity else { throw HanlinHostError.staleContext }
                    }, perform: perform)
                    .id(live.token)
                    .disabled(!isCurrent(live) || saving)
                    .environment(\.openURL, OpenURLAction { url in
                        guard isCurrent(live) else { return .discarded }
                        openURL(url)
                        return .handled
                    })
            }
            liveControls(live)
            originalApproval(live)
            if let result = live.home.currentRendererResult, !result.output.modelText.isEmpty {
                DisclosureGroup(liveText("Action result")) {
                    ChatMarkdownView(text: result.output.modelText, messageText: result.output.modelText)
                }
                .accessibilityIdentifier("hanlin-agent-home-result")
            }
            if let failure = live.home.stateError ?? live.home.rendererError ?? live.home.cancellationError {
                Label(failure.localizedDescription, systemImage: "exclamationmark.circle")
                    .font(.callout).foregroundStyle(.secondary)
                    .accessibilityIdentifier("hanlin-agent-home-state-error")
            }
        }
    }

    @ViewBuilder
    private func liveControls(_ live: LivePresentation) -> some View {
        HStack {
            Button {
                Task { @MainActor in await save(live) }
            } label: {
                Label(liveText(saving ? "Saving…" : "Save home"), systemImage: "square.and.arrow.down")
                    .frame(minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .disabled(saving || preparing || !isCurrent(live) || live.home.rendererGeneration == nil
                      || !live.home.pendingInvocationIDs.isEmpty)
            .accessibilityIdentifier("hanlin-agent-home-save")

            Button {
                if hasChanges(live) { showsReloadConfirmation = true }
                else { reload(discardingChanges: false) }
            } label: {
                Label(liveText("Reload saved home"), systemImage: "arrow.clockwise")
                    .frame(minHeight: 44)
            }
            .buttonStyle(.bordered)
            .disabled(saving || preparing || !isCurrent(live) || !live.home.pendingInvocationIDs.isEmpty)
            .accessibilityIdentifier("hanlin-agent-home-reload")
        }
        if saved, !hasChanges(live) {
            Label(liveText("Home saved"), systemImage: "checkmark.circle")
                .font(.callout).foregroundStyle(.secondary)
                .accessibilityIdentifier("hanlin-agent-home-saved")
        }
        if !live.home.pendingInvocationIDs.isEmpty {
            HStack {
                ProgressView(liveText("Working…"))
                Spacer(minLength: 8)
                Button(liveText("Stop"), role: .cancel) {
                    Task { @MainActor in await stop(live) }
                }
                .frame(minWidth: 44, minHeight: 44)
                .disabled(stopping)
                .accessibilityIdentifier("hanlin-agent-home-stop")
            }
        }
    }

    @ViewBuilder
    private func originalApproval(_ live: LivePresentation) -> some View {
        let owner = live.context.owner
        if isCurrent(live), let renderer = live.home.rendererGeneration, !live.home.pendingInvocationIDs.isEmpty,
           let request = owner.consent.pending,
           request.canonicalRunID == owner.session?.currentRunID {
            let presentation = ChatToolApprovalPresentation.original(request) { allowed in
                // The same rowless Home and original pending request must still
                // be current at the actual tap, not only when its body rendered.
                guard (try? requireCurrent(live, renderer: renderer)) != nil, !live.home.pendingInvocationIDs.isEmpty,
                      owner.consent.pending?.id == request.id,
                      owner.session?.currentRunID == request.canonicalRunID else { return }
                owner.consent.answer(id: request.id, allowed: allowed)
            }
            HanlinInlineToolApproval(requestID: presentation.requestID,
                toolName: presentation.toolName, reviewText: presentation.reviewText,
                remembersDecision: presentation.remembersDecision, answer: presentation.answer)
        }
    }

    private func hasChanges(_ live: LivePresentation) -> Bool {
        live.scope.hasPendingChanges || live.home.hasUnsavedState
    }

    private func isCurrent(_ live: LivePresentation) -> Bool {
        (try? requireCurrent(live)) != nil
    }

    private func requireCurrent(_ live: LivePresentation, state: MessageOpenUIStateStore? = nil,
                                renderer: PresentationRendererGeneration? = nil) throws {
        guard isVisible, mode == .live, activePreparation == live.preparation,
              mountToken == live.token, case .live(let current) = openUI,
              current.home === live.home, current.scope === live.scope,
              state == nil || live.home.state === state else { throw HanlinHostError.staleContext }
        try live.context.requireCurrentProfile()
        try live.home.requireCurrent()
        if let renderer, live.home.rendererGeneration != renderer { throw HanlinHostError.staleContext }
    }

    private func save(_ live: LivePresentation) async {
        guard !saving else { return }
        do { _ = try await inputCommit(for: live).perform({}, { true }) }
        catch { /* The original commit boundary retains and reports its error. */ }
    }

    private func inputCommit(for live: LivePresentation) -> HanlinComposerInputCommit {
        let commit = commitInput(for: live)
        let lifetime = lifetime
        let home = live.home, scope = live.scope, state = live.home.state
        let presentation = $openUI, token = $mountToken, failure = $error
        let retiring = $retiringHome, retirement = $retirementTask
        let retryPreparation = $needsPreparationRetry
        return .init(id: live.token, perform: commit.perform, prepareToLeave: {
            [weak lifetime] choice, validateInput, validateRoute, continuation in
            guard let lifetime else { throw HanlinHostError.staleContext }
            let departure = live.departure
            guard !departure.preparing else { throw HanlinComposerInputCommitError.busy }
            guard !departure.completed else { throw HanlinHostError.staleContext }
            departure.preparing = true
            defer { departure.preparing = false }
            let requireDisplayedView = {
                guard lifetime.isVisible,
                      lifetime.preparation == live.preparation ||
                        Self.isWithdrawnContext(lifetime.preparation, from: live.preparation),
                      case .live(let current) = presentation.wrappedValue,
                      current.home === home, current.scope === scope, current.token == live.token,
                      current.departure === departure,
                      home.state === state else { throw HanlinHostError.staleContext }
            }
            let requireView = {
                try requireDisplayedView()
                if choice == .save {
                    guard lifetime.preparation == live.preparation else { throw HanlinHostError.staleContext }
                    // Save still needs the original full execution freshness.
                    // Explicit Discard grants only departure of this exact
                    // displayed form, including after its context was revoked.
                    try live.context.requireCurrentProfile()
                }
            }
            let retireRenderer = {
                departure.retired = true
                if let renderer = home.rendererGeneration { home.rendererLifecycle(.invalidated(renderer)) }
                if token.wrappedValue == live.token { token.wrappedValue = nil }
                // Keep the SAME input registration until leave is accepted.
                // A failed join must not turn the next attempt into nil-form.
            }
            do {
                if !departure.retired {
                    try requireView()
                    switch choice {
                    case .save:
                        _ = try await commit.perform({
                            try requireView()
                            try validateInput()
                        }, {
                            // No suspension permits another action between the
                            // original successful CAS and renderer retirement.
                            retireRenderer()
                            return true
                        })
                    case .discard:
                        try Task.checkCancellation()
                        try validateInput()
                        retireRenderer()
                    }
                }
                if !departure.released {
                    // Join even if the UI task was cancelled after retirement.
                    // This is the original retained release, never a replay.
                    try await Self.retire(home, presentation: presentation, retiring: retiring,
                                          retirement: retirement, preservingPresentation: { true })
                    departure.released = true
                }
                try Task.checkCancellation()
                try requireView()
                try validateRoute()
                failure.wrappedValue = nil
                let accepted = try continuation()
                if accepted {
                    departure.completed = true
                    live.inputCommitRecipient?(.retired(live.token))
                }
                // The accepted original route may synchronously unmount Home.
                // Do not misreport that transition as a post-leave failure.
                return accepted
            } catch {
                if (try? requireDisplayedView()) != nil {
                    failure.wrappedValue = error.localizedDescription
                    // A destination can refuse after release (for example, the
                    // original New chat insertion). Keep the same blocked form
                    // and offer its existing explicit recovery; never pretend
                    // the released facade is live or remount it automatically.
                    if departure.released { retryPreparation.wrappedValue = true }
                }
                throw error
            }
        })
    }

    private func commitInput(for live: LivePresentation) -> HanlinComposerInputCommit {
        let lifetime = lifetime
        let home = live.home, scope = live.scope, context = live.context
        let preparation = live.preparation
        let state = live.home.state
        let saving = $saving, saved = $saved, failure = $error
        return .init(id: live.token) { [weak lifetime] validateInput, continuation in
            guard let lifetime, lifetime.isVisible, lifetime.preparation == preparation,
                  home.state === state else { throw HanlinHostError.staleContext }
            guard !saving.wrappedValue else { throw HanlinComposerInputCommitError.busy }
            saving.wrappedValue = true
            defer { saving.wrappedValue = false }
            var didSave = false
            do {
                let requireCurrent = {
                    guard lifetime.isVisible, lifetime.preparation == preparation,
                          home.state === state else { throw HanlinHostError.staleContext }
                    try context.requireCurrentProfile()
                    try home.requireCurrent()
                    try validateInput()
                }
                try requireCurrent()
                guard let renderer = home.rendererGeneration else { throw HanlinHostError.staleContext }
                UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                try await scope.commitPendingChanges(for: [home.part], validating: {
                    try requireCurrent()
                    guard home.rendererGeneration == renderer else { throw HanlinHostError.staleContext }
                })
                try requireCurrent()
                guard home.rendererGeneration == renderer else { throw HanlinHostError.staleContext }
                _ = try home.saveState()
                didSave = true
                failure.wrappedValue = nil
                saved.wrappedValue = true
                try requireCurrent()
                guard home.rendererGeneration == renderer else { throw HanlinHostError.staleContext }
                // The existing send may immediately retire Home. No validation
                // runs after this admitted synchronous transition has succeeded.
                return try continuation()
            } catch {
                // Keep the original state and the latest Composer draft. If a
                // later continuation was refused after CAS, retain that true
                // saved state rather than pretending persistence was undone.
                if lifetime.isVisible, lifetime.preparation == preparation, home.state === state {
                    failure.wrappedValue = error.localizedDescription
                    if !didSave { saved.wrappedValue = false }
                }
                throw error
            }
        }
    }

    private func publishInputCommit(_ live: LivePresentation) {
        live.inputCommitRecipient?(.available(inputCommit(for: live)))
    }

    private func reload(discardingChanges: Bool) {
        guard case .live(let live) = openUI, !saving else { return }
        do {
            try requireCurrent(live)
            guard discardingChanges || !hasChanges(live) else { throw HanlinHostError.storeConflict }
            try live.home.reloadState(discardingLocalChanges: discardingChanges)
            // Explicit reload creates a new original state/mount. A pending
            // field from the discarded editor must not register in its scope.
            let token = UUID()
            mountToken = token
            live.inputCommitRecipient?(.retired(live.token))
            let replacement = LivePresentation(home: live.home, scope: OpenUICommitScope(), context: live.context,
                preparation: live.preparation, token: token, inputCommitRecipient: live.inputCommitRecipient)
            openUI = .live(replacement)
            publishInputCommit(replacement)
            saved = false
            error = nil
        } catch { self.error = error.localizedDescription }
    }

    private func stop(_ live: LivePresentation) async {
        guard !stopping else { return }
        stopping = true
        defer { stopping = false }
        let home = live.home
        let ids = home.pendingInvocationIDs
        let failure = await withTaskGroup(of: String?.self, returning: String?.self) { group in
            for id in ids {
                group.addTask {
                    do { try await home.cancelInvocation(id); return nil }
                    catch { return error.localizedDescription }
                }
            }
            var failure: String?
            for await result in group { if failure == nil { failure = result } }
            return failure
        }
        if let failure, case .live(let current) = openUI, current.home === live.home { error = failure }
    }

    private func invalidate(_ live: LivePresentation, preservingInput: Bool = false) {
        if !preservingInput { live.inputCommitRecipient?(.retired(live.token)) }
        if let renderer = live.home.rendererGeneration { live.home.rendererLifecycle(.invalidated(renderer)) }
        if mountToken == live.token { mountToken = nil }
    }

    private func retire(_ live: LivePresentation) async throws {
        try await retire(live.home)
    }

    private func retire(_ home: HanlinApplicationAgentHome, preservingPresentation: Bool = false) async throws {
        let lifetime = lifetime
        let original: PreparationID?
        if case .live(let current) = openUI, current.home === home { original = current.preparation }
        else { original = nil }
        try await Self.retire(home, presentation: $openUI, retiring: $retiringHome,
            retirement: $retirementTask, preservingPresentation: { [weak lifetime] in
                // A new scope may be withdrawn while an earlier retirement is
                // already awaiting the SAME task. Decide from the actual live
                // UI after that await, never from an obsolete View capture.
                preservingPresentation || (lifetime?.isVisible == true &&
                    original.map { Self.isWithdrawnContext(lifetime?.preparation, from: $0) } == true)
            })
    }

    private static func retire(_ home: HanlinApplicationAgentHome,
                               presentation: Binding<HomeOpenUI?>,
                               retiring: Binding<HanlinApplicationAgentHome?>,
                               retirement: Binding<Task<Void, Error>?>,
                               preservingPresentation: @MainActor () -> Bool) async throws {
        let task: Task<Void, Error>
        if retiring.wrappedValue === home, let retirementTask = retirement.wrappedValue {
            task = retirementTask
        } else {
            task = Task { @MainActor in try await home.release() }
            retiring.wrappedValue = home
            retirement.wrappedValue = task
        }
        do {
            try await task.value
            if case .live(let current) = presentation.wrappedValue, current.home === home {
                current.departure.released = true
                if !preservingPresentation() {
                    current.inputCommitRecipient?(.retired(current.token))
                    presentation.wrappedValue = nil
                }
            }
            if retiring.wrappedValue === home { retiring.wrappedValue = nil; retirement.wrappedValue = nil }
        } catch {
            // The original owner joins its exact operation even on a drain
            // error. Keep the facade for visible recovery while this host lives;
            // an uncertain release never starts a replacement preparation.
            if retiring.wrappedValue === home { retirement.wrappedValue = nil }
            throw error
        }
    }

    private func prepareOpenUI() async {
        guard !Task.isCancelled else { return }
        isVisible = true
        let request = preparationID
        let attempt = UUID()
        activePreparation = request
        preparationAttempt = attempt
        preparing = true
        needsPreparationRetry = false
        defer { if preparationAttempt == attempt { preparing = false } }
        closeMiniApp()
        error = nil
        do {
            try requirePreparation(request, attempt: attempt)
            if let retiringHome {
                // A completed-stale preparation may have no installed editor.
                // Retry that same facade's original release before replacing it.
                try await retire(retiringHome)
                try requirePreparation(request, attempt: attempt)
            }
            if case .live(let previous) = openUI {
                if previous.preparation == request, !previous.home.isReleased {
                    // A normal redraw or cancelled switch keeps the actual form,
                    // scope and still-mounted renderer. It does not rerun queries.
                    mountToken = previous.token
                    pendingReplacement = nil
                    confirmedReplacement = nil
                    try previous.context.requireCurrentProfile()
                    try previous.home.requireCurrent()
                    publishInputCommit(previous)
                    return
                }
                if Self.isWithdrawnContext(request, from: previous.preparation) {
                    // Withdrawing execution scope cannot discard the visible
                    // native field or turn a pending join into nil-form exit.
                    // Retire the original renderer and exact facade immediately,
                    // but retain this displayed form/input for explicit Discard.
                    invalidate(previous, preservingInput: true)
                    if !previous.home.isReleased {
                        try await retire(previous.home, preservingPresentation: true)
                        try requirePreparation(request, attempt: attempt)
                    }
                    pendingReplacement = nil
                    confirmedReplacement = nil
                    return
                }
                if hasChanges(previous), confirmedReplacement != request {
                    // Keep the original native editor alive until explicit
                    // discard. The changed profile/context already denies its
                    // callbacks; a replacement must not erase a pending IME edit.
                    pendingReplacement = request
                    showsReplacementConfirmation = true
                    return
                }
                invalidate(previous, preservingInput: true)
                try await retire(previous)
                try requirePreparation(request, attempt: attempt)
            }
            openUI = nil
            mountToken = nil
            saved = false
            pendingReplacement = nil
            confirmedReplacement = nil
            guard profile.home.kind == .openUI else { return }
            let (part, snapshot) = try resolvedHome()
            guard mode == .live, let liveContext else {
                openUI = .local(MessageOpenUIStateStore(snapshot: snapshot), part)
                return
            }
            guard liveContext.modelContext === modelContext,
                  liveContext.conversationID == conversationID else { throw HanlinHostError.staleContext }
            try liveContext.requireCurrentProfile()
            let lifetime = lifetime
            let requireProfile = liveContext.requireCurrentProfile
            let home = try await HanlinApplicationAgentHome.prepare(owner: liveContext.owner,
                conversation: liveContext.conversation, conversationID: liveContext.conversationID,
                sceneID: liveContext.sceneID, temporary: liveContext.temporary,
                modelContext: liveContext.modelContext, profile: profile, localeIdentifier: locale.identifier,
                part: part, initialPresentation: snapshot, requireCurrentProfile: { [weak lifetime] in
                    guard let lifetime, lifetime.isVisible, lifetime.preparation == request else {
                        throw HanlinHostError.staleContext
                    }
                    try requireProfile()
                })
            do {
                try requirePreparation(request, attempt: attempt)
                try liveContext.requireCurrentProfile()
                try home.requireCurrent()
            } catch {
                let failure = error
                // Preparation can complete after this view was cancelled. Keep
                // its sole manager-retaining facade through the original join.
                try await retire(home)
                throw failure
            }
            let token = UUID()
            mountToken = token
            let live = LivePresentation(home: home, scope: OpenUICommitScope(), context: liveContext,
                preparation: request, token: token, inputCommitRecipient: onInputCommit)
            openUI = .live(live)
            publishInputCommit(live)
        } catch is CancellationError {
            return
        } catch {
            guard isVisible, preparationAttempt == attempt else { return }
            self.error = error.localizedDescription
            needsPreparationRetry = true
        }
    }

    private func requirePreparation(_ request: PreparationID, attempt: UUID) throws {
        try Task.checkCancellation()
        guard isVisible, activePreparation == request, preparationAttempt == attempt else {
            throw HanlinHostError.staleContext
        }
    }

    private func resolvedHome() throws -> (MessageRichPart, MessagePresentationSnapshot) {
        guard case let .object(content) = profile.home.content,
              case let .string(source)? = content["source"],
              !source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw HanlinAgentProfileError.invalid(text("Unable to display this home page."))
        }
        let appID = HanlinApplicationContextRegistry.configuration(for: modelContext.container).appIdentifier
        let host = try OpenUICatalogs.host(appID: appID, capabilities: ["original-host-actions"], motion: true, motionV2: true)
        let identity = PresentationMessageIdentity(appID: appID,
            conversationID: conversationID ?? profile.id, messageID: profile.id)
        var reference = host.defaultProfile
        if let id = profile.presentationProfileID, let version = profile.presentationProfileVersion {
            reference = .init(id, version: version)
        }
        if let catalogID = profile.home.catalogID {
            guard let compatible = host.availableProfiles.first(where: {
                $0.catalogIDs.contains(where: { $0.id == catalogID })
            }) else { throw PresentationResolutionError.catalogUnavailable(catalogID) }
            reference = compatible.reference
        }
        let resolved = try ProfileResolver.resolve(host: host, conversationID: identity.conversationID,
            assignment: .init(conversationID: identity.conversationID, profile: reference))
        let part = MessageRichPart(id: "agent-home-\(profile.id.uuidString)-\(profile.revision)",
            identity: identity, streamOrder: 0, catalogVersions: resolved.catalogs.map(\.reference),
            payload: .openUI(program: source, target: .swiftui), isComplete: true)
        return (part, .init(identity: identity, profile: resolved))
    }

    /// The SDK admits only a canonical local continuation in preview. Preserve
    /// the original message/part boundary and deliver solely to this preview's draft.
    private func performPreviewAction(_ action: PresentationAction) async throws {
        guard mode == .preview || liveContext == nil else {
            throw HanlinAgentProfileError.invalid(text("This home action is not supported."))
        }
        guard let openUI, action.identity == openUI.state.identity,
              action.partID == openUI.part.id else { throw PresentationResolutionError.conversationMismatch }
        guard action.name == "action", let event = action.parameters["event"]?.object,
              event["type"]?.string == "continue_conversation" else {
            throw HanlinAgentProfileError.invalid(text("This home action is not supported."))
        }
        guard let prompt = event["humanFriendlyMessage"]?.string,
              !prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw HanlinAgentProfileError.invalid(text("The action has no message."))
        }
        onDraft(prompt)
    }

    private func perform(_ action: PresentationAction) async throws -> PresentationValue {
        guard mode == .live else { throw HanlinAgentProfileError.invalid(previewNotice) }
        guard case .live(let live) = openUI, action.identity == live.home.state.identity,
              action.partID == live.home.part.id else { throw PresentationResolutionError.conversationMismatch }
        try requireCurrent(live)
        if action.name == "tool" {
            // Purpose, statement and invocation identity come only from the
            // original emitter. The facade resolves the original catalog route.
            let result = try await live.home.performPresentationToolInvocation(action)
            try requireCurrent(live)
            return result
        }
        guard action.name == "action", let event = action.parameters["event"]?.object,
              let type = event["type"]?.string else {
            throw HanlinAgentProfileError.invalid(text("This home action is not supported."))
        }
        let parameters = event["params"]?.object ?? [:]
        switch type {
        case "draft_message", "send_message", "continue_conversation":
            let prompt = type == "continue_conversation"
                ? event["humanFriendlyMessage"]?.string
                : (parameters["text"]?.string ?? parameters["message"]?.string)
            guard let prompt,
                  !prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw HanlinAgentProfileError.invalid(text("The action has no message."))
            }
            if type != "draft_message", onSend != nil {
                // The scoped OpenUI callback has already ACKed pending input.
                // Never await that scope recursively inside the Host callback.
                _ = try live.home.saveState()
                try requireCurrent(live)
                // The actual transition runs only after OpenUI submits its
                // successful reply and clears this original Host action.
            } else { onDraft(prompt) }
            return .null
        case "open_url":
            guard let raw = parameters["url"]?.string, let url = URL(string: raw), url.scheme != nil else {
                throw HanlinAgentProfileError.invalid(text("The action has no valid URL."))
            }
            let accepted = await withCheckedContinuation { continuation in
                openURL(url) { accepted in continuation.resume(returning: accepted) }
            }
            try requireCurrent(live)
            guard accepted else { throw HanlinAgentProfileError.invalid(text("The URL could not be opened.")) }
            return .null
        default:
            throw HanlinAgentProfileError.invalid(text("This home action is not supported."))
        }
    }

    private func complete(_ action: PresentationAction, for live: LivePresentation,
                          renderer: PresentationRendererGeneration) {
        guard action.name == "action", action.identity == live.home.state.identity,
              action.partID == live.home.part.id,
              let event = action.parameters["event"]?.object, let type = event["type"]?.string,
              type == "send_message" || type == "continue_conversation", let onSend else { return }
        do {
            try requireCurrent(live, renderer: renderer)
            let parameters = event["params"]?.object ?? [:]
            let prompt = type == "continue_conversation"
                ? event["humanFriendlyMessage"]?.string
                : (parameters["text"]?.string ?? parameters["message"]?.string)
            guard let prompt, !prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw HanlinAgentProfileError.invalid(text("The action has no message."))
            }
            onSend(prompt)
        } catch {
            if case .live(let current) = openUI, current.home === live.home {
                self.error = error.localizedDescription
            }
        }
    }

    private func launchMiniApp() {
        guard mode == .live else { error = previewNotice; return }
        guard launchTask == nil else { return }
        launching = true; error = nil
        launchTask = Task { @MainActor in
            defer {
                launchTask = nil
                launching = false
                if Task.isCancelled || miniApp == nil { provider = nil }
            }
            do {
                try Task.checkCancellation()
                // Constructing this provider resolves shared production Hosts.
                // Never create it merely to render a local preview.
                let provider = self.provider ?? HanlinMiniAppsProvider()
                self.provider = provider
                provider.platform.configure(applicationServices: HanlinCommittedScriptingServices(modelContext: modelContext))
                let items = try await provider.catalog()
                try Task.checkCancellation()
                guard let item = items.first(where: { $0.id.rawValue == profile.home.catalogID }) else {
                    throw HanlinAgentProfileError.invalid(text("Unavailable on this device"))
                }
                // The original foreground provider owns the single app
                // entrypoint. Never silently launch a different imported handler.
                let entries = item.descriptor.entryPoints.filter { $0.kind == .app }
                guard entries.count == 1,
                      profile.home.entrypointID == nil || profile.home.entrypointID == entries.first?.handler else {
                    throw HanlinAgentProfileError.invalid(text("Unavailable on this device"))
                }
                let view = try await provider.launch(item, includesDismissControl: false)
                if item.engine != .swift { ownedApplicationID = provider.platform.activeApplicationID }
                try Task.checkCancellation()
                miniApp = view
            } catch is CancellationError {
                releaseOwnedApplication()
            } catch {
                if !Task.isCancelled { self.error = error.localizedDescription }
                releaseOwnedApplication()
            }
        }
    }

    private func releaseOwnedApplication() {
        if let ownedApplicationID, let provider, provider.platform.activeApplicationID == ownedApplicationID {
            provider.platform.dismissActiveApplication()
        }
        ownedApplicationID = nil
        miniApp = nil
    }

    private func closeMiniApp() {
        launchTask?.cancel()
        releaseOwnedApplication()
        // A cancelling launch retains its provider until it can release any
        // application produced by the in-flight original launch.
        if launchTask == nil { provider = nil }
    }
}
