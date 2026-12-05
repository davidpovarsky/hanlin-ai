import SwiftUI
import HanlinHostContracts
import HanlinPlatformContracts
import HanlinChatUI
import HanlinScriptDeviceServices

@MainActor
struct HanlinWorkflowStepsEditor: View {
    @Binding var steps: [HanlinWorkflowStep]
    let title: String
    let workflowID: UUID
    let liveWorkflowID: () -> UUID
    let library: [HanlinAgentWorkflowDefinition]
    let capabilities: [HanlinComposerCapabilityDescriptor]
    let agents: [AllModels]
    let validity: (String, Bool) -> Void
    let path: String
    private func text(_ key: String) -> String { HanlinAgentEditorText.string(key) }

    var body: some View {
        List {
            Section {
                NavigationLink {
                    HanlinWorkflowGraphView(steps: $steps,
                        context: { .init(workflowID: liveWorkflowID(), path: path) },
                        kinds: HanlinWorkflowEditing.kinds,
                        kindTitle: HanlinWorkflowEditing.title,
                        kindSymbol: HanlinWorkflowEditing.symbol,
                        add: addFromGraph,
                        editor: { selection in
                            HanlinWorkflowGraphStepEditor(steps: $steps, selection: selection,
                                context: { .init(workflowID: liveWorkflowID(), path: path) },
                                workflowID: workflowID, liveWorkflowID: liveWorkflowID,
                                library: library, capabilities: capabilities, agents: agents,
                                validity: validity, path: path)
                        })
                } label: {
                    Label(HanlinWorkflowGraphText.string("Workflow graph"),
                          systemImage: "point.3.connected.trianglepath.dotted")
                }
                .accessibilityIdentifier("hanlin-workflow-open-graph")
            }
            Section {
                ForEach($steps) { $step in
                    NavigationLink {
                        HanlinWorkflowStepEditor(step: $step, siblings: steps, workflowID: workflowID, liveWorkflowID: liveWorkflowID,
                            library: library, capabilities: capabilities, agents: agents,
                            validity: validity, path: path + "/" + step.id)
                    } label: {
                        Label {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(step.title.isEmpty ? HanlinWorkflowEditing.title(step.kind) : step.title)
                                Text(step.id).font(.caption.monospaced()).foregroundStyle(.secondary)
                                if !step.dependencies.isEmpty {
                                    Text(text("After") + ": " + step.dependencies.joined(separator: ", "))
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        } icon: { Image(systemName: HanlinWorkflowEditing.symbol(step.kind)) }
                    }
                }
                .onDelete { offsets in
                    for index in offsets { validity(path + "/" + steps[index].id + "/", true) }
                    steps.remove(atOffsets: offsets)
                }
                .onMove { steps.move(fromOffsets: $0, toOffset: $1) }
                Menu {
                    ForEach(HanlinWorkflowEditing.kinds, id: \.self) { kind in
                        Button {
                            steps.append(HanlinWorkflowEditing.step(kind, after: steps.last?.id))
                        } label: { Label(HanlinWorkflowEditing.title(kind), systemImage: HanlinWorkflowEditing.symbol(kind)) }
                    }
                } label: { Label(text("Add step"), systemImage: "plus.circle") }
                .accessibilityIdentifier("hanlin-workflow-add-step")
            } footer: {
                Text(text("New steps follow the previous step. Edit dependencies to run independent steps in parallel. Reordering the list does not change dependencies."))
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { EditButton() }
    }

    private func addFromGraph(_ insertion: HanlinWorkflowGraphProjection.Insertion,
                              _ kind: HanlinWorkflowStep.Kind) throws {
        typealias Graph = HanlinWorkflowGraphProjection
        let current = try Graph.Snapshot(context: .init(workflowID: liveWorkflowID(), path: path), steps: steps)
        let predecessor = try Graph.predecessorID(for: insertion, current: current)
        let step = HanlinWorkflowEditing.step(kind, after: predecessor)
        let expected = try Graph.appending(step, insertion: insertion, current: current)
        steps = expected.steps
        let retained = try Graph.Snapshot(context: .init(workflowID: liveWorkflowID(), path: path), steps: steps)
        try Graph.verifyApplied(expected, current: retained)
    }
}

/// Holds the graph's opening snapshot while the existing editor changes it.
/// A stale callback cannot resolve a different row or clear another draft's validation.
@MainActor
private struct HanlinWorkflowGraphStepEditor: View {
    typealias Graph = HanlinWorkflowGraphProjection
    @Binding var steps: [HanlinWorkflowStep]
    let context: () -> Graph.Context
    let workflowID: UUID
    let liveWorkflowID: () -> UUID
    let library: [HanlinAgentWorkflowDefinition]
    let capabilities: [HanlinComposerCapabilityDescriptor]
    let agents: [AllModels]
    let validity: (String, Bool) -> Void
    let path: String
    @State private var selection: Graph.Selection
    @State private var failure: String?

    init(steps: Binding<[HanlinWorkflowStep]>, selection: Graph.Selection,
         context: @escaping () -> Graph.Context,
         workflowID: UUID, liveWorkflowID: @escaping () -> UUID,
         library: [HanlinAgentWorkflowDefinition],
         capabilities: [HanlinComposerCapabilityDescriptor], agents: [AllModels],
         validity: @escaping (String, Bool) -> Void, path: String) {
        _steps = steps
        _selection = State(initialValue: selection)
        self.context = context
        self.workflowID = workflowID
        self.liveWorkflowID = liveWorkflowID
        self.library = library
        self.capabilities = capabilities
        self.agents = agents
        self.validity = validity
        self.path = path
    }

    private var current: Graph.Snapshot? {
        try? .init(context: context(), steps: steps)
    }

    private var isCurrent: Bool {
        guard let current else { return false }
        return (try? Graph.resolve(selection, current: current)) != nil
    }

    private var step: Binding<HanlinWorkflowStep> {
        Binding(get: {
            guard let current, let index = try? Graph.resolve(selection, current: current) else {
                return selection.snapshot.steps[selection.index]
            }
            return current.steps[index]
        }, set: { value in
            do {
                let opening = try Graph.Snapshot(context: context(), steps: steps)
                let expected = try Graph.replacing(value, selection: selection, current: opening)
                steps = expected.steps
                let retained = try Graph.Snapshot(context: context(), steps: steps)
                try Graph.verifyApplied(expected, current: retained)
                selection = try Graph.selection(at: selection.index, in: retained)
                failure = nil
            } catch {
                failure = HanlinWorkflowGraphText.failure(error)
            }
        })
    }

    var body: some View {
        VStack(spacing: 0) {
            if !isCurrent || failure != nil {
                Label(failure ?? HanlinWorkflowGraphText.string(
                    "The workflow group changed. Return to the graph and reload its current steps."),
                    systemImage: "exclamationmark.triangle")
                    .font(.callout)
                    .padding()
                    .accessibilityIdentifier("hanlin-workflow-graph-stale-editor")
            }
            // Keep the original editor mounted so local field drafts survive a
            // rejected write. Its live Binding still performs every guard.
            HanlinWorkflowStepEditor(step: step, siblings: current?.steps ?? selection.snapshot.steps,
                workflowID: workflowID, liveWorkflowID: liveWorkflowID,
                library: library, capabilities: capabilities, agents: agents,
                validity: { key, valid in
                    guard isCurrent else { return }
                    validity(key, valid)
                }, path: path + "/" + selection.stepID)
                .disabled(!isCurrent || failure != nil)
        }
    }
}

@MainActor
private struct HanlinWorkflowStepEditor: View {
    @Binding var step: HanlinWorkflowStep
    let siblings: [HanlinWorkflowStep]
    let workflowID: UUID
    let liveWorkflowID: () -> UUID
    let library: [HanlinAgentWorkflowDefinition]
    let capabilities: [HanlinComposerCapabilityDescriptor]
    let agents: [AllModels]
    let validity: (String, Bool) -> Void
    let path: String
    @State private var selectingCapability = false
    @State private var argumentGeneration = UUID()
    private func text(_ key: String) -> String { HanlinAgentEditorText.string(key) }
    private var variable: Binding<String> {
        Binding(get: { step.variable ?? "" }, set: { step.variable = $0 })
    }
    private var value: Binding<HanlinWorkflowValue> {
        Binding(get: { step.value ?? .literal(.null) }, set: { step.value = $0 })
    }

    var body: some View {
        Form {
            Section {
                TextField(text("Title"), text: $step.title)
                LabeledContent(text("Step type"), value: HanlinWorkflowEditing.title(step.kind))
                LabeledContent(text("Step ID"), value: step.id).font(.caption.monospaced()).textSelection(.enabled)
            }
            Section { actionFields } header: { Text(HanlinWorkflowEditing.title(step.kind)) }
            if [.tool, .appleAPI, .agent, .workflow].contains(step.kind) {
                Section(text("Arguments")) {
                    HanlinWorkflowVisualValueField(title: text("Arguments expression"), key: path + "/arguments",
                        value: $step.arguments, references: expressionReferences, validity: validity)
                        .id(argumentGeneration)
                }
            }
            dependencies
            if step.kind == .branch {
                Section(text("Branches")) {
                    nested(text("When true"), steps: $step.steps, suffix: "then")
                    nested(text("Otherwise"), steps: $step.otherwise, suffix: "else")
                }
            } else if step.kind == .forEach {
                Section(text("Loop body")) { nested(text("Edit repeated steps"), steps: $step.steps, suffix: "loop") }
            }
            Section {
                nested(text("On failure"), steps: $step.onFailure, suffix: "failure")
            } footer: {
                Text(text("Failure steps run only after a confirmed failure. An uncertain external write requires reconciliation before it can be retried."))
            }
            NavigationLink(text("Expressions and conditions")) { HanlinWorkflowExpressionHelpView() }
        }
        .navigationTitle(step.title.isEmpty ? HanlinWorkflowEditing.title(step.kind) : step.title)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $selectingCapability) {
            NavigationStack {
                ScrollView {
                    HanlinCapabilityPicker(capabilities: capabilities, attachments: []) { descriptor, actionID in
                        let attachment = descriptor.makeAttachment(actionID: actionID)
                        step.reference = attachment.reference
                        step.actionID = attachment.actionID
                        step.arguments = .literal(attachment.configuration)
                        argumentGeneration = UUID()
                        validity(path + "/arguments", true)
                        validity(path + "/arguments-shape", true)
                        selectingCapability = false
                    }.padding()
                }
                .navigationTitle(text("Choose capability"))
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(text("Cancel")) { selectingCapability = false }
                    }
                }
            }
        }
    }

