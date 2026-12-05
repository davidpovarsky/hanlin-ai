import SwiftUI
import HanlinHostContracts
import HanlinPlatformContracts
import HanlinLocalization

/// Presents the original generated proposal without applying, saving, running,
/// installing, or changing permissions. The creation form retains those actions.
@MainActor
struct HanlinAgentCreationReviewView: View {
    let review: HanlinGeneratedAgentDraftReview
    private let projection: HanlinAgentCreationReviewProjection?

    init(review: HanlinGeneratedAgentDraftReview) {
        self.review = review
        projection = try? HanlinAgentCreationReviewProjection(review: review)
    }

    private func label(_ key: String) -> String { HanlinAgentCreationReviewText.string(key) }

    var body: some View {
        Form {
            if let projection {
                overview(projection)
                availability(projection)
                missingComponents(projection)
                modelAndRuntime(projection)
                tools(projection)
                permissions(projection)
                knowledge(projection)
                presentation(projection)
                children(projection)
                teams(projection)
                workflows(projection)
                triggers(projection)
                actions(projection)
                provenance(projection)
            } else {
                Section {
                    ContentUnavailableView(label("Review unavailable"),
                        systemImage: "doc.text.magnifyingglass",
                        description: Text(label("The proposal could not be prepared for private display. Its original draft and report have not changed.")))
                }
            }
            Section {
                Text(label("Return to the creation form to apply this proposal. Saving still uses the original checks and permissions."))
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle(label("Review generated agent"))
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("hanlin-agent-creation-review")
    }

    private func row(_ key: String, _ value: String, _ projection: HanlinAgentCreationReviewProjection) -> some View {
        LabeledContent {
            Text(verbatim: projection.text(value)).textSelection(.enabled)
        } label: { Text(label(key)) }
    }

    private func option(_ key: String, _ value: String?, _ projection: HanlinAgentCreationReviewProjection) -> some View {
        row(key, value ?? label("Not set"), projection)
    }

    private func flag(_ key: String, _ value: Bool) -> some View {
        LabeledContent(label(key), value: label(value ? "Yes" : "No"))
    }

    private func lines(_ key: String, _ values: [String], _ projection: HanlinAgentCreationReviewProjection) -> some View {
        DisclosureGroup(label(key)) {
            if values.isEmpty { Text(label("None")).foregroundStyle(.secondary) }
            ForEach(Array(values.enumerated()), id: \.offset) { _, value in
                Text(verbatim: projection.text(value)).textSelection(.enabled)
            }
        }
    }

    private func jsonLink<Value: Encodable & Hashable>(_ key: String, value: Value,
        projection: HanlinAgentCreationReviewProjection) -> some View {
        NavigationLink(label(key)) {
            HanlinAgentCreationReviewJSONView(title: label(key), review: projection.review, value: value) {
                try projection.json(value)
            }
        }
    }

    /// Native JSON values use the original natural-JSON boundary rather than
    /// their tagged Codable representation.
    private func jsonLink(_ key: String, value: HanlinJSONValue,
        projection: HanlinAgentCreationReviewProjection) -> some View {
        NavigationLink(label(key)) {
            HanlinAgentCreationReviewJSONView(title: label(key), review: projection.review, value: value) {
                try projection.json(value)
            }
        }
    }

    private func overview(_ projection: HanlinAgentCreationReviewProjection) -> some View {
        Section {
            row("Name", projection.profile.name, projection)
            row("Icon", projection.profile.icon, projection)
            row("Summary", projection.profile.summary, projection)
            DisclosureGroup(label("Instructions")) {
                Text(verbatim: projection.text(projection.profile.instructions)).textSelection(.enabled)
            }
            lines("Roles", projection.profile.roles, projection)
            lines("Conversation starters", projection.profile.suggestedStarters, projection)
            if !review.proposal.explanation.isEmpty {
                DisclosureGroup(label("Why this configuration")) {
                    Text(verbatim: projection.text(review.proposal.explanation)).textSelection(.enabled)
                }
            }
        } header: { Text(label("Proposed agent")) }
    }

    private func availability(_ projection: HanlinAgentCreationReviewProjection) -> some View {
        Section {
            LabeledContent(label("Recorded report"),
                value: label(review.report.canSave ? "No blocking findings" : "Blocking findings"))
                .accessibilityIdentifier("hanlin-agent-creation-review-report-state")
            LabeledContent(label("Checked")) {
                Text(review.report.checkedAt, format: .dateTime.year().month().day().hour().minute())
            }
            if projection.findingGroups.isEmpty {
                Text(label("No findings were recorded.")).foregroundStyle(.secondary)
            }
            ForEach(projection.findingGroups) { group in
                DisclosureGroup(label(Self.stateTitle(group.state)) + " · " + group.findings.count.formatted()) {
                    ForEach(Array(group.findings.enumerated()), id: \.offset) { _, finding in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(verbatim: projection.text(finding.reference)).font(.headline)
                            row("Field", finding.field, projection)
                            row("Source", finding.source, projection)
                            Text(verbatim: projection.text(finding.explanation)).textSelection(.enabled)
                            if finding.blocksSave {
                                Label(label("Blocks saving"), systemImage: "exclamationmark.circle")
                                    .font(.caption)
                            }
                        }
                    }
                }
            }
        } header: { Text(label("Configuration and availability")) }
        footer: {
            Text(label("These are the original report's recorded findings. Catalogue declarations do not confirm runtime readiness or grant permission."))
        }
    }

    private func missingComponents(_ projection: HanlinAgentCreationReviewProjection) -> some View {
        Section {
            if projection.missingGroups.isEmpty {
                Text(label("No missing components proposed.")).foregroundStyle(.secondary)
            }
            ForEach(projection.missingGroups) { group in
                DisclosureGroup(label(Self.componentTitle(group.kind))) {
                    ForEach(Array(group.proposals.enumerated()), id: \.offset) { _, proposal in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(verbatim: projection.text(proposal.title)).font(.headline)
                            Text(verbatim: projection.text(proposal.explanation)).textSelection(.enabled)
                        }
                    }
                }
            }
        } header: { Text(label("Suggested missing components")) }
        footer: { Text(label("These are authoring suggestions. They have not been installed or made available by this proposal.")) }
    }

