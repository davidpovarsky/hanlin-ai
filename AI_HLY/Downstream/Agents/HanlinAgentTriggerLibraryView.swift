import SwiftUI
import UniformTypeIdentifiers
import HanlinHostContracts
import HanlinPlatformContracts

/// Uses the same profile binding as the agent editor. Applying a draft does not
/// silently persist, enable, enqueue or execute a trigger.
@MainActor
struct HanlinAgentTriggerLibraryView: View {
    @Binding var profile: HanlinAgentProfile
    let agents: [AllModels]
    @State private var editing: Edit?
    @State private var importing = false
    @State private var exporting = false
    @State private var document: HanlinTriggerDocument?
    @State private var exportName = "trigger.json"
    @State private var error: String?

    private struct Edit: Identifiable {
        let id = UUID()
        let draft: HanlinAgentTriggerDefinition
        let original: HanlinAgentTriggerDefinition?
    }
    private func text(_ key: String) -> String { HanlinTriggerText.value(key) }

    var body: some View {
        List {
            if agents.contains(where: { $0.id == profile.id && $0.modelContext != nil }) {
                Section {
                    NavigationLink {
                        HanlinAgentTriggerDeliveriesView(profileID: profile.id)
                    } label: {
                        Label(HanlinTriggerDeliveryText.value("trigger.delivery.title"), systemImage: "clock.arrow.circlepath")
                    }
                }
            }
            Section {
                if profile.triggers.isEmpty {
                    ContentUnavailableView(text("trigger.empty"), systemImage: "bolt.badge.clock",
                        description: Text(text("trigger.emptyDetail")))
                }
                ForEach(profile.triggers) { trigger in
                    Button { editing = .init(draft: trigger, original: trigger) } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            Label(trigger.title, systemImage: trigger.enabled ? "bolt.circle" : "pause.circle")
                                .font(.headline).foregroundStyle(.primary)
                            Text(HanlinTriggerText.event(trigger.eventKind))
                            HStack {
                                Text(text(trigger.enabled ? "trigger.enabled" : "trigger.disabled"))
                                Text("·")
                                Text(text("trigger.mode." + trigger.mode.rawValue))
                                Text("·")
                                Text(text("trigger.revision") + " " + trigger.revision.formatted())
                            }.font(.caption)
                        }.foregroundStyle(.secondary)
                    }
                    .accessibilityIdentifier("hanlin-trigger-edit-" + trigger.id.uuidString)
                    .contextMenu {
                        Button {
                            var copy = trigger.duplicated()
                            copy.title += " · " + text("trigger.copy")
                            editing = .init(draft: copy, original: nil)
                        } label: { Label(text("trigger.duplicate"), systemImage: "plus.square.on.square") }
                        Button { export(trigger) } label: { Label(text("trigger.export"), systemImage: "square.and.arrow.up") }
                        Button(role: .destructive) { remove(trigger.id) } label: {
                            Label(text("trigger.delete"), systemImage: "trash")
                        }
                    }
                    .swipeActions {
                        Button(text("trigger.delete"), role: .destructive) { remove(trigger.id) }
                    }
                }
                .onMove { profile.triggers.move(fromOffsets: $0, toOffset: $1) }
            } footer: { Text(text("trigger.draftFooter")) }
            Section {
                Button {
                    editing = .init(draft: HanlinTriggerEditing.blank(workflows: profile.workflows), original: nil)
                } label: { Label(text("trigger.create"), systemImage: "plus.circle") }
                .accessibilityIdentifier("hanlin-trigger-create")
                Button { importing = true } label: { Label(text("trigger.import"), systemImage: "square.and.arrow.down") }
            }
        }
        .navigationTitle(text("trigger.title"))
        .toolbar { EditButton() }
        .sheet(item: $editing) { selection in
            NavigationStack {
                HanlinAgentTriggerDefinitionEditor(initial: selection.draft, original: selection.original,
                    profile: $profile, agents: agents) { candidate in
                        profile.triggers = try HanlinTriggerEditing.upserting(candidate,
                            replacing: selection.original, in: profile.triggers)
                        editing = nil
                    }
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json], allowsMultipleSelection: false) { result in
            do {
                guard let url = try result.get().first else { return }
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                // Import always creates a fresh disabled identity.
                let imported = try HanlinTriggerEditing.imported(from: Data(contentsOf: url)).duplicated()
                editing = .init(draft: imported, original: nil)
            } catch { self.error = error.localizedDescription }
        }
        .fileExporter(isPresented: $exporting, document: document, contentType: .json,
                      defaultFilename: exportName) { result in
            if case .failure(let failure) = result { error = failure.localizedDescription }
        }
        .alert(text("trigger.updateError"), isPresented: Binding(
            get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button(text("trigger.ok"), role: .cancel) {}
            } message: { Text(error ?? "") }
    }

    private func remove(_ id: UUID) { profile.triggers.removeAll { $0.id == id } }
    private func export(_ trigger: HanlinAgentTriggerDefinition) {
        do {
            document = try HanlinTriggerDocument(trigger)
            exportName = "trigger-" + trigger.id.uuidString + ".json"
            exporting = true
        } catch { self.error = error.localizedDescription }
    }
}

