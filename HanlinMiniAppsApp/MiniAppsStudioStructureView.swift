import Foundation
import HanlinLocalization
import SwiftUI

private struct StudioStructureContext {
    let snapshot: MiniAppsVisualStructure
    let source: String
    let rows: [MiniAppsVisualStructure.Row]
}

private struct StudioStructureDraft: Identifiable {
    let id = UUID()
    let context: StudioStructureContext
    let row: MiniAppsVisualStructure.Row
    let action: MiniAppsVisualStructure.Action
    let change: MiniAppsVisualStructure.Change
}

@MainActor
struct MiniAppsStudioStructureView: View {
    @Bindable var project: MiniAppsStudioProject
    @Environment(\.dismiss) private var dismiss
    @State private var context: StudioStructureContext?
    @State private var draft: StudioStructureDraft?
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
        NavigationStack {
            Group {
                if isLoading {
                    ProgressView(studioStructureText("Reading child components…"))
                } else if let failure {
                    ContentUnavailableView {
                        Label(studioStructureText("Children unavailable"), systemImage: "square.stack.3d.up")
                    } description: {
                        Text(failure)
                    } actions: {
                        Button(studioStructureText("Try again")) { refreshID = UUID() }
                    }
                } else if let context {
                    if context.rows.isEmpty {
                        ContentUnavailableView(studioStructureText("No child components"),
                            systemImage: "square.stack.3d.up",
                            description: Text(studioStructureText("Add a child component from Properties, then manage its position here.")))
                    } else {
                        children(context)
                    }
                }
            }
            .navigationTitle(studioStructureText("Manage children"))
            .navigationBarTitleDisplayMode(.inline)
            .accessibilityIdentifier("miniapps-studio-structure")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(studioStructureText("Done")) { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button(studioStructureText("Refresh"), systemImage: "arrow.clockwise") { refreshID = UUID() }
                        .disabled(isLoading || project.isBusy)
                }
            }
            .sheet(item: $draft) { value in
                MiniAppsStudioStructurePreview(project: project, draft: value, onApplied: {
                    draft = nil
                    dismiss()
                })
            }
            .task(id: request) {
                isLoading = true
                failure = nil
                context = nil
                do {
                    let loaded = try await project.loadVisualStructure()
                    try Task.checkCancellation()
                    guard let file = project.selectedPath else { throw MiniAppsVisualStructure.Failure.staleSource }
                    let rows = try loaded.snapshot.validatedRows(source: project.text, file: file,
                        version: project.version, engine: project.engine)
                    context = .init(snapshot: loaded.snapshot, source: loaded.source, rows: rows)
                    isLoading = false
                } catch is CancellationError {
                } catch MiniAppsVisualStructure.Failure.unavailable(let reason) {
                    guard !Task.isCancelled else { return }
                    failure = studioStructureUnavailable(reason)
                    isLoading = false
                } catch {
                    guard !Task.isCancelled else { return }
                    failure = studioStructureText("The source changed or its children could not be read. Refresh and try again.")
                    isLoading = false
                }
            }
        }
    }

    private func children(_ context: StudioStructureContext) -> some View {
        Form {
            Section {
                ForEach(context.rows) { row in
                    if row.kind == "component" {
                        LabeledContent {
                            Menu {
                                Button(studioStructureText("Move up"), systemImage: "arrow.up") {
                                    prepare(row, action: .moveUp, context: context)
                                }
                                .disabled(!row.allows(.moveUp))
                                Button(studioStructureText("Move down"), systemImage: "arrow.down") {
                                    prepare(row, action: .moveDown, context: context)
                                }
                                .disabled(!row.allows(.moveDown))
                                Button(studioStructureText("Remove"), role: .destructive) {
                                    prepare(row, action: .remove, context: context)
                                }
                            } label: {
                                Label(studioStructureText("Actions"), systemImage: "ellipsis.circle")
                            }
                            .disabled(project.isBusy)
                            .accessibilityLabel(studioStructureText("Child actions"))
                            .accessibilityValue(Text(verbatim: row.name ?? ""))
                            .accessibilityIdentifier("miniapps-structure-actions-" + row.id)
                        } label: {
                            Text(verbatim: row.name ?? "")
                        }
                    } else {
                        LabeledContent {
                            Image(systemName: "lock")
                                .accessibilityLabel(studioStructureText("Read only"))
                        } label: {
                            Text(studioStructureBarrier(row.reasonCode))
                            Text(verbatim: row.expectedText)
                                .font(.caption.monospaced()).foregroundStyle(.secondary).lineLimit(2)
                        }
                        .accessibilityIdentifier("miniapps-structure-barrier-" + row.id)
                    }
                }
            } header: {
                Text(verbatim: context.snapshot.context.selection?.name ?? studioStructureText("Children"))
            } footer: {
                Text(studioStructureText("Comments, expressions and other source content stay in place. Components cannot move across them."))
            }
        }
    }

    private func prepare(_ row: MiniAppsVisualStructure.Row, action: MiniAppsVisualStructure.Action,
                         context: StudioStructureContext) {
        do {
            guard let file = project.selectedPath, context.source.utf8.elementsEqual(project.text.utf8) else {
                throw MiniAppsVisualStructure.Failure.staleSource
            }
            let change = try context.snapshot.preview(childID: row.id, action: action, source: context.source,
                file: file, version: project.version, engine: project.engine)
            draft = .init(context: context, row: row, action: action, change: change)
        } catch MiniAppsVisualStructure.Failure.unchanged {
            failure = studioStructureText("These components have identical source. Moving them would not change the file.")
        } catch {
            failure = studioStructureText("The source changed. Refresh before editing its children.")
        }
    }
}

