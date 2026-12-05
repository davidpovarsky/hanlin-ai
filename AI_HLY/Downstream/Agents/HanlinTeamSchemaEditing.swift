import Foundation
import HanlinHostContracts
import HanlinPlatformContracts

/// Ephemeral editor identity over the original owner and Team DTO. This does
/// not validate schemas, persist profiles or change execution authority.
enum HanlinTeamSchemaEditing {
    /// A selected row must still exist exactly once. Array indices are not
    /// member identities and must be resolved again immediately before writing.
    static func memberIndex(_ id: UUID, in definition: HanlinAgentTeamDefinition) -> Int? {
        let matches = definition.members.indices.filter { definition.members[$0].id == id }
        return matches.count == 1 ? matches.first : nil
    }

    static func inputContext(owner: HanlinAgentProfile,
                             definition: HanlinAgentTeamDefinition) throws -> [String] {
        var context = definition
        // The shared schema Snapshot compares this field separately, including
        // its exact value. All other Team fields remain in the context.
        context.inputSchema = .object([:])
        return try identity(owner: owner, definition: context, field: ["inputSchema"])
    }

    static func outputContext(owner: HanlinAgentProfile,
                              definition: HanlinAgentTeamDefinition,
                              memberID: UUID, boundMemberID: UUID) throws -> [String] {
        guard memberID == boundMemberID,
              let index = memberIndex(memberID, in: definition) else {
            throw HanlinAgentSchemaEditing.EditError.changedValue
        }
        var context = definition
        context.members[index].outputSchema = nil
        return try identity(owner: owner, definition: context,
                            field: ["member", memberID.uuidString, "outputSchema"])
    }

    private static func identity(owner: HanlinAgentProfile,
                                 definition: HanlinAgentTeamDefinition,
                                 field: [String]) throws -> [String] {
        // The existing original codec retains Int64 and exact UTF-8 spelling.
        // These transient bytes never enter a label, log, store or grant.
        let ownerBytes = try HanlinWorkflowJSON.value(owner).canonicalJSONData(limits: .unbounded)
        let teamBytes = try HanlinWorkflowJSON.value(definition).canonicalJSONData(limits: .unbounded)
        return ["teamSchema"] + field + [ownerBytes.base64EncodedString(), teamBytes.base64EncodedString()]
    }
}
