import Foundation
import Testing
@testable import HanlinPlatformContracts

@Test
func shortcutDictionaryAndListRetainStructureAndExactNumbers() throws {
    let input = #"{"name":"שלום","empty":[],"enabled":true,"nested":{"value":null},"min":-9223372036854775808,"max":9223372036854775807,"fraction":1.5}"#
    let value = try HanlinShortcutValueCodec.decode(input, as: .dictionaryOrList)
    guard case .object(let object) = value else { Issue.record("Expected a dictionary"); return }
    #expect(object["min"] == .integer(.min))
    #expect(object["max"] == .integer(.max))
    #expect(object["enabled"] == .bool(true))
    #expect(object["nested"] == .object(["value": .null]))
    #expect(object["empty"] == .array([]))
    #expect(try HanlinShortcutValueCodec.decode(
        String(decoding: HanlinShortcutValueCodec.encodeJSON(value), as: UTF8.self),
        as: .dictionaryOrList) == value)
    #expect(try HanlinShortcutValueCodec.decode(#"[{},[],null,false,1,"שלום"]"#, as: .dictionaryOrList)
        == .array([.object([:]), .array([]), .null, .bool(false), .integer(1), .string("שלום")]))
}

@Test(arguments: ["null", "true", "42", "1.5", #""hello""#])
func shortcutJSONAcceptsScalarValuesWithoutDoubleEncoding(_ input: String) throws {
    let value = try HanlinShortcutValueCodec.decode(input, as: .json)
    #expect(try HanlinShortcutValueCodec.decode(
        String(decoding: HanlinShortcutValueCodec.encodeJSON(value), as: UTF8.self),
        as: .json) == value)
    #expect(throws: HanlinShortcutValueCodec.InputError.dictionaryOrListRequired) {
        try HanlinShortcutValueCodec.decode(input, as: .dictionaryOrList)
    }
}

@Test(arguments: ["", "[", #"{"duplicate":1,"duplicate":2}"#, "9223372036854775808", "NaN"])
func shortcutJSONRejectsMalformedOrLossyInput(_ input: String) {
    #expect(throws: (any Error).self) {
        try HanlinShortcutValueCodec.decode(input, as: .json)
    }
}

@Test
func shortcutTextRemainsTextAndBinaryOutputRequiresAFile() throws {
    #expect(try HanlinShortcutValueCodec.decode("{}", as: .text) == .string("{}"))
    #expect(try HanlinShortcutValueCodec.decode("", as: .text) == .string(""))
    #expect(throws: HanlinContractError.self) {
        try HanlinShortcutValueCodec.encodeJSON(.data(Data([0, 255])))
    }
}

@Test
func shortcutNativeTextListPreservesOrderAndExactUnicodeBytes() throws {
    let input = ["שלום", "", "{\"keep\":true}", "e\u{301}", "é", "  RTL עברית\n"]
    let value = try HanlinShortcutValueCodec.decodeNativeList(.text(input))
    guard case .array(let values) = value else { Issue.record("Expected a native list"); return }
    #expect(values.count == input.count)
    for (expected, actual) in zip(input, values) {
        guard case .string(let text) = actual else { Issue.record("Expected a text item"); continue }
        #expect(Array(text.utf8) == Array(expected.utf8))
    }
    #expect(try HanlinShortcutValueCodec.decode(
        String(decoding: HanlinShortcutValueCodec.encodeJSON(value), as: UTF8.self),
        as: .dictionaryOrList) == value)
}

@Test
func shortcutNativeIntegerListRetainsValuesBeyondBinary64Precision() throws {
    let value = try HanlinShortcutValueCodec.decodeNativeList(.integers(
        [Int.min, -1, 0, 1, 9_007_199_254_740_993, Int.max]))
    #expect(value == .array([.integer(.min), .integer(-1), .integer(0),
        .integer(1), .integer(9_007_199_254_740_993), .integer(.max)]))
    let json = try HanlinShortcutValueCodec.encodeJSON(value)
    #expect(String(decoding: json, as: UTF8.self) ==
        "[-9223372036854775808,-1,0,1,9007199254740993,9223372036854775807]")
    #expect(try HanlinShortcutValueCodec.decode(String(decoding: json, as: UTF8.self),
        as: .dictionaryOrList) == value)
}

