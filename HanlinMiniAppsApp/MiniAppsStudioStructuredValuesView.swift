import Foundation
import HanlinLocalization
import SwiftUI

private struct StudioStructuredContext {
    let snapshot: MiniAppsVisualStructuredValues
    let source: String
    let properties: [MiniAppsVisualStructuredValues.Property]
}

private struct StudioStructuredSelection: Identifiable {
    var id: String { property.id }
    let context: StudioStructuredContext
    let property: MiniAppsVisualStructuredValues.Property
}

@MainActor
struct MiniAppsStudioStructuredValuesView: View {
    @Bindable var project: MiniAppsStudioProject
    @Environment(\.dismiss) private var dismiss
    @State private var context: StudioStructuredContext?
    @State private var selected: StudioStructuredSelection?
    @State private var isLoading = true
    @State private var failure: String?
    @State private var refreshID = UUID()

    private struct Request: Hashable {
        let file: String?
        let version: Int
        let position: Int
        let refreshID: UUID
    }

    private var request: Request {
        .init(file: project.selectedPath, version: project.version,
              position: project.selection.location, refreshID: refreshID)
    }

    var body: some View {
        if project.engine == "nativescript" {
            MiniAppsStudioNativeValuesView(project: project)
        } else {
            expoBody
        }
    }