    @ViewBuilder private var actionFields: some View {
        switch step.kind {
        case .tool:
            if let reference = step.reference {
                LabeledContent(text("Capability"),
                    value: capabilities.first { $0.reference.id == reference.id }?.title ?? reference.capabilityID)
                Text(reference.sourceID).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
            }
            Button(text("Choose capability")) { selectingCapability = true }
            TextField(text("Action ID"), text: Binding(
                get: { step.actionID ?? "" }, set: { step.actionID = $0.isEmpty ? nil : $0 }))
                .textInputAutocapitalization(.never).autocorrectionDisabled()
        case .appleAPI:
            TextField(text("Apple operation ID"), text: Binding(
                get: { step.appleOperationID ?? "" }, set: { step.appleOperationID = $0 }))
                .textInputAutocapitalization(.never).autocorrectionDisabled()
            NavigationLink(text("Choose Apple operation")) {
                HanlinAppleOperationPicker { descriptor in step.appleOperationID = descriptor.operationID }
            }
            if let id = step.appleOperationID, let descriptor = HanlinAppleCapabilityCatalog.descriptor(for: id) {
                Text(HanlinAppleOperationText.title(descriptor)).font(.subheadline)
                Text(descriptor.swiftSymbol).font(.caption.monospaced()).textSelection(.enabled)
                    .environment(\.layoutDirection, .leftToRight)
            }
        case .agent:
            Picker(text("Agent"), selection: Binding<UUID?>(
                get: { step.agent?.agentID },
                set: { id in
                    if id != step.agent?.agentID { step.agent = id.map { .init(agentID: $0) } }
                })) {
                    Text(text("Choose agent")).tag(nil as UUID?)
                    ForEach(agents) { agent in Text(agent.presentationName).tag(Optional(agent.id)) }
                    if let id = step.agent?.agentID, !agents.contains(where: { $0.id == id }) {
                        Text(text("Unavailable on this device") + " · " + id.uuidString).tag(Optional(id))
                    }
                }
            if let reference = step.agent {
                TextField(text("Role"), text: Binding(get: { step.agent?.role ?? "" }, set: { step.agent?.role = $0 }))
                TextField(text("Child instructions"), text: Binding(
                    get: { step.agent?.instructions ?? "" }, set: { step.agent?.instructions = $0 }), axis: .vertical)
                Toggle(text("Pin current revision"), isOn: Binding(
                    get: { step.agent?.revision != nil },
                    set: { pin in
                        step.agent?.revision = pin ? agents.first { $0.id == reference.agentID }?.agentProfile?.revision : nil
                    }))
                .disabled(!agents.contains(where: { $0.id == reference.agentID }) && reference.revision == nil)
                if let revision = reference.revision { LabeledContent(text("Revision"), value: revision.formatted()) }
            }
            HanlinWorkflowVisualValueField(title: text("Task expression"), key: path + "/value",
                value: value, references: expressionReferences, validity: validity)
        case .assign:
            TextField(text("Variable name"), text: variable).textInputAutocapitalization(.never).autocorrectionDisabled()
            HanlinWorkflowVisualValueField(title: text("Value expression"), key: path + "/value",
                value: value, references: expressionReferences, validity: validity)
        case .branch:
            HanlinWorkflowVisualConditionField(title: text("Condition expression"), key: path + "/condition",
                condition: Binding(get: { step.condition ?? .exists("/inputs/value") }, set: { step.condition = $0 }),
                references: expressionReferences, validity: validity)
        case .forEach:
            TextField(text("Item variable"), text: variable).textInputAutocapitalization(.never).autocorrectionDisabled()
            HanlinWorkflowVisualValueField(title: text("Items expression"), key: path + "/value",
                value: value, references: expressionReferences, validity: validity)
            Text(text("The items expression must produce an array. Repeated steps can read the item variable and its Index companion."))
                .font(.caption).foregroundStyle(.secondary)
        case .workflow:
            Picker(text("Reusable workflow"), selection: $step.workflowID) {
                Text(text("Choose workflow")).tag(nil as UUID?)
                ForEach(library.filter { $0.id != workflowID }) { value in Text(value.title).tag(Optional(value.id)) }
                if let id = step.workflowID, !library.contains(where: { $0.id == id && $0.id != workflowID }) {
                    Text(text("Unavailable on this device") + " · " + id.uuidString).tag(Optional(id))
                }
            }
        case .waitForInput:
            TextField(text("Input variable"), text: variable).textInputAutocapitalization(.never).autocorrectionDisabled()
            Text(text("The run waits until this variable is supplied through live intervention, then resumes from its saved checkpoint."))
                .font(.caption).foregroundStyle(.secondary)
        }
    }


