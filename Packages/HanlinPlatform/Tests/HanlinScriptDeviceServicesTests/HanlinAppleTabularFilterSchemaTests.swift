import Foundation
import Testing
@testable import HanlinScriptDeviceServices

struct HanlinAppleTabularFilterSchemaTests {
    @Test
    func filterValueSchemaMatchesOriginalDecoderPresenceRules() throws {
        let comparisons: [HanlinTabularComparison] = [
            .equal, .notEqual, .less, .lessOrEqual, .greater, .greaterOrEqual,
            .contains, .isMissing, .isPresent
        ]
        let descriptor = try #require(HanlinAppleCapabilityCatalog.descriptor(for: "tabular.filter"))
        let schema = try descriptor.requestSchemaObject()
        let properties = try #require(schema["properties"] as? [String: Any])
        let filter = try #require(properties["filter"] as? [String: Any])
        #expect(filter["required"] as? [String] == ["column", "comparison"])
        let fields = try #require(filter["properties"] as? [String: Any])
        let comparison = try #require(fields["comparison"] as? [String: Any])
        #expect(comparison["enum"] as? [String] == comparisons.map(\.rawValue))
        let value = try #require(fields["value"] as? [String: Any])
        #expect(value["type"] as? String == "string")
        #expect(Set(value.keys) == ["type"])

        let condition = try #require(filter["if"] as? [String: Any])
        #expect(condition["required"] as? [String] == ["comparison"])
        let conditionFields = try #require(condition["properties"] as? [String: Any])
        let missingComparison = try #require(conditionFields["comparison"] as? [String: Any])
        #expect(missingComparison["enum"] as? [String] == ["is_missing", "is_present"])
        let missingRule = try #require(filter["then"] as? [String: Any])
        let forbidden = try #require(missingRule["not"] as? [String: Any])
        #expect(forbidden["required"] as? [String] == ["value"])
        let ordinaryRule = try #require(filter["else"] as? [String: Any])
        #expect(ordinaryRule["required"] as? [String] == ["value"])

        func decode(_ comparison: HanlinTabularComparison, value: String?) throws -> HanlinTabularRequest {
            var filter: [String: Any] = ["column": "text", "comparison": comparison.rawValue]
            if let value { filter["value"] = value }
            let payload: [String: Any] = [
                "operation": "filter",
                "input": ["table": ["columns": [["name": "text", "type": "string", "values": [""]]]]],
                "filter": filter
            ]
            let data = try JSONSerialization.data(withJSONObject: payload)
            return try HanlinTabularRequest.decode(String(decoding: data, as: UTF8.self))
        }

        for comparison in comparisons {
            let missingTest = comparison == .isMissing || comparison == .isPresent
            // Empty is a real supplied scalar; only omission satisfies a missing-value predicate.
            let validValue: String? = missingTest ? nil : ""
            let decoded = try decode(comparison, value: validValue)
            #expect(decoded.operation == .filter)
            #expect(decoded.filter?.comparison == comparison)
            #expect(decoded.filter?.value == validValue)
            do {
                _ = try decode(comparison, value: missingTest ? "" : nil)
                Issue.record("The original decoder must reject this filter value presence.")
            } catch HanlinAppleDeviceServiceError.invalidRequest(let reason) {
                #expect(reason == "tabular_filter_value_requirement")
            }
        }
    }
}
