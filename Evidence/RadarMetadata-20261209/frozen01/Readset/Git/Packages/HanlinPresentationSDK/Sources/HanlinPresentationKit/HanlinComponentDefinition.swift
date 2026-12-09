import Foundation
import HanlinPlatformContracts

/// Immutable metadata for one semantic component at an exact original protocol mapping.
/// This value never installs a component, resolves a binding or grants action authority.
public struct HanlinComponentDefinition: Codable, Hashable, Sendable {
    public let reference: PresentationReference
    public let mapping: HanlinComponentProtocolMapping
    public let usage: HanlinComponentUsage

    /// Resolved JSON data properties, not the original wire schema or action expressions.
    public let resolvedPropertySchema: HanlinValueSchema
    /// Documentation examples only; never defaults applied to a runtime state store.
    public let exampleProperties: [String: PresentationValue]
    public let bindings: [HanlinComponentBindingDefinition]
    public let actions: [HanlinComponentActionDefinition]
    public let childSlots: [HanlinComponentChildSlotDefinition]
    public let requirements: HanlinComponentRequirements

    public init(
        reference: PresentationReference,
        mapping: HanlinComponentProtocolMapping,
        usage: HanlinComponentUsage,
        resolvedPropertySchema: HanlinValueSchema,
        exampleProperties: [String: PresentationValue] = [:],
        bindings: [HanlinComponentBindingDefinition] = [],
        actions: [HanlinComponentActionDefinition] = [],
        childSlots: [HanlinComponentChildSlotDefinition] = [],
        requirements: HanlinComponentRequirements
    ) {
        self.reference = reference
        self.mapping = mapping
        self.usage = usage
        self.resolvedPropertySchema = resolvedPropertySchema
        self.exampleProperties = exampleProperties
        self.bindings = bindings
        self.actions = actions
        self.childSlots = childSlots
        self.requirements = requirements
    }

