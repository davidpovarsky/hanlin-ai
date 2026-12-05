import SwiftUI
import HanlinHostContracts
import HanlinPlatformContracts

/// Edits the existing condition algebra without executing an action or changing
/// the caller until a validated, source-matched Apply.
@MainActor
struct HanlinWorkflowConditionEditor: View {
    private typealias Editing = HanlinWorkflowExpressionEditing
    let title: String
    let references: [HanlinWorkflowExpressionReference]
    private let apply: (HanlinWorkflowCondition, HanlinWorkflowCondition) throws -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var edit: Editing.Draft<HanlinWorkflowCondition>
    @State private var savedKinds: [Editing.ConditionKind: HanlinWorkflowCondition] = [:]
    @State private var error: String?

    init(title: String, condition: Binding<HanlinWorkflowCondition>,
         references: [HanlinWorkflowExpressionReference] = []) {
        self.init(title: title, initial: condition.wrappedValue, references: references) { candidate, baseline in
            condition.wrappedValue = try Editing.committing(candidate, expected: baseline,
                                                           current: condition.wrappedValue)
            guard condition.wrappedValue == candidate else { throw Editing.EditError.changedValue }
        }
    }

    init(title: String, initial: HanlinWorkflowCondition,
         references: [HanlinWorkflowExpressionReference],
         apply: @escaping (HanlinWorkflowCondition, HanlinWorkflowCondition) throws -> Void) {
        self.title = title
        self.references = HanlinWorkflowExpressionReference.unique(references)
        self.apply = apply
        _edit = State(initialValue: Editing.Draft(initial: initial))
    }

    private var draft: HanlinWorkflowCondition {
        get { edit.value }
        nonmutating set { edit.value = newValue }
    }

    private func text(_ key: String) -> String { HanlinWorkflowExpressionText.string(key) }

    var body: some View {
        Form {
            Section {
                Picker(text("Condition type"), selection: Binding(
                    get: { Editing.kind(of: draft) }, set: selectKind)) {
                        ForEach(Editing.ConditionKind.allCases, id: \.self) {
                            Text(text($0.rawValue)).tag($0)
                        }
                    }
                    .accessibilityIdentifier("hanlin-workflow-condition-kind")
            }
            conditionFields
            Section {
                Text(text("Apply updates this draft. Save the workflow and its agent to keep the changes."))
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button(text("Cancel")) { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button(text("Apply")) {
                    do {
                        try Editing.validate(draft)
                        try apply(draft, edit.baseline)
                        dismiss()
                    } catch { self.error = HanlinWorkflowExpressionText.message(for: error) }
                }
                .accessibilityIdentifier("hanlin-workflow-condition-apply")
            }
        }
        .alert(text("Could not apply changes"), isPresented: Binding(
            get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button(text("OK"), role: .cancel) {}
            } message: { Text(error ?? "") }
    }

    @ViewBuilder private var conditionFields: some View {
        switch draft {
        case .equals(let left, let right):
            Section {
                NavigationLink {
                    HanlinWorkflowValueEditor(title: text("Left value"), initial: left,
                        references: references) { candidate, baseline in
                            guard case .equals(let current, let other) = draft, current == baseline else {
                                throw Editing.EditError.changedValue
                            }
                            draft = .equals(candidate, other)
                        }
                } label: {
                    LabeledContent(text("Left value"), value: text(Editing.kind(of: left).rawValue))
                }
                NavigationLink {
                    HanlinWorkflowValueEditor(title: text("Right value"), initial: right,
                        references: references) { candidate, baseline in
                            guard case .equals(let other, let current) = draft, current == baseline else {
                                throw Editing.EditError.changedValue
                            }
                            draft = .equals(other, candidate)
                        }
                } label: {
                    LabeledContent(text("Right value"), value: text(Editing.kind(of: right).rawValue))
                }
            } footer: {
                Text(text("The workflow compares the resolved values, including their types."))
            }
        case .exists(let pointer):
            Section {
                HanlinWorkflowReferenceField(pointer: Binding(
                    get: { if case .exists(let current) = draft { return current }; return pointer },
                    set: { draft = .exists($0) }), references: references)
            } footer: {
                Text(text("This checks whether the reference can be resolved when the workflow runs."))
            }
        case .all(let conditions):
            listFields(conditions, all: true)
        case .any(let conditions):
            listFields(conditions, all: false)
        case .not(let condition):
            Section {
                NavigationLink {
                    AnyView(HanlinWorkflowConditionEditor(title: text("Condition to invert"),
                        initial: condition, references: references) { candidate, baseline in
                            guard case .not(let current) = draft, current == baseline else {
                                throw Editing.EditError.changedValue
                            }
                            draft = .not(candidate)
                        })
                } label: {
                    LabeledContent(text("Condition to invert"), value: text(Editing.kind(of: condition).rawValue))
                }
            } footer: {
                Text(text("The result is true when the nested condition is false."))
            }
        }
    }

    @ViewBuilder private func listFields(_ conditions: [HanlinWorkflowCondition], all: Bool) -> some View {
        Section {
            ForEach(conditions.indices, id: \.self) { index in
                let expected = conditions[index]
                NavigationLink {
                    AnyView(HanlinWorkflowConditionEditor(
                        title: text("Condition") + " " + (index + 1).formatted(), initial: expected,
                        references: references) { candidate, baseline in
                            var current = try currentConditions(all: all)
                            guard current.indices.contains(index), current[index] == baseline else {
                                throw Editing.EditError.changedValue
                            }
                            current[index] = candidate
                            draft = all ? .all(current) : .any(current)
                        })
                } label: {
                    LabeledContent(text("Condition") + " " + (index + 1).formatted(),
                        value: text(Editing.kind(of: expected).rawValue))
                }
            }
            .onDelete { offsets in
                do {
                    var current = try currentConditions(all: all)
                    current.remove(atOffsets: offsets)
                    draft = all ? .all(current) : .any(current)
                } catch { self.error = HanlinWorkflowExpressionText.message(for: error) }
            }
            .onMove { offsets, destination in
                do {
                    var current = try currentConditions(all: all)
                    current.move(fromOffsets: offsets, toOffset: destination)
                    draft = all ? .all(current) : .any(current)
                } catch { self.error = HanlinWorkflowExpressionText.message(for: error) }
            }
            Button(text("Add condition")) {
                do {
                    var current = try currentConditions(all: all)
                    current.append(.exists(""))
                    draft = all ? .all(current) : .any(current)
                } catch { self.error = HanlinWorkflowExpressionText.message(for: error) }
            }
            .accessibilityIdentifier("hanlin-workflow-add-condition")
            if !conditions.isEmpty { EditButton() }
        } header: { Text(text("Conditions")) }
        footer: {
            Text(text(all
                ? "All nested conditions must be true. An empty group is true."
                : "At least one nested condition must be true. An empty group is false."))
        }
    }

    private func currentConditions(all: Bool) throws -> [HanlinWorkflowCondition] {
        switch draft {
        case .all(let values) where all: return values
        case .any(let values) where !all: return values
        default: throw Editing.EditError.changedValue
        }
    }

    private func selectKind(_ kind: Editing.ConditionKind) {
        let current = Editing.kind(of: draft)
        guard current != kind else { return }
        savedKinds[current] = draft
        draft = savedKinds[kind] ?? Editing.initialCondition(kind)
    }
}
