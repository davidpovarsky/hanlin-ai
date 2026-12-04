import SwiftUI
import HanlinHostContracts
import HanlinPlatformContracts

/// Native editing of the three existing interface fields. The caller owns the
/// original Definition/HostSchema validation and the eventual agent save.
@MainActor
struct HanlinWorkflowInterfaceEditor: View {
    private typealias Editing = HanlinWorkflowInterfaceEditing
    let references: [HanlinWorkflowExpressionReference]
    private let apply: (Editing.Snapshot, Editing.Snapshot) throws -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var edit: HanlinWorkflowExpressionEditing.Draft<Editing.Snapshot>
    @State private var newProperty = ""
    @State private var newDefault = ""
    @State private var newOutput = ""
    @State private var rename: Rename?
    @State private var replacement = ""
    @State private var error: String?

    private enum NamedSection { case defaults, outputs }
    private struct Rename {
        let section: NamedSection
        let name: String
    }

    init(initial: HanlinWorkflowInterfaceEditing.Snapshot,
         references: [HanlinWorkflowExpressionReference],
         apply: @escaping (HanlinWorkflowInterfaceEditing.Snapshot,
                           HanlinWorkflowInterfaceEditing.Snapshot) throws -> Void) {
        self.references = references
        self.apply = apply
        _edit = State(initialValue: .init(initial: initial))
    }

    private var draft: Editing.Snapshot {
        get { edit.value }
        nonmutating set { edit.value = newValue }
    }
    private func text(_ key: String) -> String { HanlinWorkflowInterfaceText.string(key) }