    private var expressionReferences: [HanlinWorkflowExpressionReference] {
        var result: [HanlinWorkflowExpressionReference] = [
            .init(title: HanlinWorkflowFieldText.string("Workflow inputs"), pointer: "/inputs"),
            .init(title: HanlinWorkflowFieldText.string("Workflow variables"), pointer: "/variables")
        ]
        let dependencyIDs = Set(step.dependencies)
        for source in siblings where dependencyIDs.contains(source.id) {
            let token = source.id.replacingOccurrences(of: "~", with: "~0")
                .replacingOccurrences(of: "/", with: "~1")
            result.append(.init(title: source.title.isEmpty ? source.id : source.title,
                                pointer: "/steps/\(token)/output"))
        }
        return result
    }

    private var dependencies: some View {
        Section {
            let ids = Set(siblings.map(\.id)).union(step.dependencies).subtracting([step.id]).sorted()
            if ids.isEmpty { Text(text("No other steps in this group")).foregroundStyle(.secondary) }
            ForEach(ids, id: \.self) { id in
                Toggle(isOn: Binding(
                    get: { step.dependencies.contains(id) },
                    set: { selected in
                        step.dependencies.removeAll { $0 == id }
                        if selected { step.dependencies.append(id) }
                    })) {
                        VStack(alignment: .leading) {
                            Text(siblings.first { $0.id == id }.map { $0.title.isEmpty ? $0.id : $0.title } ?? id)
                            Text(id).font(.caption.monospaced()).foregroundStyle(.secondary)
                            if !siblings.contains(where: { $0.id == id }) {
                                Text(text("Missing dependency")).font(.caption).foregroundStyle(.red)
                            }
                        }
                    }
            }
        } header: { Text(text("Wait for these steps")) }
        footer: { Text(text("Every selected dependency must finish before this step starts. Dependencies stay inside the same group.")) }
    }

