import Foundation
import HanlinLocalization
import HanlinPlatformContracts
import SwiftUI

@MainActor
struct MiniAppsStudioBindingsView: View {
    @Bindable var project: MiniAppsStudioProject
    @Environment(\.dismiss) private var dismiss
    @State private var snapshot: MiniAppsVisualBindings?
    @State private var source = ""
    @State private var properties: [MiniAppsVisualBindings.Property] = []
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
        Request(file: project.selectedPath, version: project.version,
                position: project.selection.location, refreshID: refreshID)
    }

    var body: some View {
        NavigationStack {
            Group {
                if isLoading {
                    ProgressView(studioBindingsText("Reading bindings…"))
                } else if let failure {
                    ContentUnavailableView {
                        Label(studioBindingsText("Bindings unavailable"), systemImage: "link")
                    } description: {
                        Text(failure)
                    } actions: {
                        Button(studioBindingsText("Try again")) { refreshID = UUID() }
                    }
                } else if let snapshot {
                    Form {
                        Section {
                            Text(studioBindingsText("Choose an existing value or handler. Apply saves the source."))
                                .font(.callout).foregroundStyle(.secondary)
                            if let name = snapshot.selection?.name {
                                Text(verbatim: name).font(.headline)
                            }
                        }
                        if properties.isEmpty {
                            Text(studioBindingsText("This selection has no properties that support named bindings."))
                        }
                        ForEach(properties) { property in
                            NavigationLink {
                                MiniAppsStudioBindingEditorView(project: project, snapshot: snapshot,
                                                                property: property, source: source)
                            } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(verbatim: property.name).font(.headline)
                                    Text(verbatim: property.type).font(.caption.monospaced()).foregroundStyle(.secondary)
                                    if let name = property.currentName {
                                        Text(studioBindingsText("Current: \(name)")).font(.caption)
                                    }
                                    if property.candidates.isEmpty {
                                        Text(studioBindingsText("No compatible values or handlers are in scope."))
                                            .font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                            }
                            .disabled(project.isBusy)
                            .accessibilityIdentifier("miniapps-binding-property-" + property.id)
                        }
                        if !snapshot.unsupportedProperties.isEmpty {
                            Section(studioBindingsText("Unavailable properties")) {
                                ForEach(Array(snapshot.unsupportedProperties.enumerated()), id: \.offset) { item in
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(verbatim: item.element.name).font(.headline)
                                        Text(verbatim: item.element.reason).font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle(studioBindingsText("Bindings & Events"))
            .navigationBarTitleDisplayMode(.inline)
            .accessibilityIdentifier("miniapps-studio-bindings")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(studioBindingsText("Done")) { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button(studioBindingsText("Refresh"), systemImage: "arrow.clockwise") { refreshID = UUID() }
                        .disabled(isLoading || project.isBusy)
                }
            }
            .task(id: request) {
                isLoading = true
                failure = nil
                do {
                    let loaded = try await project.loadVisualBindings()
                    try Task.checkCancellation()
                    guard let file = project.selectedPath else { throw MiniAppsVisualBindings.Failure.staleSource }
                    properties = try loaded.snapshot.validatedProperties(source: project.text, file: file,
                                                                         version: project.version, engine: project.engine)
                    snapshot = loaded.snapshot
                    source = loaded.source
                    isLoading = false
                } catch is CancellationError {
                } catch MiniAppsVisualBindings.Failure.unavailable {
                    guard !Task.isCancelled else { return }
                    failure = studioBindingsText("Select an Expo component or a writable NativeScript property.")
                    isLoading = false
                } catch {
                    guard !Task.isCancelled else { return }
                    failure = studioBindingsText("The source changed or could not be inspected. Refresh and try again.")
                    isLoading = false
                }
            }
        }
    }
}

@MainActor
private struct MiniAppsStudioBindingEditorView: View {
    @Bindable var project: MiniAppsStudioProject
    private struct Context {
        let snapshot: MiniAppsVisualBindings
        let property: MiniAppsVisualBindings.Property
        let source: String
    }
    @State private var context: Context
    private var snapshot: MiniAppsVisualBindings { context.snapshot }
    private var property: MiniAppsVisualBindings.Property { context.property }
    private var source: String { context.source }
    @Environment(\.dismiss) private var dismiss
    @State private var selectedID: String?
    @State private var failure: String?
    @State private var editRequest: UUID?

    init(project: MiniAppsStudioProject, snapshot: MiniAppsVisualBindings,
         property: MiniAppsVisualBindings.Property, source: String) {
        self.project = project
        _context = State(initialValue: Context(snapshot: snapshot, property: property, source: source))
    }

    private var selected: MiniAppsVisualBindings.Candidate? {
        property.candidates.first { $0.id == selectedID }
    }

    var body: some View {
        Form {
            Section {
                Text(verbatim: property.name).font(.headline)
                Text(verbatim: property.type).font(.callout.monospaced()).foregroundStyle(.secondary)
                if !property.documentation.isEmpty {
                    Text(verbatim: property.documentation).font(.callout)
                }
                if let current = property.currentName {
                    Text(studioBindingsText("Current: \(current)")).font(.callout)
                }
            }
            Section(studioBindingsText("Compatible values and handlers")) {
                if property.candidates.isEmpty {
                    Text(studioBindingsText("No compatible values or handlers are in scope."))
                }
                ForEach(property.candidates) { candidate in
                    Button {
                        selectedID = candidate.id
                        failure = nil
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(verbatim: candidate.name).font(.headline.monospaced())
                                Text(verbatim: candidate.type).font(.caption.monospaced()).foregroundStyle(.secondary)
                                Text(candidate.kind == "handler" ? studioBindingsText("Event handler") : studioBindingsText("Value"))
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if selectedID == candidate.id {
                                Image(systemName: "checkmark").accessibilityLabel(studioBindingsText("Selected"))
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .disabled(editRequest != nil || project.isBusy)
                    .accessibilityIdentifier("miniapps-binding-candidate-" + candidate.id)
                }
            }
            if let selected {
                Section(studioBindingsText("Proposed source")) {
                    Text(verbatim: selected.replacement).font(.body.monospaced())
                        .environment(\.layoutDirection, .leftToRight).textSelection(.enabled)
                }
            }
            if let failure {
                Text(failure).foregroundStyle(.red).accessibilityIdentifier("miniapps-binding-error")
            }
            Button(studioBindingsText("Apply binding")) { editRequest = UUID(); failure = nil }
                .disabled(editRequest != nil || project.isBusy || selected == nil
                    || (selected?.replacement.utf8.elementsEqual(property.expectedText.utf8) ?? false))
                .accessibilityIdentifier("miniapps-binding-apply")
            if editRequest != nil { ProgressView() }
        }
        .navigationTitle(studioBindingsText("Choose a binding"))
        .navigationBarTitleDisplayMode(.inline)
        .task(id: editRequest) {
            guard editRequest != nil, let selected else { return }
            defer { editRequest = nil }
            do {
                try await project.applyVisualBinding(propertyID: property.id, candidateID: selected.id,
                                                     snapshot: snapshot, source: source)
                try Task.checkCancellation()
                dismiss()
            } catch is CancellationError {
            } catch MiniAppsVisualBindings.Failure.rejected(let message) {
                guard !Task.isCancelled else { return }
                failure = message ?? studioBindingsText("The compiler did not accept this binding.")
            } catch {
                guard !Task.isCancelled else { return }
                failure = studioBindingsText("The source changed or could not be saved. Refresh and try again.")
            }
        }
    }
}

@MainActor
extension MiniAppsStudioProject {
    struct LoadedVisualBindings {
        let snapshot: MiniAppsVisualBindings
        let source: String
    }

    func loadVisualBindings() async throws -> LoadedVisualBindings {
        guard let file = selectedPath, ["expo", "nativescript"].contains(engine),
              ["ts", "tsx", "js", "jsx", "mjs", "cts", "mts"].contains((file as NSString).pathExtension) else {
            throw MiniAppsVisualBindings.Failure.unavailable
        }
        let source = text
        let revision = version
        let result = try await AppRuntimeCore.shared.node.inspectMiniAppSource(
            project: authoringRoot, engine: engine, file: file, source: source,
            position: min(selection.location, source.utf16.count), version: revision,
            includeVisualBindings: true)
        try Task.checkCancellation()
        let response = try JSONDecoder().decode(MiniAppsVisualBindings.Response.self, from: JSONEncoder().encode(result))
        guard let snapshot = response.visualBindings, let currentFile = selectedPath else {
            throw MiniAppsVisualBindings.Failure.unavailable
        }
        _ = try snapshot.validatedProperties(source: text, file: currentFile, version: version, engine: engine)
        return LoadedVisualBindings(snapshot: snapshot, source: source)
    }

    func applyVisualBinding(propertyID: String, candidateID: String, snapshot: MiniAppsVisualBindings,
                            source original: String) async throws {
        guard let file = selectedPath,
              let property = snapshot.properties.first(where: { $0.id == propertyID }) else {
            throw MiniAppsVisualBindings.Failure.unknownBinding
        }
        let request = try snapshot.editRequest(propertyID: propertyID, candidateID: candidateID,
            source: original, file: file, version: version, engine: engine)
        let json = try JSONDecoder().decode(RuntimeJSONValue.self, from: JSONEncoder().encode(request))
        try await applyInspectedSourceEdit(file: file, source: original, version: snapshot.version, fetch: {
            let result = try await AppRuntimeCore.shared.node.inspectMiniAppSource(
                project: authoringRoot, engine: engine, file: file, source: original,
                position: property.start, version: snapshot.version, visualBindingEdit: json)
            return try JSONDecoder().decode(MiniAppsVisualBindings.Response.self, from: JSONEncoder().encode(result))
        }, validate: { response in
            try snapshot.validatedProposal(response, propertyID: propertyID, candidateID: candidateID,
                source: original, file: file, version: snapshot.version, engine: engine)
        })
    }
}

func studioBindingsText(_ key: String.LocalizationValue) -> String {
    String(localized: key, table: "MiniAppsVisualBindings", bundle: HanlinLocalization.bundle)
}