@Test
func shortcutNativeBooleanListDoesNotCoerceToNumbersOrText() throws {
    let value = try HanlinShortcutValueCodec.decodeNativeList(.booleans([true, false, false]))
    #expect(value == .array([.bool(true), .bool(false), .bool(false)]))
    #expect(String(decoding: try HanlinShortcutValueCodec.encodeJSON(value), as: UTF8.self)
        == "[true,false,false]")
}

@Test
func shortcutNativeNumberListRetainsFiniteBinary64TypesAndBits() throws {
    let input: [Double] = [-0.0, 1.0, 1.25, .pi, .leastNonzeroMagnitude, .greatestFiniteMagnitude]
    let value = try HanlinShortcutValueCodec.decodeNativeList(.numbers(input))
    guard case .array(let values) = value else { Issue.record("Expected a native number list"); return }
    #expect(values.count == input.count)
    for (expected, actual) in zip(input, values) {
        guard case .number(let number) = actual else { Issue.record("Expected a Double item"); continue }
        #expect(number.bitPattern == expected.bitPattern)
    }
    // The existing tagged invocation wire preserves integral Doubles and -0.0.
    let wire = try value.canonicalJSONData(limits: .unbounded)
    let restored = try HanlinValue.decodeCanonicalJSON(wire, limits: .unbounded)
    guard case .array(let roundTrip) = restored else { Issue.record("Expected a wire list"); return }
    #expect(roundTrip.count == input.count)
    for (expected, actual) in zip(input, roundTrip) {
        guard case .number(let number) = actual else { Issue.record("Expected a Double after wire decoding"); continue }
        #expect(number.bitPattern == expected.bitPattern)
    }
}

@Test
func shortcutNativeNumberListRejectsNonfiniteItems() {
    for number in [Double.infinity, -Double.infinity, Double.nan] {
        #expect(throws: HanlinContractError.self) {
            try HanlinShortcutValueCodec.decodeNativeList(.numbers([1.25, number]))
        }
    }
}

@Test
func shortcutNativeEmptyListsRemainArrays() throws {
    let inputs: [HanlinShortcutValueCodec.NativeList] = [
        .text([]), .integers([]), .numbers([]), .booleans([])
    ]
    for input in inputs {
        let value = try HanlinShortcutValueCodec.decodeNativeList(input)
        #expect(value == .array([]))
        #expect(String(decoding: try HanlinShortcutValueCodec.encodeJSON(value), as: UTF8.self) == "[]")
    }
}

@Test
func shortcutBoundedJSONPreservesCanonicalNativeTypesAndExactUTF8Keys() throws {
    let input = #"{"nothing":null,"enabled":true,"min":-9223372036854775808,"max":9223372036854775807,"fraction":1.5,"negativeZero":-0.0,"list":[false,1,"שלום"],"é":1,"e\u0301":2}"#
    let value = try HanlinShortcutValueCodec.decode(input, as: .json, limits: .canonical)
    #expect(try value == HanlinShortcutValueCodec.decode(input, as: .dictionaryOrList))
    guard case .object(let object) = value else { Issue.record("Expected a dictionary"); return }
    #expect(object["nothing"] == .null)
    #expect(object["enabled"] == .bool(true))
    #expect(object["min"] == .integer(.min) && object["max"] == .integer(.max))
    #expect(object["fraction"] == .number(1.5))
    #expect(object["list"] == .array([.bool(false), .integer(1), .string("שלום")]))
    #expect(object["é"] == .integer(1) && object["e\u{301}"] == .integer(2))
    guard case .number(let negativeZero)? = object["negativeZero"] else {
        Issue.record("Expected a native number"); return
    }
    #expect(negativeZero.bitPattern == (-0.0).bitPattern)
    #expect(try HanlinShortcutValueCodec.decode("null", as: .json, limits: .canonical) == .null)
}

