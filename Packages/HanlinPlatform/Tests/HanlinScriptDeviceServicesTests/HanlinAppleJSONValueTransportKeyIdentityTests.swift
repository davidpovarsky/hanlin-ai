import Foundation
import Testing
import HanlinPlatformContracts
import HanlinScriptDeviceServices

@Suite("Apple JSON transport exact key paths")
struct HanlinAppleJSONValueTransportKeyIdentityTests {
    private typealias Transport = HanlinAppleJSONValueTransport
    private typealias Component = HanlinAppleJSONValueTransport.PathComponent

    @Test(arguments: [
        ("\u{00E9}", "e\u{0301}"),
        ("\u{00C5}", "A\u{030A}"),
        ("\u{AC00}", "\u{1100}\u{1161}")
    ])
    func canonicalProjectionKeepsExactKeys(composed: String, decomposed: String) throws {
        #expect(composed == decomposed)
        #expect(!composed.utf8.elementsEqual(decomposed.utf8))
        let input = try object([
            (composed, tagged(leftValue)), (decomposed, tagged(rightValue)),
            ("untouched", untouchedValue)
        ])
        let expected = try object([
            (composed, leftValue), (decomposed, rightValue), ("untouched", untouchedValue)
        ])
        let paths: [[Component]] = [[.key(composed)], [.key(decomposed)]]
        let original = try input.canonicalJSONData(limits: .unbounded)
        let projected = try Transport.canonicalData(fromCodableJSON: original, valuePaths: paths)
        let reversed = try Transport.canonicalData(fromCodableJSON: original, valuePaths: Array(paths.reversed()))
        #expect(try HanlinJSONValue.decodeCanonicalJSON(projected, limits: .unbounded) == expected)
        #expect(projected == reversed)
    }

    @Test(arguments: [
        ("\u{00E9}", "e\u{0301}"),
        ("\u{00C5}", "A\u{030A}"),
        ("\u{AC00}", "\u{1100}\u{1161}")
    ])
    func codableProjectionKeepsExactKeys(composed: String, decomposed: String) throws {
        let input = try object([
            (composed, leftValue), (decomposed, rightValue), ("untouched", untouchedValue)
        ])
        let expected = try object([
            (composed, tagged(leftValue)), (decomposed, tagged(rightValue)),
            ("untouched", untouchedValue)
        ])
        let paths: [[Component]] = [[.key(composed)], [.key(decomposed)]]
        let original = try input.canonicalJSONData(limits: .unbounded)
        let projected = try Transport.codableData(fromCanonicalJSON: original, valuePaths: paths)
        #expect(try HanlinJSONValue.decodeCanonicalJSON(projected, limits: .unbounded) == expected)
        #expect(try Transport.canonicalData(fromCodableJSON: projected, valuePaths: paths) == original)
    }

    @Test(arguments: [false, true])
    func nestedArrayPathsKeepExactKeys(optional: Bool) throws {
        let composed = "\u{00E9}"
        let decomposed = "e\u{0301}"
        let row = try object([(composed, tagged(leftValue)), (decomposed, tagged(rightValue))])
        let anotherRow = try object([(composed, tagged(.null)), (decomposed, tagged(.bool(true)))])
        let input: HanlinJSONValue = .object([
            "rows": .array([row, anotherRow]), "untouched": untouchedValue
        ])
        let expected: HanlinJSONValue = .object([
            "rows": .array([
                try object([(composed, leftValue), (decomposed, rightValue)]),
                try object([(composed, .null), (decomposed, .bool(true))])
            ]),
            "untouched": untouchedValue
        ])
        let arrayStep: Component = optional ? .optionalElements : .elements
        let paths: [[Component]] = [
            [.key("rows"), arrayStep, .key(composed)],
            [.key("rows"), arrayStep, .key(decomposed)]
        ]
        let projected = try Transport.canonicalData(
            fromCodableJSON: input.canonicalJSONData(limits: .unbounded), valuePaths: paths)
        #expect(try HanlinJSONValue.decodeCanonicalJSON(projected, limits: .unbounded) == expected)
    }

    @Test
    func differentExactPrefixesAreNotAncestorPaths() throws {
        let composed = "\u{00E9}"
        let decomposed = "e\u{0301}"
        let input = try object([
            (composed, tagged(leftValue)),
            (decomposed, .object(["payload": try tagged(rightValue), "untouched": untouchedValue]))
        ])
        let expected = try object([
            (composed, leftValue),
            (decomposed, .object(["payload": rightValue, "untouched": untouchedValue]))
        ])
        let paths: [[Component]] = [[.key(composed)], [.key(decomposed), .key("payload")]]
        let projected = try Transport.canonicalData(
            fromCodableJSON: input.canonicalJSONData(limits: .unbounded), valuePaths: paths)
        #expect(try HanlinJSONValue.decodeCanonicalJSON(projected, limits: .unbounded) == expected)
    }

    @Test(arguments: [0, 1, 2])
    func exactDuplicateAndAncestorPathsRemainRejected(order: Int) {
        let key = "e\u{0301}"
        let shallow: [Component] = [.key(key)]
        let deep: [Component] = [.key(key), .key("payload")]
        let paths: [[Component]]
        switch order {
        case 0: paths = [shallow, shallow]
        case 1: paths = [shallow, deep]
        default: paths = [deep, shallow]
        }
        let input = Data("{}".utf8)
        #expect(throws: Transport.Error.emptyOrOverlappingPath) {
            try Transport.canonicalData(fromCodableJSON: input, valuePaths: paths)
        }
        #expect(throws: Transport.Error.emptyOrOverlappingPath) {
            try Transport.codableData(fromCanonicalJSON: input, valuePaths: paths)
        }
    }

    @Test
    func omittedSpellingDoesNotAliasThePresentMember() throws {
        let composed = "\u{00E9}"
        let decomposed = "e\u{0301}"
        let input = try object([(decomposed, tagged(rightValue)), ("untouched", untouchedValue)])
        let expected = try object([(decomposed, rightValue), ("untouched", untouchedValue)])
        let paths: [[Component]] = [[.key(composed)], [.key(decomposed)]]
        let projected = try Transport.canonicalData(
            fromCodableJSON: input.canonicalJSONData(limits: .unbounded), valuePaths: paths)
        #expect(try HanlinJSONValue.decodeCanonicalJSON(projected, limits: .unbounded) == expected)
    }

    private var leftValue: HanlinJSONValue { .integer(Int64.max) }

    private var rightValue: HanlinJSONValue {
        .array([.bool(false), .null, .object(["count": .integer(-7), "label": .string("נתון")])])
    }

    private var untouchedValue: HanlinJSONValue {
        .object(["type": .string("string"), "value": .string("remain tagged")])
    }

    private func object(_ members: [(key: String, value: HanlinJSONValue)]) throws -> HanlinJSONValue {
        .object(try HanlinObject(uniqueMembers: members))
    }

    private func tagged(_ value: HanlinJSONValue) throws -> HanlinJSONValue {
        try HanlinJSONValue.decodeCanonicalJSON(JSONEncoder().encode(value), limits: .unbounded)
    }
}