@MainActor
private struct MiniAppsStudioStructurePreview: View {
    @Bindable var project: MiniAppsStudioProject
    let onApplied: @MainActor () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var draft: StudioStructureDraft
    @State private var applyID: UUID?
    @State private var errorMessage: String?
    @State private var errorDetails: String?

    init(project: MiniAppsStudioProject, draft: StudioStructureDraft, onApplied: @escaping @MainActor () -> Void) {
        self.project = project
        self.onApplied = onApplied
        // Preserve the source that opened this preview across parent refreshes.
        _draft = State(initialValue: draft)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent(studioStructureText("Component"), value: draft.row.name ?? "")
                    LabeledContent(studioStructureText("Action"), value: studioStructureAction(draft.action))
                }
                Section(studioStructureText("Current source")) {
                    source(draft.change.expectedText, identifier: "miniapps-structure-before")
                }
                Section {
                    if draft.change.replacement.isEmpty {
                        Text(studioStructureText("This child will be removed."))
                            .foregroundStyle(.secondary)
                    } else {
                        source(draft.change.replacement, identifier: "miniapps-structure-after")
                    }
                } header: {
                    Text(studioStructureText("Proposed source"))
                } footer: {
                    Text(studioStructureText("The change is checked and saved when you choose Apply."))
                }
                if applyID != nil {
                    Section { ProgressView(studioStructureText("Checking and saving…")) }
                }
                if let errorMessage {
                    Section {
                        Text(errorMessage).foregroundStyle(.red)
                        if let errorDetails {
                            DisclosureGroup(studioStructureText("Details")) {
                                Text(verbatim: errorDetails).font(.caption).textSelection(.enabled)
                            }
                        }
                    }
                    .accessibilityIdentifier("miniapps-structure-error")
                }
            }
            .navigationTitle(studioStructureAction(draft.action))
            .navigationBarTitleDisplayMode(.inline)
            .accessibilityIdentifier("miniapps-structure-preview")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(studioStructureText("Cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(studioStructureText("Apply")) {
                        errorMessage = nil
                        errorDetails = nil
                        applyID = UUID()
                    }
                    .disabled(project.isBusy || applyID != nil)
                    .accessibilityIdentifier("miniapps-structure-apply")
                }
            }
            .task(id: applyID) {
                guard applyID != nil else { return }
                defer { applyID = nil }
                do {
                    try await project.applyVisualStructure(childID: draft.row.id, action: draft.action,
                        snapshot: draft.context.snapshot, source: draft.context.source)
                    try Task.checkCancellation()
                    onApplied()
                } catch is CancellationError {
                } catch MiniAppsVisualStructure.Failure.rejected(let message) {
                    guard !Task.isCancelled else { return }
                    errorMessage = studioStructureText("This change did not pass validation.")
                    errorDetails = message
                } catch {
                    guard !Task.isCancelled else { return }
                    errorMessage = studioStructureText("The source or SDK changed. Close this preview and refresh its children.")
                }
            }
        }
    }

    private func source(_ value: String, identifier: String) -> some View {
        ScrollView(.horizontal) {
            Text(verbatim: value)
                .font(.body.monospaced())
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityIdentifier(identifier)
    }
}