    private func modelAndRuntime(_ projection: HanlinAgentCreationReviewProjection) -> some View {
        Section {
            row("Provider", projection.profile.model.provider, projection)
            row("Model", projection.profile.model.modelID, projection)
            option("Reasoning effort", projection.profile.runtime.reasoningEffort, projection)
            option("Temperature", projection.profile.runtime.temperature.map { $0.formatted() }, projection)
            option("Maximum steps", projection.profile.runtime.maxSteps.map { $0.formatted() }, projection)
            option("Maximum concurrent children", projection.profile.runtime.maxConcurrentChildren.map { $0.formatted() }, projection)
            option("Timeout in seconds", projection.profile.runtime.timeoutSeconds.map { $0.formatted() }, projection)
            flag("Dynamic subagents requested", projection.profile.runtime.allowsDynamicChildren)
            if let fallback = projection.profile.runtime.fallbackModel {
                row("Fallback provider", fallback.provider, projection)
                row("Fallback model", fallback.modelID, projection)
            } else { row("Fallback model", label("Not set"), projection) }
            if let schema = projection.profile.runtime.responseSchema {
                jsonLink("Response schema", value: schema, projection: projection)
            } else { row("Response schema", label("Not set"), projection) }
        } header: { Text(label("Model and runtime")) }
    }

    private func tools(_ projection: HanlinAgentCreationReviewProjection) -> some View {
        Section {
            row("Default tool exposure", label(Self.exposureTitle(projection.profile.defaultToolExposure)), projection)
            if projection.profile.tools.isEmpty { Text(label("No tools selected.")).foregroundStyle(.secondary) }
            ForEach(Array(projection.profile.tools.enumerated()), id: \.offset) { _, tool in
                DisclosureGroup {
                    row("Capability ID", tool.attachment.reference.id, projection)
                    option("Action ID", tool.attachment.actionID, projection)
                    row("Exposure", label(Self.exposureTitle(tool.exposure)), projection)
                    jsonLink("Parameters", value: tool.attachment.configuration, projection: projection)
                    jsonLink("Tool selection details", value: tool, projection: projection)
                } label: { Text(verbatim: projection.text(tool.attachment.title)) }
            }
        } header: { Text(label("Tools, Skills and MiniApps")) }
    }

    private func permissions(_ projection: HanlinAgentCreationReviewProjection) -> some View {
        Section {
            flag("Direct Apple API access requested", projection.profile.freeAPIAccess)
            if let operations = projection.profile.appleOperationIDs {
                lines("Selected Apple operations", operations, projection)
            } else {
                Text(label("No operation restriction configured.")).foregroundStyle(.secondary)
            }
        } header: { Text(label("Apple access configuration")) }
        footer: { Text(label("The operating system and original host still decide availability and request any required user permission when an operation runs.")) }
    }

    private func knowledge(_ projection: HanlinAgentCreationReviewProjection) -> some View {
        Section {
            row("Memory scope", label(Self.memoryTitle(projection.profile.memoryScope)), projection)
            lines("Knowledge references", projection.profile.knowledgeReferences, projection)
        } header: { Text(label("Knowledge and memory")) }
    }

