import Foundation
import HanlinLocalization
import HanlinPlatformContracts
import SwiftUI

@MainActor
struct MiniAppsStudioCompositionView: View {
    @Bindable var project: MiniAppsStudioProject
    @Environment(\.dismiss) private var dismiss
    @State private var snapshot: MiniAppsVisualComposition?
    @State private var source = ""
    @State private var components: [MiniAppsVisualComposition.Component] = []
    @State private var search = ""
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

    private var matchingComponents: [MiniAppsVisualComposition.Component] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return query.isEmpty ? components : components.filter {
            $0.name.localizedStandardContains(query) || $0.documentation.localizedStandardContains(query)
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if isLoading {
                    ProgressView(studioCompositionText("Reading available components…"))
                } else if let failure {
                    ContentUnavailableView {
                        Label(studioCompositionText("Components unavailable"), systemImage: "square.stack.3d.up")
                    } description: {
                        Text(failure)
                    } actions: {
                        Button(studioCompositionText("Try again")) { refreshID = UUID() }
                    }
                } else if let snapshot {
                    List {
                        Section {
                            Text(studioCompositionText("Choose a component to add inside the selected component. Apply adds it and saves the source."))
                                .font(.callout).foregroundStyle(.secondary)
                            if let selected = snapshot.context.selection?.name {
                                Text(verbatim: selected).font(.headline)
                            }
                        }
                        if components.isEmpty {
                            Text(studioCompositionText("No supported components are available in this SDK."))
                        } else if matchingComponents.isEmpty {
                            Text(studioCompositionText("No components match your search."))
                        }
                        ForEach(matchingComponents) { component in
                            NavigationLink {
                                MiniAppsStudioCompositionEditor(project: project, snapshot: snapshot,
                                                                component: component, source: source)
                            } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(verbatim: component.name).font(.headline)
                                    if !component.documentation.isEmpty {
                                        Text(verbatim: component.documentation).font(.caption)
                                            .foregroundStyle(.secondary).lineLimit(3)
                                    }
                                }
                            }
                            .disabled(project.isBusy)
                            .accessibilityIdentifier("miniapps-composition-component-" + component.id)
                        }
                    }
                    .searchable(text: $search, prompt: studioCompositionText("Find a component"))
                }
            }
            .navigationTitle(studioCompositionText("Add child component"))
            .navigationBarTitleDisplayMode(.inline)
            .accessibilityIdentifier("miniapps-studio-composition")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(studioCompositionText("Done")) { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button(studioCompositionText("Refresh"), systemImage: "arrow.clockwise") { refreshID = UUID() }
                        .disabled(isLoading || project.isBusy)
                }
            }
            .task(id: request) {
                isLoading = true
                failure = nil
                do {
                    let loaded = try await project.loadVisualComposition()
                    try Task.checkCancellation()
                    guard let file = project.selectedPath else { throw MiniAppsVisualComposition.Failure.staleSource }
                    components = try loaded.snapshot.validatedComponents(source: project.text, file: file,
                        version: project.version, engine: project.engine).sorted {
                            $0.name.localizedStandardCompare($1.name) == .orderedAscending
                        }
                    snapshot = loaded.snapshot
                    source = loaded.source
                    isLoading = false
                } catch is CancellationError {
                } catch MiniAppsVisualComposition.Failure.unavailable(let reason) {
                    guard !Task.isCancelled else { return }
                    failure = reason ?? studioCompositionText("Select an original Expo component that accepts child components.")
                    isLoading = false
                } catch {
                    guard !Task.isCancelled else { return }
                    failure = studioCompositionText("The source changed or could not be inspected. Refresh and try again.")
                    isLoading = false
                }
            }
        }
    }
}

@MainActor
private struct MiniAppsStudioCompositionEditor: View {
    @Bindable var project: MiniAppsStudioProject
    private struct Context {
        let snapshot: MiniAppsVisualComposition
        let component: MiniAppsVisualComposition.Component
        let source: String
    }
    @State private var context: Context
    @Environment(\.dismiss) private var dismiss
    @State private var snapshot: MiniAppsVisualComposition?
    @State private var detail: MiniAppsVisualComposition.Detail?
    @State private var fields: [MiniAppsStudioCompositionFieldDraft] = []
    @State private var includeText = false
    @State private var textContent = ""
    @State private var isLoading = true
    @State private var failure: String?
    @State private var editRequest: UUID?

    init(project: MiniAppsStudioProject, snapshot: MiniAppsVisualComposition,
         component: MiniAppsVisualComposition.Component, source: String) {
        self.project = project
        _context = State(initialValue: Context(snapshot: snapshot, component: component, source: source))
    }