@Test(arguments: [HanlinShortcutValueCodec.Input.json, .dictionaryOrList])
func shortcutBoundedJSONRejectsOversizedMultibytePayload(_ format: HanlinShortcutValueCodec.Input) {
    let maximum = HanlinValueLimits.canonical.maximumPayloadBytes
    let input = #"{"text":""# + String(repeating: "🙂", count: maximum / 4) + #""}"#
    #expect(input.count < maximum)
    #expect(input.utf8.count > maximum)
    #expect(throws: HanlinContractError.sizeLimitExceeded(
        kind: "JSON payload bytes", measured: input.utf8.count, maximum: maximum, path: "")) {
        try HanlinShortcutValueCodec.decode(input, as: format, limits: .canonical)
    }
}

@Test
func shortcutBoundedJSONChecksBytesBeforeInspectingMalformedContent() {
    let input = String(repeating: "é", count: 32)
    #expect(throws: HanlinContractError.sizeLimitExceeded(
        kind: "JSON payload bytes", measured: 64, maximum: 63, path: "")) {
        try HanlinShortcutValueCodec.decode(input, as: .json,
            limits: HanlinValueLimits(maximumPayloadBytes: 63))
    }
}

@Test
func shortcutBoundedJSONAcceptsTheExactUTF8PayloadBoundary() throws {
    let input = #"["שלום"]"#
    let bytes = input.utf8.count
    #expect(try HanlinShortcutValueCodec.decode(input, as: .dictionaryOrList,
        limits: HanlinValueLimits(maximumPayloadBytes: bytes)) == .array([.string("שלום")]))
    #expect(throws: HanlinContractError.sizeLimitExceeded(
        kind: "JSON payload bytes", measured: bytes, maximum: bytes - 1, path: "")) {
        try HanlinShortcutValueCodec.decode(input, as: .json,
            limits: HanlinValueLimits(maximumPayloadBytes: bytes - 1))
    }
}

@Test
func shortcutBoundedJSONAcceptsTheCanonicalDepthBoundary() throws {
    let depth = HanlinValueLimits.canonical.maximumDepth
    let input = String(repeating: "[", count: depth) + "null" + String(repeating: "]", count: depth)
    var expected = HanlinValue.null
    for _ in 0..<depth { expected = .array([expected]) }
    #expect(try HanlinShortcutValueCodec.decode(input, as: .json, limits: .canonical) == expected)
}

@Test(arguments: [65, 4_096])
func shortcutBoundedJSONRejectsDeepInputDuringOriginalParsing(_ depth: Int) {
    let input = String(repeating: "[", count: depth) + "null" + String(repeating: "]", count: depth)
    let maximum = HanlinValueLimits.canonical.maximumDepth
    #expect(throws: HanlinContractError.depthLimitExceeded(
        maximum: maximum, path: String(repeating: "/0", count: maximum + 1))) {
        try HanlinShortcutValueCodec.decode(input, as: .json, limits: .canonical)
    }
}

