import SwiftUI
import HanlinHostContracts
import HanlinPlatformContracts
import HanlinLocalization

/// A temporary native editor for the original expression value. Leaving the
/// screen does not mutate the caller; Apply validates and compares its source.
@MainActor
struct HanlinWorkflowValueEditor: View {
    private typealias Editing = HanlinWorkflowExpressionEditing
    let title: String
    let references: [HanlinWorkflowExpressionReference]
    private let apply: (HanlinWorkflowValue, HanlinWorkflowValue) throws -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var edit: Editing.Draft<HanlinWorkflowValue>
    @State private var savedKinds: [Editing.ValueKind: HanlinWorkflowValue] = [:]
    @State private var newMember = ""
    @State private var renamingMember: String?
    @State private var renamedMember = ""
    @State private var error: String?
    @State private var numberText: String
    @State private var invalidNumber = false
    @State private var invalidJSON = false
    @State private var missingJSON = false
    @State private var literalGeneration = UUID()

    init(title: String, value: Binding<HanlinWorkflowValue>,
         references: [HanlinWorkflowExpressionReference] = []) {
        self.init(title: title, initial: value.wrappedValue, references: references) { candidate, baseline in
            value.wrappedValue = try Editing.committing(candidate, expected: baseline,
                                                       current: value.wrappedValue)
            guard value.wrappedValue == candidate else { throw Editing.EditError.changedValue }
        }
    }

    init(title: String, initial: HanlinWorkflowValue,
         references: [HanlinWorkflowExpressionReference],
         apply: @escaping (HanlinWorkflowValue, HanlinWorkflowValue) throws -> Void) {
        self.title = title
        self.references = HanlinWorkflowExpressionReference.unique(references)
        self.apply = apply
        _edit = State(initialValue: Editing.Draft(initial: initial))
        _numberText = State(initialValue: Self.numberText(initial))
    }

    private var draft: HanlinWorkflowValue {
        get { edit.value }
        nonmutating set { edit.value = newValue }
    }

    private func text(_ key: String) -> String { HanlinWorkflowExpressionText.string(key) }
    private var hasInvalidDraft: Bool { invalidNumber || invalidJSON || missingJSON }

