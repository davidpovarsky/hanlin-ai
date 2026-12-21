import Foundation
import HanlinPlatformContracts
import HanlinScriptContracts

/// A reference to the original OpenUI program and its exact installed profile.
/// Version one is admitted only by the existing interactive Share surface.
public struct HanlinRichPresentationDescriptor: Codable, Hashable, Sendable {
    public let programRef: String
    public let programSHA256: String
    public let profileID: String
    public let profileVersion: Int
    public let resultStateKey: String
    public let allowedKinds: Set<HanlinNativePresentationKind>
    public let outputSchema: HanlinJSONSchemaDocument?

    public init(programRef: String, programSHA256: String, profileID: String,
                profileVersion: Int, resultStateKey: String,
                allowedKinds: Set<HanlinNativePresentationKind> = [.share],
                outputSchema: HanlinJSONSchemaDocument? = nil) {
        self.programRef = programRef
        self.programSHA256 = programSHA256
        self.profileID = profileID
        self.profileVersion = profileVersion
        self.resultStateKey = resultStateKey
        self.allowedKinds = allowedKinds
        self.outputSchema = outputSchema
    }

    /// Bind the schema of the exact original registered action, without a second catalog.
    public func bindingOutputSchema(_ schema: HanlinJSONSchemaDocument?) throws -> Self {
        let bound = Self(programRef: programRef, programSHA256: programSHA256,
            profileID: profileID, profileVersion: profileVersion,
            resultStateKey: resultStateKey, allowedKinds: allowedKinds, outputSchema: schema)
        try bound.validate()
        return bound
    }

    /// A declared action must satisfy its original entrypoint authority before its schema can bind.
    /// Only a genuinely undeclared presentation-only action may keep the legacy nil schema.
    public func bindingActionOutputSchema(actionID: String, exportedSymbol: String?,
                                         requiredHandler: String?,
                                         declaredActions: [HanlinActionDescriptor]) throws -> Self {
        try bindingOutputSchema(HanlinNativePresentationSchemaBinding.outputSchema(
            actionID: actionID, exportedSymbol: exportedSymbol,
            requiredHandler: requiredHandler, declaredActions: declaredActions))
    }

    // Reapply the original structural contract after synthesized Codable decoding.
    // A caller-provided contentHash is metadata, never the content-binding authority.
    func validatedOutputSchema() throws -> HanlinJSONSchemaDocument? {
        try HanlinNativePresentationSchemaBinding.validated(outputSchema)
    }

    public func validate() throws {
        try HanlinOpenUIPresentationMetadata(sourcePath: programRef,
            profileID: profileID, profileVersion: profileVersion,
            resultStateKey: resultStateKey).validate()
        guard allowedKinds == [.share] else { throw HanlinNativePresentationError.unavailable }
        _ = try validatedOutputSchema()
    }
}

/// A host's bounded local validator. It must not reenter the presentation store.
/// Required for a newly confirmed native or rich output that declares a schema.
public typealias HanlinNativePresentationOutputValidation =
    @Sendable (HanlinJSONSchemaDocument, HanlinValue) throws -> Void

public enum HanlinNativePresentationContentDescriptor: Hashable, Sendable {
    case widget(HanlinNativePresentationDescriptor)
    case openUI(HanlinRichPresentationDescriptor)

    public var programRef: String {
        switch self {
        case .widget(let descriptor): descriptor.programRef
        case .openUI(let descriptor): descriptor.programRef
        }
    }
    public var programSHA256: String {
        switch self {
        case .widget(let descriptor): descriptor.programSHA256
        case .openUI(let descriptor): descriptor.programSHA256
        }
    }

    func validatedOutputSchema() throws -> HanlinJSONSchemaDocument? {
        switch self {
        case .widget(let descriptor): try descriptor.validatedOutputSchema()
        case .openUI(let descriptor): try descriptor.validatedOutputSchema()
        }
    }
}

/// Resolves the optional output contract for one exact registered action.
/// Shared by the original presentation surfaces and direct host intent adapters;
/// this owns neither a catalog nor a schema engine.
public enum HanlinNativePresentationSchemaBinding {
    /// Undeclared legacy actions have no output contract. A declaration must be
    /// unique and match any supplied exported symbol and required handler.
    public static func outputSchema(actionID: String, exportedSymbol: String?,
                             requiredHandler: String?,
                             declaredActions: [HanlinActionDescriptor]) throws -> HanlinJSONSchemaDocument? {
        let declared = declaredActions.filter { $0.id.rawValue == actionID }
        guard !declared.isEmpty else { return nil }
        guard declared.count == 1,
              exportedSymbol == nil || exportedSymbol == actionID,
              requiredHandler == nil || declared[0].handler == requiredHandler else {
            throw HanlinNativePresentationError.invalidAction
        }
        return declared[0].outputSchema
    }

    static func validated(_ outputSchema: HanlinJSONSchemaDocument?) throws -> HanlinJSONSchemaDocument? {
        guard let outputSchema else { return nil }
        let schema = try HanlinJSONSchemaDocument(
            dialect: .init(validating: outputSchema.dialect.rawValue), root: outputSchema.root,
            contentHash: outputSchema.contentHash,
            sourceProviderInstanceID: outputSchema.sourceProviderInstanceID,
            findings: outputSchema.findings)
        _ = try schema.canonicalJSONData()
        return schema
    }
}

public struct HanlinPreparedRichPresentation: Sendable {
    public let request: HanlinNativePresentationRequest
    public let descriptor: HanlinRichPresentationDescriptor
    public let program: String
    public let revision: UInt64
    public let values: [String: HanlinValue]

    public init(request: HanlinNativePresentationRequest,
                descriptor: HanlinRichPresentationDescriptor, program: String,
                revision: UInt64, values: [String: HanlinValue]) {
        self.request = request
        self.descriptor = descriptor
        self.program = program
        self.revision = revision
        self.values = values
    }
}
