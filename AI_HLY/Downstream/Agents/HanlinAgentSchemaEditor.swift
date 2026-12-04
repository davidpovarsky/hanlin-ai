import SwiftUI
import HanlinPlatformContracts
import HanlinLocalization

/// The original JSON field remains available. Native editing never replaces an
/// unfinished JSON draft, and the caller supplies the original host validator.
@MainActor
struct HanlinAgentSchemaField: View {
    private typealias Editing = HanlinAgentSchemaEditing
    let title: String
    let key: String
    @Binding var value: HanlinJSONValue?
    let requiredObject: Bool
    let context: () -> [String]
    let isAvailable: () -> Bool
    let validate: (HanlinJSONValue) throws -> Void
    let validity: (String, Bool) -> Void
    @State private var rawValid = true
    @State private var rawGeneration = UUID()

    init(_ title: String, key: String, value: Binding<HanlinJSONValue?>,
         requiredObject: Bool = false, context: @escaping () -> [String],
         isAvailable: @escaping () -> Bool = { true },
         validate: @escaping (HanlinJSONValue) throws -> Void,
         validity: @escaping (String, Bool) -> Void) {
        self.title = title; self.key = key; self._value = value
        self.requiredObject = requiredObject; self.context = context
        self.isAvailable = isAvailable; self.validate = validate; self.validity = validity
    }

    var body: some View {
        NavigationLink {
            HanlinAgentSchemaEditor(title: title,
                initial: .init(context: context(), schema: value),
                allowsAbsent: !requiredObject, objectRequired: requiredObject) { candidate, baseline in
                    guard rawValid, isAvailable() else { throw Editing.EditError.changedValue }
                    let approved = try Editing.committing(candidate, expected: baseline,
                        current: .init(context: context(), schema: value),
                        requiredObject: requiredObject, validate: validate)
                    value = approved.schema
                    guard isAvailable(),
                          try Editing.JSONEditing.equal(
                            Editing.Snapshot(context: context(), schema: value), approved) else {
                        throw Editing.EditError.changedValue
                    }
                    rawValid = true
                    rawGeneration = UUID()
                    validity(key, true)
                }
        } label: {
            Label(title, systemImage: "list.bullet.rectangle")
        }
        .disabled(!rawValid || !isAvailable())
        .accessibilityIdentifier("hanlin-agent-schema-" + key + "-open")
        if !rawValid {
            Text(HanlinAgentSchemaText.string("Finish the JSON draft before opening the native editor."))
                .font(.caption).foregroundStyle(.secondary)
        }
        DisclosureGroup(HanlinAgentSchemaText.string("Advanced JSON")) {
            HanlinAgentJSONField(title, key: key, value: $value,
                requiredObject: requiredObject) { reportedKey, valid in
                    rawValid = valid
                    validity(reportedKey, valid)
                }
                .id(rawGeneration)
                .disabled(!isAvailable())
        }
    }
}

/// A local draft of an original schema. Recursive edits deliberately leave
/// full-schema/local-reference validation to the top-level field's compiler.
@MainActor
struct HanlinAgentSchemaEditor: View {
    private typealias Editing = HanlinAgentSchemaEditing
    private typealias JSONEditing = HanlinWorkflowInterfaceEditing
    let title: String
    let allowsAbsent: Bool
    let objectRequired: Bool
    private let apply: (Editing.Snapshot, Editing.Snapshot) throws -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var edit: HanlinWorkflowExpressionEditing.Draft<Editing.Snapshot>
    @State private var omittedValue: HanlinJSONValue?
    @State private var savedShapes: [Editing.Shape: HanlinJSONValue] = [:]
    @State private var newProperty = ""
    @State private var error: String?

    init(title: String, initial: HanlinAgentSchemaEditing.Snapshot,
         allowsAbsent: Bool = false, objectRequired: Bool = false,
         apply: @escaping (HanlinAgentSchemaEditing.Snapshot,
                           HanlinAgentSchemaEditing.Snapshot) throws -> Void) {
        self.title = title; self.allowsAbsent = allowsAbsent; self.objectRequired = objectRequired
        self.apply = apply
        _edit = State(initialValue: .init(initial: initial))
    }