    private func nested(_ title: String, steps: Binding<[HanlinWorkflowStep]>, suffix: String) -> some View {
        NavigationLink {
            // Type erasure is limited to the recursive graph-editor boundary.
            AnyView(HanlinWorkflowStepsEditor(steps: steps, title: title, workflowID: workflowID, liveWorkflowID: liveWorkflowID,
                library: library, capabilities: capabilities, agents: agents,
                validity: validity, path: path + "/" + suffix))
        } label: { LabeledContent(title, value: steps.wrappedValue.count.formatted()) }
    }
}


enum HanlinAppleOperationText {
    static func title(_ descriptor: HanlinAppleCapabilityDescriptor, locale: Locale = .current) -> String {
        descriptor.title[locale.language.languageCode?.identifier ?? "en"]
            ?? descriptor.title["en"] ?? descriptor.operationID
    }
}

/// Selection over the canonical API catalog. Browsing neither requests system
/// permission nor executes an operation.
@MainActor
struct HanlinAppleOperationPicker: View {
    let select: (HanlinAppleCapabilityDescriptor) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    private var operations: [HanlinAppleCapabilityDescriptor] {
        HanlinAppleCapabilityCatalog.search(.init(text: query))
    }

    var body: some View {
        List(operations, id: \.operationID) { operation in
            Button {
                select(operation); dismiss()
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(HanlinAppleOperationText.title(operation)).foregroundStyle(.primary)
                    Text(operation.operationID).font(.caption.monospaced()).foregroundStyle(.secondary)
                    Text(operation.frameworks.joined(separator: ", ")).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .searchable(text: $query, prompt: HanlinAgentEditorText.string("Search Apple APIs"))
        .navigationTitle(HanlinAgentEditorText.string("Choose Apple operation"))
        .navigationBarTitleDisplayMode(.inline)
    }
}
