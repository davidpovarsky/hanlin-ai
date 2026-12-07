import Foundation
import HanlinPlatformContracts
import Testing
@testable import HanlinPresentationKit

@Suite struct PresentationValuePlatformTests {
    @Test func preservesNestedFormJSONAndExactText() throws {
        let json = try HanlinJSONValue.decodeCanonicalJSON(
            Data(#"{"active":true,"title":"שלום","items":[null,false,1.25,"e\u0301"]}"#.utf8))
        let result = try PresentationValue(platformJSONValue: json)
        #expect(result == .object([
            "active": .bool(true), "title": .string("שלום"),
            "items": .array([.null, .bool(false), .number(1.25), .string("e\u{0301}")])
        ]))
        let items = try #require(result.object?["items"]?.array)
        let text = try #require(items.last?.string)
        #expect(Array(text.utf8) == [0x65, 0xCC, 0x81])
    }

    @Test(arguments: [Int64(-9_007_199_254_740_991), -1, 0, 1, 9_007_199_254_740_991])
    func preservesJavaScriptSafeIntegers(_ value: Int64) throws {
        let result = try PresentationValue(platformJSONValue: .integer(value))
        #expect(result.number == Double(value))
    }

    @Test(arguments: [Int64.min, -9_007_199_254_740_992, 9_007_199_254_740_992, Int64.max])
    func rejectsUnsafeIntegersBeforeDoubleDecode(_ value: Int64) {
        #expect(throws: HanlinContractError.integerNotExact(
            value: String(value), destination: HanlinNumericDestination.javaScriptBinary64.rawValue,
            path: "/rows/0/id")) {
            try PresentationValue(platformJSONValue: .object([
                "rows": .array([.object(["id": .integer(value)])])
            ]))
        }
    }

    @Test(arguments: [Double.nan, Double.infinity, -Double.infinity])
    func rejectsNonfiniteNumbers(_ value: Double) {
        #expect(throws: HanlinContractError.self) {
            try PresentationValue(platformJSONValue: .number(value))
        }
    }

    @Test func rejectsDistinctUTF8KeysThatTheDestinationWouldMerge() throws {
        let json = try HanlinJSONValue.decodeCanonicalJSON(
            Data(#"{"\u00e9":1,"e\u0301":2}"#.utf8))
        guard case .object(let members) = json else {
            Issue.record("The original strict JSON parser must retain this object.")
            return
        }
        #expect(members.count == 2)
        #expect(members.keys.map { Array($0.utf8) } == [[0x65, 0xCC, 0x81], [0xC3, 0xA9]])
        #expect(throws: PresentationValueConversionError.objectKeyCollision(path: "/\u{00E9}")) {
            try PresentationValue(platformJSONValue: json)
        }
    }

    @Test func rejectsNestedKeyCollisionWithOriginalPointerEscaping() throws {
        let json = try HanlinJSONValue.decodeCanonicalJSON(
            Data(#"{"a/b~":[{"\u00e9":1,"e\u0301":2}]}"#.utf8))
        #expect(throws: PresentationValueConversionError.objectKeyCollision(path: "/a~1b~0/0/\u{00E9}")) {
            try PresentationValue(platformJSONValue: json)
        }
    }

    @Test func preservesOneDecomposedKeyAndDistinctSiblingFields() throws {
        let json = try HanlinJSONValue.decodeCanonicalJSON(
            Data(#"{"e\u0301":"one","other":"two"}"#.utf8))
        let object = try #require(try PresentationValue(platformJSONValue: json).object)
        #expect(object.count == 2)
        let key = try #require(object.keys.first { $0 != "other" })
        #expect(Array(key.utf8) == [0x65, 0xCC, 0x81])
        #expect(object["other"] == .string("two"))
    }

    @Test func appliesTheOriginalPlainJSONBudgets() {
        let cases: [(HanlinJSONValue, HanlinValueLimits)] = [
            (.array([.array([.null])]), .init(maximumDepth: 1)),
            (.object(["first": .null, "second": .null]), .init(maximumObjectMembers: 1)),
            (.array([.null, .null]), .init(maximumArrayItems: 1)),
            (.string("שלום"), .init(maximumStringBytes: 3)),
            (.object(["שלום": .null]), .init(maximumKeyBytes: 3)),
            (.string("hello"), .init(maximumPayloadBytes: 3)),
            (.array([.null, .null]), .init(maximumNodes: 2))
        ]
        for (value, limits) in cases {
            #expect(throws: HanlinContractError.self) {
                try PresentationValue(platformJSONValue: value, limits: limits)
            }
        }
    }

    @Test func plainJSONBudgetDoesNotCountASecondTaggedEnvelope() throws {
        let value = HanlinJSONValue.string("text")
        let limits = HanlinValueLimits(maximumPayloadBytes: 6)
        #expect(try value.canonicalJSONData(limits: limits).count == 6)
        #expect(try PresentationValue(platformJSONValue: value, limits: limits) == .string("text"))
    }

    @Test func checksLimitsBeforeTraversingInvalidDestinationValues() {
        #expect(throws: HanlinContractError.depthLimitExceeded(maximum: 1, path: "/0/0")) {
            try PresentationValue(
                platformJSONValue: .array([.array([.integer(Int64.max)])]),
                limits: .init(maximumDepth: 1))
        }
    }

    @Test func preservesNegativeZeroAndFiniteFractions() throws {
        let zero = try PresentationValue(platformJSONValue: .number(-0.0))
        #expect(zero.number?.bitPattern == (-0.0).bitPattern)
        #expect(try PresentationValue(platformJSONValue: .number(0.125)) == .number(0.125))
    }
}
