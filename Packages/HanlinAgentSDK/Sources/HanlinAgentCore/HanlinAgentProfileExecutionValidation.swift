import Foundation
import HanlinHostContracts
import HanlinPlatformContracts

/// Reuses the SDK's original JSON Schema compiler for executable agent declarations.
public enum HanlinAgentProfileExecutionValidation {
    public static func validate(_ profile: HanlinAgentProfile) throws {
        try profile.validate()
        for action in profile.toolExports {
            let input = try action.inputSchema.canonicalJSONData()
            _ = try HanlinHostSchemaValidation.providerSchema(input)
            _ = try HanlinHostSchemaValidation(schemaJSON: input)
            if let output = action.outputSchema {
                _ = try HanlinHostSchemaValidation(schemaJSON: output.canonicalJSONData())
            }
        }
        for workflow in profile.workflows {
            _ = try HanlinHostSchemaValidation(schemaJSON: workflow.inputSchema.canonicalJSONData())
        }
        for team in profile.teams {
            _ = try HanlinHostSchemaValidation(schemaJSON: team.inputSchema.canonicalJSONData(limits: .unbounded))
            for member in team.members {
                if let schema = member.outputSchema {
                    _ = try HanlinHostSchemaValidation(schemaJSON: schema.canonicalJSONData(limits: .unbounded))
                }
                if let dynamic = member.dynamicProfile { try validate(dynamic) }
            }
        }
        if let schema = profile.runtime.responseSchema {
            _ = try HanlinHostSchemaValidation(schemaJSON: schema.canonicalJSONData())
        }
    }
}
