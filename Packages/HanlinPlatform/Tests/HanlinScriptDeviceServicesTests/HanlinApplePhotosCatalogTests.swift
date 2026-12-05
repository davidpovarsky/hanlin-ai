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
    @Test func authoredFloatingValuesKeepTheirSwiftJSONRepresentation() throws {
        let cases: [(Any, String)] = [
            (Double(0.1), "0.1"),
            (Double(0.85), "0.85"),
            (Double(Int64.max), "9223372036854776000"),
            (Float(0.1), "0.1"),
            (NSDecimalNumber(string: "0.12345678901234567890123456789012345678"),
             "0.12345678901234567890123456789012345678")
        ]
        for (value, expected) in cases {
            let data = try HanlinAppleCapabilityCatalog.schemaData(["value": value])
            let decoded = try JSONDecoder().decode([String: Decimal].self, from: data)
            #expect(decoded["value"] == Decimal(string: expected))
        }
    }

    @Test func nestedNumbersDoNotBecomeBooleansOrLoseIntegerPrecision() throws {
        struct Record: Decodable {
            let enabled: Bool
            let disabled: Bool
            let zero: Int
            let one: Int
            let signed: Int64
            let unsigned: UInt64
            let fractional: Decimal
            let text: String
            let absent: String?
        }
        struct Document: Decodable { let properties: [String: [Record]] }
        let record: [String: Any] = [
            "enabled": true, "disabled": false,
            "zero": NSNumber(value: 0), "one": NSNumber(value: 1),
            "signed": Int64.min, "unsigned": UInt64.max,
            "fractional": Double(0.1), "text": "1", "absent": NSNull()
        ]
        let data = try HanlinAppleCapabilityCatalog.schemaData([
            "properties": ["examples": [record]]
        ])
        let document = try JSONDecoder().decode(Document.self, from: data)
        let decoded = try #require(document.properties["examples"]?.first)
        #expect(decoded.enabled && !decoded.disabled)
        #expect(decoded.zero == 0 && decoded.one == 1)
        #expect(decoded.signed == Int64.min && decoded.unsigned == UInt64.max)
        #expect(decoded.fractional == Decimal(string: "0.1"))
        #expect(decoded.text == "1" && decoded.absent == nil)
        let text = try #require(String(data: data, encoding: .utf8))
        #expect(text.contains("18446744073709551615"))
        #expect(text.contains("-9223372036854775808"))
    }

    @Test func invalidSchemaFieldsAndNonfiniteNumbersAreRejected() {
        let invalid: [Any] = [
            Date(timeIntervalSince1970: 0),
            Double.nan, Double.infinity, -Double.infinity, Float.infinity,
            NSDecimalNumber.notANumber,
            [1: "non-string dictionary key"]
        ]
        for value in invalid {
            #expect(throws: EncodingError.self) {
                try HanlinAppleCapabilityCatalog.schemaData([
                    "properties": ["value": ["default": value]]
                ])
            }
        }
    }

    @Test func everyRequestSurvivesToolDictionarySerialization() throws {
        for entry in HanlinAppleCapabilityCatalog.operations {
            let object = try entry.requestSchemaObject()
            let wire = HanlinAppleCapabilityCatalog.jsonSchema(object)
            #expect(wire == entry.requestSchemaJSON, "Changed request schema for \(entry.operationID)")
        }
    }
}
