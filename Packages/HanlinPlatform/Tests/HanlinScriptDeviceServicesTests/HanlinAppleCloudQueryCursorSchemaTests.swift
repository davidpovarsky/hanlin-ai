import Foundation
import Testing
import HanlinScriptDeviceServices

@Suite("CloudKit query cursor request metadata")
struct HanlinAppleCloudQueryCursorSchemaTests {
    @Test
    func cursorKeepsFiltersAndSortEmptyWithoutRequiringEitherArray() throws {
        let descriptor = try #require(HanlinAppleCapabilityCatalog.descriptor(for: "cloudkit.query"))
        let request = try descriptor.requestSchemaObject()
        let condition = try #require(request["if"] as? [String: Any])
        let consequence = try #require(request["then"] as? [String: Any])
        let emptyArrays = try #require(consequence["properties"] as? [String: Any])

        #expect(Set(condition.keys) == Set(["required"]))
        #expect(condition["required"] as? [String] == ["cursor"])
        #expect(Set(consequence.keys) == Set(["properties"]))
        #expect(Set(emptyArrays.keys) == Set(["filters", "sort"]))
        #expect(request["else"] == nil)

        let required = try #require(request["required"] as? [String])
        #expect(Set(required) == Set(["operation", "collectionID"]))
        let properties = try #require(request["properties"] as? [String: Any])
        let originalMaxima: [String: Int64] = ["filters": 8, "sort": 4]
        for name in ["filters", "sort"] {
            let restricted = try #require(emptyArrays[name] as? [String: Any])
            #expect(Set(restricted.keys) == Set(["maxItems"]))
            #expect(restricted["maxItems"] as? Int64 == 0)

            // The original array remains optional and permits an empty value.
            // Without a cursor, its existing query bound and item schema remain.
            let ordinary = try #require(properties[name] as? [String: Any])
            #expect(ordinary["type"] as? String == "array")
            #expect(ordinary["minItems"] == nil)
            #expect(ordinary["maxItems"] as? Int64 == originalMaxima[name])
            #expect(ordinary["items"] as? [String: Any] != nil)
        }

        let cursor = try #require(properties["cursor"] as? [String: Any])
        #expect(cursor["type"] as? String == "string")
        let limit = try #require(properties["limit"] as? [String: Any])
        #expect(limit["type"] as? String == "integer")
        #expect(limit["minimum"] as? Int64 == 1)
        #expect(limit["maximum"] as? Int64 == 200)
        #expect(limit["default"] as? Int64 == 100)
        let definitions = try #require(request["$defs"] as? [String: Any])
        #expect(definitions["HanlinAppleCloudValue"] as? [String: Any] != nil)

        for other in HanlinAppleCapabilityCatalog.operations
            where other.family == "cloudkit" && other.operationID != "cloudkit.query" {
            let otherRequest = try other.requestSchemaObject()
            let otherCondition = otherRequest["if"] as? [String: Any]
            #expect(otherCondition?["required"] as? [String] != ["cursor"])
        }
    }
}