    private var expoBody: some View {
        NavigationStack {
            Group {
                if isLoading {
                    ProgressView(studioStructuredText("Reading typed data…"))
                } else if let failure {
                    ContentUnavailableView {
                        Label(studioStructuredText("Data unavailable"), systemImage: "list.bullet.rectangle")
                    } description: {
                        Text(failure)
                    } actions: {
                        Button(studioStructuredText("Try again")) { refreshID = UUID() }
                    }
                } else if let context {
                    properties(context)
                }
            }
            .navigationTitle(studioStructuredText("Data and options"))
            .navigationBarTitleDisplayMode(.inline)
            .accessibilityIdentifier("miniapps-studio-structured-values")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(studioStructuredText("Done")) { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button(studioStructuredText("Refresh"), systemImage: "arrow.clockwise") { refreshID = UUID() }
                        .disabled(project.isBusy || isLoading)
                }
            }
            .sheet(item: $selected) { selection in
                MiniAppsStudioStructuredValueEditor(project: project, selection: selection, onApplied: {
                    selected = nil
                    dismiss()
                })
            }
            .task(id: request) {
                isLoading = true
                context = nil
                failure = nil
                do {
                    let loaded = try await project.loadVisualStructuredValues()
                    try Task.checkCancellation()
                    guard let file = project.selectedPath else { throw MiniAppsVisualStructuredValues.Failure.staleSource }
                    let properties = try loaded.snapshot.validatedProperties(source: project.text, file: file,
                        version: project.version, engine: project.engine)
                    context = .init(snapshot: loaded.snapshot, source: loaded.source, properties: properties)
                    isLoading = false
                } catch is CancellationError {
                } catch {
                    guard !Task.isCancelled else { return }
                    failure = studioStructuredText("Select a complete original Expo component, then refresh. Spread attributes and unresolved types remain in the source editor.")
                    isLoading = false
                }
            }
        }
    }

    private func properties(_ context: StudioStructuredContext) -> some View {
        Form {
            if context.properties.isEmpty {
                Section {
                    Text(studioStructuredText("This selection has no editable arrays or records."))
                        .foregroundStyle(.secondary)
                }
            } else {
                Section {
                    ForEach(context.properties) { property in
                        Button {
                            selected = .init(context: context, property: property)
                        } label: {
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(verbatim: property.name).foregroundStyle(.primary)
                                    Text(verbatim: property.type).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                                }
                                Spacer()
                                Text(property.mode == "insert" ? studioStructuredText("Add") : studioStructuredText("Edit"))
                            }
                        }
                        .disabled(project.isBusy)
                        .accessibilityIdentifier("miniapps-structured-property-" + property.id)
                    }
                } header: {
                    Text(verbatim: context.snapshot.context.selection?.name ?? "")
                } footer: {
                    Text(studioStructuredText("Edit explicit data and options from the original component type. Apply saves one verified source edit."))
                }
            }
            if !context.snapshot.unsupportedProperties.isEmpty {
                Section(studioStructuredText("Read only")) {
                    ForEach(context.snapshot.unsupportedProperties) { property in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(verbatim: property.name)
                            Text(studioStructuredText("Dynamic expressions and unsupported types stay in the source editor."))
                                .font(.caption).foregroundStyle(.secondary)
                            Text(verbatim: property.reason).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }
}

@MainActor
private struct MiniAppsStudioStructuredValueEditor: View {
    @Bindable var project: MiniAppsStudioProject
    let onApplied: @MainActor () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var selection: StudioStructuredSelection
    @State private var draft: MiniAppsStructuredValueDraft
    @State private var applyID: UUID?
    @State private var failure: String?

    init(project: MiniAppsStudioProject, selection: StudioStructuredSelection,
         onApplied: @escaping @MainActor () -> Void) {
        self.project = project
        self.onApplied = onApplied
        // The opening source and local edits survive any parent refresh.
        _selection = State(initialValue: selection)
        _draft = State(initialValue: .init(schema: selection.property.schema, value: selection.property.value))
    }

    private var value: MiniAppsVisualStructuredValues.Value? { try? draft.wireValue() }
    private var canApply: Bool {
        guard !project.isBusy, applyID == nil, let value else { return false }
        return selection.property.value?.same(as: value) != true
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    MiniAppsStructuredDraftEditor(draft: $draft, label: selection.property.name, canOmit: false)
                } footer: {
                    Text(studioStructuredText("Required fields need a value. Optional fields may be omitted; omission is different from null."))
                }
                if !selection.property.documentation.isEmpty {
                    Section(studioStructuredText("Documentation")) {
                        Text(verbatim: selection.property.documentation).textSelection(.enabled)
                    }
                }
                Section {
                    Text(studioStructuredText("Up to 128 rows per array. Larger or dynamic values remain in the source editor."))
                    if value == nil {
                        Label(studioStructuredText("Complete the typed fields before applying."),
                              systemImage: "exclamationmark.circle")
                            .foregroundStyle(.secondary)
                            .accessibilityIdentifier("miniapps-structured-incomplete")
                    }
                }
                if let failure {
                    Section(studioStructuredText("Could not apply")) {
                        Text(failure).textSelection(.enabled)
                    }
                }
            }
            .disabled(applyID != nil)
            .navigationTitle(Text(verbatim: selection.property.name))
            .navigationBarTitleDisplayMode(.inline)
            .interactiveDismissDisabled(applyID != nil)
            .accessibilityIdentifier("miniapps-structured-editor")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(studioStructuredText("Cancel")) { dismiss() }.disabled(applyID != nil)
                }
                ToolbarItem(placement: .confirmationAction) {
                    if applyID != nil { ProgressView() }
                    else {
                        Button(studioStructuredText("Apply")) { failure = nil; applyID = UUID() }
                            .disabled(!canApply)
                            .accessibilityIdentifier("miniapps-structured-apply")
                    }
                }
            }
            .task(id: applyID) {
                guard applyID != nil else { return }
                defer { applyID = nil }
                do {
                    let value = try draft.wireValue()
                    try await project.applyVisualStructuredValue(propertyID: selection.property.id, value: value,
                        snapshot: selection.context.snapshot, source: selection.context.source)
                    try Task.checkCancellation()
                    onApplied()
                } catch is CancellationError {
                } catch MiniAppsVisualStructuredValues.Failure.rejected(let message) {
                    guard !Task.isCancelled else { return }
                    failure = message ?? studioStructuredText("The original compiler rejected this value.")
                } catch {
                    guard !Task.isCancelled else { return }
                    failure = studioStructuredText("The value could not be saved. Check the typed fields or reopen this editor for the current source.")
                }
            }
        }
    }
}

