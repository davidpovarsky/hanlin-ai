import Foundation
import Testing
import HanlinScriptDeviceServices

@Suite("CloudKit update change-tag request metadata")
struct HanlinAppleCloudUpdateChangeTagSchemaTests {
    @Test
    func updateRequiresNonemptyChangeTagWithoutRequiringItForOtherKinds() throws {
        let descriptor = try #require(HanlinAppleCapabilityCatalog.descriptor(for: "cloudkit.modify"))
        let request = try descriptor.requestSchemaObject()
        let required = try #require(request["required"] as? [String])
        #expect(Set(required) == Set(["operation", "collectionID", "mutations"]))

        let properties = try #require(request["properties"] as? [String: Any])
        let mutations = try #require(properties["mutations"] as? [String: Any])
        #expect(mutations["type"] as? String == "array")
        #expect(mutations["minItems"] as? Int64 == 1)
        #expect(mutations["maxItems"] as? Int64 == 100)

        let mutation = try #require(mutations["items"] as? [String: Any])
        let condition = try #require(mutation["if"] as? [String: Any])
        let conditionProperties = try #require(condition["properties"] as? [String: Any])
        let updateKind = try #require(conditionProperties["kind"] as? [String: Any])
        let consequence = try #require(mutation["then"] as? [String: Any])
        let consequenceProperties = try #require(consequence["properties"] as? [String: Any])
        let tagConstraint = try #require(consequenceProperties["expectedChangeTag"] as? [String: Any])
        #expect(Set(condition.keys) == Set(["required", "properties"]))
        #expect(condition["required"] as? [String] == ["kind"])
        #expect(Set(conditionProperties.keys) == Set(["kind"]))
        #expect(Set(updateKind.keys) == Set(["const"]))
        #expect(updateKind["const"] as? String == "update")
        #expect(Set(consequence.keys) == Set(["required", "properties"]))
        #expect(consequence["required"] as? [String] == ["expectedChangeTag"])
        #expect(Set(consequenceProperties.keys) == Set(["expectedChangeTag"]))
        #expect(Set(tagConstraint.keys) == Set(["minLength"]))
        #expect(tagConstraint["minLength"] as? Int64 == 1)
        #expect(mutation["else"] == nil)

        // Create and delete keep the original shared required fields.
        let mutationRequired = try #require(mutation["required"] as? [String])
        #expect(Set(mutationRequired) == Set(["kind", "recordName"]))
        let mutationProperties = try #require(mutation["properties"] as? [String: Any])
        #expect(Set(mutationProperties.keys) == Set(["kind", "recordName", "expectedChangeTag", "fields", "assets", "clearFields"]))
        let kind = try #require(mutationProperties["kind"] as? [String: Any])
        #expect(kind["enum"] as? [String] == ["create", "update", "delete"])
        let changeTag = try #require(mutationProperties["expectedChangeTag"] as? [String: Any])
        #expect(changeTag["type"] as? String == "string")
        #expect(changeTag["minLength"] == nil)

        for other in HanlinAppleCapabilityCatalog.operations
            where other.family == "cloudkit" && other.operationID != "cloudkit.modify" {
            let otherRequest = try other.requestSchemaObject()
            let otherProperties = try #require(otherRequest["properties"] as? [String: Any])
            #expect(otherProperties["mutations"] == nil)
        }
    }
}
