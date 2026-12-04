import Foundation
import HanlinLocalization
import HanlinSkillFormat
import SwiftUI

enum SkillImportRequirementsL10n {
    static func string(_ key: String) -> String {
        HanlinLocalization.bundle.localizedString(forKey: key, value: nil, table: "SkillImportRequirements")
    }

    static func count(_ key: String, _ value: Int) -> String {
        String(format: string(key), Int64(value))
    }
}

/// Native, passive sections embedded in the original import preview.
struct SkillImportRequirementsView: View {
    let summary: SkillImportRequirementsSummary

    var body: some View {
        Group {
            Section(SkillImportRequirementsL10n.string("Declared requirements")) {
                Text(SkillImportRequirementsL10n.string("These are declarations from SKILL.md. Importing does not check or install dependencies."))
                    .font(.footnote).foregroundStyle(.secondary)
                if !summary.hasOriginalDocument {
                    Text(SkillImportRequirementsL10n.string("Original metadata is unavailable."))
                } else if summary.requirements.isEmpty && summary.runtimeMetadata.isEmpty {
                    Text(SkillImportRequirementsL10n.string("No requirements are listed in the imported metadata."))
                        .font(.footnote).foregroundStyle(.secondary)
                }
                ForEach(summary.requirements) { declaration in
                    declarationRow(declaration, title: "Requirements")
                }
                ForEach(summary.runtimeMetadata) { declaration in
                    declarationRow(declaration, title: "Runtime metadata")
                }
            }
            .accessibilityIdentifier("hanlin-skill-import-declared-requirements")

            if !summary.compatibility.isEmpty {
                Section(SkillImportRequirementsL10n.string("Compatibility declared by author")) {
                    ForEach(summary.compatibility) { declaration in
                        declarationRow(declaration, title: "Compatibility")
                    }
                }
                .accessibilityIdentifier("hanlin-skill-import-declared-compatibility")
            }

            if !summary.invocation.isEmpty {
                Section(SkillImportRequirementsL10n.string("Invocation declarations")) {
                    Text(SkillImportRequirementsL10n.string("Invocation settings are shown as written. The runtime evaluates their effective policy."))
                        .font(.footnote).foregroundStyle(.secondary)
                    ForEach(summary.invocation) { declaration in
                        declarationRow(declaration,
                            title: declaration.kind == .manualInvocation ? "Manual invocation" : "Disable model invocation")
                    }
                }
                .accessibilityIdentifier("hanlin-skill-import-declared-invocation")
            }

            if !summary.findings.isEmpty {
                Section(SkillImportRequirementsL10n.string("Parser findings")) {
                    ForEach(Array(summary.findings.enumerated()), id: \.offset) { index, finding in
                        VStack(alignment: .leading, spacing: 4) {
                            Label(SkillImportRequirementsL10n.string(finding.severity == .error ? "Error" : "Warning"),
                                  systemImage: finding.severity == .error ? "exclamationmark.circle" : "exclamationmark.triangle")
                                .font(.caption).foregroundStyle(.secondary)
                            Text(verbatim: finding.message)
                            Text(verbatim: finding.code).font(.caption.monospaced()).foregroundStyle(.secondary)
                        }
                        .accessibilityIdentifier("hanlin-skill-import-metadata-finding-\(index)")
                    }
                }
            }

            Section(SkillImportRequirementsL10n.string("Suggested engines")) {
                Text(SkillImportRequirementsL10n.string("Engine suggestions come from resource names. Availability and execution have not been checked."))
                    .font(.footnote).foregroundStyle(.secondary)
                if summary.actionRoutes.isEmpty {
                    Text(SkillImportRequirementsL10n.string("No script engine was suggested. Instructions can still be imported."))
                        .font(.footnote).foregroundStyle(.secondary)
                }
                ForEach(Array(summary.actionRoutes.enumerated()), id: \.offset) { index, route in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(verbatim: route.relativePath).font(.body.monospaced()).textSelection(.enabled)
                        Text(verbatim: engineLabel(route.suggestedEngineID))
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    .accessibilityIdentifier("hanlin-skill-import-suggested-engine-\(index)")
                }
            }
            .accessibilityIdentifier("hanlin-skill-import-suggested-engines")
        }
    }

