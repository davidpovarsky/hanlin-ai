import Foundation
import Testing
@testable import HanlinScriptDeviceServices

@Suite("PhotoKit capability catalog")
struct HanlinApplePhotosCatalogTests {
    @Test(arguments: HanlinPhotosOperation.allCases)
    func everyNativeOperationHasExactContractAndExample(_ operation: HanlinPhotosOperation) throws {
        let descriptor = try #require(HanlinAppleCapabilityCatalog.descriptor(for: "photos." + operation.rawValue))
        let schema = try #require(JSONSerialization.jsonObject(with: Data(descriptor.requestSchemaJSON.utf8)) as? [String: Any])
        let properties = try #require(schema["properties"] as? [String: Any])
        #expect(Set(properties.keys) == operation.requestKeys.subtracting(["operation"]))
        let request = try HanlinPhotosOperationRequest.decode(HanlinAppleCapabilityCatalog.photosExample(operation),
            externalInputCount: operation == .createAsset ? 1 : 0)
        #expect(request.operation == operation)
        #expect(descriptor.swiftSymbol == "HanlinApplePhotosService.execute(_:inputs:progress:)")
        #expect(descriptor.exposure["agent"] == "notExposed")
    }

    @Test func generatedTypesContainRealResourceAndMutationDTOs() throws {
        let declarations = try HanlinAppleCapabilityCatalog.typeScriptDeclarations()
        #expect(declarations.contains("HanlinPhotosResourceReference"))
        #expect(declarations.contains("HanlinPhotosAssetFields"))
        #expect(declarations.contains("HanlinAppleMutationReceipt"))
        #expect(declarations.contains("photos.read_resource"))
    }
}


@Suite("Native capability schema fidelity")
struct NativeCapabilitySchemaFidelityTests {
    @Test func everyRequestSurvivesToolDictionarySerialization() throws {
        for entry in HanlinAppleCapabilityCatalog.operations {
            let object = try entry.requestSchemaObject()
            let wire = HanlinAppleCapabilityCatalog.jsonSchema(object)
            #expect(wire == entry.requestSchemaJSON, "Changed request schema for \(entry.operationID)")
        }
    }
}
