import SwiftUI
import HanlinHostContracts
import HanlinLocalization

/// A consumer of saved original profiles. Browsing never adds or executes a tool.
@MainActor
struct HanlinAgentToolReuseBrowser: View {
    typealias Editing = HanlinAgentToolReuseEditing
    let load: () async throws -> Editing.Inventory
    let apply: (Editing.Candidate, HanlinAgentTemplateSelection.Snapshot,
                HanlinAgentToolExposure) throws -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var openingDraft: HanlinAgentProfile
    @State private var inventory: Editing.Inventory?
    @State private var search = ""
    @State private var refreshID = UUID()
    @State private var loadingRequest: UUID?
    @State private var loadFailed = false

    init(destination: HanlinAgentProfile,
         load: @escaping () async throws -> Editing.Inventory,
         apply: @escaping (Editing.Candidate, HanlinAgentTemplateSelection.Snapshot,
                           HanlinAgentToolExposure) throws -> Void) {
        self.load = load
        self.apply = apply
        // SwiftUI may rebuild this view with a newer binding. Keep the original
        // reviewed destination with this navigation identity until explicit Add.
        _openingDraft = State(initialValue: destination)
    }

    private func text(_ key: String) -> String { HanlinAgentToolReuseText.string(key) }
    private var visible: [Editing.Candidate] {
        (inventory?.candidates ?? []).filter { $0.matches(search) }
    }

    var body: some View {
        List {
            if loadingRequest != nil {
                ProgressView(text("Loading saved actions"))
                    .accessibilityIdentifier("hanlin-agent-tool-reuse-loading")
            }
            if loadFailed {
                ContentUnavailableView(text("Saved actions unavailable"),
                    systemImage: "exclamationmark.circle",
                    description: Text(text("Your draft is unchanged. Refresh to retry the saved agents.")))
                    .accessibilityIdentifier("hanlin-agent-tool-reuse-load-failure")
            }
            if let inventory {
                if inventory.unavailableProfileCount > 0 || inventory.unavailableActionCount > 0 {
                    Section {
                        Label(text("Some saved actions could not be prepared"),
                              systemImage: "exclamationmark.circle")
                        LabeledContent(text("Unreadable or ambiguous agents"),
                                       value: inventory.unavailableProfileCount.formatted())
                        LabeledContent(text("Unavailable actions"),
                                       value: inventory.unavailableActionCount.formatted())
                        Text(text("Your draft is unchanged. Refresh to retry the saved agents."))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    .accessibilityIdentifier("hanlin-agent-tool-reuse-partial-read")
                }
                if inventory.candidates.isEmpty {
                    if inventory.unavailableProfileCount > 0 || inventory.unavailableActionCount > 0 {
                        ContentUnavailableView(text("Saved actions unavailable"),
                            systemImage: "exclamationmark.circle",
                            description: Text(text("Your draft is unchanged. Refresh to retry the saved agents.")))
                    } else {
                        ContentUnavailableView(text("No enabled saved actions"),
                            systemImage: "person.crop.circle.badge.plus",
                            description: Text(text("Enable a reusable action in another saved agent to review it here.")))
                    }
                } else if visible.isEmpty {
                    ContentUnavailableView(text("No matching actions"), systemImage: "magnifyingglass",
                        description: Text(text("Search by agent, action, summary, model or ID.")))
                } else {
                    ForEach(visible) { candidate in
                        NavigationLink {
                            HanlinAgentToolReuseDetail(candidate: candidate, add: add)
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(verbatim: candidate.title).font(.headline)
                                Text(verbatim: candidate.source.preview.name)
                                    .font(.subheadline).foregroundStyle(.secondary)
                                if !candidate.summary.isEmpty {
                                    Text(verbatim: candidate.summary).font(.caption).lineLimit(3)
                                }
                            }
                        }
                        .disabled(loadingRequest != nil)
                        .accessibilityIdentifier("hanlin-agent-tool-reuse-action-" + candidate.id)
                    }
                }
            }
            Section {
                Text(text("Review the saved action and its contracts before adding it. Search and preview keep your draft."))
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle(text("Use a saved agent as a tool"))
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $search, prompt: text("Search saved actions"))
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(text("Cancel")) { dismiss() }
            }
            ToolbarItem(placement: .primaryAction) {
                Button { refreshID = UUID() } label: { Image(systemName: "arrow.clockwise") }
                    .accessibilityLabel(text("Refresh saved actions"))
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
        do {
            let loaded = try await load()
            guard !Task.isCancelled, loadingRequest == request else { return }
            inventory = loaded
            loadFailed = false
        } catch {
            guard !Task.isCancelled, loadingRequest == request else { return }
            inventory = nil
            loadFailed = true
        }
    }

    private func add(_ candidate: Editing.Candidate, exposure: HanlinAgentToolExposure) throws {
        try apply(candidate, HanlinAgentTemplateSelection.Snapshot(openingDraft), exposure)
        dismiss()
    }
}

@MainActor
private struct HanlinAgentToolReuseDetail: View {
    typealias Editing = HanlinAgentToolReuseEditing
    let add: (Editing.Candidate, HanlinAgentToolExposure) throws -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var candidate: Editing.Candidate
    @State private var exposure: HanlinAgentToolExposure
    @State private var error: String?

    init(candidate: Editing.Candidate,
         add: @escaping (Editing.Candidate, HanlinAgentToolExposure) throws -> Void) {
        self.add = add
        // The displayed source and Apply baseline must survive reinitialization
        // together; a refreshed row must not silently approve another revision.
        _candidate = State(initialValue: candidate)
        _exposure = State(initialValue: candidate.action.exposure)
    }