    private var isWorking: Bool { editRequest != nil || project.isBusy }
    private var content: String? {
        detail?.content?.required == true || includeText ? textContent : nil
    }
    private var values: [String: MiniAppsVisualComposition.Input]? {
        var result: [String: MiniAppsVisualComposition.Input] = [:]
        for field in fields {
            guard let input = field.input else { return nil }
            result[field.id] = input
        }
        return result
    }

    var body: some View {
        Form {
            Section {
                Text(verbatim: context.component.name).font(.headline)
                Text(verbatim: context.component.type).font(.caption.monospaced()).foregroundStyle(.secondary)
                if !context.component.documentation.isEmpty {
                    Text(verbatim: context.component.documentation).font(.callout)
                }
            }
            if isLoading {
                ProgressView(studioCompositionText("Reading required values…"))
            } else if let detail {
                if fields.isEmpty {
                    Text(studioCompositionText("This component has no required properties."))
                }
                ForEach($fields) { $field in
                    MiniAppsStudioCompositionFieldEditor(draft: $field).disabled(isWorking)
                }
                if let content = detail.content, content.acceptsText {
                    Section(studioCompositionText("Child text")) {
                        if content.required {
                            Text(studioCompositionText("Required")).font(.caption).foregroundStyle(.secondary)
                        } else {
                            Toggle(studioCompositionText("Include text"), isOn: $includeText)
                        }
                        if content.required || includeText {
                            TextField(studioCompositionText("Text"), text: $textContent, axis: .vertical)
                                .accessibilityIdentifier("miniapps-composition-child-text")
                        }
                    }
                    .disabled(isWorking)
                }
                if let imports = detail.imports, !imports.isEmpty {
                    Section(studioCompositionText("Import changes")) {
                        Text(studioCompositionText("The required SDK import is included when you apply."))
                            .font(.callout).foregroundStyle(.secondary)
                        ForEach(Array(imports.enumerated()), id: \.offset) { entry in
                            Text(verbatim: entry.element.replacement.isEmpty
                                 ? entry.element.expectedText : entry.element.replacement)
                                .font(.caption.monospaced()).textSelection(.enabled)
                                .environment(\.layoutDirection, .leftToRight)
                        }
                    }
                }
                Text(studioCompositionText("Optional properties can be added after insertion."))
                    .font(.callout).foregroundStyle(.secondary)
                Button(studioCompositionText("Apply and save")) { editRequest = UUID(); failure = nil }
                    .disabled(isWorking || values == nil)
                    .accessibilityIdentifier("miniapps-composition-apply")
            }
            if let failure {
                Text(failure).foregroundStyle(.red).accessibilityIdentifier("miniapps-composition-error")
            }
            if editRequest != nil { ProgressView() }
        }
        .navigationTitle(studioCompositionText("Add child component"))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            do {
                let loaded = try await project.loadVisualComposition(
                    componentID: context.component.id, snapshot: context.snapshot, source: context.source)
                try Task.checkCancellation()
                guard let file = project.selectedPath else { throw MiniAppsVisualComposition.Failure.staleSource }
                let detail = try loaded.validatedDetail(componentID: context.component.id, source: project.text,
                    file: file, version: project.version, engine: project.engine)
                guard let properties = detail.fields else { throw MiniAppsVisualComposition.Failure.invalidSnapshot }
                fields = try properties.validatedItems(source: project.text, file: file,
                    version: project.version, engine: project.engine).map(MiniAppsStudioCompositionFieldDraft.init)
                snapshot = loaded
                self.detail = detail
                isLoading = false
            } catch is CancellationError {
            } catch MiniAppsVisualComposition.Failure.unavailable(let reason) {
                guard !Task.isCancelled else { return }
                failure = reason ?? studioCompositionText("This component cannot be added at the selected location.")
                isLoading = false
            } catch {
                guard !Task.isCancelled else { return }
                failure = studioCompositionText("The source changed or could not be inspected. Refresh and try again.")
                isLoading = false
            }
        }
        .task(id: editRequest) {
            guard editRequest != nil, let snapshot, let values else { return }
            defer { editRequest = nil }
            do {
                try await project.insertVisualComponent(componentID: context.component.id, values: values,
                    content: content, snapshot: snapshot, source: context.source)
                try Task.checkCancellation()
                dismiss()
            } catch is CancellationError {
            } catch MiniAppsVisualComposition.Failure.rejected(let message) {
                guard !Task.isCancelled else { return }
                failure = message ?? studioCompositionText("The compiler did not accept this component.")
            } catch {
                guard !Task.isCancelled else { return }
                failure = studioCompositionText("The source changed or could not be saved. Refresh and try again.")
            }
        }
    }
}

