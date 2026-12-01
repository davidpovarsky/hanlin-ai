import Foundation
import Testing
import HanlinPresentationKit

// These literal pre-metadata fixtures use the original host() values and nested
// snapshot shape in PresentationScopeTests.swift at 5d313cd7fc64945125ab684bf24a61a76d0db36b
// (SHA256 0ba62c7fbbbe6c72ae60c9bd4d5bf0ed5832a75b083d1a714042195743886ac9).
// Do not replace them with JSON produced by the candidate initializer/encoder.
private let legacyComponentCatalogJSON = #"""
{
  "reference": {"id": "test.catalog", "version": 1},
  "renderTargets": ["react", "swiftui"],
  "componentNames": ["Text", "Slider"],
  "modelInstructions": "catalog v1"
}
"""#

private let legacyResolvedProfileJSON = #"""
{
  "appID": "hanlin",
  "profile": {
    "id": "standard", "version": 1, "shellID": "standard",
    "catalogIDs": [{"id": "test.catalog", "version": 1}],
    "themeID": "system", "motionPresetID": "v1.relaxed",
    "answerMode": "mixedMarkdownOpenUI",
    "capabilities": ["read", "write"],
    "renderTargets": ["react", "swiftui"],
    "sourcePresentation": "sentenceAndAnswer"
  },
  "shell": {"id": "standard", "title": "Standard", "usesSourcesSidebar": false},
  "catalogs": [{
    "reference": {"id": "test.catalog", "version": 1},
    "renderTargets": ["react", "swiftui"],
    "componentNames": ["Text", "Slider"],
    "modelInstructions": "catalog v1"
  }],
  "capabilities": ["read"],
  "renderTargets": ["react", "swiftui"]
}
"""#

@Suite("Component metadata contracts")
struct HanlinComponentDefinitionTests {
    @Test func literalLegacyDescriptorRoundTripsWithoutAddingMetadata() throws {
        let original = try JSONDecoder().decode(
            ComponentCatalogDescriptor.self, from: Data(legacyComponentCatalogJSON.utf8)
        )
        #expect(original.reference == PresentationReference("test.catalog", version: 1))
        #expect(original.renderTargets == [.react, .swiftui])
        #expect(original.componentNames == ["Text", "Slider"])
        #expect(original.modelInstructions == "catalog v1")
        #expect(original.componentDefinitions.isEmpty)

        let encoded = try JSONEncoder().encode(original)
        let object = try jsonObject(encoded)
        #expect(Set(object.keys) == ["reference", "renderTargets", "componentNames", "modelInstructions"])
        #expect(object["componentDefinitions"] == nil)
        #expect(try JSONDecoder().decode(ComponentCatalogDescriptor.self, from: encoded) == original)

        var registry = try ComponentCatalogRegistry([original])
        try registry.register(original)
        #expect(try registry.catalog(original.reference) == original)
    }

    @Test func literalLegacyProfileKeepsItsVersionAndOriginalHostIntersection() throws {
        let restored = try JSONDecoder().decode(
            ResolvedPresentationProfile.self, from: Data(legacyResolvedProfileJSON.utf8)
        )
        let oldCatalog = try #require(restored.catalogs.first)
        #expect(restored.profile.reference == PresentationReference("standard", version: 1))
        #expect(oldCatalog.modelInstructions == "catalog v1")
        #expect(oldCatalog.componentDefinitions.isEmpty)
        #expect(restored.capabilities == ["read"])

        let nextCatalog = ComponentCatalogDescriptor(
            reference: .init("test.catalog", version: 2), renderTargets: [.react, .swiftui],
            componentNames: ["Text", "Slider"], modelInstructions: "catalog v2"
        )
        let nextProfile = PresentationProfile(
            id: "standard", version: 2, shellID: "standard",
            catalogIDs: [nextCatalog.reference], capabilities: ["read", "write"]
        )
        let host = HostPresentationDescriptor(
            appID: restored.appID, defaultProfile: nextProfile.reference,
            availableProfiles: [restored.profile, nextProfile],
            catalogProviders: [oldCatalog, nextCatalog], shells: [restored.shell],
            hostCapabilities: ["read"], renderTargets: [.swiftui]
        )
        let next = try ProfileResolver.resolve(host: host, conversationID: UUID())
        #expect(next.profile.version == 2)
        #expect(next.capabilities == ["read"])
        #expect(next.renderTargets == [.swiftui])
        #expect(restored.profile.version == 1)
        #expect(restored.catalogs == [oldCatalog])
        let registry = try ComponentCatalogRegistry([oldCatalog, nextCatalog])
        #expect(try registry.catalog(oldCatalog.reference) == oldCatalog)

        let encoded = try JSONEncoder().encode(restored)
        let root = try jsonObject(encoded)
        let catalogs = try #require(root["catalogs"] as? [[String: Any]])
        #expect(catalogs.count == 1)
        let encodedCatalog = try #require(catalogs.first)
        #expect(encodedCatalog["componentDefinitions"] == nil)
        #expect(try JSONDecoder().decode(ResolvedPresentationProfile.self, from: encoded) == restored)
    }

    @Test(arguments: ["null", "{}", "42", "[{}]"])
    func presentNullOrMalformedMetadataIsNotAnAbsentField(_ fragment: String) throws {
        var object = try jsonObject(Data(legacyComponentCatalogJSON.utf8))
        object["componentDefinitions"] = try JSONSerialization.jsonObject(
            with: Data(fragment.utf8), options: [.fragmentsAllowed]
        )
        let bytes = try JSONSerialization.data(withJSONObject: object)
        #expect(throws: (any Error).self) {
            try JSONDecoder().decode(ComponentCatalogDescriptor.self, from: bytes)
        }
    }

    @Test func emptyMetadataPreservesOriginalOldFieldDecodingSemantics() throws {
        var object = try jsonObject(Data(legacyComponentCatalogJSON.utf8))
        object["reference"] = ["id": "", "version": 0]
        object["renderTargets"] = []
        object["componentNames"] = []
        object["modelInstructions"] = ""
        object["componentDefinitions"] = []
        let decoded = try JSONDecoder().decode(
            ComponentCatalogDescriptor.self,
            from: JSONSerialization.data(withJSONObject: object)
        )
        // The original descriptor imposed no semantic restrictions on these old fields.
        #expect(decoded.reference == PresentationReference("", version: 0))
        #expect(decoded.componentDefinitions.isEmpty)
        let registry = try ComponentCatalogRegistry([decoded])
        #expect(try registry.catalog(decoded.reference) == decoded)
        #expect(try jsonObject(JSONEncoder().encode(decoded))["componentDefinitions"] == nil)

        object.removeValue(forKey: "componentDefinitions")
        object["renderTargets"] = ["not-an-original-render-target"]
        #expect(throws: (any Error).self) {
            try JSONDecoder().decode(
                ComponentCatalogDescriptor.self,
                from: JSONSerialization.data(withJSONObject: object)
            )
        }
    }

    @Test func structuralValidationRunsAtDecoderEncoderAndOriginalRegistry() throws {
        let valid = inputDefinition()
        let invalid = HanlinComponentDefinition(
            reference: valid.reference, mapping: valid.mapping, usage: valid.usage,
            resolvedPropertySchema: .string(minLength: nil, maxLength: nil, pattern: nil),
            requirements: valid.requirements
        )
        let descriptor = catalog([invalid])
        expectMetadataFailure(at: "resolvedPropertySchema") {
            _ = try JSONEncoder().encode(descriptor)
        }
        expectMetadataFailure(at: "resolvedPropertySchema") {
            _ = try ComponentCatalogRegistry([descriptor])
        }

        // The definition's Codable value can be transported independently; the real
        // catalog decoder must reject it before a malformed descriptor is admitted.
        var raw = try jsonObject(JSONEncoder().encode(catalog([])))
        raw["componentDefinitions"] = try JSONSerialization.jsonObject(
            with: JSONEncoder().encode([invalid])
        )
        let bytes = try JSONSerialization.data(withJSONObject: raw)
        expectMetadataFailure(at: "resolvedPropertySchema") {
            _ = try JSONDecoder().decode(ComponentCatalogDescriptor.self, from: bytes)
        }
    }

    @Test func metadataConflictNeverRewritesAnExistingCatalogVersion() throws {
        let original = catalog([inputDefinition()])
        let withoutMetadata = catalog([])
        var historicalRegistry = try ComponentCatalogRegistry([withoutMetadata])
        #expect(throws: PresentationResolutionError.duplicateRegistration(original.reference.key)) {
            try historicalRegistry.register(original)
        }
        #expect(try historicalRegistry.catalog(original.reference).componentDefinitions.isEmpty)

        var registry = try ComponentCatalogRegistry([original])
        try registry.register(original)
        let conflict = catalog([inputDefinition(examples: ["value": .string("different example")])])
        #expect(conflict != original)
        #expect(throws: PresentationResolutionError.duplicateRegistration(original.reference.key)) {
            try registry.register(conflict)
        }
        #expect(try registry.catalog(original.reference) == original)

        let v2Reference = PresentationReference("openui.original", version: 2)
        let v2 = catalog(
            [inputDefinition(mapping: .init(format: .openUI, catalog: v2Reference, typeName: "Input"))],
            reference: v2Reference
        )
        try registry.register(v2)
        #expect(try registry.catalog(original.reference) == original)
        #expect(try registry.catalog(v2Reference) == v2)
        #expect(original.componentDefinitions.first?.reference == v2.componentDefinitions.first?.reference)
        #expect(try JSONDecoder().decode(
            ComponentCatalogDescriptor.self, from: JSONEncoder().encode(original)
        ) == original)
    }

    @Test func originalValueSchemaDefinitionErrorsReachRegistrationUnchanged() throws {
        let template = inputDefinition()
        let invalidDefinitions = [
            HanlinComponentDefinition(
                reference: template.reference, mapping: template.mapping, usage: template.usage,
                resolvedPropertySchema: .object(
                    properties: ["value": .number(minimum: 2, maximum: 1)],
                    required: [], additionalProperties: false
                ), requirements: requirements(valueProperty: nil)
            ),
            HanlinComponentDefinition(
                reference: template.reference, mapping: template.mapping, usage: template.usage,
                resolvedPropertySchema: .object(
                    properties: ["value": .number(minimum: .infinity, maximum: nil)],
                    required: [], additionalProperties: false
                ), requirements: requirements(valueProperty: nil)
            ),
            HanlinComponentDefinition(
                reference: template.reference, mapping: template.mapping, usage: template.usage,
                resolvedPropertySchema: .object(
                    properties: [:], required: ["undeclared"], additionalProperties: false
                ), requirements: requirements(valueProperty: nil)
            )
        ]
        for definition in invalidDefinitions {
            let expected = try #require(capturedError {
                try definition.resolvedPropertySchema.validateDefinition()
            })
            let actual = try #require(capturedError {
                _ = try ComponentCatalogRegistry([catalog([definition])])
            })
            #expect(String(reflecting: actual) == String(reflecting: expected))
        }
    }

    @Test(arguments: MetadataReferenceFailure.allCases)
    func metadataReferencesAreCheckedAtTheOriginalRegistry(_ failure: MetadataReferenceFailure) throws {
        let definition: HanlinComponentDefinition
        let expectedPath: String
        switch failure {
        case .undeclaredBinding:
            definition = inputDefinition(bindings: [.init(property: "missing", access: .readWrite)])
            expectedPath = "bindings"
        case .duplicateBinding:
            definition = inputDefinition(bindings: [
                .init(property: "value", access: .readWrite),
                .init(property: "value", access: .readOnly)
            ])
            expectedPath = "bindings"
        case .missingFieldIdentity:
            definition = inputDefinition(bindings: [
                .init(property: "value", access: .readWrite, fieldIdentityProperty: "missing")
            ])
            expectedPath = "bindings.fieldIdentityProperty"
        case .actionUsesDataProperty:
            definition = inputDefinition(actions: [.init(property: "value", intent: .activate)])
            expectedPath = "actions"
        case .childUsesDataProperty:
            definition = inputDefinition(slots: [.init(property: "value", cardinality: .single)])
            expectedPath = "childSlots"
        case .actionAndChildShareKey:
            definition = inputDefinition(
                actions: [.init(property: "action", intent: .activate)],
                slots: [.init(property: "action", cardinality: .single)]
            )
            expectedPath = "childSlots"
        case .unknownLabelProperty:
            definition = inputDefinition(requirements: requirements(label: .property("missing")))
            expectedPath = "requirements.accessibility.labelSource"
        case .unknownLabelSlot:
            definition = inputDefinition(requirements: requirements(label: .childSlot("missing")))
            expectedPath = "requirements.accessibility.labelSource"
        }
        expectMetadataFailure(at: expectedPath) {
            _ = try ComponentCatalogRegistry([catalog([definition])])
        }
    }

    @Test(arguments: MetadataCatalogFailure.allCases)
    func definitionsMustMatchTheirExactContainingCatalog(_ failure: MetadataCatalogFailure) {
        let descriptor: ComponentCatalogDescriptor
        let expectedPath: String
        switch failure {
        case .wrongVersion:
            descriptor = catalog([inputDefinition(mapping: .init(
                format: .openUI, catalog: .init("openui.original", version: 2), typeName: "Input"
            ))])
            expectedPath = "mapping.catalog"
        case .unknownType:
            descriptor = catalog([inputDefinition(mapping: .init(
                format: .openUI, catalog: .init("openui.original"), typeName: "InventedInput"
            ))])
            expectedPath = "mapping.typeName"
        case .unadvertisedTarget:
            descriptor = catalog([inputDefinition(requirements: requirements(targets: [.react, .swiftui]))])
            expectedPath = "requirements.renderTargets"
        case .duplicateWireMapping:
            descriptor = catalog([inputDefinition(), inputDefinition(examples: [:])])
            expectedPath = "componentDefinitions"
        }
        expectMetadataFailure(at: expectedPath) {
            _ = try ComponentCatalogRegistry([descriptor])
        }
    }

    @Test(arguments: MetadataRequirementFailure.allCases)
    func rendererRequirementsRejectInvalidMetadataWithoutClaimingSupport(_ failure: MetadataRequirementFailure) {
        let value: HanlinComponentRequirements
        let expectedPath: String
        switch failure {
        case .nonfiniteHitTarget:
            value = requirements(hitTarget: .infinity)
            expectedPath = "requirements.minimumHitTargetPoints"
        case .nonpositiveHitTarget:
            value = requirements(hitTarget: 0)
            expectedPath = "requirements.minimumHitTargetPoints"
        case .noPlatform:
            value = requirements(platforms: [])
            expectedPath = "requirements"
        case .noRenderTarget:
            value = requirements(targets: [])
            expectedPath = "requirements"
        case .blankCapability:
            value = requirements(capabilities: ["  "])
            expectedPath = "requirements.requiredHostCapabilities"
        }
        expectMetadataFailure(at: expectedPath) {
            _ = try ComponentCatalogRegistry([catalog([inputDefinition(requirements: value)])])
        }
    }

    @Test func examplesRemainTypedDataAndCannotExpandHostCapabilities() throws {
        let examples: [String: PresentationValue] = [
            "value": .string("שלום"), "name": .string("query"),
            "extra": .object(["enabled": .bool(true), "count": .number(3), "items": .array([.null])])
        ]
        let base = inputDefinition()
        let definition = HanlinComponentDefinition(
            reference: base.reference, mapping: base.mapping, usage: .hostOnly,
            resolvedPropertySchema: .object(
                properties: ["name": .string(minLength: nil, maxLength: nil, pattern: nil),
                             "value": .string(minLength: nil, maxLength: nil, pattern: nil)],
                required: [], additionalProperties: true
            ),
            exampleProperties: examples, bindings: base.bindings,
            requirements: requirements(capabilities: ["write"])
        )
        let descriptor = catalog([definition])
        let profile = PresentationProfile(
            id: "standard", shellID: "standard", catalogIDs: [descriptor.reference],
            capabilities: ["read", "write"]
        )
        let host = HostPresentationDescriptor(
            appID: "metadata-fixture", defaultProfile: profile.reference,
            availableProfiles: [profile], catalogProviders: [descriptor],
            shells: [.init(id: "standard", title: "Standard")], hostCapabilities: ["read"],
            renderTargets: [.swiftui]
        )
        let resolved = try ProfileResolver.resolve(host: host, conversationID: UUID())
        #expect(resolved.capabilities == ["read"])
        #expect(definition.usage == .hostOnly)
        let restored = try JSONDecoder().decode(
            ComponentCatalogDescriptor.self, from: JSONEncoder().encode(descriptor)
        )
        #expect(restored.componentDefinitions.first?.exampleProperties == examples)

        let unknownExample = inputDefinition(examples: ["not-declared": .string("x")])
        expectMetadataFailure(at: "exampleProperties") {
            _ = try ComponentCatalogRegistry([catalog([unknownExample])])
        }
        #expect(throws: (any Error).self) {
            _ = try ComponentCatalogRegistry([catalog([inputDefinition(examples: ["value": .number(.nan)])])])
        }
    }

    @Test func originalProtocolMappingsPreserveFieldAndChildDifferences() throws {
        let openInput = inputDefinition()
        let basicReference = PresentationReference(
            "https://a2ui.org/specification/v1_0/catalogs/basic/catalog.json", version: 1
        )
        let basicInput = HanlinComponentDefinition(
            reference: openInput.reference,
            mapping: .init(format: .a2UI(version: "1.0"), catalog: basicReference, typeName: "TextField"),
            usage: .responseContent,
            resolvedPropertySchema: .object(
                properties: [
                    "label": .string(minLength: nil, maxLength: nil, pattern: nil),
                    "value": .string(minLength: nil, maxLength: nil, pattern: nil)
                ], required: [], additionalProperties: true
            ),
            bindings: [.init(property: "value", access: .readWrite)],
            requirements: requirements(label: .property("label"))
        )
        let openButton = containerDefinition(
            semanticID: "hanlin.component.button", format: .openUI,
            catalog: .init("openui.original"), typeName: "Button",
            slots: [], actions: [.init(property: "action", intent: .activate)],
            label: .property("label")
        )
        let basicButton = containerDefinition(
            semanticID: "hanlin.component.button", format: .a2UI(version: "1.0"),
            catalog: basicReference, typeName: "Button",
            slots: [.init(property: "child", cardinality: .single)],
            actions: [.init(property: "action", intent: .activate)], label: .childSlot("child")
        )
        let openCard = containerDefinition(
            semanticID: "hanlin.component.card", format: .openUI,
            catalog: .init("openui.original"), typeName: "Card",
            slots: [.init(property: "children", cardinality: .list)]
        )
        let basicCard = containerDefinition(
            semanticID: "hanlin.component.card", format: .a2UI(version: "1.0"),
            catalog: basicReference, typeName: "Card",
            slots: [.init(property: "child", cardinality: .single)]
        )
        // This is the existing in-memory metadata registry, not an A2UI Session or
        // a new runtime catalog installation. No model or tool is invoked here.
        let registry = try ComponentCatalogRegistry([
            catalog([openInput, openButton, openCard], names: ["Input", "Button", "Card"]),
            catalog([basicInput, basicButton, basicCard],
                    reference: basicReference, names: ["TextField", "Button", "Card"])
        ])
        #expect(try registry.catalog(basicReference).componentDefinitions.count == 3)
        #expect(openInput.reference == basicInput.reference)
        #expect(openInput.bindings.first?.fieldIdentityProperty == "name")
        #expect(basicInput.bindings.first?.fieldIdentityProperty == nil)
        #expect(basicInput.mapping.format == .a2UI(version: "1.0"))
        #expect(openButton.requirements.accessibility.labelSource == .property("label"))
        #expect(basicButton.requirements.accessibility.labelSource == .childSlot("child"))
        #expect(openCard.childSlots == [.init(property: "children", cardinality: .list)])
        #expect(basicCard.childSlots == [.init(property: "child", cardinality: .single)])
        #expect(try JSONDecoder().decode(
            HanlinComponentDefinition.self, from: JSONEncoder().encode(basicInput)
        ) == basicInput)
    }
}

enum MetadataReferenceFailure: CaseIterable, Sendable {
    case undeclaredBinding, duplicateBinding, missingFieldIdentity
    case actionUsesDataProperty, childUsesDataProperty, actionAndChildShareKey
    case unknownLabelProperty, unknownLabelSlot
}

enum MetadataCatalogFailure: CaseIterable, Sendable {
    case wrongVersion, unknownType, unadvertisedTarget, duplicateWireMapping
}

enum MetadataRequirementFailure: CaseIterable, Sendable {
    case nonfiniteHitTarget, nonpositiveHitTarget, noPlatform, noRenderTarget, blankCapability
}

private func jsonObject(_ data: Data) throws -> [String: Any] {
    let decoded = try JSONSerialization.jsonObject(with: data)
    return try #require(decoded as? [String: Any])
}

private func capturedError(_ operation: () throws -> Void) -> (any Error)? {
    do {
        try operation()
        return nil
    } catch {
        return error
    }
}

private func expectMetadataFailure(at path: String, _ operation: () throws -> Void) {
    do {
        try operation()
        Issue.record(Testing.Comment(rawValue: "Expected metadata validation failure at " + path))
    } catch let error as HanlinComponentMetadataError {
        switch error {
        case let .invalidDefinition(actualPath, _):
            #expect(actualPath == path)
        }
    } catch {
        Issue.record(Testing.Comment(rawValue: "Expected metadata error, received " + String(reflecting: error)))
    }
}

private func requirements(
    platforms: Set<HanlinComponentRequirements.Platform> = [.iOS],
    targets: Set<OpenUIRenderTarget> = [.swiftui],
    hitTarget: Double? = nil,
    label: HanlinComponentAccessibilityRequirements.LabelSource = .hostProvided,
    valueProperty: String? = "value",
    capabilities: Set<String> = []
) -> HanlinComponentRequirements {
    .init(
        platforms: platforms, renderTargets: targets, width: .containerWidth,
        minimumHitTargetPoints: hitTarget,
        accessibility: .init(
            labelSource: label, valueProperty: valueProperty,
            requiredBehaviors: [.dynamicType, .rightToLeft, .reduceMotion, .reduceTransparency]
        ), requiredHostCapabilities: capabilities
    )
}

private func inputDefinition(
    mapping: HanlinComponentProtocolMapping = .init(
        format: .openUI, catalog: .init("openui.original"), typeName: "Input"
    ),
    examples: [String: PresentationValue] = ["name": .string("query"), "value": .string("")],
    bindings: [HanlinComponentBindingDefinition] = [
        .init(property: "value", access: .readWrite, fieldIdentityProperty: "name")
    ],
    actions: [HanlinComponentActionDefinition] = [],
    slots: [HanlinComponentChildSlotDefinition] = [],
    requirements valueRequirements: HanlinComponentRequirements = requirements()
) -> HanlinComponentDefinition {
    .init(
        reference: .init("hanlin.component.text-input"), mapping: mapping, usage: .responseContent,
        resolvedPropertySchema: .object(
            properties: [
                "name": .string(minLength: nil, maxLength: nil, pattern: nil),
                "value": .string(minLength: nil, maxLength: nil, pattern: nil)
            ], required: [], additionalProperties: false
        ),
        exampleProperties: examples, bindings: bindings, actions: actions,
        childSlots: slots, requirements: valueRequirements
    )
}

private func containerDefinition(
    semanticID: String,
    format: HanlinComponentProtocolMapping.Format,
    catalog: PresentationReference,
    typeName: String,
    slots: [HanlinComponentChildSlotDefinition],
    actions: [HanlinComponentActionDefinition] = [],
    label: HanlinComponentAccessibilityRequirements.LabelSource = .notApplicable
) -> HanlinComponentDefinition {
    .init(
        reference: .init(semanticID),
        mapping: .init(format: format, catalog: catalog, typeName: typeName),
        usage: .responseContent,
        resolvedPropertySchema: .object(
            properties: label == .property("label")
                ? ["label": .string(minLength: nil, maxLength: nil, pattern: nil)] : [:],
            required: [], additionalProperties: true
        ),
        actions: actions, childSlots: slots,
        requirements: requirements(label: label, valueProperty: nil)
    )
}

private func catalog(
    _ definitions: [HanlinComponentDefinition],
    reference: PresentationReference = .init("openui.original"),
    names: [String] = ["Input"]
) -> ComponentCatalogDescriptor {
    .init(
        reference: reference, renderTargets: [.swiftui], componentNames: names,
        modelInstructions: "Metadata test fixture; no runtime catalog installation.",
        componentDefinitions: definitions
    )
}
