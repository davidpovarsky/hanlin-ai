import SwiftUI
import HanlinHostContracts
import HanlinLocalization

@MainActor
struct HanlinWorkflowVisualValueField: View {
    let title: String
    let key: String
    @Binding var value: HanlinWorkflowValue
    let references: [HanlinWorkflowExpressionReference]
    let validity: (String, Bool) -> Void

    var body: some View {
        HanlinWorkflowVisualField(title: title, key: key, value: $value,
            summary: HanlinWorkflowExpressionText.string(
                HanlinWorkflowExpressionEditing.kind(of: value).rawValue),
            validity: validity) { binding in
                HanlinWorkflowValueEditor(title: title, value: binding, references: references)
            }
    }
}

@MainActor
struct HanlinWorkflowVisualConditionField: View {
    let title: String
    let key: String
    @Binding var condition: HanlinWorkflowCondition
    let references: [HanlinWorkflowExpressionReference]
    let validity: (String, Bool) -> Void

    var body: some View {
        HanlinWorkflowVisualField(title: title, key: key, value: $condition,
            summary: HanlinWorkflowExpressionText.string(
                HanlinWorkflowExpressionEditing.kind(of: condition).rawValue),
            validity: validity) { binding in
                HanlinWorkflowConditionEditor(title: title, condition: binding, references: references)
            }
    }
}

/// Both editing surfaces update the original binding. An unfinished JSON draft
/// must be corrected before visual editing can replace it.
@MainActor
private struct HanlinWorkflowVisualField<Value: Codable & Equatable, Editor: View>: View {
    let title: String
    let key: String
    @Binding var value: Value
    let summary: String
    let validity: (String, Bool) -> Void
    let editor: (Binding<Value>) -> Editor
    @State private var showsJSON = false
    @State private var rawGeneration = UUID()
    @State private var rawValidity: [String: Bool] = [:]

    init(title: String, key: String, value: Binding<Value>, summary: String,
         validity: @escaping (String, Bool) -> Void,
         @ViewBuilder editor: @escaping (Binding<Value>) -> Editor) {
        self.title = title
        self.key = key
        self._value = value
        self.summary = summary
        self.validity = validity
        self.editor = editor
    }

    private var canEditVisually: Bool { rawValidity.values.allSatisfy { $0 } }

    private var visualBinding: Binding<Value> {
        Binding(get: { value }, set: { proposed in
            guard canEditVisually else { return }
            value = proposed
            rawValidity = [:]
            validity(key, true)
            validity(key + "-shape", true)
            rawGeneration = UUID()
        })
    }

    var body: some View {
        NavigationLink {
            editor(visualBinding)
        } label: {
            LabeledContent(HanlinWorkflowFieldText.string("Edit visually"), value: summary)
        }
        .disabled(!canEditVisually)
        .accessibilityIdentifier("hanlin-workflow-visual-field-" + key)

        DisclosureGroup(isExpanded: $showsJSON) {
            HanlinWorkflowCodableField(title, key: key, value: $value) { changedKey, isValid in
                rawValidity[changedKey] = isValid
                validity(changedKey, isValid)
                if !isValid { showsJSON = true }
            }
            .id(rawGeneration)
        } label: {
            Text(HanlinWorkflowFieldText.string("Advanced JSON"))
        }
        .accessibilityIdentifier("hanlin-workflow-advanced-json-" + key)

        if !canEditVisually {
            Text(HanlinWorkflowFieldText.string("Correct the JSON before switching to the visual editor."))
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("hanlin-workflow-visual-field-invalid-json")
        }
    }
}

enum HanlinWorkflowFieldText {
    static func string(_ key: String) -> String {
        NSLocalizedString(key, tableName: "WorkflowExpressionFields",
                          bundle: HanlinLocalization.bundle, comment: "")
    }
}