    var body: some View {
        Form {
            inputSection
            defaultsSection
            outputsSection
            Section {
                Text(text("Unknown schema keywords stay unchanged. The workflow's original validation runs when you save."))
                Text(text("Apply updates the temporary draft. Save the workflow and its agent to keep these changes."))
            }.foregroundStyle(.secondary)
        }
        .navigationTitle(text("Inputs and outputs"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button(text("Cancel")) { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button(text("Apply")) {
                    perform {
                        try apply(draft, edit.baseline)
                        dismiss()
                    }
                }.accessibilityIdentifier("hanlin-workflow-interface-apply")
            }
        }
        .alert(text("Could not apply changes"), isPresented: Binding(
            get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button(text("OK"), role: .cancel) {}
            } message: { Text(verbatim: error ?? "") }
        .alert(text("Rename field"), isPresented: Binding(
            get: { rename != nil }, set: { if !$0 { rename = nil } })) {
                TextField(text("Field name"), text: $replacement)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                Button(text("Rename")) {
                    perform {
                        guard let rename else { throw Editing.EditError.changedValue }
                        switch rename.section {
                        case .defaults:
                            draft.defaultInputs = try Editing.renaming(rename.name, to: replacement, in: draft.defaultInputs)
                        case .outputs:
                            draft.outputs = try Editing.renaming(rename.name, to: replacement, in: draft.outputs)
                        }
                    }
                    rename = nil
                }
                Button(text("Cancel"), role: .cancel) { rename = nil }
            }
    }

    @ViewBuilder private var inputSection: some View {
        Section {
            if let properties = Editing.properties(in: draft.inputSchema) {
                let rows = properties.map { Editing.NamedJSON(name: $0.key, value: $0.value) }
                if rows.isEmpty { Text(text("No input properties yet.")).foregroundStyle(.secondary) }
                ForEach(rows) { row in
                    if let property = Editing.property(named: row.name, in: draft) {
                        NavigationLink {
                            HanlinWorkflowInputPropertyEditor(initial: property) { candidate, baseline in
                                draft = try Editing.applying(candidate, replacing: baseline, in: draft)
                            }
                        } label: {
                            LabeledContent {
                                Text(text(property.required.map { $0 ? "Required" : "Optional" } ?? "Required status unavailable"))
                                    .foregroundStyle(.secondary)
                            } label: { Text(verbatim: row.name) }
                        }
                    }
                }
                .onDelete { indices in
                    perform {
                        var candidate = draft
                        for index in indices where rows.indices.contains(index) {
                            candidate = try Editing.removingProperty(rows[index].name, from: candidate)
                        }
                        draft = candidate
                    }
                }
                TextField(text("Input name"), text: $newProperty)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .accessibilityIdentifier("hanlin-workflow-interface-input-name")
                Button(text("Add input"), systemImage: "plus") {
                    perform {
                        let candidate = Editing.Property(name: newProperty, schema: .object(["type": .string("string")]),
                            required: Editing.requiredNames(in: draft.inputSchema).map { _ in false }, defaultInput: nil)
                        draft = try Editing.applying(candidate, replacing: nil, in: draft)
                        newProperty = ""
                    }
                }.accessibilityIdentifier("hanlin-workflow-interface-add-input")
            } else {
                Text(text("This schema uses a different structure. Edit its complete JSON; no keywords have been removed."))
                    .foregroundStyle(.secondary)
            }
            NavigationLink(text("Edit complete input schema")) {
                HanlinWorkflowJSONValueEditor(title: text("Input schema"), initial: draft.inputSchema) { candidate, baseline in
                    draft.inputSchema = try Editing.committing(candidate, expected: baseline, current: draft.inputSchema)
                }
            }
        } header: { Text(text("Input properties")) }
    }

    private var defaultsSection: some View {
        let rows = draft.defaultInputs.map { Editing.NamedJSON(name: $0.key, value: $0.value) }
            .sorted { $0.name.utf8.lexicographicallyPrecedes($1.name.utf8) }
        return Section {
            if rows.isEmpty { Text(text("No default inputs.")).foregroundStyle(.secondary) }
            ForEach(rows) { row in
                NavigationLink {
                    HanlinWorkflowJSONValueEditor(title: row.name, initial: row.value) { candidate, baseline in
                        guard let current = Editing.exactValue(row.name, in: draft.defaultInputs) else {
                            throw Editing.EditError.changedValue
                        }
                        draft.defaultInputs[row.name] = try Editing.committing(candidate, expected: baseline, current: current)
                    }
                } label: {
                    LabeledContent {
                        Text(text(Editing.JSONKind(row.value).rawValue)).foregroundStyle(.secondary)
                    } label: { Text(verbatim: row.name) }
                }
                .contextMenu {
                    Button(text("Rename")) { rename = .init(section: .defaults, name: row.name); replacement = row.name }
                }
            }
            .onDelete { indices in
                for index in indices where rows.indices.contains(index) { draft.defaultInputs.removeValue(forKey: rows[index].name) }
            }
            TextField(text("Default input name"), text: $newDefault)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
            Button(text("Add default input"), systemImage: "plus") {
                perform {
                    draft.defaultInputs = try Editing.adding(.null, named: newDefault, to: draft.defaultInputs)
                    newDefault = ""
                }
            }
        } header: { Text(text("Default inputs")) } footer: {
            Text(text("Defaults are workflow values. A missing value and an explicit null stay distinct."))
        }
    }

    private var outputsSection: some View {
        let names = draft.outputs.keys.sorted { $0.utf8.lexicographicallyPrecedes($1.utf8) }
        return Section {
            if names.isEmpty { Text(text("No outputs yet.")).foregroundStyle(.secondary) }
            ForEach(names, id: \.self) { name in
                if let value = Editing.exactValue(name, in: draft.outputs) {
                    NavigationLink {
                        HanlinWorkflowValueEditor(title: name, initial: value, references: references) { candidate, baseline in
                            guard let current = Editing.exactValue(name, in: draft.outputs),
                                  try Editing.equal(current, baseline) else { throw Editing.EditError.changedValue }
                            try HanlinWorkflowExpressionEditing.validate(candidate)
                            draft.outputs[name] = candidate
                        }
                    } label: {
                        LabeledContent {
                            Text(HanlinWorkflowExpressionText.string(HanlinWorkflowExpressionEditing.kind(of: value).rawValue))
                                .foregroundStyle(.secondary)
                        } label: { Text(verbatim: name) }
                    }
                    .contextMenu {
                        Button(text("Rename")) { rename = .init(section: .outputs, name: name); replacement = name }
                    }
                }
            }
            .onDelete { indices in
                for index in indices where names.indices.contains(index) { draft.outputs.removeValue(forKey: names[index]) }
            }
            TextField(text("Output name"), text: $newOutput)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
            Button(text("Add output"), systemImage: "plus") {
                perform {
                    draft.outputs = try Editing.adding(.literal(.null), named: newOutput, to: draft.outputs)
                    newOutput = ""
                }
            }.accessibilityIdentifier("hanlin-workflow-interface-add-output")
        } header: { Text(text("Output expressions")) } footer: {
            Text(text("References use workflow inputs, variables and completed top-level step outputs. A suggestion does not guarantee a value at runtime."))
        }
    }

    private func perform(_ body: () throws -> Void) {
        do { try body() } catch { self.error = HanlinWorkflowInterfaceText.message(error) }
    }
}

@MainActor
private struct HanlinWorkflowInputPropertyEditor: View {
    private typealias Editing = HanlinWorkflowInterfaceEditing
    private let apply: (Editing.Property, Editing.Property) throws -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var edit: HanlinWorkflowExpressionEditing.Draft<Editing.Property>
    @State private var error: String?

    init(initial: HanlinWorkflowInterfaceEditing.Property,
         apply: @escaping (HanlinWorkflowInterfaceEditing.Property, HanlinWorkflowInterfaceEditing.Property) throws -> Void) {
        self.apply = apply
        _edit = State(initialValue: .init(initial: initial))
    }

    private var draft: Editing.Property {
        get { edit.value }
        nonmutating set { edit.value = newValue }
    }
    private func text(_ key: String) -> String { HanlinWorkflowInterfaceText.string(key) }
    private var schemaDefault: HanlinJSONValue? {
        guard case .object(let object) = draft.schema else { return nil }
        return object["default"]
    }

    var body: some View {
        Form {
            Section {
                TextField(text("Input name"), text: Binding(get: { draft.name }, set: { draft.name = $0 }))
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                if case .object = draft.schema {
                    Picker(text("Property type"), selection: Binding(
                        get: { Editing.PropertyType(draft.schema) },
                        set: { type in perform { draft.schema = try Editing.settingType(type, in: draft.schema) } })) {
                            ForEach(Editing.PropertyType.allCases, id: \.self) { type in Text(text(type.rawValue)).tag(type) }
                        }
                }
                if let required = draft.required {
                    Toggle(text("Required"), isOn: Binding(get: { draft.required ?? required }, set: { draft.required = $0 }))
                } else {
                    Text(text("The existing required keyword needs the complete JSON editor.")).foregroundStyle(.secondary)
                }
                NavigationLink(text("Edit complete property schema")) {
                    HanlinWorkflowJSONValueEditor(title: text("Property schema"), initial: draft.schema) { candidate, baseline in
                        draft.schema = try Editing.committing(candidate, expected: baseline, current: draft.schema)
                    }
                }
            } footer: {
                Text(text("Changing type keeps every other schema keyword. Review the complete schema for advanced constraints."))
            }
            if case .object = draft.schema { schemaDefaultSection }
            defaultInputSection
        }
        .navigationTitle(text("Input property"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button(text("Cancel")) { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button(text("Apply")) {
                    perform {
                        _ = try Editing.bytes(draft)
                        try apply(draft, edit.baseline)
                        dismiss()
                    }
                }
            }
        }
        .alert(text("Could not apply changes"), isPresented: Binding(
            get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button(text("OK"), role: .cancel) {}
            } message: { Text(verbatim: error ?? "") }
    }

    private var schemaDefaultSection: some View {
        Section {
            Toggle(text("Include schema default"), isOn: Binding(
                get: { schemaDefault != nil }, set: { include in
                    perform { draft.schema = try Editing.settingSchemaDefault(include ? .null : nil, in: draft.schema) }
                }))
            if let value = schemaDefault {
                NavigationLink(text("Edit schema default")) {
                    HanlinWorkflowJSONValueEditor(title: text("Schema default"), initial: value) { candidate, baseline in
                        guard let current = schemaDefault else { throw Editing.EditError.changedValue }
                        let updated = try Editing.committing(candidate, expected: baseline, current: current)
                        draft.schema = try Editing.settingSchemaDefault(updated, in: draft.schema)
                    }
                }
            }
        } header: { Text(text("Schema default")) } footer: {
            Text(text("This is the schema's default keyword. It does not automatically add a workflow default input."))
        }
    }

    private var defaultInputSection: some View {
        Section {
            Toggle(text("Include default input"), isOn: Binding(
                get: { draft.defaultInput != nil }, set: { draft.defaultInput = $0 ? .null : nil }))
            if let value = draft.defaultInput {
                NavigationLink(text("Edit default input")) {
                    HanlinWorkflowJSONValueEditor(title: text("Default input"), initial: value) { candidate, baseline in
                        guard let current = draft.defaultInput else { throw Editing.EditError.changedValue }
                        draft.defaultInput = try Editing.committing(candidate, expected: baseline, current: current)
                    }
                }
            }
        } header: { Text(text("Default input")) } footer: {
            Text(text("Disable to omit the default input. An included null stays an explicit null."))
        }
    }

    private func perform(_ body: () throws -> Void) {
        do { try body() } catch { self.error = HanlinWorkflowInterfaceText.message(error) }
    }
}
