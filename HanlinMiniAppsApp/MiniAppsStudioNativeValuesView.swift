import Foundation
import HanlinLocalization
import SwiftUI

private struct StudioNativeValuesContext {
    let snapshot: MiniAppsVisualNativeValues
    let source: String
    let owner: MiniAppsStudioProject
    let property: MiniAppsVisualNativeValues.Property?
}

private struct StudioNativeValuesSelection: Identifiable {
    var id: String { property.id }
    let context: StudioNativeValuesContext
    let property: MiniAppsVisualNativeValues.Property
}

@MainActor
struct MiniAppsStudioNativeValuesView: View {
    @Bindable var project: MiniAppsStudioProject
    @Environment(\.dismiss) private var dismiss
    @State private var context: StudioNativeValuesContext?
    @State private var selected: StudioNativeValuesSelection?
    @State private var isLoading = true
    @State private var failure: String?
    @State private var refreshID = UUID()

    private struct Request: Hashable {
        let ownerID: ObjectIdentifier
        let file: String?
        let version: Int
        let position: Int
        let refreshID: UUID
    }

    private var request: Request {
        .init(ownerID: ObjectIdentifier(project), file: project.selectedPath, version: project.version,
              position: project.selection.location, refreshID: refreshID)
    }

    var body: some View {
        NavigationStack {
            Group {
                if isLoading {
                    ProgressView(studioNativeValuesText("Reading property alternatives…"))
                } else if let failure {
                    ContentUnavailableView {
                        Label(studioNativeValuesText("Property unavailable"), systemImage: "slider.horizontal.3")
                    } description: {
                        Text(failure)
                    } actions: {
                        Button(studioNativeValuesText("Try again")) { refreshID = UUID() }
                    }
                } else if let context {
                    property(context)
                }
            }
            .navigationTitle(studioNativeValuesText("Data and options"))
            .navigationBarTitleDisplayMode(.inline)
            .accessibilityIdentifier("miniapps-studio-native-values")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(studioNativeValuesText("Done")) { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button(studioNativeValuesText("Refresh"), systemImage: "arrow.clockwise") { refreshID = UUID() }
                        .disabled(project.isBusy || isLoading)
                }
            }
            .sheet(item: $selected) { selection in
                MiniAppsStudioNativeValueEditor(project: project, selection: selection, onApplied: {
                    selected = nil
                    dismiss()
                })
            }
            .task(id: request) {
                let openingOwner = project
                isLoading = true
                context = nil
                failure = nil
                do {
                    let loaded = try await openingOwner.loadVisualNativeValues()
                    try Task.checkCancellation()
                    guard project === openingOwner else { return }
                    guard let file = project.selectedPath else { throw MiniAppsVisualNativeValues.Failure.staleSource }
                    let property = try loaded.snapshot.validatedProperty(source: project.text, file: file,
                        version: project.version, engine: project.engine)
                    context = .init(snapshot: loaded.snapshot, source: loaded.source, owner: openingOwner, property: property)
                    isLoading = false
                } catch is CancellationError {
                } catch {
                    guard !Task.isCancelled, project === openingOwner else { return }
                    failure = studioNativeValuesText("Select a complete original NativeScript property assignment, then refresh.")
                    isLoading = false
                }
            }
        }
    }

    private func property(_ context: StudioNativeValuesContext) -> some View {
        Form {
            if let property = context.property {
                Section {
                    Button {
                        selected = .init(context: context, property: property)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Label(property.name, systemImage: "slider.horizontal.3")
                            Text(verbatim: property.type).font(.caption).foregroundStyle(.secondary)
                            Text(studioNativeValuesText("Edit typed value"))
                        }
                    }
                    .disabled(project.isBusy || project !== context.owner)
                    .accessibilityIdentifier("miniapps-native-property-" + property.id)
                } header: {
                    Text(verbatim: context.snapshot.context.selection?.name ?? "")
                } footer: {
                    Text(studioNativeValuesText("Apply saves one verified value in the existing assignment."))
                }
                Section(studioNativeValuesText("Current source value")) {
                    Text(verbatim: property.expectedText).font(.system(.body, design: .monospaced))
                        .textSelection(.enabled)
                }
            } else {
                Section(studioNativeValuesText("Read only")) {
                    Text(studioNativeValuesText("Bindings, runtime objects and unsupported expressions stay in the source editor."))
                    if let reason = context.snapshot.reason {
                        Text(verbatim: reason).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
                    }
                }
            }
            if !context.snapshot.unsupportedTypes.isEmpty {
                Section {
                    DisclosureGroup(studioNativeValuesText("Other original type forms")) {
                        ForEach(Array(context.snapshot.unsupportedTypes.enumerated()), id: \.offset) { _, item in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(verbatim: item.type)
                                Text(verbatim: item.reason).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
    }
}

@MainActor
private struct MiniAppsStudioNativeValueEditor: View {
    @Bindable var project: MiniAppsStudioProject
    let onApplied: @MainActor () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var selection: StudioNativeValuesSelection
    @State private var draft: MiniAppsNativeValueDraft
    @State private var applyID: UUID?
    @State private var failure: String?

    init(project: MiniAppsStudioProject, selection: StudioNativeValuesSelection,
         onApplied: @escaping @MainActor () -> Void) {
        self.project = project
        self.onApplied = onApplied
        // Retain the exact opening source while local fields are edited.
        _selection = State(initialValue: selection)
        _draft = State(initialValue: .init(property: selection.property))
    }

    private struct ApplyRequest: Hashable {
        let token: UUID?
        let ownerID: ObjectIdentifier
    }

    private var applyRequest: ApplyRequest {
        .init(token: applyID, ownerID: ObjectIdentifier(project))
    }

    private var ownsOpening: Bool { project === selection.context.owner }

    private var value: MiniAppsVisualStructuredValues.Value? { try? draft.wireValue() }
    private var branch: MiniAppsVisualNativeValues.Alternative? {
        selection.property.branches.first(where: { $0.id == draft.branchID })
    }
    private var canApply: Bool {
        guard ownsOpening, !project.isBusy, applyID == nil, let value, let branch else { return false }
        return selection.property.opening.branchID != branch.id || !selection.property.opening.value.same(as: value)
    }

    var body: some View {
        NavigationStack {
            Form {
                if !ownsOpening {
                    Section {
                        Label(studioNativeValuesText("The project changed. Close this draft and reopen its property."),
                              systemImage: "exclamationmark.triangle")
                            .accessibilityIdentifier("miniapps-native-stale-owner")
                    }
                }
                Section {
                    Menu {
                        ForEach(selection.property.branches) { alternative in
                            Button {
                                do {
                                    try draft.choose(branchID: alternative.id)
                                    failure = nil
                                } catch {
                                    failure = studioNativeValuesText("Refresh the property before choosing an alternative.")
                                }
                            } label: {
                                if alternative.id == draft.branchID {
                                    Label(alternative.type, systemImage: "checkmark")
                                } else {
                                    Text(verbatim: alternative.type)
                                }
                            }
                        }
                    } label: {
                        LabeledContent(studioNativeValuesText("Alternative"),
                            value: branch?.type ?? studioNativeValuesText("Choose an alternative"))
                    }
                    .accessibilityIdentifier("miniapps-native-alternative")
                } footer: {
                    Text(studioNativeValuesText("Changing alternatives starts fresh fields. Numbers are never converted or carried between units."))
                }
                if let fields = Binding($draft.fields) {
                    Section {
                        MiniAppsStructuredDraftEditor(draft: fields, label: selection.property.name, canOmit: false)
                    } footer: {
                        Text(studioNativeValuesText("Required fields need explicit values. Omitted optional fields remain absent."))
                    }
                } else {
                    Section {
                        Text(studioNativeValuesText("Choose a declared record or array alternative to begin."))
                            .foregroundStyle(.secondary)
                        Text(verbatim: selection.property.expectedText).font(.system(.body, design: .monospaced))
                            .textSelection(.enabled)
                    }
                }
                if !selection.property.documentation.isEmpty || branch?.documentation.isEmpty == false {
                    Section(studioNativeValuesText("Original documentation")) {
                        if !selection.property.documentation.isEmpty {
                            Text(verbatim: selection.property.documentation).textSelection(.enabled)
                        }
                        if let branch, !branch.documentation.isEmpty {
                            Text(verbatim: branch.documentation).textSelection(.enabled)
                        }
                    }
                }
                if value == nil {
                    Section {
                        Label(studioNativeValuesText("Complete the typed fields before applying."), systemImage: "exclamationmark.circle")
                            .foregroundStyle(.secondary)
                            .accessibilityIdentifier("miniapps-native-incomplete")
                    }
                }
                if let failure {
                    Section(studioNativeValuesText("Could not apply")) { Text(failure).textSelection(.enabled) }
                }
            }
            .disabled(applyID != nil || !ownsOpening)
            .navigationTitle(Text(verbatim: selection.property.name))
            .navigationBarTitleDisplayMode(.inline)
            .interactiveDismissDisabled(applyID != nil)
            .accessibilityIdentifier("miniapps-native-value-editor")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(studioNativeValuesText("Cancel")) { dismiss() }.disabled(applyID != nil)
                }
                ToolbarItem(placement: .confirmationAction) {
                    if applyID != nil { ProgressView() }
                    else {
                        Button(studioNativeValuesText("Apply")) { failure = nil; applyID = UUID() }
                            .disabled(!canApply)
                            .accessibilityIdentifier("miniapps-native-apply")
                    }
                }
            }
            .task(id: applyRequest) {
                let attempt = applyRequest
                let openingOwner = selection.context.owner
                guard attempt.token != nil else { return }
                defer {
                    if applyID == attempt.token, ObjectIdentifier(project) == attempt.ownerID { applyID = nil }
                }
                do {
                    guard project === openingOwner else { throw MiniAppsVisualNativeValues.Failure.staleSource }
                    guard let branchID = draft.branchID else { throw MiniAppsVisualNativeValues.Failure.unknownAlternative }
                    let value = try draft.wireValue()
                    try await openingOwner.applyVisualNativeValue(propertyID: selection.property.id, branchID: branchID, value: value,
                        snapshot: selection.context.snapshot, source: selection.context.source)
                    try Task.checkCancellation()
                    guard project === openingOwner else { throw MiniAppsVisualNativeValues.Failure.staleSource }
                    onApplied()
                } catch is CancellationError {
                } catch MiniAppsVisualNativeValues.Failure.rejected(let message) {
                    guard !Task.isCancelled, project === openingOwner else { return }
                    failure = message ?? studioNativeValuesText("The original compiler rejected this value.")
                } catch {
                    guard !Task.isCancelled, project === openingOwner else { return }
                    failure = studioNativeValuesText("The source or SDK changed. Close this draft and refresh the property.")
                }
            }
        }
    }
}

extension MiniAppsStudioProject {
    struct LoadedVisualNativeValues {
        let snapshot: MiniAppsVisualNativeValues
        let source: String
    }

    func loadVisualNativeValues() async throws -> LoadedVisualNativeValues {
        guard let file = selectedPath, engine == "nativescript",
              ["ts", "tsx", "js", "jsx", "mjs", "cts", "mts"].contains((file as NSString).pathExtension) else {
            throw MiniAppsVisualNativeValues.Failure.unavailable(nil)
        }
        let source = text
        let revision = version
        let result = try await AppRuntimeCore.shared.node.inspectMiniAppSource(
            project: authoringRoot, engine: engine, file: file, source: source,
            position: min(selection.location, source.utf16.count), version: revision,
            includeVisualStructuredValues: true)
        try Task.checkCancellation()
        let response = try JSONDecoder().decode(MiniAppsVisualNativeValues.Response.self, from: JSONEncoder().encode(result))
        guard let snapshot = response.visualNativeValues, let file = selectedPath else {
            throw MiniAppsVisualNativeValues.Failure.unavailable(nil)
        }
        _ = try snapshot.validatedProperty(source: text, file: file, version: version, engine: engine)
        return .init(snapshot: snapshot, source: source)
    }

    func applyVisualNativeValue(propertyID: String, branchID: String, value: MiniAppsVisualStructuredValues.Value,
                                snapshot: MiniAppsVisualNativeValues, source original: String) async throws {
        guard let file = selectedPath, let selection = snapshot.context.selection else {
            throw MiniAppsVisualNativeValues.Failure.staleSource
        }
        let request = try snapshot.editRequest(propertyID: propertyID, branchID: branchID, value: value,
            source: original, file: file, version: version, engine: engine)
        // Ordered member envelopes were checked above before this original
        // RuntimeJSONValue transport dictionary is formed.
        let json = try JSONDecoder().decode(RuntimeJSONValue.self, from: JSONEncoder().encode(request))
        try await applyInspectedSourceEdit(file: file, source: original, version: snapshot.context.version, fetch: {
            let result = try await AppRuntimeCore.shared.node.inspectMiniAppSource(
                project: authoringRoot, engine: engine, file: file, source: original,
                position: selection.start, version: snapshot.context.version, visualStructuredValuesEdit: json)
            return try JSONDecoder().decode(MiniAppsVisualNativeValues.Response.self, from: JSONEncoder().encode(result))
        }, validate: { response in
            try snapshot.validatedProposal(response, propertyID: propertyID, branchID: branchID, value: value,
                source: original, file: file, version: snapshot.context.version, engine: engine)
        })
    }
}

private func studioNativeValuesText(_ key: String.LocalizationValue) -> String {
    String(localized: key, table: "MiniAppsVisualNativeValues", bundle: HanlinLocalization.bundle)
}