    /// Checks metadata structure only. Original protocol validators still validate
    /// wire messages, property values, data paths, expressions, topology and authority.
    public func validateMetadata() throws {
        try requireComponentReference(reference, at: "reference")
        try requireComponentReference(mapping.catalog, at: "mapping.catalog")
        try requireComponentMetadataName(mapping.typeName, at: "mapping.typeName")
        if case let .a2UI(version) = mapping.format {
            try requireComponentMetadataName(version, at: "mapping.format.version")
        }

        try resolvedPropertySchema.validateDefinition()
        guard case let .object(properties, _, additionalProperties) = resolvedPropertySchema else {
            throw HanlinComponentMetadataError.invalidDefinition(
                path: "resolvedPropertySchema", reason: "resolved properties must use an object schema"
            )
        }
        let dataNames = Set(properties.keys)
        let bindingNames = try uniqueComponentMetadataNames(bindings.map { $0.property }, at: "bindings")
        let actionNames = try uniqueComponentMetadataNames(actions.map { $0.property }, at: "actions")
        let childNames = try uniqueComponentMetadataNames(childSlots.map { $0.property }, at: "childSlots")

        guard bindingNames.isSubset(of: dataNames) else {
            throw HanlinComponentMetadataError.invalidDefinition(
                path: "bindings", reason: "binding properties must name declared data properties"
            )
        }
        for binding in bindings {
            if let identity = binding.fieldIdentityProperty {
                try requireComponentMetadataName(identity, at: "bindings.fieldIdentityProperty")
                guard dataNames.contains(identity) else {
                    throw HanlinComponentMetadataError.invalidDefinition(
                        path: "bindings.fieldIdentityProperty",
                        reason: "field identity must name a declared data property"
                    )
                }
            }
        }
        guard actionNames.isDisjoint(with: dataNames) else {
            throw HanlinComponentMetadataError.invalidDefinition(
                path: "actions", reason: "action properties must be separate from data properties"
            )
        }
        guard childNames.isDisjoint(with: dataNames) else {
            throw HanlinComponentMetadataError.invalidDefinition(
                path: "childSlots", reason: "child slots must be separate from data properties"
            )
        }
        guard actionNames.isDisjoint(with: childNames) else {
            throw HanlinComponentMetadataError.invalidDefinition(
                path: "childSlots", reason: "child slots must be separate from action properties"
            )
        }

        switch requirements.accessibility.labelSource {
        case let .property(name):
            guard dataNames.contains(name) else {
                throw HanlinComponentMetadataError.invalidDefinition(
                    path: "requirements.accessibility.labelSource",
                    reason: "label property must name a declared data property"
                )
            }
        case let .childSlot(name):
            guard childNames.contains(name) else {
                throw HanlinComponentMetadataError.invalidDefinition(
                    path: "requirements.accessibility.labelSource",
                    reason: "label slot must name a declared child slot"
                )
            }
        case .hostProvided, .notApplicable:
            break
        }
        if let value = requirements.accessibility.valueProperty {
            guard dataNames.contains(value) else {
                throw HanlinComponentMetadataError.invalidDefinition(
                    path: "requirements.accessibility.valueProperty",
                    reason: "accessible value must name a declared data property"
                )
            }
        }

        guard !requirements.platforms.isEmpty, !requirements.renderTargets.isEmpty else {
            throw HanlinComponentMetadataError.invalidDefinition(
                path: "requirements", reason: "platform and render target requirements must be explicit"
            )
        }
        if let minimum = requirements.minimumHitTargetPoints,
           !minimum.isFinite || minimum <= 0 {
            throw HanlinComponentMetadataError.invalidDefinition(
                path: "requirements.minimumHitTargetPoints",
                reason: "minimum hit target must be finite and positive"
            )
        }
        for capability in requirements.requiredHostCapabilities.sorted() {
            try requireComponentMetadataName(capability, at: "requirements.requiredHostCapabilities")
        }

        if !additionalProperties, !Set(exampleProperties.keys).isSubset(of: dataNames) {
            throw HanlinComponentMetadataError.invalidDefinition(
                path: "exampleProperties", reason: "example keys must name declared data properties"
            )
        }
        // Use the existing value encoding boundary; do not interpret instances against
        // the descriptive schema, convert state or silently replace nonfinite values.
        _ = try JSONEncoder().encode(exampleProperties)
    }
}

public enum HanlinComponentUsage: String, Codable, Hashable, Sendable {
    /// Eligibility only; the original Host and protocol must still admit the component.
    case responseContent
    /// Host-owned UI is not made model-generatable by its metadata.
    case hostOnly
}

public struct HanlinComponentProtocolMapping: Codable, Hashable, Sendable {
    public enum Format: Codable, Hashable, Sendable {
        case openUI
        /// The actual wire version, distinct from the catalog reference's integer version.
        case a2UI(version: String)
    }

    public let format: Format
    public let catalog: PresentationReference
    public let typeName: String

    public init(format: Format, catalog: PresentationReference, typeName: String) {
        self.format = format
        self.catalog = catalog
        self.typeName = typeName
    }
}

public struct HanlinComponentBindingDefinition: Codable, Hashable, Sendable {
    public enum Access: String, Codable, Hashable, Sendable {
        case readOnly
        case readWrite
    }

    /// An original property key; its resolved type comes from resolvedPropertySchema.
    public let property: String
    public let access: Access
    /// An original form-name property, not an actual data path or writable binding.
    public let fieldIdentityProperty: String?

    public init(property: String, access: Access, fieldIdentityProperty: String? = nil) {
        self.property = property
        self.access = access
        self.fieldIdentityProperty = fieldIdentityProperty
    }
}

public struct HanlinComponentActionDefinition: Codable, Hashable, Sendable {
    public enum Intent: String, Codable, Hashable, Sendable {
        case activate
        case submit
        case dismiss
    }

