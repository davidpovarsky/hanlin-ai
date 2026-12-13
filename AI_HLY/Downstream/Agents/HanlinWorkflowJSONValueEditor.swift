import SwiftUI
import HanlinPlatformContracts
import HanlinLocalization

/// A temporary editor for original JSON values, including exact UTF-8 object
/// keys. No model reaches its parent until explicit Apply succeeds.
@MainActor
struct HanlinWorkflowJSONValueEditor: View {
    private typealias Editing = HanlinWorkflowInterfaceEditing
    let title: String
    private let apply: (HanlinJSONValue, HanlinJSONValue) throws -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var edit: HanlinWorkflowExpressionEditing.Draft<HanlinJSONValue>
    @State private var savedKinds: [Editing.JSONKind: HanlinJSONValue] = [:]
    @State private var numberText: String
    @State private var invalidNumber = false
    @State private var rawJSON: String
    @State private var invalidJSON: Bool
    @State private var showsJSON = false
    @State private var newKey = ""
    @State private var renaming: String?
    @State private var replacement = ""
    @State private var error: String?

    init(title: String, value: Binding<HanlinJSONValue>) {
        self.init(title: title, initial: value.wrappedValue) { candidate, baseline in
            value.wrappedValue = try Editing.committing(candidate, expected: baseline, current: value.wrappedValue)
            guard try Editing.equal(value.wrappedValue, candidate) else { throw Editing.EditError.changedValue }
        }
    }

    init(title: String, initial: HanlinJSONValue,
         apply: @escaping (HanlinJSONValue, HanlinJSONValue) throws -> Void) {
        self.title = title
        self.apply = apply
        _edit = State(initialValue: .init(initial: initial))
        let serialized = try? Editing.jsonText(initial)
        _rawJSON = State(initialValue: serialized ?? "")
        _invalidJSON = State(initialValue: serialized == nil)
        _numberText = State(initialValue: Editing.JSONKind(initial) == .number ? serialized ?? "" : "")
    }

    private var draft: HanlinJSONValue { edit.value }
    private var invalidDraft: Bool { invalidJSON || invalidNumber }
    private func text(_ key: String) -> String { HanlinWorkflowInterfaceText.string(key) }

