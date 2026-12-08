import Foundation
import JSON
import HanlinExactJSONSchema

/// The original bounded, offline JSON Schema plan, available without the agent runtime.
/// Canonical application values remain owned by their existing platform contracts.
public struct HanlinSchemaValidation: Sendable {
    public enum Failure: Error, Equatable, Sendable {
        case inputTooLarge, invalidArguments
    }

    private let plan: CompiledJSONSchema
    package static let maximumBytes = 1_048_576
    package static var limits: JSONLimits {
        var limits = JSONLimits.conservative
        limits[.inputBytes] = UInt64(maximumBytes)
        limits[.schemaBytes] = UInt64(maximumBytes)
        return limits
    }
    private static var options: JSONSchemaOptions { .init(limits: limits, formatAssertion: false,
        output: .basic, diagnosticPolicy: .complete, collectAnnotations: false) }

    public init(schemaJSON: Data) throws {
        try Task.checkCancellation()
        let schema = try Self.parse(schemaJSON)
        // Reuse the original offline registry. Unresolved external references fail.
        plan = try JSONSchemaCompiler(options: Self.options).compileWithReport(schema, registry: .empty).result
        try Task.checkCancellation()
    }

    public func validate(argumentsJSON: Data) throws {
        try Task.checkCancellation()
        let value = try Self.parse(argumentsJSON)
        let verdict = try plan.validate(value, options: Self.options)
        guard verdict.isValid, verdict.diagnosticsComplete else { throw Failure.invalidArguments }
        try Task.checkCancellation()
    }

    package static func parse(_ data: Data) throws -> JSON {
        guard data.count <= maximumBytes else { throw Failure.inputTooLarge }
        return try JSONParser(options: .init(limits: limits)).parse(data)
    }
}
