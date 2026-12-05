import SwiftUI
import HanlinLocalization

@MainActor
struct HanlinWorkspaceArtifactFilterView: View {
    @Binding var filters: HanlinWorkspaceArtifactFilters
    let options: HanlinWorkspaceArtifactFilters.Options
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Form {
            Section {
                field("Source", all: "All sources", selection: $filters.source,
                      options: options.sources, identifier: "source")
                field("Retention", all: "All retention types", selection: $filters.retention,
                      options: options.retentions, identifier: "retention")
                field("File type", all: "All file types", selection: $filters.mimeType,
                      options: options.mimeTypes, identifier: "type")
                field("Workspace", all: "All workspaces", selection: $filters.workspace,
                      options: options.workspaces, identifier: "workspace")
            } footer: {
                Text(HanlinWorkspaceArtifactFilterText.value(
                    "Filters apply to the displayed version. Its earlier versions remain available."))
            }
            if options.hasUnavailableSelection(filters) {
                Text(HanlinWorkspaceArtifactFilterText.value(
                    "A selected option is no longer available. Choose another option or clear the filters."))
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("hanlin-artifact-filter-unavailable")
            }
        }
        .navigationTitle(HanlinWorkspaceArtifactFilterText.value("Filter artifacts"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(HanlinWorkspaceArtifactFilterText.value("Clear filters")) { filters = .init() }
                    .disabled(!filters.isActive)
                    .accessibilityIdentifier("hanlin-artifact-filters-clear")
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(HanlinWorkspaceArtifactFilterText.value("Done")) { dismiss() }
                    .accessibilityIdentifier("hanlin-artifact-filters-done")
            }
        }
    }

    private func field(_ title: String, all: String,
                       selection: Binding<HanlinWorkspaceArtifactFilters.Choice?>,
                       options: [HanlinWorkspaceArtifactFilters.Choice], identifier: String) -> some View {
        Picker(HanlinWorkspaceArtifactFilterText.value(title), selection: selection) {
            Text(HanlinWorkspaceArtifactFilterText.value(all))
                .tag(nil as HanlinWorkspaceArtifactFilters.Choice?)
            if let selected = selection.wrappedValue, !options.contains(selected) {
                Text(String(format: HanlinWorkspaceArtifactFilterText.value("Unavailable: %@"), selected.title))
                    .tag(Optional(selected))
            }
            ForEach(options) { option in
                Text(option.title).tag(Optional(option))
            }
        }
        .accessibilityIdentifier("hanlin-artifact-filter-" + identifier)
    }
}

@MainActor
struct HanlinWorkspaceArtifactFilterSummary: View {
    @Binding var filters: HanlinWorkspaceArtifactFilters

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(HanlinWorkspaceArtifactFilterText.value("Filters active"),
                  systemImage: "line.3.horizontal.decrease.circle")
            Text(filters.selectedChoices.map(\.title).joined(separator: ", "))
                .font(.caption).foregroundStyle(.secondary)
            Button(HanlinWorkspaceArtifactFilterText.value("Clear filters")) { filters = .init() }
        }
        .accessibilityIdentifier("hanlin-artifact-filters-summary")
    }
}

enum HanlinWorkspaceArtifactFilterText {
    static func value(_ key: String) -> String {
        NSLocalizedString(key, tableName: "WorkspaceArtifactFilters",
                          bundle: HanlinLocalization.bundle, comment: "")
    }

    static func source(_ originalKind: String) -> String {
        switch originalKind {
        case "hostFile": value("Files")
        case "toolResult": value("Tool results")
        default: originalKind
        }
    }

    static func retention(_ originalKind: String) -> String {
        switch originalKind {
        case "durable": value("Persistent")
        case "cache": value("Temporary")
        default: originalKind
        }
    }
}
