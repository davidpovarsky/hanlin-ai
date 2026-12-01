import Foundation
import SwiftUI
import UniformTypeIdentifiers
import HanlinAgentCore
import HanlinHostContracts
import HanlinLocalization
import HanlinPlatformContracts

enum HanlinTeamText {
    static func value(_ key: String) -> String {
        String(localized: String.LocalizationValue("team." + key), table: "AgentTeams", bundle: HanlinLocalization.bundle)
    }
}

enum HanlinTeamMemberKind: String, CaseIterable {
    case saved, dynamic, routing
    var title: String { HanlinTeamText.value("kind." + rawValue) }
    var symbol: String {
        switch self { case .saved: "person.crop.circle"; case .dynamic: "person.crop.circle.badge.plus"; case .routing: "arrow.triangle.branch" }
    }
    init(_ member: HanlinAgentTeamMember) {
        self = member.dynamicProfile != nil ? .dynamic : member.routing != nil ? .routing : .saved
    }
}

/// Draft changes use the original SDK graph and schema validation. The existing
/// AllModels profile writer is the sole durable save and revision boundary.
enum HanlinTeamEditing {
    static func upserting(_ draft: HanlinAgentTeamDefinition, replacing original: HanlinAgentTeamDefinition?,
                          in definitions: [HanlinAgentTeamDefinition], ownerID: UUID) throws -> [HanlinAgentTeamDefinition] {
        var result = definitions, candidate = draft
        if let original {
            guard candidate.id == original.id, let index = result.firstIndex(where: { $0.id == original.id }),
                  result[index] == original else { throw HanlinAgentProfileError.revisionConflict }
            candidate.revision = original.revision
            if candidate != original {
                guard original.revision < Int.max else {
                    throw HanlinAgentProfileError.invalid(HanlinTeamText.value("revisionOverflow"))
                }
                candidate.revision += 1
            }
            result[index] = candidate
        } else {
            guard !result.contains(where: { $0.id == candidate.id }) else { throw HanlinAgentProfileError.revisionConflict }
            candidate.revision = 1
            result.append(candidate)
        }
        try validate(result, ownerID: ownerID)
        return result
    }

    static func validate(_ definitions: [HanlinAgentTeamDefinition], ownerID: UUID) throws {
        guard Set(definitions.map(\.id)).count == definitions.count else { throw HanlinHostError.invalidArguments }
        for definition in definitions {
            try definition.validate(ownerAgentID: ownerID)
            _ = try HanlinHostSchemaValidation(schemaJSON: definition.inputSchema.canonicalJSONData(limits: .unbounded))
            for member in definition.members {
                if let schema = member.outputSchema {
                    _ = try HanlinHostSchemaValidation(schemaJSON: schema.canonicalJSONData(limits: .unbounded))
                }
            }
        }
    }

    static func removingMembers(_ ids: Set<UUID>, from definition: HanlinAgentTeamDefinition) -> HanlinAgentTeamDefinition {
        var copy = definition
        copy.members.removeAll { ids.contains($0.id) }
        for index in copy.members.indices { copy.members[index].dependencies.removeAll { ids.contains($0) } }
        copy.outputMemberIDs.removeAll { ids.contains($0) }
        return copy
    }

    static func removingCandidates(_ ids: Set<UUID>, from routing: HanlinAgentRoutingConfiguration) -> HanlinAgentRoutingConfiguration {
        var copy = routing
        copy.candidates.removeAll { ids.contains($0.agentID) }
        copy.rules.removeAll { ids.contains($0.agentID) }
        if let fallback = copy.fallbackAgentID, ids.contains(fallback) { copy.fallbackAgentID = nil }
        return copy
    }

    static func member(_ kind: HanlinTeamMemberKind, owner: HanlinAgentProfile,
                       selectedAgent: HanlinAgentChildReference? = nil) -> HanlinAgentTeamMember {
        var member = HanlinAgentTeamMember(title: HanlinTeamText.value("newMember"), task: .reference("/goal"))
        switch kind {
        case .saved: member.agent = selectedAgent
        case .dynamic: member.dynamicProfile = .init(name: HanlinTeamText.value("newDynamicAgent"), model: owner.model)
        case .routing: member.routing = .init(mode: .manual)
        }
        return member
    }

    static func definition(_ data: Data, ownerID: UUID) throws -> HanlinAgentTeamDefinition {
        let value = try HanlinJSONValue.decodeCanonicalJSON(data, limits: .unbounded)
        let definition = try HanlinWorkflowJSON.decode(HanlinAgentTeamDefinition.self, from: value)
        try validate([definition], ownerID: ownerID)
        return definition
    }
}

struct HanlinTeamDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    let data: Data
    init(_ definition: HanlinAgentTeamDefinition, ownerID: UUID) throws {
        try HanlinTeamEditing.validate([definition], ownerID: ownerID)
        data = Data(try HanlinWorkflowJSON.display(definition).utf8)
    }
    init(configuration: ReadConfiguration) throws {
        guard let bytes = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        let value = try HanlinJSONValue.decodeCanonicalJSON(bytes, limits: .unbounded)
        _ = try HanlinWorkflowJSON.decode(HanlinAgentTeamDefinition.self, from: value)
        // The importing view supplies its actual owner ID for semantic validation.
        data = bytes
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}