@MainActor
struct MiniAppsStructuredDraftEditor: View {
    @Binding var draft: MiniAppsStructuredValueDraft
    let label: String
    let canOmit: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: label).font(.headline)
                Spacer()
                if canOmit, draft.schema.kind != "unsupported" {
                    Toggle(studioStructuredText("Include"), isOn: $draft.isSet)
                        .labelsHidden()
                        .accessibilityLabel(studioStructuredText("Include"))
                        .accessibilityValue(Text(verbatim: label))
                } else if !canOmit {
                    Text(studioStructuredText("Required")).font(.caption).foregroundStyle(.secondary)
                }
            }
            Text(verbatim: draft.schema.type).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
            if draft.schema.kind == "unsupported" {
                Label(studioStructuredText("Edit this type in the source editor."), systemImage: "lock")
                    .font(.caption).foregroundStyle(.secondary)
            } else if !draft.isSet {
                if !canOmit {
                    Button(studioStructuredText("Set value")) { draft.isSet = true }
                        .accessibilityIdentifier("miniapps-structured-set-" + draft.id.uuidString)
                } else {
                    Text(studioStructuredText("Omitted")).font(.caption).foregroundStyle(.secondary)
                }
            } else {
                switch draft.schema.kind {
                case "scalar": scalar
                case "array": array
                case "record": record
                default: EmptyView()
                }
            }
        }
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private var scalar: some View {
        if let kinds = draft.schema.kinds, kinds.count > 1 {
            Picker(studioStructuredText("Value type"), selection: $draft.scalarKind) {
                Text(studioStructuredText("Choose type")).tag(nil as String?)
                ForEach(kinds, id: \.self) { kind in
                    Text(studioStructuredKind(kind)).tag(Optional(kind))
                }
            }
        }
        if let kind = draft.scalarKind {
            if draft.schema.broadKinds?.contains(kind) != true {
                Menu {
                    ForEach(Array((draft.schema.choices ?? []).enumerated()), id: \.offset) { _, choice in
                        if MiniAppsVisualStructuredValues.Schema.scalarKind(choice) == kind {
                            Button(studioStructuredScalar(choice)) { draft.choose(choice) }
                        }
                    }
                } label: {
                    LabeledContent(studioStructuredText("Allowed value"),
                                   value: scalarSummary)
                }
            } else if kind == "boolean" {
                Toggle(studioStructuredText("Value"), isOn: $draft.boolean)
            } else {
                TextField(studioStructuredText("Value"), text: $draft.text, axis: .vertical)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .accessibilityIdentifier("miniapps-structured-value-" + draft.id.uuidString)
                if kind == "number", (try? draft.wireValue()) == nil {
                    Text(studioStructuredText("Enter a finite number that can be represented exactly."))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        if draft.schema.unsupportedBranches?.isEmpty == false {
            Text(studioStructuredText("Other branches of this original type require source editing."))
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private var scalarSummary: String {
        guard let value = try? draft.wireValue(), let scalar = value.scalar else {
            return studioStructuredText("Choose value")
        }
        return studioStructuredScalar(scalar)
    }

    private var array: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach($draft.items) { $item in
                GroupBox {
                    VStack(alignment: .leading, spacing: 8) {
                        AnyView(MiniAppsStructuredDraftEditor(draft: $item,
                            label: studioStructuredRowLabel((draft.items.firstIndex(where: { $0.id == item.id }) ?? 0) + 1),
                            canOmit: false))
                        Button(studioStructuredText("Remove row"), role: .destructive) {
                            draft.items.removeAll { $0.id == item.id }
                        }
                        .accessibilityIdentifier("miniapps-structured-remove-" + item.id.uuidString)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            if draft.items.isEmpty {
                Text(studioStructuredText("No rows yet")).foregroundStyle(.secondary)
            }
            Button(studioStructuredText("Add row"), systemImage: "plus") { draft.addRow() }
                .disabled(draft.items.count >= MiniAppsVisualStructuredValues.Limits.supported.arrayRows)
                .accessibilityIdentifier("miniapps-structured-add-row-" + draft.id.uuidString)
        }
    }

    private var record: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach($draft.members) { $member in
                GroupBox {
                    VStack(alignment: .leading, spacing: 6) {
                        AnyView(MiniAppsStructuredDraftEditor(draft: $member.draft, label: member.name,
                                                             canOmit: !member.required))
                        if !member.documentation.isEmpty {
                            Text(verbatim: member.documentation).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }
}

extension MiniAppsStudioProject {
    struct LoadedVisualStructuredValues {
        let snapshot: MiniAppsVisualStructuredValues
        let source: String
    }

    func loadVisualStructuredValues() async throws -> LoadedVisualStructuredValues {
        guard let file = selectedPath, engine == "expo",
              ["ts", "tsx", "js", "jsx", "mjs", "cts", "mts"].contains((file as NSString).pathExtension) else {
            throw MiniAppsVisualStructuredValues.Failure.unavailable(nil)
        }
        let source = text
        let revision = version
        let result = try await AppRuntimeCore.shared.node.inspectMiniAppSource(
            project: authoringRoot, engine: engine, file: file, source: source,
            position: min(selection.location, source.utf16.count), version: revision,
            includeVisualStructuredValues: true)
        try Task.checkCancellation()
        let response = try JSONDecoder().decode(MiniAppsVisualStructuredValues.Response.self, from: JSONEncoder().encode(result))
        guard let snapshot = response.visualStructuredValues, let file = selectedPath else {
            throw MiniAppsVisualStructuredValues.Failure.unavailable(nil)
        }
        _ = try snapshot.validatedProperties(source: text, file: file, version: version, engine: engine)
        return .init(snapshot: snapshot, source: source)
    }

    func applyVisualStructuredValue(propertyID: String, value: MiniAppsVisualStructuredValues.Value,
                                    snapshot: MiniAppsVisualStructuredValues, source original: String) async throws {
        guard let file = selectedPath, let selection = snapshot.context.selection else {
            throw MiniAppsVisualStructuredValues.Failure.staleSource
        }
        let request = try snapshot.editRequest(propertyID: propertyID, value: value, source: original,
            file: file, version: version, engine: engine)
        let json = try JSONDecoder().decode(RuntimeJSONValue.self, from: JSONEncoder().encode(request))
        try await applyInspectedSourceEdit(file: file, source: original, version: snapshot.context.version, fetch: {
            let result = try await AppRuntimeCore.shared.node.inspectMiniAppSource(
                project: authoringRoot, engine: engine, file: file, source: original,
                position: selection.start, version: snapshot.context.version, visualStructuredValuesEdit: json)
            return try JSONDecoder().decode(MiniAppsVisualStructuredValues.Response.self, from: JSONEncoder().encode(result))
        }, validate: { response in
            try snapshot.validatedProposal(response, propertyID: propertyID, value: value, source: original,
                file: file, version: snapshot.context.version, engine: engine)
        })
    }
}

private func studioStructuredKind(_ kind: String) -> String {
    switch kind {
    case "string": studioStructuredText("Text")
    case "number": studioStructuredText("Number")
    case "boolean": studioStructuredText("Boolean")
    default: kind
    }
}

private func studioStructuredScalar(_ value: RuntimeJSONValue) -> String {
    switch value {
    case .string(let value): value.isEmpty ? studioStructuredText("Empty text") : value
    case .number(let value): String(value)
    case .boolean(let value): value ? studioStructuredText("True") : studioStructuredText("False")
    default: studioStructuredText("Choose value")
    }
}

private func studioStructuredRowLabel(_ number: Int) -> String {
    String(format: studioStructuredText("Row %lld"), locale: Locale.current, Int64(number))
}

func studioStructuredText(_ key: String.LocalizationValue) -> String {
    String(localized: key, table: "MiniAppsVisualStructuredValues", bundle: HanlinLocalization.bundle)
}
