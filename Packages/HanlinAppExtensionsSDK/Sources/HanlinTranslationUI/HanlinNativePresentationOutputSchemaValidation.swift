import Foundation
import HanlinPlatformContracts
import HanlinSchemaValidation
import HanlinScriptExtensions

/// Shared surface adapter over the original bounded, offline schema plan.
/// It owns no schemas, catalog, runtime, persistence or terminal state.
public enum HanlinNativePresentationOutputSchemaValidation {
    /// Retains the existing rich/JavaScript numeric boundary.
    public static func validate(_ schema: HanlinJSONSchemaDocument, _ output: HanlinValue) throws {
        try validate(schema) {
            try output.jsonValue(destination: .javaScriptBinary64).canonicalJSONData(limits: .canonical)
        }
    }

    /// Native JSON preserves the original exact Int64 representation.
    public static func validateNative(_ schema: HanlinJSONSchemaDocument, _ output: HanlinValue) throws {
        try validate(schema) {
            try output.jsonValue().canonicalJSONData(limits: .canonical)
        }
    }

    private static func validate(_ schema: HanlinJSONSchemaDocument,
                                 arguments: () throws -> Data) throws {
        let plan: HanlinSchemaValidation
        do {
            plan = try HanlinSchemaValidation(schemaJSON: schema.canonicalJSONData())
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw HanlinNativePresentationError.outputSchemaUnavailable
        }
        do {
            try plan.validate(argumentsJSON: arguments())
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw HanlinNativePresentationError.outputSchemaRejected
        }
    }
}
