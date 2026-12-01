import Foundation
import Testing
@testable import HanlinScriptDeviceServices

@Suite("NaturalLanguage capability contracts")
struct HanlinAppleNaturalLanguageCatalogTests {
    @Test(arguments: HanlinNaturalLanguageOperation.allCases)
    func everyOperationHasExactFieldsAndDecodableExample(_ operation: HanlinNaturalLanguageOperation) throws {
        let descriptor = try #require(HanlinAppleCapabilityCatalog.descriptor(for: "natural_language." + operation.rawValue))
        let schema = try #require(JSONSerialization.jsonObject(with: Data(descriptor.requestSchemaJSON.utf8)) as? [String: Any])
        let properties = try #require(schema["properties"] as? [String: Any])
        #expect(Set(properties.keys) == operation.requestKeys.subtracting(["operation"]))
        let example = HanlinAppleCapabilityCatalog.naturalLanguageExample(operation)
        let request = try HanlinNaturalLanguageRequest.decode(example)
        #expect(request.operation == operation)
        #expect(descriptor.swiftSymbol == "HanlinAppleNaturalLanguageService.execute(_:)")
        #expect(descriptor.implementationStatus == "implemented")
        #expect(descriptor.verification["simulator"] == "NOT_RUN")
    }

    @Test func generatedTypesIncludeRealNestedDTOs() throws {
        let types = try HanlinAppleCapabilityCatalog.typeScriptDeclarations()
        for name in ["HanlinNaturalLanguageToken", "HanlinNaturalLanguageContextualModel",
                     "HanlinNaturalLanguageGazetteer", "HanlinNaturalLanguageRange"] {
            #expect(types.contains(name))
        }
    }
}
