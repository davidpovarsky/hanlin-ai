import Foundation
import HanlinHostContracts
import HanlinPlatformContracts
import Testing
@testable import AI_Hanlin

@MainActor
@Suite("Original Host catalog effect revision")
struct HanlinHostCatalogEffectRevisionTests {
    @Test(arguments: [
        HanlinHostWriteGuarantee.independentObjectCreation,
        .atomicRevisionMutation,
        .hostManagedMutation
    ])
    func changedEffectPolicyInvalidatesTheOriginalCatalogSnapshot(
        guarantee: HanlinHostWriteGuarantee
    ) throws {
        let namespace = try HanlinConversationNamespace(
            app: "hanlin", account: "catalog-test", workspace: "catalog-test", space: "catalog-test"
        )
        let context = HanlinHostContext(namespace: namespace, sceneID: UUID(), generation: UUID())
        let logical = try HanlinLogicalToolID(
            providerInstanceID: .init(validating: "native.catalog-test"),
            localToolID: .init(validating: "same-declaration")
        )
        let revision = try HanlinDescriptorRevision(1)
        let schemaData = Data(#"{"type":"object","additionalProperties":false}"#.utf8)
        let schema = try HanlinJSONSchemaDocument.decodeCanonicalJSON(schemaData, defaultDialect: .draft2020_12)
        let descriptor = try HanlinToolDescriptor(
            logicalID: logical, descriptorRevision: revision, owner: .system,
            title: .init(["en": "Same declaration"]), summary: .init(["en": "Same original declaration"]),
            inputSchema: schema, capabilities: [], risk: .read, presentation: .init()
        )
        let route = HanlinToolRoute(alias: "same_declaration", logicalToolID: logical, descriptorRevision: revision)
        let readTool = HanlinHostTool(route: route, descriptor: descriptor, writeGuarantee: .readOnly,
            originalInputSchemaJSON: schemaData)
        let changedTool = HanlinHostTool(route: route, descriptor: descriptor, writeGuarantee: guarantee,
            originalInputSchemaJSON: schemaData)

        let original = try HanlinOriginalToolCatalog.make(source: nil, context: context,
            additionalTools: [readTool])
        let repeated = try HanlinOriginalToolCatalog.make(source: nil, context: context,
            additionalTools: [readTool])
        let changed = try HanlinOriginalToolCatalog.make(source: nil, context: context,
            additionalTools: [changedTool])

        // Exercise the actual application catalog; the only changed input is the
        // Host's typed effect guarantee, not a second hash or a test catalog.
        #expect(original.catalog.revision == repeated.catalog.revision)
        #expect(original.catalog.revision != changed.catalog.revision)
        #expect(original.catalog.context == changed.catalog.context)
        #expect(original.catalog.tools.count == 1 && changed.catalog.tools.count == 1)
        #expect(original.catalog.tools[0].route.logicalToolID == changed.catalog.tools[0].route.logicalToolID)
        #expect(original.catalog.tools[0].descriptor.descriptorRevision == changed.catalog.tools[0].descriptor.descriptorRevision)
        #expect(original.catalog.tools[0].originalInputSchemaJSON == changed.catalog.tools[0].originalInputSchemaJSON)
        #expect(original.catalog.tools[0].writeGuarantee == .readOnly)
        #expect(changed.catalog.tools[0].writeGuarantee == guarantee)
        #expect(original.definitions.isEmpty && changed.definitions.isEmpty)
    }

    @Test(arguments: [
        HanlinHostNativeUIComponent(kind: .screen, placements: [.sheet]),
        .init(kind: .picker, placements: [.inline]),
        .init(kind: .screen, placements: [.inline, .sheet])
    ])
    func changedNativeUIMetadataInvalidatesTheOriginalCatalogSnapshot(
        component: HanlinHostNativeUIComponent
    ) throws {
        let namespace = try HanlinConversationNamespace(
            app: "hanlin", account: "catalog-test", workspace: "catalog-test", space: "catalog-test"
        )
        let context = HanlinHostContext(namespace: namespace, sceneID: UUID(), generation: UUID())
        let logical = try HanlinLogicalToolID(
            providerInstanceID: .init(validating: "native.catalog-test"),
            localToolID: .init(validating: "same-native-declaration")
        )
        let revision = try HanlinDescriptorRevision(1)
        let schemaData = Data(#"{"type":"object","additionalProperties":false}"#.utf8)
        let schema = try HanlinJSONSchemaDocument.decodeCanonicalJSON(schemaData, defaultDialect: .draft2020_12)
        let descriptor = try HanlinToolDescriptor(
            logicalID: logical, descriptorRevision: revision, owner: .system,
            title: .init(["en": "Same native declaration"]), summary: .init(["en": "Same original declaration"]),
            inputSchema: schema, outputSchema: schema, capabilities: [], risk: .read, presentation: .init()
        )
        let route = HanlinToolRoute(alias: "same_native_declaration", logicalToolID: logical, descriptorRevision: revision)
        let plainTool = HanlinHostTool(route: route, descriptor: descriptor, writeGuarantee: .readOnly,
            originalInputSchemaJSON: schemaData)
        let nativeTool = HanlinHostTool(route: route, descriptor: descriptor, writeGuarantee: .readOnly,
            originalInputSchemaJSON: schemaData, nativeUI: .init(kind: .screen, placements: [.inline]))
        let changedTool = HanlinHostTool(route: route, descriptor: descriptor, writeGuarantee: .readOnly,
            originalInputSchemaJSON: schemaData, nativeUI: component)

        let without = try HanlinOriginalToolCatalog.make(source: nil, context: context,
            additionalTools: [plainTool])
        let original = try HanlinOriginalToolCatalog.make(source: nil, context: context,
            additionalTools: [nativeTool])
        let repeated = try HanlinOriginalToolCatalog.make(source: nil, context: context,
            additionalTools: [nativeTool])
        let changed = try HanlinOriginalToolCatalog.make(source: nil, context: context,
            additionalTools: [changedTool])

        // Exercise the application's original catalog with only presentation metadata changed.
        #expect(original.catalog.revision == repeated.catalog.revision)
        #expect(original.catalog.revision != without.catalog.revision)
        #expect(original.catalog.revision != changed.catalog.revision)
        #expect(original.catalog.context == changed.catalog.context)
        #expect(without.catalog.tools.count == 1 && original.catalog.tools.count == 1 && changed.catalog.tools.count == 1)
        #expect(without.catalog.tools[0].nativeUI == nil)
        #expect(original.catalog.tools[0].nativeUI == nativeTool.nativeUI)
        #expect(changed.catalog.tools[0].nativeUI == component)
        #expect(original.catalog.tools[0].route.logicalToolID == changed.catalog.tools[0].route.logicalToolID)
        #expect(original.catalog.tools[0].descriptor.descriptorRevision == changed.catalog.tools[0].descriptor.descriptorRevision)
        #expect(original.catalog.tools[0].descriptor.outputSchema == changed.catalog.tools[0].descriptor.outputSchema)
        #expect(original.catalog.tools[0].originalInputSchemaJSON == changed.catalog.tools[0].originalInputSchemaJSON)
        #expect(original.catalog.tools[0].writeGuarantee == changed.catalog.tools[0].writeGuarantee)
        #expect(without.definitions.isEmpty && original.definitions.isEmpty && changed.definitions.isEmpty)
    }
}
