import Testing
import HanlinScriptDeviceServices

@Suite("Contacts vCard export schema")
struct HanlinAppleContactVCardExportSchemaTests {
    @Test
    func exportVCardSchemaRequiresAtLeastOneIdentifier() throws {
        let descriptor = try #require(HanlinAppleCapabilityCatalog.descriptor(for: "contacts.export_vcard"))
        let schema = try descriptor.requestSchemaObject()
        let properties = try #require(schema["properties"] as? [String: Any])
        let identifiers = try #require(properties["identifiers"] as? [String: Any])
        #expect(identifiers["type"] as? String == "array")
        #expect(identifiers["minItems"] as? Int64 == 1)
        #expect(identifiers["maxItems"] == nil)
        let item = try #require(identifiers["items"] as? [String: Any])
        #expect(item["type"] as? String == "string")
        #expect(Set(try #require(schema["required"] as? [String])) == ["operation", "identifiers"])

        // Empty-list rejection and valid repeated identifiers already have public
        // decoder/admission coverage. This test adds the missing catalog contract.
        for operation in HanlinContactOperation.allCases where operation != .exportVCard {
            let other = try #require(HanlinAppleCapabilityCatalog.descriptor(for: "contacts." + operation.rawValue))
            let otherSchema = try other.requestSchemaObject()
            let otherProperties = try #require(otherSchema["properties"] as? [String: Any])
            #expect(otherProperties["identifiers"] == nil)
        }
    }
}
