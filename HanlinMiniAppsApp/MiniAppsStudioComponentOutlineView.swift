import Foundation
import HanlinLocalization
import SwiftUI

@MainActor
struct MiniAppsStudioComponentOutlineView: View {
    @Bindable var project: MiniAppsStudioProject
    @Environment(\.dismiss) private var dismiss
    @State private var outline: MiniAppsComponentOutline?
    @State private var roots: [MiniAppsComponentOutline.Node] = []
    @State private var query = ""
    @State private var isLoading = true
    @State private var failure: String?
    @State private var refreshID = UUID()

    private struct Request: Hashable {
        let file: String?
        let version: Int
        let refreshID: UUID
    }

    private var request: Request {
        Request(file: project.selectedPath, version: project.version, refreshID: refreshID)
    }

    private var matches: [MiniAppsComponentOutline.Node] {
        roots.compactMap { $0.matching(query) }
    }

    var body: some View {
        NavigationStack {
            Group {
                if isLoading {
                    ProgressView(studioOutlineText("Reading components…"))
                } else if let failure {
                    ContentUnavailableView {
                        Label(studioOutlineText("Components unavailable"), systemImage: "square.grid.2x2")
                    } description: {
                        Text(failure)
                    } actions: {
                        Button(studioOutlineText("Try again")) { refreshID = UUID() }
                    }
                } else if roots.isEmpty, (outline?.unsupportedNodeCount ?? 0) > 0 {
                    ContentUnavailableView(studioOutlineText("Components unavailable"),
                        systemImage: "square.grid.2x2",
                        description: Text(studioOutlineText("Some source items cannot be inspected visually.")))
                } else if roots.isEmpty {
                    ContentUnavailableView(studioOutlineText("No components in this file"),
                        systemImage: "list.bullet.indent",
                        description: Text(studioOutlineText("Choose a source file with Expo or NativeScript components.")))
                } else {
                    List {
                        if (outline?.unsupportedNodeCount ?? 0) > 0 {
                            Text(studioOutlineText("Some source items cannot be inspected visually."))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        OutlineGroup(matches, children: \.children) { node in
                            Button {
                                do {
                                    guard let outline else { return }
                                    try project.selectComponent(node.id, from: outline)
                                    dismiss()
                                } catch {
                                    failure = studioOutlineText("This source changed. Refresh the components before selecting one.")
                                }
                            } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(verbatim: node.entry.name).font(.headline)
                                    if node.entry.editablePropertyCount > 0 {
                                        Text(studioOutlineText("Editable values: \(node.entry.editablePropertyCount)"))
                                            .font(.caption).foregroundStyle(.secondary)
                                    } else {
                                        Text(studioOutlineText("No editable literal values"))
                                            .font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                            }
                            .disabled(project.isBusy)
                            .accessibilityIdentifier("miniapps-component-" + node.id)
                        }
                    }
                    .overlay {
                        if matches.isEmpty { ContentUnavailableView.search(text: query) }
                    }
                }
            }
            .navigationTitle(studioOutlineText("Components"))
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, prompt: studioOutlineText("Search components"))
            .accessibilityIdentifier("miniapps-studio-components")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(studioOutlineText("Done")) { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button(studioOutlineText("Refresh"), systemImage: "arrow.clockwise") { refreshID = UUID() }
                        .disabled(isLoading)
                }
            }
            .task(id: request) {
                isLoading = true
                failure = nil
                do {
                    let value = try await project.loadComponentOutline()
                    try Task.checkCancellation()
                    guard let file = project.selectedPath else { throw MiniAppsComponentOutline.Failure.staleSource }
                    let tree = try value.tree(source: project.text, file: file,
                                              version: project.version, engine: project.engine)
                    outline = value
                    roots = tree
                    isLoading = false
                } catch is CancellationError {
                } catch MiniAppsComponentOutline.Failure.unavailable {
                    guard !Task.isCancelled else { return }
                    failure = studioOutlineText("Choose a source file with Expo or NativeScript components.")
                    isLoading = false
                } catch {
                    guard !Task.isCancelled else { return }
                    failure = studioOutlineText("The components could not be read. Refresh and try again.")
                    isLoading = false
                }
            }
        }
    }
}

@MainActor
extension MiniAppsStudioProject {
    private struct OutlineResponse: Decodable {
        let componentOutline: MiniAppsComponentOutline?
    }

    func loadComponentOutline() async throws -> MiniAppsComponentOutline {
        guard let file = selectedPath, ["expo", "nativescript"].contains(engine),
              ["ts", "tsx", "js", "jsx", "mjs", "cts", "mts"].contains((file as NSString).pathExtension) else {
            throw MiniAppsComponentOutline.Failure.unavailable
        }
        let source = text
        let revision = version
        let result = try await AppRuntimeCore.shared.node.inspectMiniAppSource(
            project: authoringRoot, engine: engine, file: file, source: source,
            position: min(selection.location, source.utf16.count), version: revision,
            includeComponentOutline: true)
        try Task.checkCancellation()
        let response = try JSONDecoder().decode(OutlineResponse.self, from: JSONEncoder().encode(result))
        guard let outline = response.componentOutline, let currentFile = selectedPath else {
            throw MiniAppsComponentOutline.Failure.unavailable
        }
        _ = try outline.tree(source: text, file: currentFile, version: version, engine: engine)
        return outline
    }

    func selectComponent(_ id: String, from outline: MiniAppsComponentOutline) throws {
        guard !isBusy, let file = selectedPath else { throw MiniAppsComponentOutline.Failure.unavailable }
        let next = try outline.selection(for: id, source: text, file: file, version: version, engine: engine)
        selection = next
        selectedCompletion = nil
        showsSuggestions = false
    }
}

func studioOutlineText(_ key: String.LocalizationValue) -> String {
    String(localized: key, table: "MiniAppsComponentOutline", bundle: HanlinLocalization.bundle)
}
