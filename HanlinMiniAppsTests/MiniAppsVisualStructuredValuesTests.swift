import Foundation
import CryptoKit
import Testing
@testable import HanlinMiniApps

@Suite("Studio original typed structured values")
struct MiniAppsVisualStructuredValuesTests {
    typealias Snapshot = MiniAppsVisualStructuredValues
    typealias Value = Snapshot.Value
    private let propertyID = String(repeating: "a", count: 64)

    private func digest(_ text: String) -> String {
        SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    // Protocol fixtures for COMPLETE production DTOs and original RuntimeJSONValue.
    // Original checker/AST and Workspace persistence are separately exercised.
    private func scalarSchema(_ kinds: [String] = ["string"], choices: [Any] = [], broad: [String]? = nil) -> [String: Any] {
        ["kind": "scalar", "type": kinds.joined(separator: " | "), "kinds": kinds,
         "broadKinds": broad ?? kinds, "choices": choices, "unsupportedBranches": []]
    }

    private func pointSchema() -> [String: Any] {
        var color = scalarSchema()
        color["type"] = "string | OpaqueColor"
        color["unsupportedBranches"] = ["OpaqueColor"]
        return ["kind": "record", "type": "OriginalPoint", "fields": [
            ["name": "x", "required": true, "documentation": "", "schema": scalarSchema(["string", "number"])],
            ["name": "y", "required": true, "documentation": "", "schema": scalarSchema(["number"])],
            ["name": "color", "required": false, "documentation": "", "schema": color]
        ]]
    }

    private func dataSchema() -> [String: Any] { ["kind": "array", "type": "OriginalPoint[]", "items": [pointSchema()]] }
    private func scalar(_ value: RuntimeJSONValue) -> Value { .init(kind: "scalar", scalar: value) }
    private func point(_ x: RuntimeJSONValue = .string("é"), y: Double = 1) -> Value {
        .init(kind: "record", members: [.init(name: "x", value: scalar(x)), .init(name: "y", value: scalar(.number(y)))])
    }
    private func data(_ x: RuntimeJSONValue = .string("é"), y: Double = 1) -> Value { .init(kind: "array", items: [point(x, y: y)]) }

    private func object<T: Encodable>(_ value: T) throws -> [String: Any] {
        try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(value)) as? [String: Any])
    }

    private func decode<T: Decodable>(_ value: [String: Any], as type: T.Type) throws -> T {
        try JSONDecoder().decode(type, from: JSONSerialization.data(withJSONObject: value, options: [.sortedKeys]))
    }

    private func fixture(insert: Bool = false) throws -> (source: String, metadata: [String: Any]) {
        let head = "// שלום 😀 e\u{301}\r\nconst view = "
        let expression = "{[{x:\"é\",y:1}]}"
        let jsx = insert ? "<Chart title=\"keep\"/>" : "<Chart data=" + expression + " title=\"keep\"/>"
        let source = head + jsx + ";\r\nconst outside = 42;"
        let start = insert ? head.utf16.count + "<Chart title=\"keep\"".utf16.count
            : head.utf16.count + "<Chart data=".utf16.count
        let origin: [String: Any] = ["packageName": "@original/chart", "packageVersion": "1.0.0-fixture",
            "declarationFile": "tooling/node_modules/@original/chart/index.d.ts", "sha256": String(repeating: "b", count: 64)]
        let context: [String: Any] = [
            "schemaVersion": 1, "status": "supported", "file": "App.tsx", "version": 17, "engine": "expo",
            "sourceSHA256": digest(source), "compilerVersion": "original-fixture",
            "manifestSHA256": String(repeating: "c", count: 64), "appleTypesSHA256": String(repeating: "d", count: 64),
            "properties": [], "unsupportedProperties": [],
            "selection": ["kind": "expo-jsx", "name": "Chart", "start": head.utf16.count,
                          "length": jsx.utf16.count, "provenance": origin]
        ]
        var property: [String: Any] = ["id": propertyID, "name": "data", "type": "OriginalPoint[]", "documentation": "",
            "required": true, "mode": insert ? "insert" : "replace", "schema": dataSchema(),
            "start": start, "length": insert ? 0 : expression.utf16.count,
            "expectedText": insert ? "" : expression, "provenance": origin]
        if !insert { property["value"] = try object(data()) }
        return (source, ["schemaVersion": 1, "status": "supported", "context": context,
                         "limits": try object(Snapshot.Limits.supported), "properties": [property], "unsupportedProperties": []])
    }

    private func snapshot(_ fixture: (source: String, metadata: [String: Any])) throws -> Snapshot {
        try decode(fixture.metadata, as: Snapshot.self)
    }

    private func properties(_ fixture: (source: String, metadata: [String: Any])) throws -> [Snapshot.Property] {
        try snapshot(fixture).validatedProperties(source: fixture.source, file: "App.tsx", version: 17, engine: "expo")
    }

    private func response(_ fixture: (source: String, metadata: [String: Any]), value: Value) throws -> [String: Any] {
        let property = try #require(properties(fixture).first)
        let replacement = property.mode == "insert" ? " data={[{x:\"next 😀\",y:2}]}" : "{[{x:\"next 😀\",y:2}]}"
        let changed = (fixture.source as NSString).replacingCharacters(in: .init(location: property.start, length: property.length),
                                                                      with: replacement)
        return ["visualStructuredValues": fixture.metadata, "visualStructuredValuesEdit": [
            "schemaVersion": 1, "status": "proposed", "propertyID": propertyID, "value": try object(value),
            "start": property.start, "length": property.length, "expectedText": property.expectedText,
            "replacement": replacement, "source": changed, "sourceSHA256": digest(changed)
        ]]
    }

    @Test func authenticatedArraysAndRecordsKeepTheirOriginalSourceRanges() throws {
        for insertion in [false, true] {
            let f = try fixture(insert: insertion), property = try #require(properties(f).first)
            #expect(property.mode == (insertion ? "insert" : "replace"))
            #expect(property.schema.items?.first?.fields?.map(\.name) == ["x", "y", "color"])
            #expect((f.source as NSString).substring(with: .init(location: property.start, length: property.length))
                .utf8.elementsEqual(property.expectedText.utf8))
            #expect(property.provenance.packageName == "@original/chart")
        }
    }

    @Test(arguments: ["text", "number", "color"])
    func mixedKindsPreserveTheOriginalRuntimeValue(_ choice: String) throws {
        let schema = try decode(dataSchema(), as: Snapshot.Schema.self)
        var value = data(choice == "number" ? .number(2) : .string("2"))
        if choice == "color" {
            value = .init(kind: "array", items: [.init(kind: "record", members: [
                .init(name: "x", value: scalar(.string("A"))), .init(name: "y", value: scalar(.number(2))),
                .init(name: "color", value: scalar(.string("#fff")))
            ])])
        }
        let original = try value.validatedRuntimeValue(schema: schema)
        guard case .array(let rows) = original, case .object(let record) = rows[0] else { Issue.record("not the original runtime types"); return }
        if choice == "number" { #expect(record["x"] == .number(2)) }
        else if choice == "text" { #expect(record["x"] == .string("2")) }
        else { #expect(record["color"] == .string("#fff")) }
    }

    @Test(arguments: ["duplicate", "canonical", "prototype", "constructor", "excess"])
    func exactKeysAreCheckedBeforeDictionaryCreation(_ kind: String) throws {
        let schema = try decode(pointSchema(), as: Snapshot.Schema.self)
        var members = try #require(point().members)
        switch kind {
        case "duplicate": members.append(members[0])
        case "canonical":
            members += [.init(name: "é", value: scalar(.number(1))), .init(name: "e\u{301}", value: scalar(.number(2)))]
        case "prototype": members.append(.init(name: "__proto__", value: scalar(.string("no"))))
        case "constructor": members.append(.init(name: "constructor", value: scalar(.string("no"))))
        default: members.append(.init(name: "other", value: scalar(.number(1))))
        }
        // The wire array retains BOTH spellings before validation rejects them.
        let value = try decode(try object(Value(kind: "record", members: members)), as: Value.self)
        #expect(value.members?.count == members.count)
        #expect(throws: (any Error).self) { try value.validatedRuntimeValue(schema: schema) }
    }

    @Test(arguments: ["null", "object", "array"])
    func scalarDecoderNeverCollapsesAnUnexpectedObject(_ kind: String) throws {
        let value: Any = kind == "null" ? NSNull() : kind == "object" ? ["é": 1, "plain": 2] : [1, 2]
        #expect(throws: (any Error).self) {
            try decode(["kind": "scalar", "scalar": value], as: Value.self)
        }
    }

    @Test func requiredFieldsAndOmissionRemainDistinctFromNull() throws {
        let schema = try decode(pointSchema(), as: Snapshot.Schema.self)
        _ = try point().validatedRuntimeValue(schema: schema)
        #expect(throws: (any Error).self) {
            try Value(kind: "record", members: [.init(name: "x", value: scalar(.string("A")))])
                .validatedRuntimeValue(schema: schema)
        }
        #expect(throws: (any Error).self) {
            try Value(kind: "record", members: try #require(point().members) + [.init(name: "color", value: scalar(.null))])
                .validatedRuntimeValue(schema: schema)
        }
    }

    @Test(arguments: ["abc", "1e", "nan", "inf", "-0", "9007199254740992"])
    func invalidNumericDraftTextIsPreserved(_ text: String) throws {
        var draft = MiniAppsStructuredValueDraft(schema: try decode(scalarSchema(["number"]), as: Snapshot.Schema.self))
        draft.isSet = true; draft.text = text
        #expect(throws: (any Error).self) { try draft.wireValue() }
        #expect(draft.text.utf8.elementsEqual(text.utf8))
        draft.text = "-2.5"
        #expect(try draft.wireValue().scalar == .number(-2.5))
    }

    @Test func mixedNewFieldsRequireAnExplicitKind() throws {
        var draft = MiniAppsStructuredValueDraft(schema: try decode(scalarSchema(["string", "number"]), as: Snapshot.Schema.self))
        draft.isSet = true
        #expect(draft.scalarKind == nil)
        #expect(throws: (any Error).self) { try draft.wireValue() }
        draft.scalarKind = "string"; draft.text = "2"
        #expect(try draft.wireValue().scalar == .string("2"))
        draft.scalarKind = "number"
        #expect(try draft.wireValue().scalar == .number(2))
    }

    @Test func rowDraftIdentitiesSurviveDeletionAndAddingDoesNotInventRequiredValues() throws {
        var draft = MiniAppsStructuredValueDraft(schema: try decode(dataSchema(), as: Snapshot.Schema.self))
        #expect(!draft.isSet)
        draft.isSet = true; draft.addRow(); draft.addRow()
        let retained = draft.items[1].id
        #expect(draft.items[0].isSet)
        #expect(throws: (any Error).self) { try draft.wireValue() }
        draft.items.removeFirst()
        #expect(draft.items[0].id == retained)
        draft.items[0].members[0].draft.choose(.string("row"))
        draft.items[0].members[1].draft.choose(.number(3))
        #expect(try draft.wireValue().items?.count == 1)
        draft.addRow()
        #expect(draft.items[0].id == retained)
        #expect(draft.items[1].id != retained)
        #expect(!draft.items[1].members[0].draft.isSet)
    }

    @Test(arguments: ["schemaDepth", "schemaNodes", "recordMembers", "arrayRows", "valueNodes", "valueBytes"])
    func supportedBudgetsDoNotTruncateData(_ boundary: String) throws {
        switch boundary {
        case "schemaDepth":
            var schema = scalarSchema(["number"])
            for _ in 0..<10 { schema = ["kind": "array", "type": "Nested[]", "items": [schema]] }
            let value = try decode(schema, as: Snapshot.Schema.self)
            #expect(throws: (any Error).self) { try value.validate() }
        case "schemaNodes":
            let inner: [String: Any] = ["kind": "record", "type": "Inner", "fields": (0..<4).map {
                ["name": "p\($0)", "required": false, "documentation": "", "schema": scalarSchema()] as [String: Any]
            }]
            let schema: [String: Any] = ["kind": "record", "type": "Large", "fields": (0..<64).map {
                ["name": "p\($0)", "required": false, "documentation": "", "schema": inner] as [String: Any]
            }]
            let value = try decode(schema, as: Snapshot.Schema.self)
            #expect(throws: (any Error).self) { try value.validate() }
        case "recordMembers":
            let schema: [String: Any] = ["kind": "record", "type": "Wide", "fields": (0..<65).map {
                ["name": "p\($0)", "required": false, "documentation": "", "schema": scalarSchema()] as [String: Any]
            }]
            let value = try decode(schema, as: Snapshot.Schema.self)
            #expect(throws: (any Error).self) { try value.validate() }
        case "arrayRows":
            let schema = try decode(dataSchema(), as: Snapshot.Schema.self)
            let value = Value(kind: "array", items: Array(repeating: point(), count: 129))
            #expect(throws: (any Error).self) { try value.validatedRuntimeValue(schema: schema) }
            var draft = MiniAppsStructuredValueDraft(schema: schema, value: .init(kind: "array", items: Array(repeating: point(), count: 128)))
            draft.addRow()
            #expect(draft.items.count == 128)
        case "valueNodes":
            let schema = try decode(["kind": "array", "type": "number[][]", "items": [
                ["kind": "array", "type": "number[]", "items": [scalarSchema(["number"])]]
            ]], as: Snapshot.Schema.self)
            let row = Value(kind: "array", items: Array(repeating: scalar(.number(1)), count: 8))
            #expect(throws: (any Error).self) {
                try Value(kind: "array", items: Array(repeating: row, count: 128)).validatedRuntimeValue(schema: schema)
            }
        default:
            let schema = try decode(dataSchema(), as: Snapshot.Schema.self)
            #expect(throws: (any Error).self) {
                try data(.string(String(repeating: "א", count: 262144))).validatedRuntimeValue(schema: schema)
            }
        }
    }

    @Test(arguments: ["bytes", "file", "version", "engine", "span", "surrogate", "duplicateID", "limits"])
    func staleSourceAndForgedSnapshotRangesAreRejected(_ change: String) throws {
        var f = try fixture()
        var file = "App.tsx", revision = 17, engine = "expo"
        switch change {
        case "bytes": f.source = f.source.replacingOccurrences(of: "é", with: "e\u{301}")
        case "file": file = "app.tsx"
        case "version": revision = 18
        case "engine": engine = "nativescript"
        case "span", "surrogate":
            var property = try #require(f.metadata["properties"] as? [[String: Any]]).first!
            property["start"] = change == "span" ? f.source.utf16.count : (f.source as NSString).range(of: "😀").location + 1
            f.metadata["properties"] = [property]
        case "duplicateID":
            let property = try #require(f.metadata["properties"] as? [[String: Any]]).first!
            f.metadata["properties"] = [property, property]
        default:
            var limits = try #require(f.metadata["limits"] as? [String: Any]); limits["arrayRows"] = 129
            f.metadata["limits"] = limits
        }
        let value = try snapshot(f)
        #expect(throws: (any Error).self) {
            try value.validatedProperties(source: f.source, file: file, version: revision, engine: engine)
        }
    }

    @Test func originalRuntimeTransportRoundTripsTheOrderedRequest() throws {
        let f = try fixture(), model = try snapshot(f), value = data(.string("next 😀"), y: 2)
        let request = try model.editRequest(propertyID: propertyID, value: value, source: f.source,
                                            file: "App.tsx", version: 17, engine: "expo")
        let runtime = try JSONDecoder().decode(RuntimeJSONValue.self, from: JSONEncoder().encode(request))
        let wire = try JSONSerialization.jsonObject(with: JSONEncoder().encode(runtime)) as! [String: Any]
        #expect(wire["propertyID"] as? String == propertyID)
        let decoded = try decode(try #require(wire["value"] as? [String: Any]), as: Value.self)
        #expect(decoded.same(as: value))
        #expect(try decoded.validatedRuntimeValue(schema: model.properties[0].schema) == .array([.object(["x": .string("next 😀"), "y": .number(2)])]))
    }

    @Test func unchangedAndUnknownPropertyRequestsAreRejected() throws {
        let f = try fixture(), model = try snapshot(f)
        #expect(throws: Snapshot.Failure.unchanged) {
            try model.editRequest(propertyID: propertyID, value: data(), source: f.source,
                                  file: "App.tsx", version: 17, engine: "expo")
        }
        #expect(throws: Snapshot.Failure.unknownProperty) {
            try model.editRequest(propertyID: String(repeating: "f", count: 64), value: data(.number(2)), source: f.source,
                                  file: "App.tsx", version: 17, engine: "expo")
        }
    }

    @Test func aSingleExactProposalProducesTheOriginalUTF16Caret() throws {
        for insertion in [false, true] {
            let f = try fixture(insert: insertion), value = data(.string("next 😀"), y: 2), model = try snapshot(f)
            let wire = try response(f, value: value), proposal = try #require(wire["visualStructuredValuesEdit"] as? [String: Any])
            let result = try model.validatedProposal(decode(wire, as: Snapshot.Response.self), propertyID: propertyID, value: value,
                                                    source: f.source, file: "App.tsx", version: 17, engine: "expo")
            #expect(result.source == proposal["source"] as? String)
            #expect(result.caret == model.properties[0].start + (proposal["replacement"] as! String).utf16.count)
            #expect(result.source.hasSuffix(";\r\nconst outside = 42;"))
        }
    }

    @Test(arguments: ["echo", "start", "length", "expected", "replacement", "outside", "hash", "status", "id", "metadata"])
    func malformedOrStaleProposalsCannotReachTheSaveTransaction(_ change: String) throws {
        let f = try fixture(), value = data(.string("next 😀"), y: 2), model = try snapshot(f)
        var wire = try response(f, value: value), proposal = try #require(wire["visualStructuredValuesEdit"] as? [String: Any])
        switch change {
        case "echo": proposal["value"] = try object(data(.string("different"), y: 2))
        case "start": proposal["start"] = model.properties[0].start + 1
        case "length": proposal["length"] = model.properties[0].length - 1
        case "expected": proposal["expectedText"] = model.properties[0].expectedText.replacingOccurrences(of: "é", with: "e\u{301}")
        case "replacement": proposal["replacement"] = ""
        case "outside":
            let changed = (proposal["source"] as! String) + "\nexecute()"
            proposal["source"] = changed; proposal["sourceSHA256"] = digest(changed)
        case "hash": proposal["sourceSHA256"] = String(repeating: "0", count: 64)
        case "status": proposal["status"] = "rejected"; proposal["message"] = "Original compiler rejected"
        case "id": proposal["propertyID"] = String(repeating: "e", count: 64)
        default:
            var metadata = f.metadata, context = try #require(metadata["context"] as? [String: Any])
            context["compilerVersion"] = "different"; metadata["context"] = context
            wire["visualStructuredValues"] = metadata
        }
        wire["visualStructuredValuesEdit"] = proposal
        let reply = try decode(wire, as: Snapshot.Response.self)
        #expect(throws: (any Error).self) {
            try model.validatedProposal(reply, propertyID: propertyID, value: value,
                                        source: f.source, file: "App.tsx", version: 17, engine: "expo")
        }
    }

    @Test func openingADraftPreservesMemberOrderAndExactUnicodeWithoutBecomingChanged() throws {
        let schema = try decode(pointSchema(), as: Snapshot.Schema.self)
        let original = Value(kind: "record", members: [
            .init(name: "y", value: scalar(.number(2))),
            .init(name: "x", value: scalar(.string("e\u{301} 😀")))
        ])
        let draft = MiniAppsStructuredValueDraft(schema: schema, value: original)
        #expect(draft.members.map(\.name) == ["y", "x", "color"])
        #expect(try draft.wireValue().same(as: original))
        #expect(!scalar(.string("é")).same(as: scalar(.string("e\u{301}"))))
    }

    @Test func optionalUnsupportedMembersRemainOmittedAndCannotBeSynthesized() throws {
        var schema = pointSchema()
        var fields = try #require(schema["fields"] as? [[String: Any]])
        fields.append(["name": "opaque", "required": false, "documentation": "",
                       "schema": ["kind": "unsupported", "type": "Opaque", "reason": "Source editing required"]])
        schema["fields"] = fields
        var draft = MiniAppsStructuredValueDraft(schema: try decode(schema, as: Snapshot.Schema.self), value: point())
        #expect(try draft.wireValue().members?.count == 2)
        draft.members[3].draft.isSet = true
        #expect(throws: (any Error).self) { try draft.wireValue() }
    }

    @Test(arguments: ["extra", "unknown", "memberExtra", "scalarObject", "schemaChoiceObject"])
    func envelopeDecodingRejectsUnknownShapesBeforeDictionaryUse(_ change: String) throws {
        if change == "schemaChoiceObject" {
            var value = scalarSchema()
            value["choices"] = [["unexpected": 1]]
            #expect(throws: (any Error).self) { try decode(value, as: Snapshot.Schema.self) }
            return
        }
        var value = try object(point())
        switch change {
        case "extra": value["replacement"] = "escape()"
        case "unknown": value["kind"] = "execute"
        case "memberExtra":
            var members = try #require(value["members"] as? [[String: Any]])
            members[0]["extra"] = true; value["members"] = members
        default: value = ["kind": "scalar", "scalar": ["unexpected": 1]]
        }
        #expect(throws: (any Error).self) { try decode(value, as: Value.self) }
    }

    @Test(arguments: ["recordDuplicate", "recordCanonical", "requiredUnsupported", "scalarKinds", "enumChoice"])
    func malformedOriginalSchemaMetadataFailsClosed(_ change: String) throws {
        var value = pointSchema()
        var fields = try #require(value["fields"] as? [[String: Any]])
        switch change {
        case "recordDuplicate": fields.append(fields[0]); value["fields"] = fields
        case "recordCanonical":
            var first = fields[0], second = fields[1]
            first["name"] = "é"; second["name"] = "e\u{301}"
            value["fields"] = [first, second]
        case "requiredUnsupported":
            fields[0]["schema"] = ["kind": "unsupported", "type": "Unknown", "reason": "Unavailable"]
            value["fields"] = fields
        case "scalarKinds": value = scalarSchema(["string", "function"])
        default: value = scalarSchema(["string"], choices: [3], broad: [])
        }
        let schema = try decode(value, as: Snapshot.Schema.self)
        #expect(throws: (any Error).self) { try schema.validate() }
    }
}