    private func presentation(_ projection: HanlinAgentCreationReviewProjection) -> some View {
        Section {
            option("Presentation profile", projection.profile.presentationProfileID, projection)
            option("Presentation version", projection.profile.presentationProfileVersion.map { $0.formatted() }, projection)
            row("Home page", label(Self.homeTitle(projection.profile.home.kind)), projection)
            option("Component library", projection.profile.home.catalogID, projection)
            option("Entrypoint", projection.profile.home.entrypointID, projection)
            jsonLink("Home content", value: projection.profile.home.content, projection: projection)
        } header: { Text(label("Presentation and home")) }
    }

    private func children(_ projection: HanlinAgentCreationReviewProjection) -> some View {
        Section {
            if projection.profile.children.isEmpty { Text(label("No children configured.")).foregroundStyle(.secondary) }
            ForEach(Array(projection.profile.children.enumerated()), id: \.offset) { _, child in
                DisclosureGroup {
                    row("Agent ID", child.agentID.uuidString, projection)
                    row("Revision", child.revision.map { $0.formatted() } ?? label("Not pinned"), projection)
                    row("Role", child.role, projection)
                    Text(verbatim: projection.text(child.instructions)).textSelection(.enabled)
                } label: { Text(verbatim: projection.text(child.role.isEmpty ? child.agentID.uuidString : child.role)) }
            }
        } header: { Text(label("Child agents")) }
    }

    private func teams(_ projection: HanlinAgentCreationReviewProjection) -> some View {
        Section {
            if projection.profile.teams.isEmpty { Text(label("No teams configured.")).foregroundStyle(.secondary) }
            ForEach(Array(projection.profile.teams.enumerated()), id: \.offset) { _, team in
                DisclosureGroup {
                    row("Goal", team.goal, projection)
                    row("Scheduling", label(Self.schedulingTitle(team.scheduling)), projection)
                    row("Members", team.members.count.formatted(), projection)
                    jsonLink("Team definition", value: team, projection: projection)
                } label: { Text(verbatim: projection.text(team.title)) }
            }
        } header: { Text(label("Teams")) }
    }

    private func workflows(_ projection: HanlinAgentCreationReviewProjection) -> some View {
        Section {
            if projection.profile.workflows.isEmpty { Text(label("No workflows configured.")).foregroundStyle(.secondary) }
            ForEach(Array(projection.profile.workflows.enumerated()), id: \.offset) { _, workflow in
                DisclosureGroup {
                    row("Revision", workflow.revision.formatted(), projection)
                    row("Exposure", label(Self.exposureTitle(workflow.toolExposure)), projection)
                    jsonLink("Workflow definition", value: workflow, projection: projection)
                } label: { Text(verbatim: projection.text(workflow.title)) }
            }
        } header: { Text(label("Workflows")) }
    }

    private func triggers(_ projection: HanlinAgentCreationReviewProjection) -> some View {
        Section {
            if projection.profile.triggers.isEmpty { Text(label("No triggers configured.")).foregroundStyle(.secondary) }
            ForEach(Array(projection.profile.triggers.enumerated()), id: \.offset) { index, trigger in
                NavigationLink(label("Trigger") + " " + (index + 1).formatted()) {
                    HanlinAgentCreationReviewJSONView(title: label("Trigger definition"), review: projection.review, value: trigger) {
                        try projection.json(trigger)
                    }
                }
            }
        } header: { Text(label("Automation triggers")) }
    }

    private func actions(_ projection: HanlinAgentCreationReviewProjection) -> some View {
        Section {
            if projection.profile.toolExports.isEmpty { Text(label("No reusable actions configured.")).foregroundStyle(.secondary) }
            ForEach(Array(projection.profile.toolExports.enumerated()), id: \.offset) { _, action in
                DisclosureGroup {
                    row("Action ID", action.id, projection)
                    row("Summary", action.summary, projection)
                    row("Exposure", label(Self.exposureTitle(action.exposure)), projection)
                    Text(verbatim: projection.text(action.instructions)).textSelection(.enabled)
                    jsonLink("Input schema", value: action.inputSchema, projection: projection)
                    if let schema = action.outputSchema {
                        jsonLink("Output schema", value: schema, projection: projection)
                    } else { row("Output schema", label("Not set"), projection) }
                } label: { Text(verbatim: projection.text(action.title)) }
            }
        } header: { Text(label("Reusable agent actions")) }
    }