    private var schema: HanlinJSONValue? {
        get { edit.value.schema }
        nonmutating set { edit.value.schema = newValue }
    }
    private func text(_ key: String) -> String { HanlinAgentSchemaText.string(key) }
    private func childContext(_ component: String) -> [String] { edit.baseline.context + [component] }

    var body: some View {
        Form {
            if allowsAbsent {
                Section {
                    Toggle(text("Include schema"), isOn: Binding(get: { schema != nil }, set: { included in
                        if included { schema = omittedValue ?? .object([:]) }
                        else { omittedValue = schema; schema = nil }
                    }))
                    .accessibilityIdentifier("hanlin-agent-schema-presence")
                } footer: {
                    Text(text("An omitted schema differs from an included schema. Changes stay in this draft until Apply."))
                }
            }
            if let schema {
                shapeSection(schema)
                if case .object = schema {
                    propertiesSection(schema)
                    keywordsSection(schema)
                } else if case .bool(let value) = schema {
                    Section {
                        Toggle(text("Accept every value"), isOn: Binding(
                            get: { if case .bool(let current) = self.schema { return current }; return value },
                            set: { self.schema = .bool($0) }))
                        Text(text("True accepts every value. False rejects every value."))
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Section {
                        Text(text("This shape needs the complete JSON editor. Its original value has been kept."))
                            .foregroundStyle(.secondary)
                    }
                }
                Section {
                    NavigationLink(text("Edit complete schema")) {
                        HanlinWorkflowJSONValueEditor(title: title, initial: schema) { candidate, baseline in
                            guard let current = self.schema else { throw Editing.EditError.changedValue }
                            self.schema = try JSONEditing.committing(candidate, expected: baseline, current: current)
                        }
                    }
                }
            } else {
                Section { Text(text("No schema supplied.")).foregroundStyle(.secondary) }
            }
            Section {
                Text(text("Unknown keywords are preserved. The original validator checks the complete schema when you apply the top-level field."))
                Text(text("Apply updates this draft. Save the agent to keep the changes. Cancel leaves the caller unchanged."))
            }.foregroundStyle(.secondary)
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button(text("Cancel")) { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button(text("Apply")) {
                    perform {
                        guard allowsAbsent || schema != nil else { throw Editing.EditError.requiredSchema }
                        if let schema { _ = try schema.canonicalJSONData(limits: .unbounded) }
                        try apply(edit.value, edit.baseline)
                        dismiss()
                    }
                }
                .accessibilityIdentifier("hanlin-agent-schema-apply")
            }
        }
        .alert(text("Could not apply schema"), isPresented: Binding(
            get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button(text("OK"), role: .cancel) {}
            } message: { Text(verbatim: error ?? "") }
    }

    private func shapeSection(_ value: HanlinJSONValue) -> some View {
        Section {
            Picker(text("Schema shape"), selection: Binding(
                get: { Editing.Shape(self.schema ?? value) }, set: selectShape)) {
                    ForEach(Editing.Shape.allCases.filter { !objectRequired || $0 != .boolean || $0 == Editing.Shape(value) }, id: \.self) { shape in
                        Text(text(shape.rawValue)).tag(shape)
                    }
                }
            if case .object = value {
                Picker(text("Value type"), selection: Binding(
                    get: { JSONEditing.PropertyType(self.schema ?? value) },
                    set: { type in
                        perform {
                            guard let current = schema else { throw Editing.EditError.changedValue }
                            schema = try JSONEditing.settingType(type, in: current)
                        }
                    })) {
                        ForEach(JSONEditing.PropertyType.allCases, id: \.self) { type in
                            Text(HanlinWorkflowInterfaceText.string(type.rawValue)).tag(type)
                        }
                    }
                    .accessibilityIdentifier("hanlin-agent-schema-type")
            }
        } header: { Text(text("Schema")) } footer: {
            Text(text("Changing a type keeps every other keyword. Review constraints in the complete schema."))
        }
    }

    private func propertiesSection(_ value: HanlinJSONValue) -> some View {
        Section {
            if let properties = JSONEditing.properties(in: value) {
                let rows = properties.map { JSONEditing.NamedJSON(name: $0.key, value: $0.value) }
                if rows.isEmpty { Text(text("No properties yet.")).foregroundStyle(.secondary) }
                ForEach(rows) { row in
                    if let property = Editing.property(named: row.name, in: value) {
                        NavigationLink {
                            HanlinAgentSchemaPropertyEditor(initial: property) { candidate, baseline in
                                guard let current = schema else { throw Editing.EditError.changedValue }
                                schema = try Editing.applying(candidate, replacing: baseline, in: current)
                            }
                        } label: {
                            LabeledContent {
                                Text(text(property.required.map { $0 ? "Required" : "Optional" } ?? "Required status unavailable"))
                                    .foregroundStyle(.secondary)
                            } label: { Text(verbatim: row.name.isEmpty ? text("Empty property name") : row.name) }
                        }
                    }
                }
                .onDelete { indices in
                    perform {
                        guard var candidate = schema else { throw Editing.EditError.changedValue }
                        for index in indices where rows.indices.contains(index) {
                            candidate = try Editing.removingProperty(rows[index].name, from: candidate)
                        }
                        schema = candidate
                    }
                }
                TextField(text("Property name"), text: $newProperty)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .accessibilityIdentifier("hanlin-agent-schema-property-name")
                Button(text("Add property"), systemImage: "plus") {
                    perform {
                        guard let current = schema else { throw Editing.EditError.changedValue }
                        schema = try Editing.applying(.init(name: newProperty,
                            schema: .object(["type": .string("string")]),
                            required: JSONEditing.requiredNames(in: current).map { _ in false }),
                            replacing: nil, in: current)
                        newProperty = ""
                    }
                }.accessibilityIdentifier("hanlin-agent-schema-add-property")
            } else {
                Text(text("This schema uses another property structure. Edit its complete JSON without discarding it."))
                    .foregroundStyle(.secondary)
            }
        } header: { Text(text("Properties")) }
    }

    private func keywordsSection(_ value: HanlinJSONValue) -> some View {
        let existing = Editing.Keyword.allCases.filter { Editing.keyword($0, in: value) != nil }
        return Section {
            ForEach(existing) { keyword in
                if let item = Editing.keyword(keyword, in: value) {
                    NavigationLink {
                        if keyword.isSchema, Editing.Shape(item) != .unchanged {
                            HanlinAgentSchemaEditor(title: text(keyword.title),
                                initial: .init(context: childContext(keyword.rawValue), schema: item)) { candidate, baseline in
                                    guard try JSONEditing.equal(baseline.context, childContext(keyword.rawValue)),
                                          let changed = candidate.schema, let expected = baseline.schema else {
                                        throw Editing.EditError.changedValue
                                    }
                                    try setKeyword(keyword, to: changed, expected: expected)
                                }
                        } else {
                            HanlinWorkflowJSONValueEditor(title: text(keyword.title), initial: item) { candidate, baseline in
                                try setKeyword(keyword, to: candidate, expected: baseline)
                            }
                        }
                    } label: {
                        LabeledContent {
                            Text(HanlinWorkflowInterfaceText.string(JSONEditing.JSONKind(item).rawValue))
                                .foregroundStyle(.secondary)
                        } label: { Text(text(keyword.title)) }
                    }
                }
            }
            .onDelete { indices in
                perform {
                    guard var candidate = schema else { throw Editing.EditError.changedValue }
                    for index in indices where existing.indices.contains(index) {
                        let keyword = existing[index]
                        candidate = try Editing.settingKeyword(keyword, to: nil,
                            expected: Editing.keyword(keyword, in: value), in: candidate)
                    }
                    schema = candidate
                }
            }
            Menu(text("Add schema keyword"), systemImage: "plus") {
                ForEach(Editing.Keyword.allCases.filter { Editing.keyword($0, in: value) == nil }) { keyword in
                    Button(text(keyword.title)) {
                        perform { try setKeyword(keyword, to: keyword.initialValue, expected: nil) }
                    }
                }
            }
            .disabled(existing.count == Editing.Keyword.allCases.count)
        } header: { Text(text("Schema keywords")) } footer: {
            Text(text("Defaults and examples do not supply runtime arguments. Allowed values must pass the original schema validator."))
        }
    }

    private func selectShape(_ shape: Editing.Shape) {
        guard shape != .unchanged, let current = schema else { return }
        let previous = Editing.Shape(current)
        guard previous != shape else { return }
        savedShapes[previous] = current
        schema = savedShapes[shape] ?? shape.initialValue
    }

    private func setKeyword(_ keyword: Editing.Keyword, to value: HanlinJSONValue?,
                            expected: HanlinJSONValue?) throws {
        guard let current = schema else { throw Editing.EditError.changedValue }
        schema = try Editing.settingKeyword(keyword, to: value, expected: expected, in: current)
    }

    private func perform(_ body: () throws -> Void) {
        do { try body() } catch { self.error = HanlinAgentSchemaText.message(error) }
    }
}

@MainActor
private struct HanlinAgentSchemaPropertyEditor: View {
    private typealias Editing = HanlinAgentSchemaEditing
    private typealias JSONEditing = HanlinWorkflowInterfaceEditing
    private let apply: (Editing.Property, Editing.Property) throws -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var edit: HanlinWorkflowExpressionEditing.Draft<Editing.Property>
    @State private var error: String?

    init(initial: HanlinAgentSchemaEditing.Property,
         apply: @escaping (HanlinAgentSchemaEditing.Property, HanlinAgentSchemaEditing.Property) throws -> Void) {
        self.apply = apply
        _edit = State(initialValue: .init(initial: initial))
    }

    private func text(_ key: String) -> String { HanlinAgentSchemaText.string(key) }

    var body: some View {
        Form {
            Section {
                TextField(text("Property name"), text: $edit.value.name)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                if let required = edit.value.required {
                    Toggle(text("Required"), isOn: Binding(
                        get: { edit.value.required ?? required }, set: { edit.value.required = $0 }))
                } else {
                    Text(text("The existing required keyword needs the complete JSON editor."))
                        .foregroundStyle(.secondary)
                }
                NavigationLink(text("Edit property schema")) {
                    HanlinAgentSchemaEditor(title: text("Property schema"),
                        initial: .init(context: [edit.baseline.name], schema: edit.value.schema)) { candidate, baseline in
                            guard try JSONEditing.equal(baseline.context, [edit.baseline.name]),
                                  let changed = candidate.schema, let expected = baseline.schema else {
                                throw Editing.EditError.changedValue
                            }
                            edit.value.schema = try JSONEditing.committing(
                                changed, expected: expected, current: edit.value.schema)
                        }
                }
            }
        }
        .navigationTitle(text("Property"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button(text("Cancel")) { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button(text("Apply")) {
                    do {
                        _ = try edit.value.schema.canonicalJSONData(limits: .unbounded)
                        try apply(edit.value, edit.baseline)
                        dismiss()
                    } catch { self.error = HanlinAgentSchemaText.message(error) }
                }
            }
        }
        .alert(text("Could not apply schema"), isPresented: Binding(
            get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button(text("OK"), role: .cancel) {}
            } message: { Text(verbatim: error ?? "") }
    }
}

enum HanlinAgentSchemaText {
    static func string(_ key: String) -> String {
        NSLocalizedString(key, tableName: "AgentSchemas", bundle: HanlinLocalization.bundle, comment: "")
    }

    static func message(_ error: Error) -> String {
        switch error {
        case HanlinAgentSchemaEditing.EditError.changedValue,
             HanlinWorkflowInterfaceEditing.EditError.changedValue:
            string("This field or its owner changed while the editor was open. Keep this draft or cancel and reopen.")
        case HanlinAgentSchemaEditing.EditError.duplicateName:
            string("A property with this exact name already exists.")
        case HanlinAgentSchemaEditing.EditError.unsupportedRequired:
            string("The existing required keyword needs the complete JSON editor.")
        case HanlinAgentSchemaEditing.EditError.unsupportedProperties:
            string("This schema uses another property structure. Edit its complete JSON without discarding it.")
        case HanlinAgentSchemaEditing.EditError.requiredSchema:
            string("This field requires a schema.")
        case HanlinAgentSchemaEditing.EditError.objectRequired:
            string("The action input requires an object schema.")
        case HanlinAgentSchemaEditing.EditError.schemaRootRequired:
            string("Use an object or boolean schema for this field.")
        default:
            string("The original validator could not accept this schema. Review the complete JSON and its references.")
        }
    }
}
