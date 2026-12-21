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

    @Test func originalSourcesWithoutNativeUIDeclarationsKeepTheirLegacyCatalog() throws {
        let fixture = try OriginalLocalExecutionFixture.make()
        let source: any HanlinOriginalToolSource = fixture.source
        let context = fixture.invocation.session.context
        let first = try HanlinOriginalToolCatalog.make(source: source, context: context)
        let repeated = try HanlinOriginalToolCatalog.make(source: source, context: context)
        let tool = try #require(first.catalog.tools.first)

        // This original source predates the optional declaration and has no new witness.
        #expect(source.nativeUI(for: "local_receipt") == nil)
        #expect(source.nativeUI(for: "unknown") == nil)
        #expect(first.catalog.tools.count == 1 && first.definitions.count == 1)
        #expect(tool.nativeUI == nil && tool.descriptor.outputSchema == nil)
        #expect(first.catalog.revision == repeated.catalog.revision)
        #expect(tool.route.logicalToolID == fixture.invocation.request.logicalToolID)
        #expect(fixture.source.calls == 0)
    }

    @Test func nativeDeclarationsSurviveTheOriginalAuthorityAndHostCatalog() throws {
        let tool = QuickCalculateTool(), original = tool.catalogEntry
        let namespace = try HanlinConversationNamespace(
            app: "hanlin", account: "catalog-test", workspace: "catalog-test", space: "catalog-test")
        let context = HanlinHostContext(namespace: namespace, sceneID: UUID(), generation: UUID())
        let output = try HanlinJSONSchemaDocument.decodeCanonicalJSON(
            Data(#"{"type":"object","properties":{"value":{"type":"number"}},"required":["value"],"additionalProperties":false}"#.utf8),
            defaultDialect: .draft2020_12)
        let changedOutput = try HanlinJSONSchemaDocument.decodeCanonicalJSON(
            Data(#"{"type":"object","properties":{"value":{"type":"integer"}},"required":["value"],"additionalProperties":false}"#.utf8),
            defaultDialect: .draft2020_12)
        let component = HanlinHostNativeUIComponent(kind: .screen, placements: [.inline])
        let changedComponent = HanlinHostNativeUIComponent(kind: .picker, placements: [.sheet])

        func declaration(outputSchema: HanlinJSONSchemaDocument? = nil,
                         nativeUI: HanlinHostNativeUIComponent? = nil) -> NativeToolCatalogEntry {
            .init(name: original.name, title: original.title, summary: original.summary,
                categories: original.categories, keywords: original.keywords, examples: original.examples,
                isSensitive: original.isSensitive, requiredCapabilities: original.requiredCapabilities,
                approval: original.approval, systemImage: original.systemImage,
                sourceAppID: original.sourceAppID, sourceAppTitle: original.sourceAppTitle,
                isEnabledByDefault: original.isEnabledByDefault, isVisibleInSettings: original.isVisibleInSettings,
                presentationProfile: original.presentationProfile, composerConfiguration: original.composerConfiguration,
                outputSchema: outputSchema, nativeUI: nativeUI)
        }

        let legacy = try nativeDeclarationCatalog(entry: original, context: context)
        let explicitNil = try nativeDeclarationCatalog(entry: declaration(), context: context)
        let schemaOnly = try nativeDeclarationCatalog(entry: declaration(outputSchema: output), context: context)
        let native = try nativeDeclarationCatalog(entry: declaration(outputSchema: output, nativeUI: component), context: context)
        let repeated = try nativeDeclarationCatalog(entry: declaration(outputSchema: output, nativeUI: component), context: context)
        let newSchema = try nativeDeclarationCatalog(entry: declaration(outputSchema: changedOutput, nativeUI: component), context: context)
        let newUI = try nativeDeclarationCatalog(entry: declaration(outputSchema: output, nativeUI: changedComponent), context: context)
        let legacyTool = try #require(legacy.catalog.tools.first { $0.route.alias == tool.name })
        let legacyRoute = try #require(legacy.authority.resolution(alias: tool.name))
        let nativeTool = try #require(native.catalog.tools.first { $0.route.alias == tool.name })
        let newUITool = try #require(newUI.catalog.tools.first { $0.route.alias == tool.name })

        #expect(legacyTool.descriptor.outputSchema == nil && legacyTool.nativeUI == nil)
        #expect(legacy.authority.catalog.revision == explicitNil.authority.catalog.revision)
        #expect(legacy.catalog.revision == explicitNil.catalog.revision)
        #expect(native.authority.catalog.revision == repeated.authority.catalog.revision)
        #expect(native.catalog.revision == repeated.catalog.revision)
        #expect(schemaOnly.authority.catalog.revision != legacy.authority.catalog.revision)
        #expect(schemaOnly.catalog.revision != legacy.catalog.revision)
        #expect(native.authority.catalog.revision != schemaOnly.authority.catalog.revision)
        #expect(native.catalog.revision != schemaOnly.catalog.revision)
        #expect(newSchema.authority.catalog.revision != native.authority.catalog.revision)
        #expect(newSchema.catalog.revision != native.catalog.revision)
        #expect(newUI.authority.catalog.revision != native.authority.catalog.revision)
        #expect(newUI.catalog.revision != native.catalog.revision)
        #expect(nativeTool.descriptor.outputSchema == output && nativeTool.nativeUI == component)
        #expect(newUITool.nativeUI == changedComponent && newUITool.descriptor == nativeTool.descriptor)
        #expect(newSchema.catalog.tools.first { $0.route.alias == tool.name }?.descriptor.outputSchema == changedOutput)
        #expect(schemaOnly.source.nativeUI(for: tool.name) == nil)
        #expect(native.source.nativeUI(for: tool.name) == component)
        #expect(native.authority.resolution(alias: tool.name)?.nativeUI == component)

        for current in [legacy, explicitNil, schemaOnly, native, repeated, newSchema, newUI] {
            let currentTool = try #require(current.catalog.tools.first { $0.route.alias == tool.name })
            let resolution = try #require(current.authority.resolution(alias: tool.name))
            #expect(current.catalog.context == context)
            #expect(currentTool.route == legacyTool.route)
            #expect(currentTool.descriptor.inputSchema == legacyTool.descriptor.inputSchema)
            #expect(currentTool.descriptor.presentation == legacyTool.descriptor.presentation)
            #expect(currentTool.originalInputSchemaJSON == legacyTool.originalInputSchemaJSON)
            #expect(currentTool.writeGuarantee == legacyTool.writeGuarantee)
            #expect(resolution.backend == legacyRoute.backend)
            #expect(current.source.nativeUI(for: "unknown") == nil)
            #expect(current.catalog.tools.filter { $0.route.alias != tool.name }.allSatisfy { $0.nativeUI == nil })
            #expect(try JSONSerialization.data(withJSONObject: current.authority.modelSchemas, options: [.sortedKeys])
                == JSONSerialization.data(withJSONObject: legacy.authority.modelSchemas, options: [.sortedKeys]))
        }
        // The installed service stays a legacy tool; the declaration belongs only to this fixture snapshot.
        #expect(tool.catalogEntry.outputSchema == nil && tool.catalogEntry.nativeUI == nil)
    }

    @Test func nativeDeclarationsKeepTheOriginalHostValidation() throws {
        let namespace = try HanlinConversationNamespace(
            app: "hanlin", account: "catalog-test", workspace: "catalog-test", space: "catalog-test")
        let context = HanlinHostContext(namespace: namespace, sceneID: UUID(), generation: UUID())
        let output = try HanlinJSONSchemaDocument.decodeCanonicalJSON(
            Data(#"{"type":"object","additionalProperties":false}"#.utf8), defaultDialect: .draft2020_12)
        var missingOutput = QuickCalculateTool().catalogEntry
        missingOutput.nativeUI = .init(kind: .screen, placements: [.inline])
        #expect(throws: HanlinHostError.invalidArguments) {
            try nativeDeclarationCatalog(entry: missingOutput, context: context)
        }
        for component in [
            HanlinHostNativeUIComponent(kind: .screen, placements: []),
            .init(kind: .screen, placements: [.inline, .inline])
        ] {
            var invalid = missingOutput
            invalid.outputSchema = output
            invalid.nativeUI = component
            #expect(throws: HanlinHostError.invalidArguments) {
                try nativeDeclarationCatalog(entry: invalid, context: context)
            }
        }
        var unsupported = missingOutput
        unsupported.outputSchema = output
        unsupported.nativeUI = .init(schemaVersion: 2, kind: .screen, placements: [.inline])
        #expect(throws: HanlinHostError.unsupportedVersion) {
            try nativeDeclarationCatalog(entry: unsupported, context: context)
        }
    }

    private func nativeDeclarationCatalog(entry: NativeToolCatalogEntry, context: HanlinHostContext) throws
        -> (authority: HanlinCanonicalToolAuthority, source: HanlinAISDKToolAdapter, catalog: HanlinHostCatalog) {
        let schema = QuickCalculateTool().openAIToolSchema()
        let authority = try HanlinCanonicalToolAuthority.build(nativeSources: [
            .init(entry: entry, canonicalSchema: schema,
                modelSchema: ToolSchemaDecorator.decorate(schema: schema, profile: entry.presentationProfile,
                    progressSummaryRequired: false))
        ], mcpTools: [])
        let prepared = AssistantToolBridge.PreparedTools(authority: authority,
            executors: .init(executeNative: { _, _, _, _ in
                Issue.record("Catalog projection must not execute the native tool.")
                return NativeToolResult(modelText: "Unexpected native execution", outcome: .failed)
            }, executeScripting: { _, _ in
                Issue.record("Catalog projection must not execute a script.")
                return NativeToolResult(modelText: "Unexpected script execution", outcome: .failed)
            }))
        let source = HanlinAISDKToolAdapter(session: .init(isTemporaryChat: true), preparedTools: prepared)
        return (authority, source, try HanlinOriginalToolCatalog.make(source: source, context: context).catalog)
    }
}
