import Foundation
import HanlinPlatformContracts
import HanlinSchemaValidation
import HanlinScriptExtensions

/// A thin presentation boundary over the original bounded, offline schema plan.
/// It owns no schemas, catalog, runtime, persistence or terminal state.
enum HanlinMiniAppOutputSchemaValidation {
    static func validate(_ schema: HanlinJSONSchemaDocument, _ output: HanlinValue) throws {
        let plan: HanlinSchemaValidation
        do {
            plan = try HanlinSchemaValidation(schemaJSON: schema.canonicalJSONData())
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw HanlinNativePresentationError.outputSchemaUnavailable
        }
        do {
            try plan.validate(argumentsJSON: output.jsonValue(destination: .javaScriptBinary64)
                .canonicalJSONData(limits: .canonical))
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw HanlinNativePresentationError.outputSchemaRejected
        }
    }
}
