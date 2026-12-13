import Foundation
import HanlinSkillFormat

/// A read-only presentation of the document already parsed by the original importer.
/// No metadata is reparsed, coerced into policy, or evaluated against an environment.
struct SkillImportRequirementsSummary: Sendable {
    struct Declaration: Identifiable, Sendable {
        enum Kind: Equatable, Sendable {
            case requirements, compatibility, manualInvocation, modelInvocation, runtimeMetadata
        }

        let id: String
        let kind: Kind
        let fieldPath: String
        let value: SkillMetadataNode
    }

    struct ActionRoute: Sendable {
        let relativePath: String
        /// Supplied by the original SkillRuntimeRequirements.suggestedEngine(path:).
        /// This identifier is a route suggestion, never an observed engine binding.
        let suggestedEngineID: String
    }

    let hasOriginalDocument: Bool
    let requirements: [Declaration]
    let compatibility: [Declaration]
    let invocation: [Declaration]
    let runtimeMetadata: [Declaration]
    let findings: [SkillMetadataFinding]
    let actionRoutes: [ActionRoute]

    init(document: SkillMarkdownDocument?, actionRoutes: [ActionRoute]) {
        hasOriginalDocument = document != nil
        self.actionRoutes = actionRoutes
        findings = document?.findings ?? []
        var requirements: [Declaration] = []
        var compatibility: [Declaration] = []
        var invocation: [Declaration] = []
        var runtimeMetadata: [Declaration] = []

        // Preserve ordering and every exact matching entry; do not use a Dictionary
        // or a last-key-wins projection for tagged/Unicode/ambiguous metadata.
        for (index, entry) in (document?.root.mapping ?? []).enumerated() {
            guard let key = entry.key.stringValue else { continue }
            func declaration(_ kind: Declaration.Kind) -> Declaration {
                .init(id: "root-\(index)", kind: kind, fieldPath: key, value: entry.value)
            }
            if key.utf8.elementsEqual("requires".utf8) {
                requirements.append(declaration(.requirements))
            } else if key.utf8.elementsEqual("compatibility".utf8) {
                compatibility.append(declaration(.compatibility))
            } else if key.utf8.elementsEqual("user-invocable".utf8) {
                invocation.append(declaration(.manualInvocation))
            } else if key.utf8.elementsEqual("disable-model-invocation".utf8) {
                invocation.append(declaration(.modelInvocation))
            } else if key.utf8.elementsEqual("metadata".utf8) {
                if case .mapping(let tag, let entries) = entry.value,
                   tag.rawValue == "tag:yaml.org,2002:map" {
                    for (childIndex, child) in entries.enumerated() {
                        guard let name = child.key.stringValue,
                              name.utf8.elementsEqual("openclaw".utf8)
                                || name.utf8.elementsEqual("clawdbot".utf8) else { continue }
                        runtimeMetadata.append(.init(id: "root-\(index)-\(childIndex)",
                            kind: .runtimeMetadata, fieldPath: "metadata.\(name)", value: child.value))
                    }
                } else {
                    // Upstream also accepts a metadata string. Display its original
                    // value instead of parsing JSON or starting Node in this preview.
                    runtimeMetadata.append(declaration(.runtimeMetadata))
                }
            }
        }
        self.requirements = requirements
        self.compatibility = compatibility
        self.invocation = invocation
        self.runtimeMetadata = runtimeMetadata
    }
}