    /// The original action property; its expression and dispatch stay with the runtime.
    public let property: String
    public let intent: Intent

    public init(property: String, intent: Intent) {
        self.property = property
        self.intent = intent
    }
}

public struct HanlinComponentChildSlotDefinition: Codable, Hashable, Sendable {
    public enum Cardinality: String, Codable, Hashable, Sendable {
        case single
        case list
    }

    public let property: String
    /// Shape only. Original schema owns requiredness, allowed types, limits and topology.
    public let cardinality: Cardinality

    public init(property: String, cardinality: Cardinality) {
        self.property = property
        self.cardinality = cardinality
    }
}

public struct HanlinComponentAccessibilityRequirements: Codable, Hashable, Sendable {
    public enum LabelSource: Codable, Hashable, Sendable {
        case property(String)
        case childSlot(String)
        case hostProvided
        case notApplicable
    }

    public enum Behavior: String, Codable, Hashable, Sendable {
        case dynamicType
        case rightToLeft
        case reduceMotion
        case reduceTransparency
    }

    public let labelSource: LabelSource
    public let valueProperty: String?
    /// Renderer obligations, not a claim of tested accessibility conformance.
    public let requiredBehaviors: Set<Behavior>

    public init(
        labelSource: LabelSource,
        valueProperty: String? = nil,
        requiredBehaviors: Set<Behavior>
    ) {
        self.labelSource = labelSource
        self.valueProperty = valueProperty
        self.requiredBehaviors = requiredBehaviors
    }
}

public struct HanlinComponentRequirements: Codable, Hashable, Sendable {
    public enum Platform: String, Codable, Hashable, Sendable {
        case iOS
        case macOS
    }

    public enum WidthBehavior: String, Codable, Hashable, Sendable {
        case intrinsic
        case containerWidth
    }

    /// Deployment/renderer obligations; actual implementation availability still applies.
    public let platforms: Set<Platform>
    public let renderTargets: Set<OpenUIRenderTarget>
    public let width: WidthBehavior
    public let minimumHitTargetPoints: Double?
    public let ownsScrolling: Bool
    public let accessibility: HanlinComponentAccessibilityRequirements
    /// Existing Host/profile capability keys, never new tool permissions.
    public let requiredHostCapabilities: Set<String>

    public init(
        platforms: Set<Platform>,
        renderTargets: Set<OpenUIRenderTarget>,
        width: WidthBehavior,
        minimumHitTargetPoints: Double? = nil,
        ownsScrolling: Bool = false,
        accessibility: HanlinComponentAccessibilityRequirements,
        requiredHostCapabilities: Set<String> = []
    ) {
        self.platforms = platforms
        self.renderTargets = renderTargets
        self.width = width
        self.minimumHitTargetPoints = minimumHitTargetPoints
        self.ownsScrolling = ownsScrolling
        self.accessibility = accessibility
        self.requiredHostCapabilities = requiredHostCapabilities
    }
}

public enum HanlinComponentMetadataError: Error, Equatable, Sendable {
    case invalidDefinition(path: String, reason: String)
}

private func requireComponentMetadataName(_ value: String, at path: String) throws {
    guard !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
        throw HanlinComponentMetadataError.invalidDefinition(path: path, reason: "name must not be blank")
    }
}

private func requireComponentReference(_ value: PresentationReference, at path: String) throws {
    try requireComponentMetadataName(value.id, at: path)
    guard value.version > 0 else {
        throw HanlinComponentMetadataError.invalidDefinition(path: path, reason: "version must be positive")
    }
}

private func uniqueComponentMetadataNames(_ values: [String], at path: String) throws -> Set<String> {
    var names: Set<String> = []
    for value in values {
        try requireComponentMetadataName(value, at: path)
        guard names.insert(value).inserted else {
            throw HanlinComponentMetadataError.invalidDefinition(
                path: path, reason: "property names must be unique"
            )
        }
    }
    return names
}
