import SwiftUI
import HanlinLocalization

/// Native presentation of already available metadata. Opening is an explicit
/// callback to the original Detail/issued-handle boundary, never a payload read.
@MainActor
struct HanlinWorkspaceArtifactProvenanceView: View {
    typealias Projection = HanlinWorkspaceArtifactProvenance
    let snapshot: Projection.Snapshot?
    let sourceLabel: String
    let titleFor: (HanlinAgentArtifactDescriptor) -> String
    let onOpen: (Projection.Selection) -> Void

    var body: some View {
        Section {
            if let snapshot {
                LabeledContent(artifactProvenanceText("Source"), value: sourceLabel)
                if snapshot.rows.isEmpty {
                    Text(artifactProvenanceText("No recorded dependencies."))
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(snapshot.rows) { row in
                        if row.canOpen, let selection = try? snapshot.selection(at: row.index) {
                            Button { onOpen(selection) } label: { label(row) }
                                .accessibilityIdentifier("hanlin-artifact-related-open-" + String(row.index))
                        } else {
                            LabeledContent {
                                Text(status(row.availability)).foregroundStyle(.secondary)
                            } label: {
                                label(row)
                            }
                            .accessibilityIdentifier("hanlin-artifact-related-unavailable-" + String(row.index))
                        }
                    }
                }
            } else {
                Text(artifactProvenanceText("Related artifacts are unavailable."))
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text(artifactProvenanceText("Related artifacts"))
        } footer: {
            Text(artifactProvenanceText("Opens the recorded version in this workspace. A newer version is never substituted."))
        }
        .accessibilityIdentifier("hanlin-artifact-related-section")
    }

    private func label(_ row: Projection.Row) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: row.artifact.map(titleFor) ?? artifactProvenanceText("Recorded artifact"))
            Text(artifactProvenanceText("Version") + " " + row.reference.version.formatted())
                .font(.caption).foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.leading)
    }

    private func status(_ availability: Projection.Availability) -> String {
        switch availability {
        case .available: artifactProvenanceText("Available")
        case .missing: artifactProvenanceText("Version unavailable")
        case .removed: artifactProvenanceText("Removed")
        case .ambiguous: artifactProvenanceText("Conflicting records")
        case .changed: artifactProvenanceText("Version no longer matches")
        case .invalid: artifactProvenanceText("Record unavailable")
        case .sourceRemoved: artifactProvenanceText("Source removed")
        }
    }
}

func artifactProvenanceText(_ key: String.LocalizationValue) -> String {
    String(localized: key, table: "WorkspaceArtifactProvenance", bundle: HanlinLocalization.bundle)
}
