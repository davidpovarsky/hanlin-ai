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
}
