import Foundation
import HanlinPlatformContracts
import Testing

@Suite("Value schema required key byte identity")
struct HanlinValueSchemaRequiredKeyIdentityTests {
    enum KeySpelling: String, CaseIterable, Sendable {
        case precomposed
        case decomposed

        var property: String {
            switch self {
            case .precomposed: "\u{00E9}"
            case .decomposed: "e\u{0301}"
            }
        }

        var canonicallyEquivalentOther: String {
            switch self {
            case .precomposed: "e\u{0301}"
            case .decomposed: "\u{00E9}"
            }
        }
    }

    @Test(arguments: KeySpelling.allCases)
    func requiredKeyUsesExactUTF8Identity(spelling: KeySpelling) throws {
        let property = spelling.property
        let required = spelling.canonicallyEquivalentOther
        #expect(property == required)
        #expect(!property.utf8.elementsEqual(required.utf8))

        let schema = HanlinValueSchema.object(
            properties: [property: .boolean],
            required: [required],
            additionalProperties: false
        )
        #expect(throws: HanlinContractError.self) {
            try schema.validateDefinition()
        }
        #expect(throws: HanlinContractError.self) {
            _ = try JSONEncoder().encode(schema)
        }

        let wire = try JSONSerialization.data(withJSONObject: [
            "type": "object",
            "properties": [property: ["type": "boolean"]],
            "required": [required],
            "additionalProperties": false
        ], options: [.sortedKeys])
        #expect(throws: HanlinContractError.self) {
            _ = try JSONDecoder().decode(HanlinValueSchema.self, from: wire)
        }
    }

    @Test(arguments: KeySpelling.allCases)
    func matchingRequiredKeyPreservesEncodingRoundTrip(spelling: KeySpelling) throws {
        let key = spelling.property
        let schema = HanlinValueSchema.object(
            properties: [key: .boolean],
            required: [key],
            additionalProperties: false
        )
        try schema.validateDefinition()
        let wire = try JSONEncoder().encode(schema)
        let decoded = try JSONDecoder().decode(HanlinValueSchema.self, from: wire)
        guard case let .object(properties, required, additionalProperties) = decoded else {
            Issue.record("Object schema changed its public wire type")
            return
        }
        #expect(properties.count == 1)
        #expect(required.count == 1)
        #expect(properties[key] == .boolean)
        #expect(!additionalProperties)
        let property = try #require(properties.keys.first)
        let requirement = try #require(required.first)
        #expect(property.utf8.elementsEqual(key.utf8))
        #expect(requirement.utf8.elementsEqual(key.utf8))
    }
}
