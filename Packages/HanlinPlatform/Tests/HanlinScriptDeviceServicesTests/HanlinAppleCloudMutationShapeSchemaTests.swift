import Foundation
import Testing
import HanlinScriptDeviceServices

@Suite("CloudKit mutation kind request metadata")
struct HanlinAppleCloudMutationShapeSchemaTests {
    @Test
    func mutationKindsExposeOriginalEmptyPayloadAndWriteRules() throws {
        let descriptor = try #require(HanlinAppleCapabilityCatalog.descriptor(for: "cloudkit.modify"))
        let request = try descriptor.requestSchemaObject()
        let requestProperties = try #require(request["properties"] as? [String: Any])
        let mutations = try #require(requestProperties["mutations"] as? [String: Any])
        let mutation = try #require(mutations["items"] as? [String: Any])
        let sharedRequired = try #require(mutation["required"] as? [String])
        #expect(Set(sharedRequired) == Set(["kind", "recordName"]))

        // Payload containers remain optional and allow empty values at the shared level.
        let shared = try #require(mutation["properties"] as? [String: Any])
        for name in ["fields", "assets"] {
            let property = try #require(shared[name] as? [String: Any])
            #expect(property["type"] as? String == "object")
            #expect(property["minProperties"] == nil)
        }
        let clearFields = try #require(shared["clearFields"] as? [String: Any])
        #expect(clearFields["type"] as? String == "array")
        #expect(clearFields["minItems"] == nil)

        let clauses = try #require(mutation["allOf"] as? [[String: Any]])
        try #require(clauses.count == 3)
        var consequences: [String: [String: Any]] = [:]
        for clause in clauses {
            #expect(Set(clause.keys) == Set(["if", "then"]))
            let condition = try #require(clause["if"] as? [String: Any])
            #expect(Set(condition.keys) == Set(["required", "properties"]))
            #expect(condition["required"] as? [String] == ["kind"])
            let properties = try #require(condition["properties"] as? [String: Any])
            #expect(Set(properties.keys) == Set(["kind"]))
            let kindRule = try #require(properties["kind"] as? [String: Any])
            #expect(Set(kindRule.keys) == Set(["const"]))
            let kind = try #require(kindRule["const"] as? String)
            consequences[kind] = try #require(clause["then"] as? [String: Any])
        }
        #expect(Set(consequences.keys) == Set(["create", "update", "delete"]))

        // Zero maxima allow omitted or empty payloads, while forbidding the prohibited actions.
        for kind in ["create", "delete"] {
            let consequence = try #require(consequences[kind])
            #expect(Set(consequence.keys) == Set(["not", "properties"]))
            let forbiddenTag = try #require(consequence["not"] as? [String: Any])
            #expect(Set(forbiddenTag.keys) == Set(["required"]))
            #expect(forbiddenTag["required"] as? [String] == ["expectedChangeTag"])
            let properties = try #require(consequence["properties"] as? [String: Any])
            let emptyOnly = kind == "create" ? ["clearFields"] : ["fields", "assets", "clearFields"]
            #expect(Set(properties.keys) == Set(emptyOnly))
            for name in emptyOnly {
                let constraint = try #require(properties[name] as? [String: Any])
                let maximum = name == "clearFields" ? "maxItems" : "maxProperties"
                #expect(Set(constraint.keys) == Set([maximum]))
                #expect(constraint[maximum] as? Int64 == 0)
            }
        }

        let update = try #require(consequences["update"])
        #expect(Set(update.keys) == Set(["anyOf"]))
        let alternatives = try #require(update["anyOf"] as? [[String: Any]])
        try #require(alternatives.count == 3)
        var suppliedAlternatives: Set<String> = []
        for alternative in alternatives {
            #expect(Set(alternative.keys) == Set(["required", "properties"]))
            let required = try #require(alternative["required"] as? [String])
            try #require(required.count == 1)
            let name = required[0]
            let properties = try #require(alternative["properties"] as? [String: Any])
            #expect(Set(properties.keys) == Set([name]))
            let constraint = try #require(properties[name] as? [String: Any])
            let minimum = name == "clearFields" ? "minItems" : "minProperties"
            #expect(Set(constraint.keys) == Set([minimum]))
            #expect(constraint[minimum] as? Int64 == 1)
            suppliedAlternatives.insert(name)
        }
        #expect(suppliedAlternatives == Set(["fields", "assets", "clearFields"]))
    }
}