@Test
func shortcutBoundedJSONUsesTheOriginalStructureAndStringLimits() throws {
    let cases: [(String, HanlinValueLimits, HanlinContractError)] = [
        ("[0,1]", HanlinValueLimits(maximumArrayItems: 1),
         .sizeLimitExceeded(kind: "array items", measured: 2, maximum: 1, path: "")),
        (#"{"a":0,"b":1}"#, HanlinValueLimits(maximumObjectMembers: 1),
         .sizeLimitExceeded(kind: "object members", measured: 2, maximum: 1, path: "")),
        (#"{"a":[null]}"#, HanlinValueLimits(maximumNodes: 2),
         .sizeLimitExceeded(kind: "JSON value nodes", measured: 3, maximum: 2, path: "/a/0")),
        (#""éé""#, HanlinValueLimits(maximumStringBytes: 3),
         .sizeLimitExceeded(kind: "string UTF-8 bytes", measured: 4, maximum: 3, path: "")),
        (#"{"éé":null}"#, HanlinValueLimits(maximumKeyBytes: 3),
         .sizeLimitExceeded(kind: "string UTF-8 bytes", measured: 4, maximum: 3, path: "")),
        (#"{"a":[null]}"#, HanlinValueLimits(maximumDepth: 1),
         .depthLimitExceeded(maximum: 1, path: "/a/0")),
        ("null", HanlinValueLimits(maximumNodes: 0),
         .sizeLimitExceeded(kind: "JSON value nodes", measured: 1, maximum: 0, path: "")),
    ]
    for (input, limits, expected) in cases {
        #expect(throws: expected) {
            try HanlinShortcutValueCodec.decode(input, as: .json, limits: limits)
        }
    }

    let boundary = #"{"é":[null,"שלום"]}"#
    let limits = HanlinValueLimits(maximumDepth: 2, maximumObjectMembers: 1,
        maximumArrayItems: 2, maximumStringBytes: 8, maximumKeyBytes: 2,
        maximumPayloadBytes: boundary.utf8.count, maximumNodes: 4)
    #expect(try HanlinShortcutValueCodec.decode(boundary, as: .dictionaryOrList, limits: limits)
        == .object(["é": .array([.null, .string("שלום")])]))
}

@Test
func shortcutBoundedJSONRetainsStrictParserAndContainerErrors() {
    #expect(throws: HanlinContractError.duplicateObjectKey(key: "a", path: "")) {
        try HanlinShortcutValueCodec.decode(#"{"a":1,"a":2}"#, as: .json, limits: .canonical)
    }
    #expect(throws: HanlinShortcutValueCodec.InputError.dictionaryOrListRequired) {
        try HanlinShortcutValueCodec.decode("null", as: .dictionaryOrList, limits: .canonical)
    }
    for input in ["", "[", "9223372036854775808", "NaN"] {
        #expect(throws: HanlinContractError.self) {
            try HanlinShortcutValueCodec.decode(input, as: .json, limits: .canonical)
        }
    }
}

@Test
func shortcutLegacyJSONKeepsItsOriginalUnboundedPolicy() throws {
    let depth = HanlinValueLimits.canonical.maximumDepth + 1
    let nested = String(repeating: "[", count: depth) + "null" + String(repeating: "]", count: depth)
    #expect(try HanlinShortcutValueCodec.decode(nested, as: .json)
        == HanlinShortcutValueCodec.decode(nested, as: .json, limits: .unbounded))

    let text = String(repeating: "é", count: HanlinValueLimits.canonical.maximumPayloadBytes / 2)
    let json = "\"" + text + "\""
    #expect(try HanlinShortcutValueCodec.decode(json, as: .json) == .string(text))
    #expect(throws: HanlinContractError.sizeLimitExceeded(
        kind: "JSON payload bytes", measured: json.utf8.count,
        maximum: HanlinValueLimits.canonical.maximumPayloadBytes, path: "")) {
        try HanlinShortcutValueCodec.decode(json, as: .json, limits: .canonical)
    }
}

@Test
func shortcutExplicitJSONLimitsDoNotReinterpretLiteralText() throws {
    let input = "not JSON: { שלום"
    let limits = HanlinValueLimits(maximumStringBytes: 0, maximumPayloadBytes: 0, maximumNodes: 0)
    #expect(try HanlinShortcutValueCodec.decode(input, as: .text, limits: limits) == .string(input))
    #expect(try HanlinShortcutValueCodec.decode(input, as: .text) == .string(input))
}
