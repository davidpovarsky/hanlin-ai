import SwiftUI
import HanlinHostContracts
import HanlinLocalization

/// A browser over snapshots supplied by the existing AllModels editor. It owns
/// only temporary search/preview state and never saves or duplicates a profile.
@MainActor
struct HanlinAgentTemplateBrowserView: View {
    typealias Selection = HanlinAgentTemplateSelection
    let load: () async throws -> Selection.Inventory
    let apply: (Selection.Snapshot, Selection.Snapshot) throws -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var openingDraft: HanlinAgentProfile
    @State private var entries: [Entry]?
    @State private var searchText = ""
    @State private var refreshID = UUID()
    @State private var loadingRequest: UUID?
    @State private var unavailableCount = 0
    @State private var hasLoadFailure = false

    private struct Entry: Identifiable {
        enum Content {
            case available(Selection.Preview)
            case unavailable
        }
        let id = UUID()
        let sourceID: UUID
        let content: Content

        func matches(_ query: String) -> Bool {
            if case .available(let preview) = content { return preview.matches(query) }
            let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
            return query.isEmpty || sourceID.uuidString.localizedStandardContains(query)
        }
    }

    init(destination: HanlinAgentProfile,
         load: @escaping () async throws -> Selection.Inventory,
         apply: @escaping (Selection.Snapshot, Selection.Snapshot) throws -> Void) {
        self.load = load
        self.apply = apply
        // The original draft is retained with this browser identity. Rebuilding
        // the parent view must not silently approve replacing a newer draft.
        _openingDraft = State(initialValue: destination)
    }

    private func text(_ key: String) -> String { HanlinAgentTemplateText.string(key) }
    private var visibleEntries: [Entry] { (entries ?? []).filter { $0.matches(searchText) } }

    var body: some View {
        List {
            if loadingRequest != nil {
                ProgressView(text("Preparing template previews"))
                    .accessibilityIdentifier("hanlin-agent-template-loading")
            }
            if hasLoadFailure || unavailableCount > 0 {
                Section {
                    Label(text("Some saved agents could not be read."), systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.secondary)
                    if unavailableCount > 0 {
                        LabeledContent(text("Unreadable agent profiles"), value: unavailableCount.formatted())
                    }
                    Text(text("Your draft is unchanged. Refresh to retry the original saved profiles."))
                        .font(.caption).foregroundStyle(.secondary)
                }
                .accessibilityIdentifier("hanlin-agent-template-partial-read")
            }
            if hasLoadFailure || (entries?.isEmpty == true && unavailableCount > 0) {
                ContentUnavailableView(text("Saved agent templates unavailable"),
                    systemImage: "exclamationmark.circle")
                    .accessibilityIdentifier("hanlin-agent-template-read-unavailable")
            } else if let entries {
                if entries.isEmpty {
                    ContentUnavailableView(text("No saved agent templates"),
                        systemImage: "person.crop.rectangle.stack",
                        description: Text(text("Save another agent to use its configuration as a template.")))
                } else if visibleEntries.isEmpty {
                    ContentUnavailableView(text("No matching templates"), systemImage: "magnifyingglass",
                        description: Text(text("Search by name, summary, role, model, provider or agent ID.")))
                } else {
                    ForEach(visibleEntries) { entry in
                        switch entry.content {
                        case .available(let preview):
                            NavigationLink {
                                HanlinAgentTemplatePreviewView(preview: preview, use: use)
                            } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(verbatim: preview.name).font(.headline)
                                    if !preview.summary.isEmpty {
                                        Text(verbatim: preview.summary)
                                            .font(.subheadline).foregroundStyle(.secondary).lineLimit(3)
                                    }
                                    Text(verbatim: preview.provider + " · " + preview.modelID)
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            .disabled(loadingRequest != nil)
                            .accessibilityIdentifier("hanlin-agent-template-" + entry.sourceID.uuidString)
                        case .unavailable:
                            VStack(alignment: .leading, spacing: 4) {
                                Label(text("Template preview unavailable"), systemImage: "exclamationmark.circle")
                                Text(verbatim: entry.sourceID.uuidString).font(.caption.monospaced())
                                Text(text("The saved configuration could not be prepared safely. Refresh to try again."))
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            .accessibilityIdentifier("hanlin-agent-template-unavailable")
                        }
                    }
                }
            }
            Section {
                Text(text("Search and preview keep your current draft. Only Use this template replaces it."))
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle(text("Agent templates"))
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $searchText, prompt: text("Search saved agents"))
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(text("Cancel")) { dismiss() }
            }
            ToolbarItem(placement: .primaryAction) {
                Button { refreshID = UUID() } label: { Image(systemName: "arrow.clockwise") }
                    .accessibilityLabel(text("Refresh templates"))
                    .disabled(loadingRequest != nil)
            }
        }
        .task(id: refreshID) { await reload() }
        .refreshable { await reload() }
    }