    private func declarationRow(_ declaration: SkillImportRequirementsSummary.Declaration, title: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(SkillImportRequirementsL10n.string(title)).font(.subheadline)
            Text(verbatim: declaration.fieldPath).font(.caption.monospaced()).foregroundStyle(.secondary)
            SkillImportMetadataValueView(node: declaration.value)
        }
        .accessibilityIdentifier("hanlin-skill-import-declaration-\(declaration.id)")
    }

    /// Display labels only. The caller supplies the route from the original router.
    private func engineLabel(_ identifier: String) -> String {
        switch identifier {
        case "hanlin.node": "Node.js"
        case "hanlin.typescript": "TypeScript"
        case "hanlin.python": "Python"
        case "hanlin.javascriptcore": "JavaScriptCore"
        case "hanlin.ios-system": SkillImportRequirementsL10n.string("Shell")
        default: SkillImportRequirementsL10n.string("Unknown engine")
        }
    }
}

/// Collections are expanded on demand using the original nodes. This avoids
/// eagerly materializing a potentially large nested metadata tree in the List.
private struct SkillImportMetadataValueView: View {
    let node: SkillMetadataNode
    @State private var expanded = false

    var body: some View {
        switch node {
        case .scalar(let scalar):
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: scalar.text.isEmpty
                     ? SkillImportRequirementsL10n.string("Empty value") : scalar.text)
                    .textSelection(.enabled)
                Text(verbatim: scalarType(scalar.tag.rawValue))
                    .font(.caption2).foregroundStyle(.secondary)
            }
        case .sequence(let tag, let values):
            DisclosureGroup(isExpanded: $expanded) {
                if expanded {
                    ForEach(Array(values.enumerated()), id: \.offset) { index, value in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(SkillImportRequirementsL10n.count("Item %lld", index + 1))
                                .font(.caption).foregroundStyle(.secondary)
                            SkillImportMetadataValueView(node: value)
                        }
                    }
                }
            } label: {
                collectionLabel("%lld items", count: values.count, tag: tag, standardTag: "tag:yaml.org,2002:seq")
            }
        case .mapping(let tag, let entries):
            DisclosureGroup(isExpanded: $expanded) {
                if expanded {
                    ForEach(Array(entries.enumerated()), id: \.offset) { _, entry in
                        VStack(alignment: .leading, spacing: 4) {
                            if let key = entry.key.stringValue {
                                Text(verbatim: key).font(.caption.monospaced()).textSelection(.enabled)
                            } else {
                                Text(SkillImportRequirementsL10n.string("Mapping key")).font(.caption)
                                SkillImportMetadataValueView(node: entry.key)
                                Text(SkillImportRequirementsL10n.string("Mapping value")).font(.caption)
                            }
                            SkillImportMetadataValueView(node: entry.value)
                        }
                    }
                }
            } label: {
                collectionLabel("%lld fields", count: entries.count, tag: tag, standardTag: "tag:yaml.org,2002:map")
            }
        }
    }

    private func collectionLabel(_ key: String, count: Int, tag: SkillYAMLTag, standardTag: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(SkillImportRequirementsL10n.count(key, count))
            if tag.rawValue != standardTag {
                Text(verbatim: tag.rawValue).font(.caption2.monospaced()).foregroundStyle(.secondary)
            }
        }
    }

    private func scalarType(_ tag: String) -> String {
        switch tag {
        case "tag:yaml.org,2002:str": SkillImportRequirementsL10n.string("String")
        case "tag:yaml.org,2002:bool": SkillImportRequirementsL10n.string("Boolean")
        case "tag:yaml.org,2002:int", "tag:yaml.org,2002:float": SkillImportRequirementsL10n.string("Number")
        case "tag:yaml.org,2002:null": SkillImportRequirementsL10n.string("Null")
        default: tag
        }
    }
}
