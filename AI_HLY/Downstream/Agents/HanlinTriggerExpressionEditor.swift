import SwiftUI
import HanlinHostContracts
import HanlinLocalization

enum HanlinTriggerExpressionText {
    static func string(_ key: String) -> String {
        String(localized: String.LocalizationValue(key), table: "TriggerExpressions",
               bundle: HanlinLocalization.bundle)
    }
}

/// Reuses the original expression editors; Apply changes only the caller's
/// temporary trigger draft. It never enables, queues or executes a trigger.
@MainActor
struct HanlinTriggerExpressionEditor: View {
    private typealias Editing = HanlinTriggerExpressionEditing
    private let apply: (Editing.Draft) throws -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var edit: Editing.Draft
    @State private var rememberedFilter: HanlinWorkflowCondition?
    @State private var rememberedTask: HanlinWorkflowValue?
    @State private var error: String?

    init(context: HanlinTriggerExpressionEditing.Context,
         apply: @escaping (HanlinTriggerExpressionEditing.Draft) throws -> Void) {
        self.apply = apply
        _edit = State(initialValue: Editing.Draft(context))
        _rememberedFilter = State(initialValue: context.definition.filter)
        _rememberedTask = State(initialValue: context.definition.task)
    }

    private func text(_ key: String) -> String { HanlinTriggerExpressionText.string(key) }
    private var references: [HanlinWorkflowExpressionReference] {
        Editing.references.map { .init(title: text($0.title), pointer: $0.pointer) }
    }
    private func kind(_ value: HanlinWorkflowValue) -> String {
        HanlinWorkflowExpressionText.string(HanlinWorkflowExpressionEditing.kind(of: value).rawValue)
    }
    private func kind(_ condition: HanlinWorkflowCondition) -> String {
        HanlinWorkflowExpressionText.string(HanlinWorkflowExpressionEditing.kind(of: condition).rawValue)
    }

    var body: some View {
        Form {
            Section {
                LabeledContent(text("Event kind"),
                               value: HanlinTriggerText.event(edit.baseline.definition.eventKind))
                Text(text("References use the observed event. A payload value does not grant permission to run an action."))
                    .foregroundStyle(.secondary)
            }
            Section {
                Toggle(text("Include a filter"), isOn: Binding(
                    get: { edit.filter != nil },
                    set: { included in
                        if included {
                            edit.filter = rememberedFilter ?? .exists("/event/payload")
                        } else {
                            rememberedFilter = edit.filter
                            edit.filter = nil
                        }
                    }))
                .accessibilityIdentifier("hanlin-trigger-expression-filter-enabled")
                if let filter = edit.filter {
                    NavigationLink {
                        HanlinWorkflowConditionEditor(title: text("Filter"), initial: filter,
                            references: references) { candidate, baseline in
                                edit.filter = try Editing.replacing(Optional(candidate),
                                    expected: Optional(baseline), current: edit.filter)
                            }
                    } label: {
                        LabeledContent(text("Edit filter"), value: kind(filter))
                    }
                    .accessibilityIdentifier("hanlin-trigger-expression-filter")
                }
            } header: { Text(text("Filter")) }
            footer: { Text(text("Without a filter, matching event kinds and sources are handled by the original trigger.")) }

            Section {
                NavigationLink {
                    HanlinWorkflowValueEditor(title: text("Input mapping"), initial: edit.inputs,
                        references: references) { candidate, baseline in
                            edit.inputs = try Editing.replacing(candidate, expected: baseline,
                                                               current: edit.inputs)
                        }
                } label: {
                    LabeledContent(text("Edit input mapping"), value: kind(edit.inputs))
                }
                .accessibilityIdentifier("hanlin-trigger-expression-inputs")
            } header: { Text(text("Input mapping")) }
            footer: { Text(text("Map event values to the original agent or workflow inputs.")) }

            Section {
                Toggle(text("Include a task expression"), isOn: Binding(
                    get: { edit.task != nil },
                    set: { included in
                        if included {
                            edit.task = rememberedTask ?? .reference("/event/payload/task")
                        } else {
                            rememberedTask = edit.task
                            edit.task = nil
                        }
                    }))
                .accessibilityIdentifier("hanlin-trigger-expression-task-enabled")
                if let task = edit.task {
                    NavigationLink {
                        HanlinWorkflowValueEditor(title: text("Task expression"), initial: task,
                            references: references) { candidate, baseline in
                                edit.task = try Editing.replacing(Optional(candidate),
                                    expected: Optional(baseline), current: edit.task)
                            }
                    } label: {
                        LabeledContent(text("Edit task expression"), value: kind(task))
                    }
                    .accessibilityIdentifier("hanlin-trigger-expression-task")
                }
            } header: { Text(text("Task expression")) }
            footer: { Text(text("An agent target requires a task expression. The original trigger save validates the complete definition.")) }

            Section {
                Text(text("Apply updates this trigger draft. Save the trigger and its agent to keep the changes."))
                    .foregroundStyle(.secondary)
                Text(text("Cancel keeps the original draft. Advanced JSON remains available in the trigger editor."))
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle(text("Edit trigger expressions"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(text("Cancel")) { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(text("Apply")) {
                    do {
                        try apply(edit)
                        dismiss()
                    } catch {
                        switch error {
                        case Editing.EditError.changedContext, Editing.EditError.changedExpression:
                            self.error = text("The trigger or its agent changed. Your draft is kept. Cancel and reopen to edit the current version.")
                        case Editing.EditError.invalidRawDraft:
                            self.error = text("An expression or complete trigger JSON draft is invalid. Keep it and correct it before applying visual edits.")
                        default:
                            self.error = text("An expression could not be applied. Check references and values; your draft is kept.")
                        }
                    }
                }
                .accessibilityIdentifier("hanlin-trigger-expression-apply")
            }
        }
        .alert(text("Could not apply expressions"), isPresented: Binding(
            get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button(text("OK"), role: .cancel) {}
            } message: { Text(error ?? "") }
    }
}
