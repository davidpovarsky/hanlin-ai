import SwiftUI
import UniformTypeIdentifiers
import HanlinHostContracts
import HanlinPlatformContracts

/// A gallery over the original agent's draft. Saving the agent remains the
/// single durable transaction for definitions, revisions, imports and deletion.
@MainActor
struct HanlinAgentWorkflowLibraryView: View {
    @Binding var workflows: [HanlinAgentWorkflowDefinition]
    let capabilities: [HanlinComposerCapabilityDescriptor]
    let agents: [AllModels]
    @State private var editing: Edit?
    @State private var searchText = ""
    @State private var importing = false
    @State private var exporting = false
    @State private var document: HanlinWorkflowDocument?
    @State private var exportName = "workflow.json"
    @State private var error: String?

    private struct Edit: Identifiable {
        let id = UUID()
        let draft: HanlinAgentWorkflowDefinition
        let original: HanlinAgentWorkflowDefinition?
    }
    private func text(_ key: String) -> String { HanlinAgentEditorText.string(key) }
    private var query: String { searchText.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var visibleWorkflows: [HanlinAgentWorkflowDefinition] {
        guard !query.isEmpty else { return workflows }
        return workflows.filter {
            $0.title.localizedStandardContains(query) || $0.summary.localizedStandardContains(query)
                || $0.id.uuidString.localizedStandardContains(query)
        }
    }

    var body: some View {
        List {
            Section {
                if workflows.isEmpty {
                    ContentUnavailableView(text("No workflows yet"),
                        systemImage: "point.3.connected.trianglepath.dotted",
                        description: Text(text("Create reusable steps for this agent.")))
                } else if visibleWorkflows.isEmpty {
                    ContentUnavailableView(text("No matching workflows"), systemImage: "magnifyingglass",
                        description: Text(text("Search by title, summary or workflow ID.")))
                }
                ForEach(visibleWorkflows) { workflow in
                    Button {
                        editing = .init(draft: workflow, original: workflow)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(workflow.title).font(.headline).foregroundStyle(.primary)
                            if !workflow.summary.isEmpty {
                                Text(workflow.summary).font(.subheadline).foregroundStyle(.secondary)
                            }
                            HStack {
                                Text(text("Revision") + " " + workflow.revision.formatted())
                                Text("·")
                                Text(HanlinAgentEditorText.exposure(workflow.toolExposure))
                            }.font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityIdentifier("hanlin-workflow-edit-" + workflow.id.uuidString)
                    .contextMenu {
                        Button { duplicate(workflow) } label: { Label(text("Duplicate workflow"), systemImage: "plus.square.on.square") }
                        Button { export(workflow) } label: { Label(text("Export workflow"), systemImage: "square.and.arrow.up") }
                        Button(role: .destructive) { remove([workflow.id]) } label: { Label(text("Delete workflow"), systemImage: "trash") }
                    }
                    .swipeActions {
                        Button(text("Delete workflow"), role: .destructive) { remove([workflow.id]) }
                    }
                    .moveDisabled(!query.isEmpty)
                }
                .onMove { source, destination in
                    guard query.isEmpty else { return }
                    workflows.move(fromOffsets: source, toOffset: destination)
                }
            } footer: {
                Text(text("Workflow changes are saved with the agent. Existing runs keep their original workflow revision."))
            }
            Section {
                newWorkflowMenu
                Button { importing = true } label: { Label(text("Import workflow"), systemImage: "square.and.arrow.down") }
                NavigationLink(text("Expressions and conditions")) { HanlinWorkflowExpressionHelpView() }
            }
        }
        .navigationTitle(text("Workflows"))
        .searchable(text: $searchText, prompt: text("Search workflows"))
        .toolbar { EditButton().disabled(!query.isEmpty) }
        .sheet(item: $editing) { selection in
            NavigationStack {
                HanlinWorkflowDefinitionEditor(initial: selection.draft, original: selection.original,
                    library: workflows, capabilities: capabilities, agents: agents) { candidate in
                        workflows = try HanlinWorkflowEditing.upserting(candidate, replacing: selection.original, in: workflows)
                        editing = nil
                    }
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json], allowsMultipleSelection: false) { result in
            do {
                guard let url = try result.get().first else { return }
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                // Imported definitions are new identities. Editing/replacing an
                // existing definition is explicit in its own source editor.
                let imported = try HanlinWorkflowJSON.definition(from: Data(contentsOf: url)).duplicated()
                editing = .init(draft: imported, original: nil)
            } catch { self.error = error.localizedDescription }
        }
        .fileExporter(isPresented: $exporting, document: document, contentType: .json,
                      defaultFilename: exportName) { result in
            if case .failure(let failure) = result { error = failure.localizedDescription }
        }
        .alert(text("Could not update workflow"), isPresented: Binding(
            get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button(text("OK"), role: .cancel) {}
            } message: { Text(error ?? "") }
    }

    private var newWorkflowMenu: some View {
        Menu {
            Button(text("Blank workflow")) { editing = .init(draft: HanlinWorkflowEditing.blank(), original: nil) }
            Button(text("Conditional greeting")) { editing = .init(draft: HanlinWorkflowEditing.conditionExample(), original: nil) }
            Button(text("Process a list")) { editing = .init(draft: HanlinWorkflowEditing.loopExample(), original: nil) }
        } label: { Label(text("Create workflow"), systemImage: "plus.circle") }
        .accessibilityIdentifier("hanlin-workflow-create")
    }

    private func duplicate(_ workflow: HanlinAgentWorkflowDefinition) {
        editing = .init(draft: workflow.duplicated(title: workflow.title + " · " + text("Copy")), original: nil)
    }
    private func export(_ workflow: HanlinAgentWorkflowDefinition) {
        do {
            document = try HanlinWorkflowDocument(workflow)
            exportName = "workflow-" + workflow.id.uuidString + ".json"
            exporting = true
        } catch { self.error = error.localizedDescription }
    }
    private func remove(_ ids: Set<UUID>) {
        do { workflows = try HanlinWorkflowEditing.removing(ids, from: workflows) }
        catch { self.error = error.localizedDescription }
    }
}

@MainActor
struct HanlinWorkflowDefinitionEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var draft: HanlinAgentWorkflowDefinition
    @State private var invalidFields: Set<String> = []
    @State private var fieldGeneration = UUID()
    @State private var interfaceGeneration = UUID()
    @State private var error: String?
    let original: HanlinAgentWorkflowDefinition?
    let library: [HanlinAgentWorkflowDefinition]
    let capabilities: [HanlinComposerCapabilityDescriptor]
    let agents: [AllModels]
    let reviewSummary: String?
    let saveTitle: String?
    let saveFooter: String?
    let save: (HanlinAgentWorkflowDefinition) throws -> Void

    init(initial: HanlinAgentWorkflowDefinition, original: HanlinAgentWorkflowDefinition?,
         library: [HanlinAgentWorkflowDefinition], capabilities: [HanlinComposerCapabilityDescriptor],
         agents: [AllModels], reviewSummary: String? = nil, saveTitle: String? = nil, saveFooter: String? = nil,
         save: @escaping (HanlinAgentWorkflowDefinition) throws -> Void) {
        _draft = State(initialValue: initial); self.original = original
        self.library = library; self.capabilities = capabilities; self.agents = agents
        self.reviewSummary = reviewSummary; self.saveTitle = saveTitle; self.saveFooter = saveFooter; self.save = save
    }
    private func text(_ key: String) -> String { HanlinAgentEditorText.string(key) }
    private func validity(_ key: String, _ valid: Bool) {
        if valid, key.hasSuffix("/") {
            invalidFields = invalidFields.filter { !$0.hasPrefix(key) }
        } else if valid { invalidFields.remove(key) } else { invalidFields.insert(key) }
    }

    private var canEditInterface: Bool {
        !invalidFields.contains { key in
            ["workflow-input-schema", "workflow-default-inputs", "workflow-outputs", "workflow-definition"]
                .contains { key == $0 || key.hasPrefix($0 + "-") }
        }
    }

    var body: some View {
        Form {
            if let reviewSummary {
                Section { Text(reviewSummary).textSelection(.enabled) }
                    .accessibilityIdentifier("hanlin-workflow-copy-source")
            }
            Section {
                TextField(text("Title"), text: $draft.title)
                TextField(text("Summary"), text: $draft.summary, axis: .vertical)
                Picker(text("Exposure"), selection: $draft.toolExposure) {
                    ForEach(HanlinAgentToolExposure.allCases, id: \.self) {
                        Text(HanlinAgentEditorText.exposure($0)).tag($0)
                    }
                }
                HanlinAgentOptionalNumberField(text("Concurrent workflow steps"), key: "workflow-parallelism",
                    value: Binding(get: { draft.maximumParallelSteps.map(Double.init) },
                        set: { draft.maximumParallelSteps = $0.flatMap { Int(exactly: $0) } }),
                    integer: true, validity: validity)
            } footer: {
                Text(text("Leave parallelism empty to use supported capacity. Dependencies decide which steps can run together."))
            }
            Section(text("Workflow steps")) {
                NavigationLink {
                    HanlinWorkflowStepsEditor(steps: $draft.steps, title: text("Workflow steps"),
                        workflowID: draft.id, liveWorkflowID: { draft.id }, library: library, capabilities: capabilities, agents: agents,
                        validity: validity, path: "steps")
                        .id(fieldGeneration)
                } label: {
                    LabeledContent(text("Edit steps"), value: draft.steps.count.formatted())
                }
                NavigationLink(text("Expressions and conditions")) { HanlinWorkflowExpressionHelpView() }
            }
            Section(text("Inputs and outputs")) {
                NavigationLink(HanlinWorkflowInterfaceText.string("Edit inputs and outputs visually")) {
                    HanlinWorkflowInterfaceEditor(initial: .init(draft),
                        references: HanlinWorkflowInterfaceEditing.outputReferences(steps: draft.steps)) { candidate, baseline in
                            guard canEditInterface else { throw HanlinWorkflowInterfaceEditing.EditError.changedValue }
                            let updated = try HanlinWorkflowInterfaceEditing.committing(
                                candidate, expected: baseline, current: .init(draft))
                            draft.inputSchema = updated.inputSchema
                            draft.defaultInputs = updated.defaultInputs
                            draft.outputs = updated.outputs
                            // Recreate only these three valid JSON fields.
                            // Unfinished step/definition text keeps its identity.
                            interfaceGeneration = UUID()
                        }
                }
                .disabled(!canEditInterface)
                .accessibilityIdentifier("hanlin-workflow-interface-open")
                if !canEditInterface {
                    Text(HanlinWorkflowInterfaceText.string("Correct the interface or complete workflow JSON before visual editing."))
                        .font(.caption).foregroundStyle(.secondary)
                }
                DisclosureGroup(HanlinWorkflowInterfaceText.string("Advanced JSON")) {
                    HanlinWorkflowCodableField(text("Input schema"), key: "workflow-input-schema",
                        value: $draft.inputSchema, validity: validity)
                        .id("schema-" + fieldGeneration.uuidString + interfaceGeneration.uuidString)
                    HanlinWorkflowCodableField(text("Default inputs"), key: "workflow-default-inputs",
                        value: $draft.defaultInputs, validity: validity)
                        .id("defaults-" + fieldGeneration.uuidString + interfaceGeneration.uuidString)
                    HanlinWorkflowCodableField(text("Output expressions"), key: "workflow-outputs",
                        value: $draft.outputs, validity: validity)
                        .id("outputs-" + fieldGeneration.uuidString + interfaceGeneration.uuidString)
                }
            }
            Section {
                NavigationLink(text("Edit complete workflow JSON")) {
                    Form {
                        HanlinWorkflowCodableField(text("Workflow definition"), key: "workflow-definition",
                            value: Binding(get: { draft }, set: { updated in
                                draft = updated
                                fieldGeneration = UUID()
                                invalidFields = invalidFields.filter { $0.hasPrefix("workflow-definition") }
                            }), validity: validity)
                    }
                    .navigationTitle(text("Workflow definition"))
                    .navigationBarTitleDisplayMode(.inline)
                }
                LabeledContent(text("Workflow ID"), value: draft.id.uuidString)
                    .font(.caption).textSelection(.enabled)
                LabeledContent(text("Revision"), value: (original?.revision ?? 1).formatted())
            } footer: {
                Text(saveFooter ?? text("A changed saved definition advances its revision when applied. The agent must then be saved to keep the changes."))
            }
            if !invalidFields.isEmpty {
                Section {
                    Label(text("Complete the invalid fields before saving."), systemImage: "exclamationmark.circle")
                        .foregroundStyle(.red)
                }
            }
        }
        .navigationTitle(text("Edit workflow"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button(text("Cancel")) { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button(saveTitle ?? text("Apply")) {
                    do { try save(draft) }
                    catch { self.error = error.localizedDescription }
                }
                .disabled(!invalidFields.isEmpty)
                .accessibilityIdentifier("hanlin-workflow-apply")
            }
        }
        .alert(text("Could not update workflow"), isPresented: Binding(
            get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button(text("OK"), role: .cancel) {}
            } message: { Text(error ?? "") }
    }
}

struct HanlinWorkflowExpressionHelpView: View {
    private func text(_ key: String) -> String { HanlinAgentEditorText.string(key) }
    private var examples: [(String, String)] {
        [
            (text("Literal value"), (try? HanlinWorkflowJSON.display(HanlinWorkflowValue.literal(.string("Hello")))) ?? ""),
            (text("Input reference"), (try? HanlinWorkflowJSON.display(HanlinWorkflowValue.reference("/inputs/name"))) ?? ""),
            (text("Variable reference"), (try? HanlinWorkflowJSON.display(HanlinWorkflowValue.reference("/variables/item"))) ?? ""),
            (text("Step result reference"), (try? HanlinWorkflowJSON.display(HanlinWorkflowValue.reference("/steps/lookup/output"))) ?? ""),
            (text("Object expression"), (try? HanlinWorkflowJSON.display(HanlinWorkflowValue.object([
                "query": .reference("/inputs/query")
            ]))) ?? ""),
            (text("Array expression"), (try? HanlinWorkflowJSON.display(HanlinWorkflowValue.array([
                .literal(.integer(1)), .reference("/inputs/second")
            ]))) ?? ""),
            (text("Text template"), (try? HanlinWorkflowJSON.display(HanlinWorkflowValue.template("Hello " + "$" + "{/inputs/name}"))) ?? ""),
            (text("Condition"), (try? HanlinWorkflowJSON.display(HanlinWorkflowCondition.all([
                .exists("/inputs/enabled"),
                .equals(.reference("/inputs/enabled"), .literal(.bool(true)))
            ]))) ?? "")
        ]
    }
    var body: some View {
        List {
            Section {
                Text(text("Expressions read inputs, variables and completed step outputs through JSON pointers. Values keep their JSON types."))
                Text(text("Use dependencies before reading another step's output. A loop exposes its item variable and a companion variable ending in Index."))
                Text(text("Conditions support equals, exists, all, any and not. Nested workflows use the definitions saved in this agent."))
            }
            ForEach(examples, id: \.0) { example in
                Section(example.0) {
                    Text(example.1).font(.system(.caption, design: .monospaced))
                        .textSelection(.enabled).environment(\.layoutDirection, .leftToRight)
                }
            }
        }
        .navigationTitle(text("Expressions and conditions"))
        .navigationBarTitleDisplayMode(.inline)
    }
}