@MainActor
private struct HanlinAgentTriggerDefinitionEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var draft: HanlinAgentTriggerDefinition
    @State private var invalidFields: Set<String> = []
    @State private var generation = UUID()
    @State private var expressionGeneration = UUID()
    @State private var error: String?
    let original: HanlinAgentTriggerDefinition?
    @Binding private var profile: HanlinAgentProfile
    let agents: [AllModels]
    let save: (HanlinAgentTriggerDefinition) throws -> Void

    init(initial: HanlinAgentTriggerDefinition, original: HanlinAgentTriggerDefinition?,
         profile: Binding<HanlinAgentProfile>, agents: [AllModels],
         save: @escaping (HanlinAgentTriggerDefinition) throws -> Void) {
        _draft = State(initialValue: initial); self.original = original
        _profile = profile; self.agents = agents; self.save = save
    }
    private func text(_ key: String) -> String { HanlinTriggerText.value(key) }
    private func validity(_ key: String, _ valid: Bool) {
        if valid { invalidFields.remove(key) } else { invalidFields.insert(key) }
    }
    private var targetVersions: [HanlinAgentProfile] {
        if draft.agentID == nil || draft.agentID == profile.id {
            let history = agents.first { $0.id == profile.id }?.agentProfileHistory ?? []
            return [profile] + history.filter { $0.revision != profile.revision }
        }
        guard let model = agents.first(where: { $0.id == draft.agentID }),
              let current = try? model.agentProfileSnapshot() else { return [] }
        return [current] + model.agentProfileHistory.filter { $0.revision != current.revision }
    }
    private var targetProfile: HanlinAgentProfile? {
        guard let revision = draft.agentRevision else { return targetVersions.first }
        return targetVersions.first { $0.revision == revision }
    }

    private var expressionContext: HanlinTriggerExpressionEditing.Context {
        .init(owner: profile, targetProfile: targetProfile, definition: draft)
    }

    var body: some View {
        Form {
            Section {
                TextField(text("trigger.name"), text: $draft.title)
                Toggle(text("trigger.enabled"), isOn: $draft.enabled)
                Picker(text("trigger.mode"), selection: $draft.mode) {
                    ForEach(HanlinAgentTriggerDefinition.Mode.allCases, id: \.self) {
                        Text(text("trigger.mode." + $0.rawValue)).tag($0)
                    }
                }
            } footer: { Text(text("trigger.enableFooter")) }
            sourceSection.id("source-" + generation.uuidString)
            targetSection.id("target-" + generation.uuidString)
            mappingSection.id("mapping-" + generation.uuidString)
            deliverySection.id("delivery-" + generation.uuidString)
            if draft.eventKind == .scheduled {
                HanlinTriggerScheduleSection(schedule: Binding(
                    get: { draft.schedule ?? .init(kind: .once, startAt: .now) },
                    set: { draft.schedule = $0 }), validity: validity)
            }
            Section {
                NavigationLink(text("trigger.preview")) { HanlinTriggerPreviewView(definition: draft) }
                NavigationLink(text("trigger.completeJSON")) {
                    Form {
                        HanlinWorkflowCodableField(text("trigger.definition"), key: "trigger-definition",
                            value: Binding(get: { draft }, set: { value in
                                draft = value; generation = UUID()
                                invalidFields = invalidFields.filter { $0.hasPrefix("trigger-definition") }
                            }), validity: validity)
                            .id("definition-expressions-" + expressionGeneration.uuidString)
                    }
                    .navigationTitle(text("trigger.definition"))
                    .navigationBarTitleDisplayMode(.inline)
                }
                LabeledContent(text("trigger.id"), value: draft.id.uuidString)
                    .font(.caption).textSelection(.enabled)
                LabeledContent(text("trigger.revision"), value: (original?.revision ?? 1).formatted())
            } footer: { Text(text("trigger.revisionFooter")) }
            if !invalidFields.isEmpty {
                Section {
                    Label(text("trigger.invalidFields"), systemImage: "exclamationmark.circle")
                        .foregroundStyle(.red)
                }
            }
        }
        .navigationTitle(text("trigger.edit"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button(text("trigger.cancel")) { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button(text("trigger.apply")) {
                    do { try save(draft) } catch { self.error = error.localizedDescription }
                }.disabled(!invalidFields.isEmpty)
                    .accessibilityIdentifier("hanlin-trigger-apply")
            }
        }
        .alert(text("trigger.updateError"), isPresented: Binding(
            get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button(text("trigger.ok"), role: .cancel) {}
            } message: { Text(error ?? "") }
    }

    private var sourceSection: some View {
        Section {
            Picker(text("trigger.event"), selection: Binding(get: { draft.eventKind }, set: { kind in
                draft.eventKind = kind
                if kind == .scheduled, draft.schedule == nil { draft.schedule = .init(kind: .once, startAt: .now) }
                if kind != .scheduled { invalidFields = invalidFields.filter { !$0.hasPrefix("trigger-schedule-") } }
            })) {
                ForEach(HanlinAgentTriggerEvent.Kind.allCases, id: \.self) {
                    Text(HanlinTriggerText.event($0)).tag($0)
                }
            }
            TextField(text("trigger.sourceID"), text: Binding(
                get: { draft.sourceID ?? "" }, set: { draft.sourceID = $0.isEmpty ? nil : $0 }))
                .autocorrectionDisabled().textInputAutocapitalization(.never)
            Toggle(text("trigger.useFilter"), isOn: Binding(get: { draft.filter != nil },
                set: { enabled in
                    draft.filter = enabled ? .exists("/event/payload") : nil
                    if !enabled { invalidFields = invalidFields.filter { !$0.hasPrefix("trigger-filter") } }
                }))
            if let filter = draft.filter {
                HanlinWorkflowCodableField(text("trigger.filter"), key: "trigger-filter",
                    value: Binding(get: { draft.filter ?? filter }, set: { draft.filter = $0 }),
                    validity: validity)
                    .id("filter-expressions-" + expressionGeneration.uuidString)
            }
        } header: { Text(text("trigger.source")) }
        footer: { Text(text("trigger.sourceFooter")) }
    }

    private var targetSection: some View {
        Section {
            Picker(text("trigger.target"), selection: Binding(get: { draft.target }, set: { target in
                draft.target = target
                if target != .agent { invalidFields = invalidFields.filter { !$0.hasPrefix("trigger-task") } }
            })) {
                ForEach(HanlinAgentTriggerDefinition.Target.allCases, id: \.self) {
                    Text(text("trigger.target." + $0.rawValue)).tag($0)
                }
            }
            Picker(text("trigger.agent"), selection: Binding(get: { draft.agentID }, set: { id in
                draft.agentID = id; draft.agentRevision = nil; draft.workflowID = nil; draft.workflowRevision = nil
            })) {
                Text(text("trigger.thisAgent")).tag(Optional<UUID>.none)
                ForEach(agents.filter { $0.identity == "agent" && $0.id != profile.id }) {
                    Text($0.presentationName).tag(Optional($0.id))
                }
                if let id = draft.agentID, id == profile.id || !agents.contains(where: { $0.id == id }) {
                    Text(id == profile.id ? profile.name : text("trigger.unavailable") + " · " + id.uuidString)
                        .tag(Optional(id))
                }
            }
            Picker(text("trigger.agentRevision"), selection: $draft.agentRevision) {
                Text(text("trigger.latestRevision")).tag(Optional<Int>.none)
                ForEach(targetVersions, id: \.revision) {
                    Text($0.revision.formatted()).tag(Optional($0.revision))
                }
                if let revision = draft.agentRevision, !targetVersions.contains(where: { $0.revision == revision }) {
                    Text(text("trigger.unavailable") + " · " + revision.formatted()).tag(Optional(revision))
                }
            }
            if draft.target == .workflow {
                Picker(text("trigger.workflow"), selection: Binding(get: { draft.workflowID }, set: { id in
                    draft.workflowID = id; draft.workflowRevision = nil
                })) {
                    Text(text("trigger.chooseWorkflow")).tag(Optional<UUID>.none)
                    ForEach(targetProfile?.workflows ?? []) { Text($0.title).tag(Optional($0.id)) }
                    if let id = draft.workflowID, targetProfile?.workflows.contains(where: { $0.id == id }) != true {
                        Text(text("trigger.unavailable") + " · " + id.uuidString).tag(Optional(id))
                    }
                }
                Toggle(text("trigger.pinWorkflow"), isOn: Binding(get: { draft.workflowRevision != nil },
                    set: { pin in
                        draft.workflowRevision = pin ? targetProfile?.workflows.first { $0.id == draft.workflowID }?.revision : nil
                    }))
                .disabled(draft.workflowID == nil)
                if let revision = draft.workflowRevision {
                    LabeledContent(text("trigger.workflowRevision"), value: revision.formatted())
                }
            }
            HanlinTriggerConversationField(value: $draft.conversationID, validity: validity)
        } header: { Text(text("trigger.destination")) }
        footer: { Text(text("trigger.targetFooter")) }
    }

    private var mappingSection: some View {
        Section {
            NavigationLink {
                HanlinTriggerExpressionEditor(context: expressionContext) { candidate in
                    let updated = try HanlinTriggerExpressionEditing.committing(candidate,
                        current: expressionContext, invalidFields: invalidFields)
                    draft = updated
                    guard try HanlinTriggerExpressionEditing.equal(draft, updated) else {
                        throw HanlinTriggerExpressionEditing.EditError.changedContext
                    }
                    // All affected raw drafts were valid at commit. Refresh only
                    // these expression/definition fields; retain unrelated input.
                    expressionGeneration = UUID()
                }
            } label: {
                Label(HanlinTriggerExpressionText.string("Edit trigger expressions"),
                      systemImage: "slider.horizontal.3")
            }
            .disabled(HanlinTriggerExpressionEditing.hasInvalidExpressionDraft(invalidFields))
            .accessibilityIdentifier("hanlin-trigger-edit-expressions")
            if HanlinTriggerExpressionEditing.hasInvalidExpressionDraft(invalidFields) {
                Text(HanlinTriggerExpressionText.string(
                    "Correct the expression or complete trigger JSON draft before opening the visual editor."))
                    .font(.caption).foregroundStyle(.secondary)
            }
            HanlinWorkflowCodableField(text("trigger.inputs"), key: "trigger-inputs",
                value: $draft.inputs, validity: validity)
                .id("inputs-expressions-" + expressionGeneration.uuidString)
            if draft.target == .agent {
                HanlinWorkflowCodableField(text("trigger.task"), key: "trigger-task",
                    value: $draft.task, validity: validity)
                    .id("task-expressions-" + expressionGeneration.uuidString)
            }
            NavigationLink(HanlinAgentEditorText.string("Expressions and conditions")) { HanlinWorkflowExpressionHelpView() }
            Text("/event/payload\n/event/kind\n/event/sourceID\n/event/correlationID\n/event/occurredAt")
                .font(.system(.caption, design: .monospaced))
                .textSelection(.enabled).environment(\.layoutDirection, .leftToRight)
        } header: { Text(text("trigger.mapping")) }
        footer: { Text(text("trigger.mappingFooter")) }
    }

    private var deliverySection: some View {
        Section {
            Picker(text("trigger.executionPolicy"), selection: $draft.executionPolicy) {
                ForEach(HanlinAgentTriggerDefinition.ExecutionPolicy.allCases, id: \.self) {
                    Text(text("trigger.policy." + $0.rawValue)).tag($0)
                }
            }
            Picker(text("trigger.coalescing"), selection: $draft.coalescing) {
                ForEach(HanlinAgentTriggerDefinition.Coalescing.allCases, id: \.self) {
                    Text(text("trigger.coalescing." + $0.rawValue)).tag($0)
                }
            }
            HanlinAgentOptionalNumberField(text("trigger.delaySeconds"), key: "trigger-delay",
                value: Binding(get: { draft.delaySeconds }, set: { draft.delaySeconds = $0 ?? 0 }),
                positive: false, placeholder: "0", validity: validity)
            HanlinAgentOptionalNumberField(text("trigger.maximumConcurrentRuns"), key: "trigger-concurrency",
                value: Binding(get: { draft.maximumConcurrentRuns.map(Double.init) },
                    set: { draft.maximumConcurrentRuns = $0.flatMap { Int(exactly: $0) } }),
                integer: true, validity: validity)
            Toggle(text("trigger.retry"), isOn: Binding(get: { draft.readOnlyRetry != nil },
                set: { enabled in
                    draft.readOnlyRetry = enabled ? .init(maximumAttempts: 2) : nil
                    if !enabled { invalidFields = invalidFields.filter { !$0.hasPrefix("trigger-retry-") } }
                }))
            if let retry = draft.readOnlyRetry {
                HanlinAgentOptionalNumberField(text("trigger.maximumAttempts"), key: "trigger-retry-attempts",
                    value: Binding(get: { Double(draft.readOnlyRetry?.maximumAttempts ?? retry.maximumAttempts) },
                        set: { draft.readOnlyRetry?.maximumAttempts = $0.flatMap { Int(exactly: $0) } ?? 0 }),
                    integer: true, validity: validity)
                HanlinAgentOptionalNumberField(text("trigger.retryDelay"), key: "trigger-retry-delay",
                    value: Binding(get: { draft.readOnlyRetry?.delaySeconds ?? retry.delaySeconds },
                        set: { draft.readOnlyRetry?.delaySeconds = $0 ?? 0 }),
                    positive: false, placeholder: "0", validity: validity)
            }
        } header: { Text(text("trigger.delivery")) }
        footer: { Text(text("trigger.deliveryFooter")) }
    }
}

/// Invalid UUID input remains visible and cannot silently select a different
/// conversation. Empty means the host creates a new original conversation.
private struct HanlinTriggerConversationField: View {
    @Binding var value: UUID?
    let validity: (String, Bool) -> Void
    @State private var raw: String
    @State private var invalid = false
    init(value: Binding<UUID?>, validity: @escaping (String, Bool) -> Void) {
        _value = value; self.validity = validity
        _raw = State(initialValue: value.wrappedValue?.uuidString ?? "")
    }
    var body: some View {
        VStack(alignment: .leading) {
            TextField(HanlinTriggerText.value("trigger.conversationID"), text: Binding(get: { raw }, set: { text in
                raw = text
                let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                if trimmed.isEmpty {
                    value = nil; invalid = false
                } else if let id = UUID(uuidString: trimmed) {
                    value = id; invalid = false
                } else { invalid = true }
                validity("trigger-conversation", !invalid)
            }))
            .autocorrectionDisabled().textInputAutocapitalization(.never)
            if invalid {
                Text(HanlinTriggerText.value("trigger.invalidUUID")).font(.caption).foregroundStyle(.red)
            }
        }
        .onChange(of: value) { _, value in
            if !invalid, UUID(uuidString: raw) != value { raw = value?.uuidString ?? "" }
        }
    }
}

private struct HanlinTriggerPreviewView: View {
    let definition: HanlinAgentTriggerDefinition
    @State private var event: HanlinAgentTriggerEvent
    @State private var result: HanlinTriggerEditing.Preview?
    @State private var invalidFields: Set<String> = []
    @State private var error: String?
    init(definition: HanlinAgentTriggerDefinition) {
        self.definition = definition
        _event = State(initialValue: .init(id: UUID().uuidString, kind: definition.eventKind,
            sourceID: definition.sourceID ?? "preview", payload: .object([:]), isTest: true))
    }
    private func text(_ key: String) -> String { HanlinTriggerText.value(key) }
    var body: some View {
        Form {
            Section { Text(text("trigger.previewFooter")) }
            Section {
                HanlinWorkflowCodableField(text("trigger.previewEvent"), key: "trigger-preview-event",
                    value: $event) { key, valid in
                        if valid { invalidFields.remove(key) } else { invalidFields.insert(key) }
                        result = nil
                        error = nil
                    }
                Button(text("trigger.evaluate")) {
                    do { result = try HanlinTriggerEditing.preview(definition, event: event); error = nil }
                    catch { result = nil; self.error = error.localizedDescription }
                }.disabled(!invalidFields.isEmpty)
            }
            if let result {
                Section(text("trigger.previewResult")) {
                    Label(text(result.matches ? "trigger.match" : "trigger.noMatch"),
                          systemImage: result.matches ? "checkmark.circle" : "minus.circle")
                    if let inputs = result.inputs {
                        Text((try? HanlinWorkflowJSON.display(inputs)) ?? "")
                            .font(.system(.caption, design: .monospaced)).textSelection(.enabled)
                            .environment(\.layoutDirection, .leftToRight)
                    }
                    if let task = result.task { Text(task).textSelection(.enabled) }
                }
            }
            if let error { Section { Text(error).foregroundStyle(.red).textSelection(.enabled) } }
        }
        .navigationTitle(text("trigger.preview"))
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: event) { _, _ in result = nil; error = nil }
    }
}
