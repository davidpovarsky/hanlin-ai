import CryptoKit
import Foundation
import Testing
import HanlinPlatformContracts
import HanlinPresentationKit
@testable import HanlinRichUI

struct OpenUIComponentMetadataTests {
    @Test(arguments: ["original", "torah"])
    func exactBundledProvenanceAndExistingMappings(_ key: String) async throws {
        let catalog = try key == "torah" ? OpenUICatalogs.torah() : OpenUICatalogs.original()
        let metadata = try await requiredMetadata(catalog.reference)
        #expect(metadata.schemaVersion == 1)
        #expect(metadata.catalog == catalog.reference)
        let directory = try #require(OpenUICatalogs.resourceDirectory)
        let manifestData = try Data(contentsOf: directory.appending(path: "catalog-manifest.json"))
        let manifest = try #require(JSONSerialization.jsonObject(with: manifestData) as? [String: Any])
        let nativeNames = Set(try #require(manifest["native"] as? [String]))
        #expect(metadata.sourcePackages == (manifest["packages"] as? [String: String]))
        #expect(metadata.sourcePackages["@openuidev/lang-core"] == "1.1.1")
        #expect(metadata.sourcePackages["@openuidev/react-ui"] == "0.18.9")
        #expect(Set(metadata.resourceSHA256.keys) == [
            "catalog-manifest.json", key + "-prompt.txt", "bridge.js"
        ])
        for (resource, digest) in metadata.resourceSHA256 {
            let bytes = try Data(contentsOf: directory.appending(path: resource))
            #expect(digest == SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined())
        }
        let names = Set(metadata.definitions.map { $0.mapping.typeName })
        #expect(names.count == metadata.definitions.count)
        #expect(!names.isEmpty)
        #expect(metadata.childOnlyComponentNames == [
            "CheckBoxItem", "Col", "RadioItem", "SelectItem", "Series", "SwitchItem", "TabItem"
        ])
        #expect(Set(metadata.childOnlyComponentNames).isSubset(of: names))
        #expect(names.isSubset(of: Set(catalog.componentNames)))
        #expect(names.isSubset(of: nativeNames))
        #expect(Set(metadata.unavailableComponentNames) == Set(catalog.componentNames).subtracting(names))
        for definition in metadata.definitions {
            try definition.validateMetadata()
            #expect(definition.mapping.format == .openUI)
            #expect(definition.mapping.catalog == catalog.reference)
            #expect(definition.usage == .responseContent)
            #expect(definition.requirements.requiredHostCapabilities.isEmpty)
            #expect(!definition.requirements.ownsScrolling)
            #expect(definition.requirements.accessibility.requiredBehaviors == [
                .dynamicType, .rightToLeft, .reduceMotion, .reduceTransparency
            ])
        }
    }

    @Test func descriptionsDoNotMutateHistoricalProfilesOrInstallCatalogs() async throws {
        let conversation = UUID()
        let hostBefore = try OpenUICatalogs.host(appID: "metadata.contract", capabilities: [])
        let profileBefore = try ProfileResolver.resolve(host: hostBefore, conversationID: conversation)
        for catalog in hostBefore.catalogProviders {
            let metadata = try await requiredMetadata(catalog.reference)
            #expect(!metadata.definitions.isEmpty)
        }
        let hostAfter = try OpenUICatalogs.host(appID: "metadata.contract", capabilities: [])
        let profileAfter = try ProfileResolver.resolve(host: hostAfter, conversationID: conversation)
        #expect(hostBefore == hostAfter)
        #expect(profileBefore == profileAfter)
        #expect(profileAfter.capabilities.isEmpty)
        for catalog in hostAfter.catalogProviders {
            #expect(catalog.componentDefinitions.isEmpty)
            let json = try #require(JSONSerialization.jsonObject(
                with: JSONEncoder().encode(catalog)
            ) as? [String: Any])
            #expect(json["componentDefinitions"] == nil)
        }
        // Existing registries accept the unchanged descriptors. The metadata
        // accessor must not create a different descriptor at the same @1 key.
        var registry = try ComponentCatalogRegistry(hostBefore.catalogProviders)
        for catalog in hostAfter.catalogProviders {
            try registry.register(catalog)
            #expect(try registry.catalog(catalog.reference) == catalog)
        }
    }

    @Test func unsupportedReferencesAndUnmappedComponentsRemainUnavailable() async throws {
        #expect(try await OpenUICatalogs.componentMetadata(for: .init("openui.original", version: 2)) == nil)
        #expect(try await OpenUICatalogs.componentMetadata(for: .init("hanlin.torah", version: 0)) == nil)
        #expect(try await OpenUICatalogs.componentMetadata(for: .init("external.catalog", version: 1)) == nil)
        let original = try OpenUICatalogs.original()
        let metadata = try await requiredMetadata(original.reference)
        #expect(original.componentNames.contains("Icon"))
        #expect(metadata.definition(named: "Icon") == nil)
        #expect(metadata.unavailableComponentNames.contains("Icon"))
        #expect(metadata.definition(named: "unknown") == nil)
        #expect(metadata.definition(named: "Input")?.mapping.catalog == original.reference)
    }

    @Test func changedBundledInterpreterCannotReuseReviewedDescriptions() throws {
        let directory = try #require(OpenUICatalogs.resourceDirectory)
        let owned = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: owned, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: owned) }
        for name in ["catalog-manifest.json", "original-prompt.txt", "bridge.js"] {
            try FileManager.default.copyItem(
                at: directory.appending(path: name), to: owned.appending(path: name)
            )
        }
        let reference = try OpenUICatalogs.original().reference
        #expect(try OpenUIComponentMetadataSource.load(catalog: reference, resourceDirectory: owned) != nil)
        let bridge = owned.appending(path: "bridge.js")
        var changed = try Data(contentsOf: bridge)
        changed.append(contentsOf: Array("\n// changed source\n".utf8))
        try changed.write(to: bridge)
        #expect(try OpenUIComponentMetadataSource.load(catalog: reference, resourceDirectory: owned) == nil)
    }

    @Test func mixedReviewedResourceTuplesRemainUnavailable() throws {
        let directory = try #require(OpenUICatalogs.resourceDirectory)
        for prompt in ["original-prompt.txt", "torah-prompt.txt"] {
            let promptData = try Data(contentsOf: directory.appending(path: prompt))
            let promptDigest = SHA256.hash(data: promptData)
                .map { String(format: "%02x", $0) }.joined()
            let original = [
                "catalog-manifest.json": "96e45bc8bbcef66e46acaf96afc516545001cca4250d5f3d2c06b1ea5ab92b5d",
                prompt: promptDigest,
                "bridge.js": "0648b7da23b307d60a6c8e7d4836af0ca732dd9c37264bc9f7939eafe33ea59f"
            ]
            let successor = [
                "catalog-manifest.json": "702df002d69ae1bdae1d2f96df6a49dcfc7ac14bec500d8cba5e4346e7bf5156",
                prompt: promptDigest,
                "bridge.js": "af79240479c3af2d89027f542df77b0a3926dbff78f64613558fd3cff2979073"
            ]
            let tabsSuccessor = [
                "catalog-manifest.json": "f06fdf5ce0e873fe092272bd0fd10e97f4638d236b49966c8a326ec863b89b30",
                prompt: promptDigest,
                "bridge.js": "f1bc06127ba28fca8d9800a70635b0edc0716ad62b1f9786849818d3d1cdb4c9"
            ]
            let formCommitSuccessor = [
                "catalog-manifest.json": "5885a97a3f91d88b9b5047b5662f1108103597885ab10ea9475f6f7b1033940c",
                prompt: promptDigest,
                "bridge.js": "9622f65f3a02e63780fd8bf17758a194d12d1ac33d94cce5005f4fda7f413510"
            ]
            #expect(OpenUIComponentMetadataSource.isReviewedResourceTuple(formCommitSuccessor))
            for earlier in [original, successor, tabsSuccessor] {
                var mixedForm = earlier
                mixedForm["bridge.js"] = formCommitSuccessor["bridge.js"]
                #expect(!OpenUIComponentMetadataSource.isReviewedResourceTuple(mixedForm))
                mixedForm = formCommitSuccessor
                mixedForm["bridge.js"] = earlier["bridge.js"]
                #expect(!OpenUIComponentMetadataSource.isReviewedResourceTuple(mixedForm))
            }
            var incompleteForm = formCommitSuccessor
            incompleteForm.removeValue(forKey: "bridge.js")
            #expect(!OpenUIComponentMetadataSource.isReviewedResourceTuple(incompleteForm))
            #expect(OpenUIComponentMetadataSource.isReviewedResourceTuple(original))
            #expect(OpenUIComponentMetadataSource.isReviewedResourceTuple(successor))
            #expect(OpenUIComponentMetadataSource.isReviewedResourceTuple(tabsSuccessor))
            // Each file is authentic, but neither cross-build pair is an
            // authenticated renderer/manifest combination.
            var mixed = original
            mixed["bridge.js"] = successor["bridge.js"]
            #expect(!OpenUIComponentMetadataSource.isReviewedResourceTuple(mixed))
            mixed = successor
            mixed["bridge.js"] = original["bridge.js"]
            #expect(!OpenUIComponentMetadataSource.isReviewedResourceTuple(mixed))
            var incomplete = successor
            incomplete.removeValue(forKey: "bridge.js")
            #expect(!OpenUIComponentMetadataSource.isReviewedResourceTuple(incomplete))
            for earlier in [original, successor] {
                var mixedTabs = earlier
                mixedTabs["bridge.js"] = tabsSuccessor["bridge.js"]
                #expect(!OpenUIComponentMetadataSource.isReviewedResourceTuple(mixedTabs))
                mixedTabs = tabsSuccessor
                mixedTabs["bridge.js"] = earlier["bridge.js"]
                #expect(!OpenUIComponentMetadataSource.isReviewedResourceTuple(mixedTabs))
            }
            var incompleteTabs = tabsSuccessor
            incompleteTabs.removeValue(forKey: "bridge.js")
            #expect(!OpenUIComponentMetadataSource.isReviewedResourceTuple(incompleteTabs))
        }
    }

    @Test(arguments: ["original", "torah"])
    func tabsMetadataPreservesOriginalChildAndSelectionBoundaries(_ key: String) async throws {
        let catalog = try key == "torah" ? OpenUICatalogs.torah() : OpenUICatalogs.original()
        let metadata = try await requiredMetadata(catalog.reference)
        let names = Set(metadata.definitions.map { $0.mapping.typeName })
        #expect(names == [
            "Input", "TextArea", "Select", "SelectItem", "Slider", "Button", "Buttons",
            "Form", "FormControl", "Label", "CheckBoxGroup", "CheckBoxItem",
            "SwitchGroup", "SwitchItem", "RadioGroup", "RadioItem", "Tabs", "TabItem", "Table", "Col",
            "RadarChart", "Series", "RadialChart"
        ])
        let tabs = try #require(metadata.definition(named: "Tabs"))
        let item = try #require(metadata.definition(named: "TabItem"))
        #expect(tabs.reference == .init("hanlin.component.tabs"))
        #expect(item.reference == .init("hanlin.component.tab-item"))

        // Child slots retain their original schema authority. They are not
        // resolved data properties, bindings or model-writable selection state.
        #expect(tabs.resolvedPropertySchema == .object(
            properties: [:], required: [], additionalProperties: false
        ))
        #expect(tabs.childSlots == [.init(property: "items", cardinality: .list)])
        let string: HanlinValueSchema = .string(minLength: nil, maxLength: nil, pattern: nil)
        #expect(item.resolvedPropertySchema == .object(
            properties: ["value": string, "trigger": string],
            required: ["value", "trigger"], additionalProperties: false
        ))
        #expect(item.childSlots == [.init(property: "content", cardinality: .list)])
        #expect(item.requirements.accessibility.labelSource == .property("trigger"))
        for definition in [tabs, item] {
            #expect(definition.bindings.isEmpty)
            #expect(definition.actions.isEmpty)
            #expect(definition.requirements.accessibility.valueProperty == nil)
            #expect(definition.mapping.catalog == catalog.reference)
            #expect(!metadata.unavailableComponentNames.contains(definition.mapping.typeName))
        }

        // The existing gallery/Studio callback carries this parent requirement;
        // describing TabItem does not make it a standalone rendered card.
        #expect(metadata.childOnlyComponentNames.contains("TabItem"))
        #expect(!metadata.childOnlyComponentNames.contains("Tabs"))
    }

    @Test func fieldAndActionMetadataPreservesOriginalProtocolBoundaries() async throws {
        let metadata = try await requiredMetadata(.init("openui.original"))
        let input = try #require(metadata.definition(named: "Input"))
        #expect(input.reference == .init("hanlin.component.text-input"))
        #expect(input.bindings == [
            .init(property: "value", access: .readWrite, fieldIdentityProperty: "name")
        ])
        #expect(input.actions.isEmpty)
        #expect(input.requirements.minimumHitTargetPoints == 44)
        guard case let .object(properties, required, additionalProperties) = input.resolvedPropertySchema else {
            Issue.record("Expected original resolved property object"); return
        }
        #expect(required == ["name"])
        #expect(!additionalProperties)
        #expect(properties["value"] == .oneOf([
            .string(minLength: nil, maxLength: nil, pattern: nil), .null
        ]))
        #expect(properties["action"] == nil)
        // The runtime's currentValue and validationError projections are not new
        // model-writable fields or replacements for the original $binding.
        #expect(properties["currentValue"] == nil)
        #expect(properties["validationError"] == nil)
        let button = try #require(metadata.definition(named: "Button"))
        #expect(button.actions == [.init(property: "action", intent: .activate)])
        #expect(button.bindings.isEmpty)
        #expect(button.requirements.accessibility.labelSource == .property("label"))
        let form = try #require(metadata.definition(named: "Form"))
        #expect(form.childSlots == [
            .init(property: "buttons", cardinality: .single),
            .init(property: "fields", cardinality: .list)
        ])
        #expect(form.actions.isEmpty)
        let torah = try await requiredMetadata(.init("hanlin.torah"))
        let torahInput = try #require(torah.definition(named: "Input"))
        #expect(torahInput.reference == input.reference)
        #expect(torahInput.mapping.catalog != input.mapping.catalog)
        #expect(torahInput.resolvedPropertySchema == input.resolvedPropertySchema)
    }

    @Test(arguments: ["original", "torah"])
    func tableMetadataPreservesOriginalColumnAndLocalStateBoundaries(_ key: String) async throws {
        let catalog = try key == "torah" ? OpenUICatalogs.torah() : OpenUICatalogs.original()
        let metadata = try await requiredMetadata(catalog.reference)
        let table = try #require(metadata.definition(named: "Table"))
        let column = try #require(metadata.definition(named: "Col"))
        #expect(table.reference == .init("hanlin.component.table"))
        #expect(column.reference == .init("hanlin.component.table-column"))

        // The original schema owns column topology. Local paging, search and
        // sorting are not additional model-writable properties or bindings.
        #expect(table.resolvedPropertySchema == .object(
            properties: [:], required: [], additionalProperties: false
        ))
        #expect(table.childSlots == [.init(property: "columns", cardinality: .list)])
        let string: HanlinValueSchema = .string(minLength: nil, maxLength: nil, pattern: nil)
        #expect(column.resolvedPropertySchema == .object(
            properties: [
                "label": string, "data": .any,
                "type": .oneOf([
                    .enumeration([.string("string"), .string("number"), .string("action")]), .null
                ])
            ], required: ["label", "data"], additionalProperties: false
        ))
        #expect(column.childSlots.isEmpty)
        #expect(column.requirements.accessibility.labelSource == .property("label"))
        for definition in [table, column] {
            try definition.validateMetadata()
            #expect(definition.bindings.isEmpty)
            #expect(definition.actions.isEmpty)
            #expect(definition.requirements.accessibility.valueProperty == nil)
            #expect(definition.mapping.catalog == catalog.reference)
            #expect(!metadata.unavailableComponentNames.contains(definition.mapping.typeName))
        }
        // An "action" display hint does not grant an action. The original
        // evaluator/renderer still owns nested cell actions and their context.
        #expect(metadata.childOnlyComponentNames.contains("Col"))
        #expect(!metadata.childOnlyComponentNames.contains("Table"))
    }

    @Test(arguments: [
        PresentationValue.null,
        .string("scalar"),
        .number(3),
        .array([.string("First"), .number(2), .null]),
        .object(["label": .string("Continue"), "nested": .array([.object(["enabled": .bool(true)])])])
    ])
    func columnMetadataRoundTripsUnconstrainedExampleData(_ data: PresentationValue) async throws {
        let metadata = try await requiredMetadata(.init("openui.original"))
        let column = try #require(metadata.definition(named: "Col"))
        let example = HanlinComponentDefinition(
            reference: column.reference, mapping: column.mapping, usage: column.usage,
            resolvedPropertySchema: column.resolvedPropertySchema,
            exampleProperties: ["label": .string("Example"), "data": data],
            bindings: column.bindings, actions: column.actions,
            childSlots: column.childSlots, requirements: column.requirements
        )
        // Metadata validates and encodes documentation data only. It neither
        // validates a wire program nor evaluates or renders these cell values.
        try example.validateMetadata()
        let restored = try JSONDecoder().decode(
            HanlinComponentDefinition.self, from: JSONEncoder().encode(example)
        )
        #expect(restored == example)
        #expect(restored.exampleProperties["data"] == data)
        guard case let .object(properties, required, _) = restored.resolvedPropertySchema else {
            Issue.record("Expected original column property object"); return
        }
        #expect(properties["data"] == .any)
        #expect(required == ["label", "data"])
        #expect(restored.bindings.isEmpty)
        #expect(restored.actions.isEmpty)
    }
    @Test(arguments: ["original", "torah"])
    func radarMetadataPreservesOriginalSeriesAndLocalLegendBoundaries(_ key: String) async throws {
        let catalog = try key == "torah" ? OpenUICatalogs.torah() : OpenUICatalogs.original()
        let metadata = try await requiredMetadata(catalog.reference)
        let radar = try #require(metadata.definition(named: "RadarChart"))
        let series = try #require(metadata.definition(named: "Series"))
        #expect(radar.reference == .init("hanlin.component.radar-chart"))
        #expect(series.reference == .init("hanlin.component.chart-series"))

        let string: HanlinValueSchema = .string(minLength: nil, maxLength: nil, pattern: nil)
        let number: HanlinValueSchema = .number(minimum: nil, maximum: nil)
        #expect(radar.resolvedPropertySchema == .object(
            properties: ["labels": .array(items: string, minItems: nil, maxItems: nil)],
            required: ["labels"], additionalProperties: false
        ))
        #expect(radar.childSlots == [.init(property: "series", cardinality: .list)])
        #expect(series.resolvedPropertySchema == .object(
            properties: [
                "category": string,
                "values": .array(items: number, minItems: nil, maxItems: nil)
            ], required: ["category", "values"], additionalProperties: false
        ))
        #expect(series.childSlots.isEmpty)
        #expect(series.requirements.accessibility.labelSource == .property("category"))
        for definition in [radar, series] {
            try definition.validateMetadata()
            #expect(definition.bindings.isEmpty)
            #expect(definition.actions.isEmpty)
            #expect(definition.requirements.accessibility.valueProperty == nil)
            #expect(definition.mapping.catalog == catalog.reference)
            #expect(!metadata.unavailableComponentNames.contains(definition.mapping.typeName))
        }

        // The gallery/Studio handoff retains the original parent requirement.
        // Legend visibility is presentation state, never an exported field/action.
        #expect(metadata.childOnlyComponentNames.contains("Series"))
        #expect(!metadata.childOnlyComponentNames.contains("RadarChart"))
    }

    @Test(arguments: [
        PresentationValue.array([]),
        .array([.number(0)]),
        .array([.number(-5), .number(0), .number(12.5)]),
        .array([.number(1e20), .number(0.0001)])
    ])
    func seriesMetadataRoundTripsOriginalNumericData(_ values: PresentationValue) async throws {
        let metadata = try await requiredMetadata(.init("openui.original"))
        let series = try #require(metadata.definition(named: "Series"))
        let example = HanlinComponentDefinition(
            reference: series.reference, mapping: series.mapping, usage: series.usage,
            resolvedPropertySchema: series.resolvedPropertySchema,
            exampleProperties: ["category": .string("Example · דוגמה"), "values": values],
            bindings: series.bindings, actions: series.actions,
            childSlots: series.childSlots, requirements: series.requirements
        )
        // Preserve original numeric documentation data without inventing plot
        // limits. The unchanged renderer owns eligibility and full-data fallback.
        try example.validateMetadata()
        let restored = try JSONDecoder().decode(
            HanlinComponentDefinition.self, from: JSONEncoder().encode(example)
        )
        #expect(restored == example)
        #expect(restored.exampleProperties["values"] == values)
        guard case let .object(properties, required, additionalProperties) = restored.resolvedPropertySchema else {
            Issue.record("Expected original series property object"); return
        }
        #expect(properties["values"] == .array(
            items: .number(minimum: nil, maximum: nil), minItems: nil, maxItems: nil
        ))
        #expect(required == ["category", "values"])
        #expect(!additionalProperties)
        #expect(restored.bindings.isEmpty)
        #expect(restored.actions.isEmpty)
    }

    @Test(arguments: ["original", "torah"])
    func radialMetadataPreservesOriginalArraysAndLocalStateBoundaries(_ key: String) async throws {
        let catalog = try key == "torah" ? OpenUICatalogs.torah() : OpenUICatalogs.original()
        let metadata = try await requiredMetadata(catalog.reference)
        let radial = try #require(metadata.definition(named: "RadialChart"))
        #expect(radial.reference == .init("hanlin.component.radial-chart"))

        let string: HanlinValueSchema = .string(minLength: nil, maxLength: nil, pattern: nil)
        let number: HanlinValueSchema = .number(minimum: nil, maximum: nil)
        #expect(radial.resolvedPropertySchema == .object(
            properties: [
                "labels": .array(items: string, minItems: nil, maxItems: nil),
                "values": .array(items: number, minItems: nil, maxItems: nil)
            ], required: ["labels", "values"], additionalProperties: false
        ))
        #expect(radial.childSlots.isEmpty)
        #expect(radial.bindings.isEmpty)
        #expect(radial.actions.isEmpty)
        #expect(radial.requirements.accessibility.labelSource == .hostProvided)
        #expect(radial.requirements.accessibility.valueProperty == nil)
        #expect(radial.requirements.minimumHitTargetPoints == 44)
        #expect(radial.mapping.catalog == catalog.reference)
        #expect(!metadata.childOnlyComponentNames.contains("RadialChart"))
        #expect(!metadata.unavailableComponentNames.contains("RadialChart"))

        // Metadata preserves supplied numbers and array lengths. Plot eligibility
        // and complete-data fallback remain with the original renderer.
        let data: [String: PresentationValue] = [
            "labels": .array([.string("First"), .string("Second")]),
            "values": .array([.number(-5), .number(0), .number(1e20)])
        ]
        let example = HanlinComponentDefinition(
            reference: radial.reference, mapping: radial.mapping, usage: radial.usage,
            resolvedPropertySchema: radial.resolvedPropertySchema,
            exampleProperties: data, bindings: radial.bindings, actions: radial.actions,
            childSlots: radial.childSlots, requirements: radial.requirements
        )
        try radial.validateMetadata()
        try example.validateMetadata()
        let restored = try JSONDecoder().decode(
            HanlinComponentDefinition.self, from: JSONEncoder().encode(example)
        )
        #expect(restored == example)
        #expect(restored.exampleProperties == data)
    }

}

private func requiredMetadata(_ reference: PresentationReference) async throws -> OpenUIComponentMetadata {
    let result = try await OpenUICatalogs.componentMetadata(for: reference)
    return try #require(result)
}
