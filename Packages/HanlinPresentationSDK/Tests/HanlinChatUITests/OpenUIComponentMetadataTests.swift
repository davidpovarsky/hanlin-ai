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
            "CheckBoxItem", "RadioItem", "SelectItem", "SwitchItem"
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
            #expect(OpenUIComponentMetadataSource.isReviewedResourceTuple(original))
            #expect(OpenUIComponentMetadataSource.isReviewedResourceTuple(successor))
            #expect(OpenUIComponentMetadataSource.isReviewedResourceTuple(tabsSuccessor))
            // Bind the currently shipped original build as one tuple, then
            // reject mixing it with independently authentic earlier files.
            let current = [
                "catalog-manifest.json": SHA256.hash(data: try Data(contentsOf:
                    directory.appending(path: "catalog-manifest.json")))
                    .map { String(format: "%02x", $0) }.joined(),
                prompt: promptDigest,
                "bridge.js": SHA256.hash(data: try Data(contentsOf:
                    directory.appending(path: "bridge.js")))
                    .map { String(format: "%02x", $0) }.joined()
            ]
            #expect(OpenUIComponentMetadataSource.isReviewedResourceTuple(current))
            for earlier in [original, successor, tabsSuccessor] {
                var mixedCurrent = current
                mixedCurrent["bridge.js"] = earlier["bridge.js"]
                #expect(!OpenUIComponentMetadataSource.isReviewedResourceTuple(mixedCurrent))
                mixedCurrent = earlier
                mixedCurrent["bridge.js"] = current["bridge.js"]
                #expect(!OpenUIComponentMetadataSource.isReviewedResourceTuple(mixedCurrent))
            }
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
}

private func requiredMetadata(_ reference: PresentationReference) async throws -> OpenUIComponentMetadata {
    let result = try await OpenUICatalogs.componentMetadata(for: reference)
    return try #require(result)
}