private struct MiniAppsStudioCompositionFieldDraft: Identifiable {
    let item: MiniAppsVisualPropertyInsertion.Item
    var id: String { item.id }
    var mode: String
    var literalKind: String
    var stringValue = ""
    var numberValue = "0"
    var booleanValue = false
    var choiceIndex: Int?
    var candidateID: String?

    init(item: MiniAppsVisualPropertyInsertion.Item) {
        self.item = item
        literalKind = item.capability.literalKinds.first ?? ""
        mode = literalKind.isEmpty ? "binding" : "literal"
        choiceIndex = item.capability.choices.firstIndex(where: { $0.kind == literalKind })
    }

    var input: MiniAppsVisualComposition.Input? {
        if mode == "binding" {
            return candidateID.flatMap { identifier in
                item.property.candidates.contains(where: { $0.id == identifier }) ? .binding(identifier) : nil
            }
        }
        guard item.capability.literalKinds.contains(literalKind) else { return nil }
        if !item.capability.broadLiteralKinds.contains(literalKind) {
            guard let choiceIndex, item.capability.choices.indices.contains(choiceIndex),
                  item.capability.choices[choiceIndex].kind == literalKind else { return nil }
            return .literal(item.capability.choices[choiceIndex])
        }
        switch literalKind {
        case "string": return .literal(.string(stringValue))
        case "number":
            guard let value = Double(numberValue), value.isFinite else { return nil }
            return .literal(.number(value))
        case "boolean": return .literal(.boolean(booleanValue))
        default: return nil
        }
    }
}

@MainActor
private struct MiniAppsStudioCompositionFieldEditor: View {
    @Binding var draft: MiniAppsStudioCompositionFieldDraft