@MainActor
extension MiniAppsStudioProject {
    struct LoadedVisualStructure {
        let snapshot: MiniAppsVisualStructure
        let source: String
    }

    func loadVisualStructure() async throws -> LoadedVisualStructure {
        guard let file = selectedPath, engine == "expo",
              ["ts", "tsx", "js", "jsx", "mjs", "cts", "mts"].contains((file as NSString).pathExtension) else {
            throw MiniAppsVisualStructure.Failure.unavailable(nil)
        }
        let source = text
        let revision = version
        let result = try await AppRuntimeCore.shared.node.inspectMiniAppSource(
            project: authoringRoot, engine: engine, file: file, source: source,
            position: min(selection.location, source.utf16.count), version: revision,
            includeVisualStructure: true)
        try Task.checkCancellation()
        let response = try JSONDecoder().decode(MiniAppsVisualStructure.Response.self, from: JSONEncoder().encode(result))
        guard let snapshot = response.visualStructure, let currentFile = selectedPath else {
            throw MiniAppsVisualStructure.Failure.unavailable(nil)
        }
        guard snapshot.status == "supported" else {
            throw MiniAppsVisualStructure.Failure.unavailable(snapshot.reasonCode)
        }
        _ = try snapshot.validatedRows(source: text, file: currentFile, version: version, engine: engine)
        return .init(snapshot: snapshot, source: source)
    }

    func applyVisualStructure(childID: String, action: MiniAppsVisualStructure.Action,
                              snapshot: MiniAppsVisualStructure, source original: String) async throws {
        guard let file = selectedPath, let selection = snapshot.context.selection else {
            throw MiniAppsVisualStructure.Failure.staleSource
        }
        let request = try snapshot.editRequest(childID: childID, action: action, source: original,
            file: file, version: version, engine: engine)
        let json = try JSONDecoder().decode(RuntimeJSONValue.self, from: JSONEncoder().encode(request))
        try await applyInspectedSourceEdit(file: file, source: original, version: snapshot.context.version, fetch: {
            let result = try await AppRuntimeCore.shared.node.inspectMiniAppSource(
                project: authoringRoot, engine: engine, file: file, source: original,
                position: selection.start, version: snapshot.context.version, visualStructureEdit: json)
            return try JSONDecoder().decode(MiniAppsVisualStructure.Response.self, from: JSONEncoder().encode(result))
        }, validate: { response in
            try snapshot.validatedProposal(response, childID: childID, action: action, source: original,
                file: file, version: snapshot.context.version, engine: engine)
        })
    }
}

private func studioStructureAction(_ action: MiniAppsVisualStructure.Action) -> String {
    switch action {
    case .moveUp: studioStructureText("Move up")
    case .moveDown: studioStructureText("Move down")
    case .remove: studioStructureText("Remove child")
    }
}

private func studioStructureBarrier(_ reason: String?) -> String {
    switch reason {
    case "COMMENT_CHILD": studioStructureText("Comment")
    case "DYNAMIC_CHILD": studioStructureText("Dynamic expression")
    case "FRAGMENT_CHILD": studioStructureText("Fragment")
    case "TEXT_CHILD": studioStructureText("Text content")
    case "UNVERIFIED_CHILD": studioStructureText("Unverified component")
    default: studioStructureText("Source content")
    }
}

private func studioStructureUnavailable(_ reason: String?) -> String {
    switch reason {
    case "INCOMPLETE_PARENT": studioStructureText("Complete this JSX component in the source editor first.")
    case "AMBIGUOUS_CHILDREN", "JSX_SPREAD":
        studioStructureText("Edit spread, duplicate or explicit children attributes in the source editor.")
    case "UNRESOLVED_CHILDREN":
        studioStructureText("This component has no supported children slot in its original SDK.")
    default:
        studioStructureText("Select an original Expo parent component to manage its direct children.")
    }
}

func studioStructureText(_ key: String.LocalizationValue) -> String {
    String(localized: key, table: "MiniAppsVisualStructure", bundle: HanlinLocalization.bundle)
}
