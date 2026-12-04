import Foundation
import HanlinLocalization
import HanlinPlatformContracts
import SwiftUI

@MainActor
struct MiniAppsStudioPropertyInsertionView: View {
    @Bindable var project: MiniAppsStudioProject
    @Environment(\.dismiss) private var dismiss
    @State private var snapshot: MiniAppsVisualPropertyInsertion?
    @State private var source = ""
    @State private var items: [MiniAppsVisualPropertyInsertion.Item] = []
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
                    ProgressView(studioPropertyInsertionText("Reading available properties…"))
                } else if let failure {
                    ContentUnavailableView {
                        Label(studioPropertyInsertionText("Properties unavailable"), systemImage: "plus")
                    } description: {
                        Text(failure)
                    } actions: {
                        Button(studioPropertyInsertionText("Try again")) { refreshID = UUID() }
                    }
                } else if let snapshot {
                    Form {
                        Section {
                            Text(studioPropertyInsertionText("Choose a missing property. Apply adds it and saves the source."))
                                .font(.callout).foregroundStyle(.secondary)
                            if let name = snapshot.bindings.selection?.name {
                                Text(verbatim: name).font(.headline)
                            }
                        }
                        if items.isEmpty {
                            Text(studioPropertyInsertionText("This component has no missing supported properties."))
                        }
                        ForEach(items) { item in
                            NavigationLink {
                                MiniAppsStudioPropertyInsertionEditor(project: project, snapshot: snapshot,
                                                                      item: item, source: source)
                            } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Text(verbatim: item.property.name).font(.headline)
                                        if item.capability.required {
                                            Text(studioPropertyInsertionText("Required"))
                                                .font(.caption).foregroundStyle(.secondary)
                                        }
                                    }
                                    Text(verbatim: item.property.type).font(.caption.monospaced())
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .disabled(project.isBusy)
                            .accessibilityIdentifier("miniapps-add-property-" + item.id)
                        }
                        if !snapshot.unsupportedProperties.isEmpty {
                            Section {
                                DisclosureGroup(studioPropertyInsertionText("Unavailable properties")) {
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
            }
            .navigationTitle(studioPropertyInsertionText("Add property"))
            .navigationBarTitleDisplayMode(.inline)
            .accessibilityIdentifier("miniapps-studio-property-insertion")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(studioPropertyInsertionText("Done")) { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button(studioPropertyInsertionText("Refresh"), systemImage: "arrow.clockwise") { refreshID = UUID() }
                        .disabled(isLoading || project.isBusy)
                }
            }
            .task(id: request) {
                isLoading = true
                failure = nil
                do {
                    let loaded = try await project.loadVisualPropertyInsertion()
                    try Task.checkCancellation()
                    guard let file = project.selectedPath else { throw MiniAppsVisualPropertyInsertion.Failure.staleSource }
                    items = try loaded.snapshot.validatedItems(source: project.text, file: file,
                        version: project.version, engine: project.engine).sorted {
                            if $0.capability.required != $1.capability.required { return $0.capability.required }
                            return $0.property.name.localizedStandardCompare($1.property.name) == .orderedAscending
                        }
                    snapshot = loaded.snapshot
                    source = loaded.source
                    isLoading = false
                } catch is CancellationError {
                } catch MiniAppsVisualPropertyInsertion.Failure.unavailable(let reason) {
                    guard !Task.isCancelled else { return }
                    failure = reason ?? studioPropertyInsertionText("Select an original Expo component to add a property.")
                    isLoading = false
                } catch {
                    guard !Task.isCancelled else { return }
                    failure = studioPropertyInsertionText("The source changed or could not be inspected. Refresh and try again.")
                    isLoading = false
                }
            }
        }
    }
}

@MainActor
private struct MiniAppsStudioPropertyInsertionEditor: View {
    @Bindable var project: MiniAppsStudioProject
    private struct Context {
        let snapshot: MiniAppsVisualPropertyInsertion
        let item: MiniAppsVisualPropertyInsertion.Item
        let source: String
    }
    @State private var context: Context
    private var snapshot: MiniAppsVisualPropertyInsertion { context.snapshot }
    private var item: MiniAppsVisualPropertyInsertion.Item { context.item }
    private var source: String { context.source }
    @Environment(\.dismiss) private var dismiss
    @State private var mode: String
    @State private var literalKind: String
    @State private var stringValue = ""
    @State private var numberValue = "0"
    @State private var booleanValue = false
    @State private var choiceIndex: Int?
    @State private var candidateID: String?
    @State private var failure: String?
    @State private var editRequest: UUID?