    var body: some View {
        Form {
            Section {
                Picker(text("Value type"), selection: Binding(
                    get: { Editing.JSONKind(draft) }, set: selectKind)) {
                        ForEach(Editing.JSONKind.allCases, id: \.self) { kind in
                            Text(text(kind.rawValue)).tag(kind)
                        }
                    }
                    .disabled(invalidDraft)
                    .accessibilityIdentifier("hanlin-workflow-json-kind")
            }
            valueFields
            Section {
                DisclosureGroup(text("Advanced JSON"), isExpanded: $showsJSON) {
                    TextEditor(text: Binding(get: { rawJSON }, set: updateJSON))
                        .font(.system(.body, design: .monospaced))
                        .frame(minHeight: 160)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .environment(\.layoutDirection, .leftToRight)
                        .accessibilityLabel(text("JSON value"))
                        .accessibilityIdentifier("hanlin-workflow-json-source")
                        .disabled(invalidNumber)
                    if invalidJSON {
                        Text(text("Enter valid JSON. Your unfinished text is retained.")).foregroundStyle(.red)
                    }
                }
            } footer: {
                Text(text("Apply updates the temporary draft. Cancel keeps the original value."))
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button(text("Cancel")) { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button(text("Apply")) {
                    do {
                        _ = try draft.canonicalJSONData(limits: .unbounded)
                        try apply(draft, edit.baseline)
                        dismiss()
                    } catch { self.error = HanlinWorkflowInterfaceText.message(error) }
                }
                .disabled(invalidDraft)
                .accessibilityIdentifier("hanlin-workflow-json-apply")
            }
        }
        .alert(text("Could not apply changes"), isPresented: Binding(
            get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button(text("OK"), role: .cancel) {}
            } message: { Text(verbatim: error ?? "") }
        .alert(text("Rename field"), isPresented: Binding(
            get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
                TextField(text("Field name"), text: $replacement)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                Button(text("Rename")) {
                    perform {
                        guard let name = renaming, case .object(let members) = draft else {
                            throw Editing.EditError.changedValue
                        }
                        setDraft(.object(try Editing.renamingJSONMember(name, to: replacement, in: members)))
                    }
                    renaming = nil
                }
                Button(text("Cancel"), role: .cancel) { renaming = nil }
            }
    }

    @ViewBuilder private var valueFields: some View {
        switch draft {
        case .string(let value):
            Section {
                TextField(text("Text"), text: Binding(
                    get: { if case .string(let current) = draft { return current }; return value },
                    set: { setDraft(.string($0)) }), axis: .vertical)
                    .disabled(invalidJSON)
            }
        case .integer, .number:
            Section {
                TextField(text("Number"), text: Binding(get: { numberText }, set: updateNumber))
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .environment(\.layoutDirection, .leftToRight)
                    .disabled(invalidJSON)
                if invalidNumber { Text(text("Enter a valid JSON number.")).foregroundStyle(.red) }
            }
        case .bool(let value):
            Section {
                Toggle(text("Boolean"), isOn: Binding(
                    get: { if case .bool(let current) = draft { return current }; return value },
                    set: { setDraft(.bool($0)) })).disabled(invalidJSON)
            }
        case .null:
            Section { Text(text("This value is explicitly null.")).foregroundStyle(.secondary) }
        case .object(let members):
            objectFields(members)
        case .array(let items):
            arrayFields(items)
        }
    }

    private func objectFields(_ members: HanlinObject<HanlinJSONValue>) -> some View {
        let rows = members.map { Editing.NamedJSON(name: $0.key, value: $0.value) }
        return Section {
            ForEach(rows) { row in
                NavigationLink {
                    HanlinWorkflowJSONValueEditor(title: row.name, initial: row.value) { candidate, baseline in
                        guard case .object(var current) = draft, let value = current[row.name] else {
                            throw Editing.EditError.changedValue
                        }
                        current[row.name] = try Editing.committing(candidate, expected: baseline, current: value)
                        setDraft(.object(current))
                    }
                } label: {
                    LabeledContent {
                        Text(text(Editing.JSONKind(row.value).rawValue)).foregroundStyle(.secondary)
                    } label: { Text(verbatim: row.name) }
                }
                .contextMenu {
                    Button(text("Rename")) { renaming = row.name; replacement = row.name }
                }
            }
            .onDelete { indices in
                guard !invalidDraft, case .object(var current) = draft else { return }
                for index in indices where rows.indices.contains(index) { current[rows[index].name] = nil }
                setDraft(.object(current))
            }
            TextField(text("Field name"), text: $newKey)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
            Button(text("Add field"), systemImage: "plus") {
                perform {
                    guard case .object(var current) = draft else { throw Editing.EditError.changedValue }
                    guard !current.containsKey(newKey) else { throw Editing.EditError.duplicateName }
                    current[newKey] = .null
                    setDraft(.object(current))
                    newKey = ""
                }
            }
        } header: { Text(text("Object fields")) }
        .disabled(invalidDraft)
    }

    private func arrayFields(_ items: [HanlinJSONValue]) -> some View {
        Section {
            ForEach(items.indices, id: \.self) { index in
                NavigationLink {
                    HanlinWorkflowJSONValueEditor(title: text("Item") + " " + (index + 1).formatted(),
                                                  initial: items[index]) { candidate, baseline in
                        guard case .array(var current) = draft, current.indices.contains(index) else {
                            throw Editing.EditError.changedValue
                        }
                        current[index] = try Editing.committing(candidate, expected: baseline, current: current[index])
                        setDraft(.array(current))
                    }
                } label: {
                    LabeledContent(text("Item") + " " + (index + 1).formatted(),
                                   value: text(Editing.JSONKind(items[index]).rawValue))
                }
                .contextMenu {
                    Button(text("Move earlier"), systemImage: "arrow.up") { moveItem(index, by: -1) }
                        .disabled(index == 0)
                    Button(text("Move later"), systemImage: "arrow.down") { moveItem(index, by: 1) }
                        .disabled(index + 1 == items.count)
                }
            }
            .onDelete { indices in
                guard !invalidDraft, case .array(var current) = draft else { return }
                current.remove(atOffsets: indices)
                setDraft(.array(current))
            }
            Button(text("Add item"), systemImage: "plus") {
                guard case .array(var current) = draft else { return }
                current.append(.null)
                setDraft(.array(current))
            }
        } header: { Text(text("List items")) }
        .disabled(invalidDraft)
    }

    private func moveItem(_ index: Int, by offset: Int) {
        guard !invalidDraft, case .array(var items) = draft,
              items.indices.contains(index), items.indices.contains(index + offset) else { return }
        items.swapAt(index, index + offset)
        setDraft(.array(items))
    }

    private func setDraft(_ value: HanlinJSONValue) {
        edit.value = value
        if let json = try? Editing.jsonText(value) {
            rawJSON = json
            invalidJSON = false
            if Editing.JSONKind(value) == .number { numberText = json }
        } else { invalidJSON = true }
    }

    private func selectKind(_ kind: Editing.JSONKind) {
        guard !invalidDraft else { return }
        let current = Editing.JSONKind(draft)
        guard current != kind else { return }
        savedKinds[current] = draft
        setDraft(savedKinds[kind] ?? kind.initialValue)
        invalidNumber = false
    }

    private func updateNumber(_ text: String) {
        numberText = text
        do {
            let value = try HanlinWorkflowExpressionEditing.number(from: text)
            edit.value = value
            rawJSON = try Editing.jsonText(value)
            invalidNumber = false
        } catch { invalidNumber = true }
    }

    private func updateJSON(_ text: String) {
        rawJSON = text
        do {
            let value = try Editing.json(from: text)
            edit.value = value
            invalidJSON = false
            if Editing.JSONKind(value) == .number { numberText = try Editing.jsonText(value) }
        } catch { invalidJSON = true }
    }

    private func perform(_ body: () throws -> Void) {
        do { try body() } catch { self.error = HanlinWorkflowInterfaceText.message(error) }
    }
}

enum HanlinWorkflowInterfaceText {
    static func string(_ key: String) -> String {
        NSLocalizedString(key, tableName: "WorkflowInterface", bundle: HanlinLocalization.bundle, comment: "")
    }

    static func message(_ error: Error) -> String {
        switch error {
        case HanlinWorkflowInterfaceEditing.EditError.changedValue:
            string("The source changed while this editor was open. Keep this draft or cancel and reopen.")
        case HanlinWorkflowInterfaceEditing.EditError.duplicateName:
            string("A field with this name already exists. Choose another name.")
        case HanlinWorkflowInterfaceEditing.EditError.unsupportedSchema:
            string("Keep this schema in the complete JSON editor. Its original structure is preserved.")
        case HanlinWorkflowInterfaceEditing.EditError.unsupportedRequired:
            string("The existing required keyword needs the complete JSON editor.")
        default:
            string("Could not apply the value. Check its JSON and try again.")
        }
    }
}
