import SwiftUI
import SwiftData
import HanlinHostContracts
import HanlinPlatformContracts
import HanlinPresentationKit
import HanlinRichUI
import HanlinMiniAppCore
import HanlinScriptStore

/// An empty-conversation surface composed from the original OpenUI renderer and
/// MiniApp host. It creates no message rows and grants no tool authority.
@MainActor
struct HanlinAgentHomeView: View {
    let profile: HanlinAgentProfile
    var conversationID: UUID?
    let onDraft: (String) -> Void
    var onSend: ((String) -> Void)?
    @Environment(\.modelContext) private var modelContext
    @Environment(\.openURL) private var openURL
    @State private var openUI: HomeOpenUI?
    @State private var miniApp: AnyView?
    @State private var provider = HanlinMiniAppsProvider()
    @State private var launchTask: Task<Void, Never>?
    @State private var ownedApplicationID: HanlinInstalledPackageID?
    @State private var error: String?
    @State private var launching = false

    private struct HomeOpenUI {
        let state: MessageOpenUIStateStore
        let part: MessageRichPart
    }
    private func text(_ key: String) -> String { HanlinAgentEditorText.string(key) }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label {
                Text(profile.name).font(.title2.weight(.semibold))
            } icon: {
                Image(systemName: profile.icon.isEmpty ? "person.crop.circle" : profile.icon)
            }
            .accessibilityAddTraits(.isHeader)
            if !profile.summary.isEmpty { Text(profile.summary).foregroundStyle(.secondary) }
            if let openUI {
                OpenUIBlock(part: openUI.part, state: openUI.state, perform: perform)
            }
            if profile.home.kind == .miniApp {
                if let miniApp {
                    miniApp.frame(minHeight: 320)
                } else {
                    Button {
                        launchMiniApp()
                    } label: {
                        Label(text("Open app"), systemImage: "app.badge")
                            .frame(minHeight: 44)
                    }
                    .buttonStyle(.glass)
                    .disabled(launching)
                    .accessibilityIdentifier("hanlin-agent-home-launch")
                    if launching { ProgressView() }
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
                    HanlinAgentWorkflowRunsView(profileID: profile.id, conversationID: conversationID)
                } label: {
                    Label(HanlinWorkflowRunText.value("workflow.run.savedDefinitions"), systemImage: "play.circle")
                        .frame(minHeight: 44)
                }.buttonStyle(.bordered)
            }
            if let error {
                Label(error, systemImage: "exclamationmark.circle")
                    .font(.callout).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("hanlin-agent-home")
        .task(id: profile) { prepareOpenUI() }
        .onDisappear { closeMiniApp() }
    }

    private func prepareOpenUI() {
        closeMiniApp()
        openUI = nil
        error = nil
        guard profile.home.kind == .openUI else { return }
        do {
            guard case let .object(content) = profile.home.content,
                  case let .string(source)? = content["source"],
                  !source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw HanlinAgentProfileError.invalid(text("Unable to display this home page."))
            }
            let appID = HanlinApplicationContextRegistry.configuration(for: modelContext.container).appIdentifier
            let host = try OpenUICatalogs.host(appID: appID, capabilities: ["original-host-actions"])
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
            let state = MessageOpenUIStateStore(snapshot: .init(identity: identity, profile: resolved))
            let part = MessageRichPart(id: "agent-home-\(profile.id.uuidString)-\(profile.revision)",
                identity: identity, streamOrder: 0, catalogVersions: resolved.catalogs.map(\.reference),
                payload: .openUI(program: source, target: .swiftui), isComplete: true)
            openUI = .init(state: state, part: part)
        } catch { self.error = error.localizedDescription }
    }

    private func perform(_ action: PresentationAction) async throws -> PresentationValue {
        guard let openUI, action.identity == openUI.state.identity,
              action.partID == openUI.part.id else { throw PresentationResolutionError.conversationMismatch }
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
            if type != "draft_message", let onSend { onSend(prompt) } else { onDraft(prompt) }
            return .null
        case "open_url":
            guard let raw = parameters["url"]?.string, let url = URL(string: raw), url.scheme != nil else {
                throw HanlinAgentProfileError.invalid(text("The action has no valid URL."))
            }
            let accepted = await withCheckedContinuation { continuation in
                openURL(url) { accepted in continuation.resume(returning: accepted) }
            }
            guard accepted else { throw HanlinAgentProfileError.invalid(text("The URL could not be opened.")) }
            return .null
        default:
            throw HanlinAgentProfileError.invalid(text("This home action is not supported."))
        }
    }

    private func launchMiniApp() {
        guard launchTask == nil else { return }
        launching = true; error = nil
        launchTask = Task { @MainActor in
            defer { launchTask = nil; launching = false }
            do {
                provider.platform.configure(modelContext: modelContext)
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
            } catch { self.error = error.localizedDescription; releaseOwnedApplication() }
        }
    }

    private func releaseOwnedApplication() {
        if let ownedApplicationID, provider.platform.activeApplicationID == ownedApplicationID {
            provider.platform.dismissActiveApplication()
        }
        ownedApplicationID = nil
        miniApp = nil
    }

    private func closeMiniApp() {
        launchTask?.cancel()
        releaseOwnedApplication()
    }
}
