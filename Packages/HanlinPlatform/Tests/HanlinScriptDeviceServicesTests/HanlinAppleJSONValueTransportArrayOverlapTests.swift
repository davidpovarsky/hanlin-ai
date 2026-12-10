import Foundation
import Testing
import HanlinPlatformContracts
import HanlinScriptDeviceServices

@Suite("Apple JSON transport array path overlap")
struct HanlinAppleJSONValueTransportArrayOverlapTests {
    private typealias Transport = HanlinAppleJSONValueTransport
    private typealias Component = HanlinAppleJSONValueTransport.PathComponent

    @Test(arguments: [false, true])
    func mixedArrayAliasesRejectSameLeaf(reversed: Bool) throws {
        let required: [Component] = [.key("rows"), .elements, .key("payload")]
        let optional: [Component] = [.key("rows"), .optionalElements, .key("payload")]
        let paths = reversed ? [optional, required] : [required, optional]
        let dto = Envelope(rows: [Row(payload: .integer(7), note: "same value")])
        let canonical = Data(#"{"rows":[{"payload":7,"note":"same value"}]}"#.utf8)

        // Both public directions must reject the declaration before projecting
        // a leaf twice. Decoding must not turn the original integer into an
        // object containing its previously generated tagged representation.
        #expect(throws: Transport.Error.emptyOrOverlappingPath) {
            try Transport.decode(Envelope.self, from: canonical, valuePaths: paths)
        }
        #expect(throws: Transport.Error.emptyOrOverlappingPath) {
            try Transport.encode(dto, valuePaths: paths)
        }
    }

    @Test(arguments: [false, true])
    func mixedArrayAliasesRejectAncestorPaths(reversed: Bool) {
        let ancestor: [Component] = [.key("rows"), .elements]
        let descendant: [Component] = [.key("rows"), .optionalElements, .key("payload")]
        let paths = reversed ? [descendant, ancestor] : [ancestor, descendant]
        // The declarations overlap even when this particular response has no
        // rows. Empty data must not hide the invalid parent/child projection.
        let emptyRows = Data(#"{"rows":[]}"#.utf8)
        #expect(throws: Transport.Error.emptyOrOverlappingPath) {
            try Transport.codableData(fromCanonicalJSON: emptyRows, valuePaths: paths)
        }
        #expect(throws: Transport.Error.emptyOrOverlappingPath) {
            try Transport.canonicalData(fromCodableJSON: emptyRows, valuePaths: paths)
        }
    }

    @Test(arguments: [false, true])
    func mixedArrayAliasesKeepDisjointLeaves(reversed: Bool) throws {
        let left: [Component] = [.key("rows"), .elements, .key("left")]
        let right: [Component] = [.key("rows"), .optionalElements, .key("right")]
        let paths = reversed ? [right, left] : [left, right]
        let rightValue: HanlinJSONValue = .object([
            "values": .array([.null, .bool(false), .number(1.5)]),
            "text": .string("kept")
        ])
        let dto = PairEnvelope(rows: [
            PairRow(left: .integer(Int64.max), right: rightValue, note: "untouched")
        ])
        let expected: HanlinJSONValue = .object([
            "rows": .array([.object([
                "left": .integer(Int64.max), "right": rightValue, "note": .string("untouched")
            ])])
        ])
        let canonical = try expected.canonicalJSONData(limits: .unbounded)
        #expect(try Transport.encode(dto, valuePaths: paths) == canonical)
        #expect(try Transport.decode(PairEnvelope.self, from: canonical, valuePaths: paths) == dto)

        // The overlap comparison does not make a required array nullable.
        // With distinct leaves, the required step still rejects explicit null
        // regardless of whether the optional projection appears first.
        let nullRows = Data(#"{"rows":null}"#.utf8)
        #expect(throws: Transport.Error.expectedArray) {
            try Transport.codableData(fromCanonicalJSON: nullRows, valuePaths: paths)
        }
    }

    @Test
    func mixedArrayAliasesKeepExactUnicodeKeys() throws {
        let composed = "\u{00E9}"
        let decomposed = "e\u{0301}"
        #expect(composed == decomposed)
        #expect(!composed.utf8.elementsEqual(decomposed.utf8))
        let row: HanlinJSONValue = .object(try HanlinObject(uniqueMembers: [
            (key: composed, value: .integer(11)),
            (key: decomposed, value: .string("independent"))
        ]))
        let original: HanlinJSONValue = .object(["rows": .array([row])])
        let canonical = try original.canonicalJSONData(limits: .unbounded)
        let paths: [[Component]] = [
            [.key("rows"), .elements, .key(composed)],
            [.key("rows"), .optionalElements, .key(decomposed)]
        ]
        let projected = try Transport.codableData(fromCanonicalJSON: canonical, valuePaths: paths)
        #expect(try Transport.canonicalData(fromCodableJSON: projected, valuePaths: paths) == canonical)
        let reversed = try Transport.codableData(
            fromCanonicalJSON: canonical, valuePaths: Array(paths.reversed()))
        #expect(projected == reversed)
    }

    private struct Row: Codable, Equatable {
        let payload: HanlinJSONValue
        let note: String
    }

    private struct Envelope: Codable, Equatable {
        let rows: [Row]
    }

    private struct PairRow: Codable, Equatable {
        let left: HanlinJSONValue
        let right: HanlinJSONValue
        let note: String
    }

    private struct PairEnvelope: Codable, Equatable {
        let rows: [PairRow]
    }
}