    var body: some View {
        Form {
            Section {
                Picker(text("Expression type"), selection: Binding(
                    get: { Editing.kind(of: draft) }, set: selectKind)) {
                        ForEach(Editing.ValueKind.allCases, id: \.self) {
                            Text(text($0.rawValue)).tag($0)
                        }
                    }
                    .disabled(hasInvalidDraft)
                    .accessibilityIdentifier("hanlin-workflow-value-kind")
            }
            valueFields
            Section {
                Text(text("Apply updates this draft. Save the workflow and its agent to keep the changes."))
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(text("Cancel")) { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(text("Apply")) {
                    do {
                        try Editing.validate(draft)
                        try apply(draft, edit.baseline)
                        dismiss()
                    } catch { self.error = HanlinWorkflowExpressionText.message(for: error) }
                }
                .disabled(hasInvalidDraft)
                .accessibilityIdentifier("hanlin-workflow-value-apply")
            }
        }
        .alert(text("Could not apply changes"), isPresented: Binding(
            get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button(text("OK"), role: .cancel) {}
            } message: { Text(error ?? "") }
        .alert(text("Rename field"), isPresented: Binding(
            get: { renamingMember != nil }, set: { if !$0 { renamingMember = nil } })) {
                TextField(text("Field name"), text: $renamedMember)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button(text("Rename")) {
                    do {
                        guard let original = renamingMember, case .object(let members) = draft else {
                            throw Editing.EditError.changedValue
                        }
                        draft = .object(try Editing.renamingMember(original, to: renamedMember, in: members))
                    } catch { self.error = HanlinWorkflowExpressionText.message(for: error) }
                    renamingMember = nil
                }
                Button(text("Cancel"), role: .cancel) { renamingMember = nil }
            }
    }

    @ViewBuilder private var valueFields: some View {
        switch draft {
        case .literal(let value):
            literalFields(value)
        case .reference(let pointer):
            Section {
                HanlinWorkflowReferenceField(pointer: Binding(
                    get: { if case .reference(let value) = draft { return value }; return pointer },
                    set: { draft = .reference($0) }), references: references)
            }
        case .object(let members):
            objectFields(members)
        case .array(let items):
            arrayFields(items)
        case .template(let value):
            Section {
                TextField(text("Text"), text: Binding(
                    get: { if case .template(let text) = draft { return text }; return value },
                    set: { draft = .template($0) }), axis: .vertical)
                    .accessibilityIdentifier("hanlin-workflow-template-text")
                if !references.isEmpty {
                    Menu(text("Insert reference")) {
                        ForEach(references) { reference in
                            Button(reference.title) {
                                guard case .template(let current) = draft else { return }
                                draft = .template(current + "$" + "{" + reference.pointer + "}")
                            }
                        }
                    }
                }
            } footer: {
                Text(text("Reference placeholders are resolved when the workflow runs."))
            }
        }
    }

    private enum LiteralKind: String, CaseIterable {
        case text = "Text", number = "Number", boolean = "Boolean", null = "Null", json = "Structured JSON"
        init(_ value: HanlinJSONValue) {
            switch value {
            case .string: self = .text
            case .integer, .number: self = .number
            case .bool: self = .boolean
            case .null: self = .null
            case .array, .object: self = .json
            }
        }
        var value: HanlinJSONValue {
            switch self {
            case .text: .string("")
            case .number: .integer(0)
            case .boolean: .bool(false)
            case .null: .null
            case .json: .object([:])
            }
        }
    }

    @ViewBuilder private func literalFields(_ value: HanlinJSONValue) -> some View {
        Section {
            Picker(text("Literal type"), selection: Binding(
                get: { LiteralKind(value) },
                set: { draft = .literal($0.value); resetLiteralInput() })) {
                    ForEach(LiteralKind.allCases, id: \.self) {
                        Text(text($0.rawValue)).tag($0)
                    }
                }
                .disabled(hasInvalidDraft)
            switch value {
            case .string(let string):
                TextField(text("Text"), text: Binding(
                    get: { if case .literal(.string(let current)) = draft { return current }; return string },
                    set: { draft = .literal(.string($0)) }), axis: .vertical)
                    .accessibilityIdentifier("hanlin-workflow-literal-text")
            case .integer, .number:
                TextField(text("Number"), text: Binding(get: { numberText }, set: { raw in
                    numberText = raw
                    do { draft = .literal(try Editing.number(from: raw)); invalidNumber = false }
                    catch { invalidNumber = true }
                }))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .environment(\.layoutDirection, .leftToRight)
                .accessibilityIdentifier("hanlin-workflow-literal-number")
            case .bool(let boolean):
                Toggle(text("Value"), isOn: Binding(
                    get: { if case .literal(.bool(let current)) = draft { return current }; return boolean },
                    set: { draft = .literal(.bool($0)) }))
            case .null:
                Text(text("Null represents no value.")).foregroundStyle(.secondary)
            case .array, .object:
                HanlinAgentJSONField(text("Structured JSON"), key: "workflow-expression-literal",
                    value: Binding(get: {
                        if case .literal(let current) = draft { return current }; return value
                    }, set: { proposed in
                        missingJSON = proposed == nil
                        if let proposed { draft = .literal(proposed) }
                    }), validity: { _, valid in invalidJSON = !valid })
                    .id(literalGeneration)
            }
            if hasInvalidDraft {
                Label(text(invalidNumber ? "Enter a valid JSON number." : "Enter a valid JSON value."),
                      systemImage: "exclamationmark.circle")
                    .foregroundStyle(.red)
                Button(text("Discard invalid edits")) { resetLiteralInput() }
            }
        } header: { Text(text("Literal value")) }
    }

    @ViewBuilder private func objectFields(_ members: [String: HanlinWorkflowValue]) -> some View {
        Section {
            ForEach(members.keys.sorted(), id: \.self) { key in
                if let value = members[key] {
                    NavigationLink {
                        AnyView(HanlinWorkflowValueEditor(title: fieldTitle(key), initial: value,
                            references: references) { candidate, baseline in
                                guard case .object(var current) = draft, current[key] == baseline else {
                                    throw Editing.EditError.changedValue
                                }
                                current[key] = candidate
                                draft = .object(current)
                            })
                    } label: {
                        LabeledContent(fieldTitle(key), value: text(Editing.kind(of: value).rawValue))
                    }
                    .contextMenu {
                        Button(text("Rename")) { renamedMember = key; renamingMember = key }
                        Button(text("Delete"), role: .destructive) {
                            guard case .object(var current) = draft else { return }
                            current.removeValue(forKey: key); draft = .object(current)
                        }
                    }
                }
            }
            .onDelete { offsets in
                guard case .object(var current) = draft else { return }
                let keys = members.keys.sorted()
                for index in offsets where keys.indices.contains(index) { current.removeValue(forKey: keys[index]) }
                draft = .object(current)
            }
            TextField(text("Field name"), text: $newMember)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .accessibilityIdentifier("hanlin-workflow-new-field")
            Button(text("Add field")) {
                do {
                    guard case .object(let current) = draft else { throw Editing.EditError.changedValue }
                    draft = .object(try Editing.addingMember(named: newMember, to: current))
                    newMember = ""
                } catch { self.error = HanlinWorkflowExpressionText.message(for: error) }
            }
            .accessibilityIdentifier("hanlin-workflow-add-field")
        } header: { Text(text("Fields")) }
        footer: { Text(text("Field names are exact, including spaces. Each field can use its own expression.")) }
    }

    @ViewBuilder private func arrayFields(_ items: [HanlinWorkflowValue]) -> some View {
        Section {
            ForEach(items.indices, id: \.self) { index in
                let expected = items[index]
                NavigationLink {
                    AnyView(HanlinWorkflowValueEditor(title: text("Item") + " " + (index + 1).formatted(),
                        initial: expected, references: references) { candidate, baseline in
                            guard case .array(var current) = draft, current.indices.contains(index),
                                  current[index] == baseline else { throw Editing.EditError.changedValue }
                            current[index] = candidate; draft = .array(current)
                        })
                } label: {
                    LabeledContent(text("Item") + " " + (index + 1).formatted(),
                        value: text(Editing.kind(of: expected).rawValue))
                }
            }
            .onDelete { offsets in
                guard case .array(var current) = draft else { return }
                current.remove(atOffsets: offsets); draft = .array(current)
            }
            .onMove { offsets, destination in
                guard case .array(var current) = draft else { return }
                current.move(fromOffsets: offsets, toOffset: destination); draft = .array(current)
            }
            Button(text("Add item")) {
                guard case .array(var current) = draft else { return }
                current.append(.literal(.string(""))); draft = .array(current)
            }
            .accessibilityIdentifier("hanlin-workflow-add-item")
            if !items.isEmpty { EditButton() }
        } header: { Text(text("Items")) }
        footer: { Text(text("Items are resolved in their listed order.")) }
    }

    private func fieldTitle(_ key: String) -> String { key.isEmpty ? text("Empty field name") : key }

    private func selectKind(_ kind: Editing.ValueKind) {
        let current = Editing.kind(of: draft)
        guard current != kind else { return }
        savedKinds[current] = draft
        draft = savedKinds[kind] ?? Editing.initialValue(kind)
        resetLiteralInput()
    }

    private func resetLiteralInput() {
        invalidNumber = false; invalidJSON = false; missingJSON = false
        numberText = Self.numberText(draft)
        literalGeneration = UUID()
    }

    private static func numberText(_ value: HanlinWorkflowValue) -> String {
        guard case .literal(let json) = value,
              let data = try? json.canonicalJSONData(limits: .unbounded) else { return "" }
        return String(decoding: data, as: UTF8.self)
    }
}

@MainActor
struct HanlinWorkflowReferenceField: View {
    @Binding var pointer: String
    let references: [HanlinWorkflowExpressionReference]

    var body: some View {
        TextField(HanlinWorkflowExpressionText.string("Reference path"), text: $pointer, axis: .vertical)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .font(.body.monospaced())
            .environment(\.layoutDirection, .leftToRight)
            .accessibilityIdentifier("hanlin-workflow-reference-path")
        if !references.isEmpty {
            Menu(HanlinWorkflowExpressionText.string("Choose reference")) {
                ForEach(references) { reference in
                    Button(reference.title) { pointer = reference.pointer }
                }
            }
        }
        Text(HanlinWorkflowExpressionText.string("Use a JSON pointer. An empty path refers to the complete workflow context."))
            .font(.caption).foregroundStyle(.secondary)
    }
}

enum HanlinWorkflowExpressionText {
    static func string(_ key: String) -> String {
        String(localized: String.LocalizationValue(key), table: "WorkflowExpressions",
               bundle: HanlinLocalization.bundle)
    }

    static func message(for error: Error) -> String {
        guard let error = error as? HanlinWorkflowExpressionEditing.EditError else {
            return error.localizedDescription
        }
        switch error {
        case .invalidReference(let pointer):
            return string("Use a valid JSON pointer. Escape ~ as ~0 and / inside a field name as ~1.") + "\n" + pointer
        case .invalidTemplate:
            return string("Close every reference placeholder with a closing brace.")
        case .invalidLiteral:
            return string("Enter a valid JSON value.")
        case .invalidNumber:
            return string("Enter a valid JSON number.")
        case .duplicateMember(let name):
            return string("A field with this name already exists.") + "\n" + name
        case .changedValue:
            return string("This expression changed while you were editing. Reopen it before applying changes.")
        }
    }
}