    private func text(_ key: String) -> String { HanlinAgentToolReuseText.string(key) }

    var body: some View {
        Form {
            Section(text("Saved action")) {
                row("Action", candidate.title)
                row("Action ID", candidate.actionID)
                if !candidate.summary.isEmpty {
                    Text(verbatim: candidate.summary).textSelection(.enabled)
                }
                if !candidate.instructions.isEmpty {
                    Text(verbatim: candidate.instructions).textSelection(.enabled)
                }
            }
            Section(text("Source agent")) {
                row("Agent", candidate.source.preview.name)
                row("Agent ID", candidate.source.profile.id.uuidString)
                LabeledContent(text("Saved revision"), value: candidate.source.profile.revision.formatted())
                row("Provider", candidate.source.preview.provider)
                row("Model", candidate.source.preview.modelID)
                NavigationLink(text("Complete saved configuration")) {
                    HanlinAgentToolReuseJSONDetail(candidate: candidate, detail: .sourceConfiguration,
                                                  title: text("Complete saved configuration"))
                }
            }
            Section {
                NavigationLink(text("Input schema")) {
                    HanlinAgentToolReuseJSONDetail(candidate: candidate, detail: .inputSchema,
                                                  title: text("Input schema"))
                }
                if candidate.action.outputSchema != nil {
                    NavigationLink(text("Output schema")) {
                        HanlinAgentToolReuseJSONDetail(candidate: candidate, detail: .outputSchema,
                                                      title: text("Output schema"))
                    }
                } else {
                    row("Output schema", text("Not specified"))
                }
            } header: { Text(text("Action contracts")) } footer: {
                Text(text("These are the saved action's contracts. Credentials are hidden in this preview."))
            }
            Section(text("Visibility for this agent")) {
                Picker(text("Visibility"), selection: $exposure) {
                    Text(text("Direct")).tag(HanlinAgentToolExposure.direct)
                    Text(text("Deferred")).tag(HanlinAgentToolExposure.deferred)
                }
                LabeledContent(text("Saved action default"),
                    value: text(candidate.action.exposure == .direct ? "Direct" : "Deferred"))
                Text(text("Direct actions are included in the first model request. Deferred actions can be discovered when needed."))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section {
                Text(text("Adding an action does not run it. Availability, the current saved revision and system permissions are checked by the existing runtime."))
                    .foregroundStyle(.secondary)
                Text(text("Add keeps your other tool selections. Save the agent to keep this draft change."))
                    .foregroundStyle(.secondary)
                if let error {
                    Label(error, systemImage: "exclamationmark.circle").foregroundStyle(.red)
                        .accessibilityIdentifier("hanlin-agent-tool-reuse-conflict")
                }
            }
        }
        .navigationTitle(text("Review saved action"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(text("Cancel")) { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(text("Add action")) {
                    do { try add(candidate, exposure) }
                    catch { self.error = HanlinAgentToolReuseText.message(for: error) }
                }
                .disabled(error != nil)
                .accessibilityIdentifier("hanlin-agent-tool-reuse-add")
            }
        }
    }

    private func row(_ key: String, _ value: String) -> some View {
        LabeledContent(text(key)) { Text(verbatim: value).textSelection(.enabled) }
    }
}

@MainActor
private struct HanlinAgentToolReuseJSONDetail: View {
    typealias Editing = HanlinAgentToolReuseEditing
    let candidate: Editing.Candidate
    let detail: Editing.Detail
    let title: String
    @State private var renderedID: Identity?
    @State private var rendered: String?
    @State private var failed = false

    private struct Identity: Hashable {
        let review: Editing.ReviewID
        let detail: Editing.Detail
    }
    private var identity: Identity { .init(review: candidate.reviewID, detail: detail) }

    var body: some View {
        Group {
            if renderedID != identity {
                ProgressView(HanlinAgentToolReuseText.string("Preparing preview"))
            } else if failed {
                ContentUnavailableView(HanlinAgentToolReuseText.string("Preview unavailable"),
                                       systemImage: "exclamationmark.circle")
            } else {
                ScrollView {
                    Text(verbatim: rendered ?? HanlinAgentToolReuseText.string("Not specified"))
                        .font(.system(.body, design: .monospaced)).textSelection(.enabled)
                        .environment(\.layoutDirection, .leftToRight)
                        .frame(maxWidth: .infinity, alignment: .leading).padding()
                }
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: identity) {
            let request = identity
            await Task.yield()
            guard !Task.isCancelled else { return }
            do {
                let value = try candidate.detailJSON(detail)
                guard !Task.isCancelled else { return }
                rendered = value
                failed = false
            } catch {
                guard !Task.isCancelled else { return }
                rendered = nil
                failed = true
            }
            renderedID = request
        }
    }
}

enum HanlinAgentToolReuseText {
    static func string(_ key: String) -> String {
        NSLocalizedString(key, tableName: "AgentToolReuse",
            bundle: HanlinLocalization.bundle, comment: "")
    }

    static func message(for error: Error) -> String {
        switch error {
        case HanlinAgentToolReuseEditing.Failure.duplicateSelection:
            string("This action is already selected. Its existing visibility and configuration were kept.")
        case HanlinAgentToolReuseEditing.Failure.changedDestination:
            string("Your agent draft changed during review. Return and open the action browser again.")
        case HanlinAgentToolReuseEditing.Failure.writeNotRetained:
            string("The updated selection could not be confirmed. Return to the agent and review its current tools.")
        default:
            string("The saved agent or action changed or is unavailable. Your draft is unchanged. Return and refresh.")
        }
    }
}