    var body: some View {
        Section {
            Text(verbatim: draft.item.property.name).font(.headline)
            Text(verbatim: draft.item.property.type).font(.caption.monospaced()).foregroundStyle(.secondary)
            if !draft.item.property.documentation.isEmpty {
                Text(verbatim: draft.item.property.documentation).font(.callout)
            }
            Text(studioCompositionText("Required")).font(.caption).foregroundStyle(.secondary)
            if !draft.item.capability.literalKinds.isEmpty {
                Picker(studioCompositionText("Value source"), selection: $draft.mode) {
                    Text(studioCompositionText("Literal value")).tag("literal")
                    Text(studioCompositionText("Existing value or handler")).tag("binding")
                }
            }
            if draft.mode == "literal" {
                literalEditor
            } else {
                if draft.item.property.candidates.isEmpty {
                    Text(studioCompositionText("No compatible values or handlers are in scope."))
                }
                ForEach(draft.item.property.candidates) { candidate in
                    Button {
                        draft.candidateID = candidate.id
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(verbatim: candidate.name).font(.headline.monospaced())
                                Text(verbatim: candidate.type).font(.caption.monospaced()).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if draft.candidateID == candidate.id {
                                Image(systemName: "checkmark").accessibilityLabel(studioCompositionText("Selected"))
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("miniapps-composition-value-" + draft.id + "-" + candidate.id)
                }
            }
        }
        .accessibilityIdentifier("miniapps-composition-field-" + draft.id)
        .onChange(of: draft.literalKind) { _, kind in
            draft.choiceIndex = draft.item.capability.choices.firstIndex(where: { $0.kind == kind })
        }
    }

    @ViewBuilder
    private var literalEditor: some View {
        if draft.item.capability.literalKinds.count > 1 {
            Picker(studioCompositionText("Value type"), selection: $draft.literalKind) {
                ForEach(draft.item.capability.literalKinds, id: \.self) { kind in
                    Text(verbatim: kind).tag(kind)
                }
            }
        }
        if draft.item.capability.broadLiteralKinds.contains(draft.literalKind) {
            switch draft.literalKind {
            case "string":
                TextField(studioCompositionText("Text"), text: $draft.stringValue, axis: .vertical)
                    .accessibilityIdentifier("miniapps-composition-text-" + draft.id)
            case "number":
                TextField(studioCompositionText("Number"), text: $draft.numberValue)
                    .keyboardType(.numbersAndPunctuation).environment(\.layoutDirection, .leftToRight)
                    .accessibilityIdentifier("miniapps-composition-number-" + draft.id)
                if draft.input == nil { Text(studioCompositionText("Enter a finite number.")).foregroundStyle(.secondary) }
            case "boolean":
                Toggle(studioCompositionText("Enabled"), isOn: $draft.booleanValue)
                    .accessibilityIdentifier("miniapps-composition-boolean-" + draft.id)
            default: EmptyView()
            }
        } else {
            ForEach(draft.item.capability.choices.indices.filter {
                draft.item.capability.choices[$0].kind == draft.literalKind
            }, id: \.self) { index in
                Button { draft.choiceIndex = index } label: {
                    HStack {
                        Text(verbatim: literalLabel(draft.item.capability.choices[index]))
                        Spacer()
                        if draft.choiceIndex == index {
                            Image(systemName: "checkmark").accessibilityLabel(studioCompositionText("Selected"))
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("miniapps-composition-choice-" + draft.id + "-" + String(index))
            }
        }
    }

    private func literalLabel(_ literal: MiniAppsVisualComposition.Literal) -> String {
        switch literal {
        case .string(let value): value
        case .number(let value): String(value)
        case .boolean(let value): value ? studioCompositionText("True") : studioCompositionText("False")
        }
    }
}

@MainActor
extension MiniAppsStudioProject {
    struct LoadedVisualComposition {
        let snapshot: MiniAppsVisualComposition
        let source: String
    }

    func loadVisualComposition() async throws -> LoadedVisualComposition {
        guard let file = selectedPath, engine == "expo",
              ["ts", "tsx", "js", "jsx", "mjs", "cts", "mts"].contains((file as NSString).pathExtension) else {
            throw MiniAppsVisualComposition.Failure.unavailable(nil)
        }
        let source = text
        let revision = version
        let result = try await AppRuntimeCore.shared.node.inspectMiniAppSource(
            project: authoringRoot, engine: engine, file: file, source: source,
            position: min(selection.location, source.utf16.count), version: revision,
            includeVisualComposition: true)
        try Task.checkCancellation()
        let response = try JSONDecoder().decode(MiniAppsVisualComposition.Response.self, from: JSONEncoder().encode(result))
        guard let snapshot = response.visualComposition, let currentFile = selectedPath else {
            throw MiniAppsVisualComposition.Failure.unavailable(nil)
        }
        _ = try snapshot.validatedComponents(source: text, file: currentFile, version: version, engine: engine)
        return LoadedVisualComposition(snapshot: snapshot, source: source)
    }

    func loadVisualComposition(componentID: String, snapshot: MiniAppsVisualComposition,
                               source original: String) async throws -> MiniAppsVisualComposition {
        guard let file = selectedPath, let selection = snapshot.context.selection,
              original.utf8.elementsEqual(text.utf8) else { throw MiniAppsVisualComposition.Failure.staleSource }
        _ = try snapshot.validatedComponents(source: original, file: file, version: version, engine: engine)
        let result = try await AppRuntimeCore.shared.node.inspectMiniAppSource(
            project: authoringRoot, engine: engine, file: file, source: original,
            position: selection.start, version: snapshot.context.version,
            includeVisualComposition: true, compositionComponentID: componentID)
        try Task.checkCancellation()
        let response = try JSONDecoder().decode(MiniAppsVisualComposition.Response.self, from: JSONEncoder().encode(result))
        guard let loaded = response.visualComposition, let currentFile = selectedPath else {
            throw MiniAppsVisualComposition.Failure.unavailable(nil)
        }
        _ = try loaded.validatedDetail(componentID: componentID, source: text, file: currentFile,
                                       version: version, engine: engine)
        return loaded
    }

    func insertVisualComponent(componentID: String, values: [String: MiniAppsVisualComposition.Input],
                               content: String?, snapshot: MiniAppsVisualComposition,
                               source original: String) async throws {
        guard let file = selectedPath, let selection = snapshot.context.selection else {
            throw MiniAppsVisualComposition.Failure.staleSource
        }
        let request = try snapshot.editRequest(componentID: componentID, values: values, content: content,
            source: original, file: file, version: version, engine: engine)
        let json = try JSONDecoder().decode(RuntimeJSONValue.self, from: JSONEncoder().encode(request))
        try await applyInspectedSourceEdit(file: file, source: original, version: snapshot.context.version, fetch: {
            let result = try await AppRuntimeCore.shared.node.inspectMiniAppSource(
                project: authoringRoot, engine: engine, file: file, source: original,
                position: selection.start, version: snapshot.context.version, visualCompositionEdit: json)
            return try JSONDecoder().decode(MiniAppsVisualComposition.Response.self, from: JSONEncoder().encode(result))
        }, validate: { response in
            try snapshot.validatedProposal(response, componentID: componentID, values: values, content: content,
                source: original, file: file, version: snapshot.context.version, engine: engine)
        })
    }
}

func studioCompositionText(_ key: String.LocalizationValue) -> String {
    String(localized: key, table: "MiniAppsVisualComposition", bundle: HanlinLocalization.bundle)
}