    init(project: MiniAppsStudioProject, snapshot: MiniAppsVisualPropertyInsertion,
         item: MiniAppsVisualPropertyInsertion.Item, source: String) {
        self.project = project
        _context = State(initialValue: Context(snapshot: snapshot, item: item, source: source))
        let kind = item.capability.literalKinds.first ?? ""
        _literalKind = State(initialValue: kind)
        _mode = State(initialValue: kind.isEmpty ? "binding" : "literal")
        _choiceIndex = State(initialValue: item.capability.choices.firstIndex(where: { $0.kind == kind }))
    }

    private var isWorking: Bool { editRequest != nil || project.isBusy }

    private var input: MiniAppsVisualPropertyInsertion.Input? {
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

    var body: some View {
        Form {
            Section {
                Text(verbatim: item.property.name).font(.headline)
                Text(verbatim: item.property.type).font(.callout.monospaced()).foregroundStyle(.secondary)
                if !item.property.documentation.isEmpty { Text(verbatim: item.property.documentation).font(.callout) }
                if item.capability.required { Text(studioPropertyInsertionText("Required")).font(.caption) }
            }
            if !item.capability.literalKinds.isEmpty {
                Section {
                    Picker(studioPropertyInsertionText("Value source"), selection: $mode) {
                        Text(studioPropertyInsertionText("Literal value")).tag("literal")
                        Text(studioPropertyInsertionText("Existing value or handler")).tag("binding")
                    }
                }
                .disabled(isWorking)
            }
            if mode == "literal" {
                literalEditor.disabled(isWorking)
            } else {
                Section(studioPropertyInsertionText("Compatible values and handlers")) {
                    if item.property.candidates.isEmpty {
                        Text(studioPropertyInsertionText("No compatible values or handlers are in scope."))
                    }
                    ForEach(item.property.candidates) { candidate in
                        Button {
                            candidateID = candidate.id
                            failure = nil
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(verbatim: candidate.name).font(.headline.monospaced())
                                    Text(verbatim: candidate.type).font(.caption.monospaced()).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if candidateID == candidate.id {
                                    Image(systemName: "checkmark").accessibilityLabel(studioPropertyInsertionText("Selected"))
                                }
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("miniapps-add-property-candidate-" + candidate.id)
                    }
                }
                .disabled(isWorking)
            }
            if let input {
                Section(studioPropertyInsertionText("Value to add")) {
                    switch input {
                    case .literal(let value):
                        Text(verbatim: literalLabel(value)).textSelection(.enabled)
                    case .binding(let identifier):
                        if let candidate = item.property.candidates.first(where: { $0.id == identifier }) {
                            Text(verbatim: " " + item.property.name + candidate.replacement)
                                .font(.body.monospaced()).environment(\.layoutDirection, .leftToRight)
                                .textSelection(.enabled)
                        }
                    }
                }
            }
            if let failure {
                Text(failure).foregroundStyle(.red).accessibilityIdentifier("miniapps-add-property-error")
            }
            Button(studioPropertyInsertionText("Apply and save")) { editRequest = UUID() }
                .disabled(isWorking || input == nil)
                .accessibilityIdentifier("miniapps-add-property-apply")
            if editRequest != nil { ProgressView() }
        }
        .navigationTitle(studioPropertyInsertionText("Add property"))
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: literalKind) { _, kind in
            choiceIndex = item.capability.choices.firstIndex(where: { $0.kind == kind })
            failure = nil
        }
        .task(id: editRequest) {
            guard editRequest != nil, let input else { return }
            defer { editRequest = nil }
            do {
                try await project.insertVisualProperty(propertyID: item.id, input: input, snapshot: snapshot, source: source)
                try Task.checkCancellation()
                dismiss()
            } catch is CancellationError {
            } catch MiniAppsVisualPropertyInsertion.Failure.rejected(let message) {
                guard !Task.isCancelled else { return }
                failure = message ?? studioPropertyInsertionText("The compiler did not accept this property.")
            } catch {
                guard !Task.isCancelled else { return }
                failure = studioPropertyInsertionText("The source changed or could not be saved. Refresh and try again.")
            }
        }
    }

    @ViewBuilder
    private var literalEditor: some View {
        Section(studioPropertyInsertionText("Literal value")) {
            if item.capability.literalKinds.count > 1 {
                Picker(studioPropertyInsertionText("Value type"), selection: $literalKind) {
                    ForEach(item.capability.literalKinds, id: \.self) { kind in
                        Text(verbatim: kind).tag(kind)
                    }
                }
            }
            if item.capability.broadLiteralKinds.contains(literalKind) {
                switch literalKind {
                case "string":
                    TextField(studioPropertyInsertionText("Text"), text: $stringValue, axis: .vertical)
                        .accessibilityIdentifier("miniapps-add-property-text")
                case "number":
                    TextField(studioPropertyInsertionText("Number"), text: $numberValue)
                        .keyboardType(.numbersAndPunctuation).environment(\.layoutDirection, .leftToRight)
                        .accessibilityIdentifier("miniapps-add-property-number")
                    if input == nil { Text(studioPropertyInsertionText("Enter a finite number.")).foregroundStyle(.secondary) }
                case "boolean":
                    Toggle(studioPropertyInsertionText("Enabled"), isOn: $booleanValue)
                        .accessibilityIdentifier("miniapps-add-property-boolean")
                default: EmptyView()
                }
            } else {
                ForEach(item.capability.choices.indices.filter { item.capability.choices[$0].kind == literalKind }, id: \.self) { index in
                    Button {
                        choiceIndex = index
                        failure = nil
                    } label: {
                        HStack {
                            Text(verbatim: literalLabel(item.capability.choices[index]))
                            Spacer()
                            if choiceIndex == index {
                                Image(systemName: "checkmark").accessibilityLabel(studioPropertyInsertionText("Selected"))
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("miniapps-add-property-choice-" + String(index))
                }
            }
        }
    }

    private func literalLabel(_ literal: MiniAppsVisualPropertyInsertion.Literal) -> String {
        switch literal {
        case .string(let value): value
        case .number(let value): String(value)
        case .boolean(let value): value ? studioPropertyInsertionText("True") : studioPropertyInsertionText("False")
        }
    }
}

@MainActor
extension MiniAppsStudioProject {
    struct LoadedVisualPropertyInsertion {
        let snapshot: MiniAppsVisualPropertyInsertion
        let source: String
    }

    func loadVisualPropertyInsertion() async throws -> LoadedVisualPropertyInsertion {
        guard let file = selectedPath, engine == "expo",
              ["ts", "tsx", "js", "jsx", "mjs", "cts", "mts"].contains((file as NSString).pathExtension) else {
            throw MiniAppsVisualPropertyInsertion.Failure.unavailable(nil)
        }
        let source = text
        let revision = version
        let result = try await AppRuntimeCore.shared.node.inspectMiniAppSource(
            project: authoringRoot, engine: engine, file: file, source: source,
            position: min(selection.location, source.utf16.count), version: revision,
            includeVisualPropertyInsertion: true)
        try Task.checkCancellation()
        let response = try JSONDecoder().decode(MiniAppsVisualPropertyInsertion.Response.self, from: JSONEncoder().encode(result))
        guard let snapshot = response.visualPropertyInsertion, let currentFile = selectedPath else {
            throw MiniAppsVisualPropertyInsertion.Failure.unavailable(nil)
        }
        _ = try snapshot.validatedItems(source: text, file: currentFile, version: version, engine: engine)
        return LoadedVisualPropertyInsertion(snapshot: snapshot, source: source)
    }

    func insertVisualProperty(propertyID: String, input: MiniAppsVisualPropertyInsertion.Input,
                              snapshot: MiniAppsVisualPropertyInsertion, source original: String) async throws {
        guard let file = selectedPath,
              let property = snapshot.bindings.properties.first(where: { $0.id == propertyID }) else {
            throw MiniAppsVisualPropertyInsertion.Failure.invalidValue
        }
        let request = try snapshot.editRequest(propertyID: propertyID, input: input,
            source: original, file: file, version: version, engine: engine)
        let json = try JSONDecoder().decode(RuntimeJSONValue.self, from: JSONEncoder().encode(request))
        try await applyInspectedSourceEdit(file: file, source: original, version: snapshot.bindings.version, fetch: {
            let result = try await AppRuntimeCore.shared.node.inspectMiniAppSource(
                project: authoringRoot, engine: engine, file: file, source: original,
                position: property.start, version: snapshot.bindings.version, visualPropertyInsertionEdit: json)
            return try JSONDecoder().decode(MiniAppsVisualPropertyInsertion.Response.self, from: JSONEncoder().encode(result))
        }, validate: { response in
            try snapshot.validatedProposal(response, propertyID: propertyID, input: input,
                source: original, file: file, version: snapshot.bindings.version, engine: engine)
        })
    }
}

func studioPropertyInsertionText(_ key: String.LocalizationValue) -> String {
    String(localized: key, table: "MiniAppsVisualPropertyInsertion", bundle: HanlinLocalization.bundle)
}