    private func provenance(_ projection: HanlinAgentCreationReviewProjection) -> some View {
        Section {
            row("Agent ID", projection.profile.id.uuidString, projection)
            row("Revision", projection.profile.revision.formatted(), projection)
            row("Profile schema version", projection.profile.schemaVersion.formatted(), projection)
            DisclosureGroup(label("Generation details")) {
                row("Generation provider", review.source.model.provider, projection)
                row("Generation model", review.source.model.modelID, projection)
                row("Conversation ID", review.source.conversationID.uuidString, projection)
                row("Response ID", review.source.responseRowID.uuidString, projection)
                row("UI run ID", review.source.uiRunID.uuidString, projection)
                option("Canonical run ID", review.source.canonicalRunID?.uuidString, projection)
            }
        } header: { Text(label("Identity and provenance")) }
        footer: { Text(label("Recorded generation identities are shown exactly as supplied by the original engine. Missing identities are not inferred.")) }
    }

    private static func stateTitle(_ state: HanlinAgentAuthoringReport.Finding.State) -> String {
        switch state {
        case .declared: "Declared in catalogue"
        case .requiresRuntimeCheck: "Needs runtime check"
        case .unavailable: "Unavailable"
        case .invalid: "Invalid"
        case .unsupported: "Unsupported"
        }
    }

    private static func componentTitle(_ kind: HanlinAgentComponentProposal.Kind) -> String {
        switch kind {
        case .tool: "Tools"
        case .appleAPI: "Apple operations"
        case .skill: "Skills"
        case .mcp: "MCP connections"
        case .miniApp: "MiniApps"
        case .agent: "Agents"
        case .knowledge: "Knowledge"
        case .presentation: "Presentation"
        case .model: "Models"
        }
    }

    private static func exposureTitle(_ value: HanlinAgentToolExposure) -> String {
        switch value {
        case .direct: "Direct"
        case .deferred: "Discover when needed"
        case .disabled: "Disabled"
        }
    }

    private static func memoryTitle(_ value: HanlinAgentMemoryScope) -> String {
        switch value {
        case .conversation: "This conversation"
        case .agent: "This agent"
        case .shared: "Shared workspace"
        case .off: "Off"
        }
    }

    private static func schedulingTitle(_ value: HanlinAgentTeamDefinition.Scheduling) -> String {
        switch value {
        case .parallel: "Parallel"
        case .sequential: "Sequential"
        }
    }

    private static func homeTitle(_ value: HanlinAgentHomeConfiguration.Kind) -> String {
        switch value {
        case .standard: "Standard"
        case .starterPrompts: "Conversation starters"
        case .openUI: "Interactive page"
        case .miniApp: "MiniApp"
        }
    }
}

@MainActor
private struct HanlinAgentCreationReviewJSONView<Value: Hashable>: View {
    private struct Identity: Hashable {
        let proposal: HanlinAgentCreationProposal
        let report: HanlinAgentAuthoringReport
        let source: HanlinAgentAuthoringSource
        let value: Value
    }

    private struct Loaded {
        let identity: Identity
        let content: Result<String, Error>
    }

    let title: String
    let review: HanlinGeneratedAgentDraftReview
    let value: Value
    private let load: @MainActor () throws -> String
    @State private var loaded: Loaded?

    init(title: String, review: HanlinGeneratedAgentDraftReview, value: Value,
         load: @escaping @MainActor () throws -> String) {
        self.title = title
        self.review = review
        self.value = value
        self.load = load
    }

    private var identity: Identity {
        .init(proposal: review.proposal, report: review.report, source: review.source, value: value)
    }

    var body: some View {
        Form {
            if let loaded, loaded.identity == identity {
                switch loaded.content {
                case .success(let value):
                    Text(verbatim: value)
                        .font(.body.monospaced())
                        .textSelection(.enabled)
                        .environment(\.layoutDirection, .leftToRight)
                case .failure:
                    Text(HanlinAgentCreationReviewText.string("These details could not be displayed. The original proposal has not changed."))
                }
            } else {
                ProgressView(HanlinAgentCreationReviewText.string("Preparing details"))
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        // Creating a NavigationLink destination does not serialize its payload.
        // The original review and value key the task; a replaced review cannot
        // show a cached string or accept a result from the previous task.
        .task(id: identity) {
            let requested = identity
            await Task.yield()
            guard !Task.isCancelled else { return }
            let content = Result { try load() }
            guard !Task.isCancelled else { return }
            loaded = .init(identity: requested, content: content)
        }
    }
}

enum HanlinAgentCreationReviewText {
    static func string(_ key: String) -> String {
        String(localized: String.LocalizationValue(key), table: "AgentCreationReview",
               bundle: HanlinLocalization.bundle)
    }
}