    private func reload() async {
        let request = UUID()
        loadingRequest = request
        defer { if loadingRequest == request { loadingRequest = nil } }
        await Task.yield()
        guard !Task.isCancelled, loadingRequest == request else { return }
        let inventory: Selection.Inventory
        do {
            inventory = try await load()
        } catch {
            guard !Task.isCancelled, loadingRequest == request else { return }
            hasLoadFailure = true
            unavailableCount = 0
            entries = []
            return
        }
        var prepared: [Entry] = []
        for source in inventory.profiles {
            guard !Task.isCancelled, loadingRequest == request else { return }
            let content: Entry.Content
            do { content = .available(try Selection.Preview(source)) }
            catch { content = .unavailable }
            prepared.append(.init(sourceID: source.id, content: content))
            await Task.yield()
        }
        guard !Task.isCancelled, loadingRequest == request else { return }
        entries = prepared
        unavailableCount = inventory.unavailableCount
        hasLoadFailure = false
    }

    private func use(_ selected: Selection.Snapshot) throws {
        try apply(selected, Selection.Snapshot(openingDraft))
        dismiss()
    }
}

@MainActor
private struct HanlinAgentTemplatePreviewView: View {
    private typealias Selection = HanlinAgentTemplateSelection
    @State private var preview: Selection.Preview
    @State private var error: String?
    @Environment(\.dismiss) private var dismiss
    let use: (Selection.Snapshot) throws -> Void

    init(preview: Selection.Preview, use: @escaping (Selection.Snapshot) throws -> Void) {
        // Display and Apply retain the same immutable original source even if
        // SwiftUI rebuilds this destination while its source row changes.
        _preview = State(initialValue: preview)
        self.use = use
    }

    private func text(_ key: String) -> String { HanlinAgentTemplateText.string(key) }
    private var profile: HanlinAgentProfile { preview.profile }

    var body: some View {
        Form {
            Section {
                row("Name", preview.name)
                if !preview.summary.isEmpty { Text(verbatim: preview.summary).textSelection(.enabled) }
                row("Provider", preview.provider)
                row("Model", preview.modelID)
                row("Agent ID", preview.snapshot.profile.id.uuidString)
                LabeledContent(text("Saved revision"), value: preview.snapshot.profile.revision.formatted())
                NavigationLink(text("Instructions")) {
                    HanlinAgentTemplateInstructionsView(preview: preview)
                }
                if !profile.roles.isEmpty { values("Roles", profile.roles) }
                if !profile.suggestedStarters.isEmpty { values("Conversation starters", profile.suggestedStarters) }
            }

            runtime
            tools
            knowledgeAndPresentation

            Section(text("Delegation and automations")) {
                ForEach(Array(profile.children.enumerated()), id: \.offset) { _, child in
                    VStack(alignment: .leading, spacing: 4) {
                        row("Child agent", child.agentID.uuidString)
                        if !child.role.isEmpty { row("Role", preview.text(child.role)) }
                        if let revision = child.revision {
                            LabeledContent(text("Pinned revision"), value: revision.formatted())
                        }
                    }
                }
                LabeledContent(text("Child agents"), value: profile.children.count.formatted())
                values("Teams", profile.teams.map(\.title))
                values("Workflows", profile.workflows.map(\.title))
                LabeledContent(text("Event triggers"), value: profile.triggers.count.formatted())
                values("Reusable actions", profile.toolExports.map(\.title))
                Text(text("Copied automations start disabled. Configure and enable them explicitly after saving."))
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section {
                NavigationLink(text("Complete configuration")) {
                    HanlinAgentTemplateJSONView(preview: preview)
                }
                .accessibilityIdentifier("hanlin-agent-template-complete-configuration")
            } footer: {
                Text(text("Inspect the complete saved configuration, including schemas, tools, teams, workflows and home content. Saved credentials are hidden in this preview."))
            }

            Section {
                if let error {
                    Label(error, systemImage: "exclamationmark.circle").foregroundStyle(.red)
                        .accessibilityIdentifier("hanlin-agent-template-conflict")
                }
                Text(text("Use this template replaces the current draft. Save the agent to keep the changes."))
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle(text("Preview template"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button(text("Cancel")) { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button(text("Use this template")) {
                    do { try use(preview.snapshot) }
                    catch { self.error = HanlinAgentTemplateText.message(for: error) }
                }
                .disabled(error != nil)
                .accessibilityIdentifier("hanlin-agent-template-use")
            }
        }
    }

    private func row(_ key: String, _ value: String) -> some View {
        LabeledContent(text(key)) { Text(verbatim: value).textSelection(.enabled) }
    }

    private func values(_ key: String, _ values: [String]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            LabeledContent(text(key), value: values.count.formatted())
            ForEach(Array(values.enumerated()), id: \.offset) { _, value in
                Text(verbatim: preview.text(value)).font(.subheadline).textSelection(.enabled)
            }
        }
    }

    private var runtime: some View {
        Section(text("Generation settings")) {
            LabeledContent(text("Maximum steps"),
                value: profile.runtime.maxSteps.map { $0.formatted() } ?? text("No user limit"))
            LabeledContent(text("Concurrent child agents"),
                value: profile.runtime.maxConcurrentChildren.map { $0.formatted() } ?? text("No user limit"))
            LabeledContent(text("Timeout in seconds"),
                value: profile.runtime.timeoutSeconds.map { $0.formatted() } ?? text("No user limit"))
            if let temperature = profile.runtime.temperature {
                LabeledContent(text("Temperature"), value: temperature.formatted())
            }
            if let effort = profile.runtime.reasoningEffort { row("Reasoning effort", preview.text(effort)) }
            if let fallback = profile.runtime.fallbackModel {
                row("Fallback model", preview.text(fallback.provider + " · " + fallback.modelID))
            } else {
                row("Fallback model", text("Not selected"))
            }
            row("Dynamic child agents", text(profile.runtime.allowsDynamicChildren ? "Enabled" : "Disabled"))
            row("Response schema", text(profile.runtime.responseSchema == nil ? "Not selected" : "Configured"))
        }
    }

    private var tools: some View {
        Section(text("Tools and requested access")) {
            row("Default tool exposure", text(HanlinAgentTemplateText.exposure(profile.defaultToolExposure)))
            ForEach(Array(profile.tools.enumerated()), id: \.offset) { _, tool in
                VStack(alignment: .leading, spacing: 4) {
                    row("Tool", preview.text(tool.attachment.title))
                    row("Exposure", text(HanlinAgentTemplateText.exposure(tool.exposure)))
                    Text(verbatim: preview.text(tool.attachment.reference.sourceID + " · "
                        + tool.attachment.reference.capabilityID)).font(.caption).textSelection(.enabled)
                    if let action = tool.attachment.actionID { row("Action ID", preview.text(action)) }
                }
            }
            row("Free Apple API requested", text(profile.freeAPIAccess ? "Yes" : "No"))
            if let operations = profile.appleOperationIDs { values("Selected Apple operations", operations) }
            else { row("Selected Apple operations", text("Not specified")) }
            Text(text("This preview shows saved choices. Actual availability and permissions are checked by the existing host when used."))
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private var knowledgeAndPresentation: some View {
        Section(text("Knowledge, memory and presentation")) {
            values("Knowledge references", profile.knowledgeReferences)
            row("Memory", text(HanlinAgentTemplateText.memory(profile.memoryScope)))
            if let id = profile.presentationProfileID { row("Presentation profile", preview.text(id)) }
            else { row("Presentation profile", text("Not selected")) }
            if let version = profile.presentationProfileVersion {
                LabeledContent(text("Presentation version"), value: version.formatted())
            }
            row("Home page", text(HanlinAgentTemplateText.home(profile.home.kind)))
            if let catalog = profile.home.catalogID { row("Component library", preview.text(catalog)) }
            if let entrypoint = profile.home.entrypointID { row("App entrypoint", preview.text(entrypoint)) }
        }
    }
}

@MainActor
private struct HanlinAgentTemplateInstructionsView: View {
    let preview: HanlinAgentTemplateSelection.Preview
    var body: some View {
        ScrollView {
            Text(verbatim: preview.text(preview.profile.instructions))
                .frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled).padding()
        }
        .navigationTitle(HanlinAgentTemplateText.string("Instructions"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

@MainActor
private struct HanlinAgentTemplateJSONView: View {
    private struct Loaded {
        let source: HanlinAgentTemplateSelection.Snapshot
        let text: String?
    }
    let preview: HanlinAgentTemplateSelection.Preview
    @State private var loaded: Loaded?

    var body: some View {
        Group {
            if let loaded, loaded.source == preview.snapshot {
                if let value = loaded.text {
                    ScrollView {
                        Text(verbatim: value).font(.system(.body, design: .monospaced))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled).padding()
                    }
                } else {
                    ContentUnavailableView(HanlinAgentTemplateText.string("Template preview unavailable"),
                        systemImage: "exclamationmark.circle")
                }
            } else {
                ProgressView()
            }
        }
        .navigationTitle(HanlinAgentTemplateText.string("Complete configuration"))
        .navigationBarTitleDisplayMode(.inline)
        .task(id: preview.snapshot) {
            let source = preview.snapshot
            await Task.yield()
            guard !Task.isCancelled else { return }
            let value = try? preview.configurationJSON()
            guard !Task.isCancelled else { return }
            loaded = Loaded(source: source, text: value)
        }
    }
}

enum HanlinAgentTemplateText {
    static func string(_ key: String) -> String {
        HanlinLocalization.bundle.localizedString(forKey: key, value: nil, table: "AgentTemplates")
    }

    static func message(for error: Error) -> String {
        switch error as? HanlinAgentTemplateSelection.Conflict {
        case .templateUnavailable:
            string("This template is no longer available. Your current draft has not changed.")
        case .templateChanged:
            string("This template changed. Go back and refresh the list before using it. Your draft has not changed.")
        case .destinationChanged:
            string("Your agent draft changed while this browser was open. Close it and open templates again.")
        case nil:
            string("The template could not be applied. Your current draft has been kept.")
        }
    }

    static func exposure(_ value: HanlinAgentToolExposure) -> String {
        switch value {
        case .direct: "Direct"
        case .deferred: "Discover when needed"
        case .disabled: "Disabled"
        }
    }
    static func memory(_ value: HanlinAgentMemoryScope) -> String {
        switch value {
        case .conversation: "This conversation"
        case .agent: "This agent"
        case .shared: "Shared workspace"
        case .off: "Off"
        }
    }
    static func home(_ value: HanlinAgentHomeConfiguration.Kind) -> String {
        switch value {
        case .standard: "Standard"
        case .starterPrompts: "Conversation starters"
        case .openUI: "Interactive page"
        case .miniApp: "MiniApp"
        }
    }
}
