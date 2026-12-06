import Foundation
import CryptoKit
import Testing
@testable import HanlinMiniApps

@Suite("Studio original NativeScript typed values")
struct MiniAppsVisualNativeValuesTests {
    typealias Snapshot = MiniAppsVisualNativeValues
    typealias Value = MiniAppsVisualStructuredValues.Value
    private let propertyID = String(repeating: "a", count: 64)
    private let dipID = String(repeating: "1", count: 64)
    private let pxID = String(repeating: "2", count: 64)
    private let percentID = String(repeating: "3", count: 64)

    private func digest(_ text: String) -> String {
        SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }
    private func scalar(_ value: RuntimeJSONValue) -> Value { .init(kind: "scalar", scalar: value) }
    private func length(_ unit: String = "dip", _ amount: Double = 1) -> Value {
        .init(kind: "record", members: [.init(name: "unit", value: scalar(.string(unit))),
                                       .init(name: "value", value: scalar(.number(amount)))])
    }
    private func object<T: Encodable>(_ value: T) throws -> [String: Any] {
        try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(value)) as? [String: Any])
    }
    private func decode<T: Decodable>(_ value: [String: Any], as type: T.Type) throws -> T {
        try JSONDecoder().decode(type, from: JSONSerialization.data(withJSONObject: value, options: [.sortedKeys]))
    }
    private func scalarSchema(_ kind: String, choices: [Any] = [], broad: Bool = true) -> [String: Any] {
        ["kind": "scalar", "type": kind, "kinds": [kind], "broadKinds": broad ? [kind] : [],
         "choices": choices, "unsupportedBranches": []]
    }
    private func schema(_ unit: String, type: String) -> [String: Any] {
        ["kind": "record", "type": type, "fields": [
            ["name": "unit", "required": true, "documentation": "", "schema": scalarSchema("string", choices: [unit], broad: false)],
            ["name": "value", "required": true, "documentation": "", "schema": scalarSchema("number")],
            ["name": "note", "required": false, "documentation": "", "schema": scalarSchema("string")]
        ]]
    }
    private var origin: [String: Any] {
        ["packageName": "@original/native", "packageVersion": "1.0.0-fixture",
         "declarationFile": "tooling/node_modules/@original/native/index.d.ts", "sha256": String(repeating: "b", count: 64)]
    }
    private func alternative(_ id: String, unit: String, type: String) -> [String: Any] {
        ["id": id, "type": type, "documentation": unit == "%" ? "0.5 means 50 percent." : "",
         "provenance": origin, "schema": schema(unit, type: type)]
    }

    // Complete production DTO protocol fixtures, not parser/runtime stand-ins.
    // Original checker and real Workspace persistence are separate gates.
    private func fixture(scalarOpening: Bool = false) throws -> (source: String, metadata: [String: Any]) {
        let prefix = "// שלום 😀 e\u{301}\r\n"
        let receiver = "layout.width = "
        let expression = scalarOpening ? "0.5" : "{unit:\"dip\",value:1}"
        let assignment = receiver + expression
        let source = prefix + assignment + ";\r\nconst tail = \"é\";"
        let context: [String: Any] = [
            "schemaVersion": 1, "status": "supported", "file": "index.ts", "version": 23, "engine": "nativescript",
            "sourceSHA256": digest(source), "compilerVersion": "original-fixture",
            "manifestSHA256": String(repeating: "c", count: 64), "appleTypesSHA256": String(repeating: "d", count: 64),
            "properties": [], "unsupportedProperties": [],
            "selection": ["kind": "nativescript-property", "name": "Layout", "start": prefix.utf16.count,
                          "length": assignment.utf16.count, "provenance": origin]
        ]
        let opening: [String: Any] = scalarOpening
            ? ["kind": "scalar", "schema": scalarSchema("number"), "value": try object(scalar(.number(0.5)))]
            : ["kind": "branch", "branchID": dipID, "value": try object(length())]
        let property: [String: Any] = [
            "id": propertyID, "name": "width", "type": "Length", "documentation": "",
            "start": prefix.utf16.count + receiver.utf16.count, "length": expression.utf16.count,
            "expectedText": expression, "provenance": origin, "opening": opening,
            "branches": [alternative(dipID, unit: "dip", type: "Dip"), alternative(pxID, unit: "px", type: "Px"),
                         alternative(percentID, unit: "%", type: "Percent")]
        ]
        return (source, ["schemaVersion": 1, "status": "supported", "context": context,
                         "limits": try object(Snapshot.Limits.supported), "property": property,
                         "unsupportedTypes": [["type": "${number}%", "reason": "Use the source editor."]]])
    }
    private func snapshot(_ fixture: (source: String, metadata: [String: Any])) throws -> Snapshot {
        try decode(fixture.metadata, as: Snapshot.self)
    }
    private func property(_ fixture: (source: String, metadata: [String: Any])) throws -> Snapshot.Property {
        let value = try snapshot(fixture).validatedProperty(source: fixture.source, file: "index.ts", version: 23, engine: "nativescript")
        return try #require(value)
    }
    private func response(_ fixture: (source: String, metadata: [String: Any]), value: Value? = nil) throws -> [String: Any] {
        let target = try property(fixture), value = value ?? length("px", 2)
        let replacement = "{ unit: \"px\", value: 2 }"
        let changed = (fixture.source as NSString).replacingCharacters(in: .init(location: target.start, length: target.length),
                                                                      with: replacement)
        return ["visualNativeValues": fixture.metadata, "visualNativeValuesEdit": [
            "schemaVersion": 1, "status": "proposed", "propertyID": propertyID, "branchID": pxID, "value": try object(value),
            "start": target.start, "length": target.length, "expectedText": target.expectedText,
            "replacement": replacement, "source": changed, "sourceSHA256": digest(changed)
        ]]
    }
    private func accept(_ response: [String: Any], fixture: (source: String, metadata: [String: Any])) throws -> (source: String, caret: Int) {
        try snapshot(fixture).validatedProposal(decode(response, as: Snapshot.Response.self),
            propertyID: propertyID, branchID: pxID, value: length("px", 2),
            source: fixture.source, file: "index.ts", version: 23, engine: "nativescript")
    }

    @Test(arguments: [false, true])
    func authenticAssignmentAndScalarOpeningKeepExactUTF16RHS(_ scalarOpening: Bool) throws {
        let f = try fixture(scalarOpening: scalarOpening), property = try property(f)
        #expect(property.branches.count == 3)
        #expect((f.source as NSString).substring(with: .init(location: property.start, length: property.length))
            .utf8.elementsEqual(property.expectedText.utf8))
        #expect(property.opening.kind == (scalarOpening ? "scalar" : "branch"))
        #expect(property.branches.last?.documentation == "0.5 means 50 percent.")
        let accepted = try accept(response(f), fixture: f)
        #expect(accepted.source.contains("const tail = \"é\";"))
        #expect(accepted.caret == property.start + "{ unit: \"px\", value: 2 }".utf16.count)
    }

    @Test(arguments: ["engine", "file", "version", "source", "compiler", "manifest", "selection", "origin", "range"])
    func wrongOriginalContextIsRejected(_ mutation: String) throws {
        var f = try fixture()
        var context = try #require(f.metadata["context"] as? [String: Any])
        switch mutation {
        case "engine": context["engine"] = "expo"
        case "file": context["file"] = "other.ts"
        case "version": context["version"] = 24
        case "source": context["sourceSHA256"] = digest(f.source.precomposedStringWithCanonicalMapping)
        case "compiler": context["compilerVersion"] = ""
        case "manifest": context["manifestSHA256"] = "invalid"
        default:
            var selection = try #require(context["selection"] as? [String: Any])
            if mutation == "selection" { selection["kind"] = "expo-jsx" }
            else if mutation == "origin" { selection["provenance"] = ["packageName": ""] }
            else { selection["length"] = Int.max }
            context["selection"] = selection
        }
        f.metadata["context"] = context
        #expect(throws: (any Error).self) { _ = try property(f) }
    }

    @Test(arguments: ["id", "name", "type", "provenance", "span", "expected", "empty", "outside"])
    func tamperedAssignmentMetadataCannotReachApply(_ mutation: String) throws {
        var f = try fixture()
        var property = try #require(f.metadata["property"] as? [String: Any])
        switch mutation {
        case "id": property["id"] = "not-a-digest"
        case "name": property["name"] = ""
        case "type": property["type"] = ""
        case "provenance": property["provenance"] = ["packageName": ""]
        case "span": property["start"] = 1
        case "expected": property["expectedText"] = "different"
        case "empty": property["length"] = 0
        default: property["length"] = Int.max
        }
        f.metadata["property"] = property
        #expect(throws: (any Error).self) { _ = try self.property(f) }
    }

    @Test(arguments: ["duplicate", "scalar", "schema", "origin", "type", "unknownOpening", "ambiguous"])
    func alternativesRetainDistinctOriginalSchemaAndOpeningAuthority(_ mutation: String) throws {
        var f = try fixture()
        var property = try #require(f.metadata["property"] as? [String: Any])
        var branches = try #require(property["branches"] as? [[String: Any]])
        switch mutation {
        case "duplicate": branches[1]["id"] = dipID
        case "scalar": branches[1]["schema"] = scalarSchema("number"); branches[1]["type"] = "number"
        case "schema":
            var schema = try #require(branches[1]["schema"] as? [String: Any]); schema["fields"] = []; branches[1]["schema"] = schema
        case "origin": branches[1]["provenance"] = ["packageName": ""]
        case "type": branches[1]["type"] = "unrelated"
        case "unknownOpening":
            var opening = try #require(property["opening"] as? [String: Any]); opening["branchID"] = String(repeating: "0", count: 64); property["opening"] = opening
        default: branches[1] = alternative(pxID, unit: "dip", type: "OverlappingDip")
        }
        property["branches"] = branches; f.metadata["property"] = property
        #expect(throws: (any Error).self) { _ = try self.property(f) }
    }

    @Test func oneAggregateSchemaBudgetAllowsNineButRejectsCombinedExhaustion() throws {
        for count in [9, 86] {
            var f = try fixture()
            var property = try #require(f.metadata["property"] as? [String: Any])
            property["branches"] = (0..<count).map { index in
                alternative(index == 0 ? dipID : digest("branch-\(index)"), unit: index == 0 ? "dip" : "u\(index)", type: "Variant\(index)")
            }
            f.metadata["property"] = property
            if count == 9 { #expect(try self.property(f).branches.count == 9) }
            else { #expect(throws: (any Error).self) { _ = try self.property(f) } }
        }
    }

    @Test func supportedReadOnlySnapshotPreservesItsReasonWithoutAnEditableProperty() throws {
        var f = try fixture()
        f.metadata.removeValue(forKey: "property")
        f.metadata["reasonCode"] = "READ_ONLY_EXPRESSION"
        f.metadata["reason"] = "Original binding remains intact."
        let snapshot = try snapshot(f)
        #expect(try snapshot.validatedProperty(source: f.source, file: "index.ts", version: 23, engine: "nativescript") == nil)
        #expect(throws: (any Error).self) {
            _ = try snapshot.editRequest(propertyID: propertyID, branchID: pxID, value: length("px", 2),
                source: f.source, file: "index.ts", version: 23, engine: "nativescript")
        }
    }

    @Test(arguments: ["exact", "canonical", "unsafe", "unknown", "missing"])
    func orderedKeysAreValidatedBeforeOriginalRuntimeDictionaryConversion(_ mutation: String) throws {
        let f = try fixture(), snapshot = try snapshot(f)
        var members = try #require(length("px", 2).members)
        switch mutation {
        case "exact": members.append(members[0])
        case "canonical": members += [.init(name: "é", value: scalar(.number(1))), .init(name: "e\u{301}", value: scalar(.number(2)))]
        case "unsafe": members.append(.init(name: "__proto__", value: scalar(.number(1))))
        case "unknown": members.append(.init(name: "unlisted", value: scalar(.number(1))))
        default: members.removeLast()
        }
        #expect(throws: (any Error).self) {
            _ = try snapshot.editRequest(propertyID: propertyID, branchID: pxID, value: .init(kind: "record", members: members),
                source: f.source, file: "index.ts", version: 23, engine: "nativescript")
        }
    }

    @Test(arguments: ["null", "negativeZero", "unsafe", "infinite", "wrongKind", "wrongUnit"])
    func originalValuePolicyRejectsUnrepresentableOrWrongAlternativeValues(_ mutation: String) throws {
        let f = try fixture(), snapshot = try snapshot(f)
        let scalarValue: RuntimeJSONValue
        switch mutation {
        case "null": scalarValue = .null
        case "negativeZero": scalarValue = .number(-0.0)
        case "unsafe": scalarValue = .number(9_007_199_254_740_992)
        case "infinite": scalarValue = .number(.infinity)
        case "wrongKind": scalarValue = .string("2")
        default: scalarValue = .number(2)
        }
        let value = Value(kind: "record", members: [
            .init(name: "unit", value: scalar(.string(mutation == "wrongUnit" ? "%" : "px"))),
            .init(name: "value", value: scalar(scalarValue))
        ])
        #expect(throws: (any Error).self) {
            _ = try snapshot.editRequest(propertyID: propertyID, branchID: pxID, value: value,
                source: f.source, file: "index.ts", version: 23, engine: "nativescript")
        }
    }

    @Test(arguments: ["property", "branch", "version", "source"])
    func anEditNeedsTheExactOpeningAndDeclaredAlternative(_ mutation: String) throws {
        let f = try fixture(), snapshot = try snapshot(f)
        #expect(throws: (any Error).self) {
            _ = try snapshot.editRequest(propertyID: mutation == "property" ? String(repeating: "0", count: 64) : propertyID,
                branchID: mutation == "branch" ? String(repeating: "0", count: 64) : pxID, value: length("px", 2),
                source: mutation == "source" ? f.source + " " : f.source, file: "index.ts",
                version: mutation == "version" ? 24 : 23, engine: "nativescript")
        }
    }

    @Test(arguments: ["property", "branch", "start", "length", "expected", "digest", "outside", "value", "replacement", "source", "context", "sdk"])
    func proposalsCannotEscapeTheExactOriginalRHSOrEchoAnotherValue(_ mutation: String) throws {
        let f = try fixture()
        var response = try response(f)
        var proposal = try #require(response["visualNativeValuesEdit"] as? [String: Any])
        switch mutation {
        case "property": proposal["propertyID"] = String(repeating: "0", count: 64)
        case "branch": proposal["branchID"] = dipID
        case "start": proposal["start"] = 0
        case "length": proposal["length"] = 0
        case "expected": proposal["expectedText"] = "other"
        case "digest": proposal["sourceSHA256"] = String(repeating: "0", count: 64)
        case "outside":
            let changed = try #require(proposal["source"] as? String) + "changedOutside()"
            proposal["source"] = changed; proposal["sourceSHA256"] = digest(changed)
        case "value": proposal["value"] = try object(length("px", 3))
        case "replacement": proposal["replacement"] = ""
        case "source": proposal["source"] = f.source
        default:
            var snapshot = try #require(response["visualNativeValues"] as? [String: Any])
            var context = try #require(snapshot["context"] as? [String: Any])
            context[mutation == "sdk" ? "manifestSHA256" : "compilerVersion"] = mutation == "sdk" ? String(repeating: "0", count: 64) : "other-compiler"
            snapshot["context"] = context; response["visualNativeValues"] = snapshot
        }
        response["visualNativeValuesEdit"] = proposal
        #expect(throws: (any Error).self) { _ = try accept(response, fixture: f) }
    }

    @Test func originalCompilerRejectionRemainsARejection() throws {
        let f = try fixture()
        var response = try response(f)
        response["visualNativeValuesEdit"] = ["schemaVersion": 1, "status": "rejected", "message": "Original diagnostic."]
        #expect(throws: Snapshot.Failure.rejected("Original diagnostic.")) { _ = try accept(response, fixture: f) }
    }

    @Test func unchangedCurrentAlternativeCannotCreateASave() throws {
        let f = try fixture(), snapshot = try snapshot(f)
        #expect(throws: Snapshot.Failure.unchanged) {
            _ = try snapshot.editRequest(propertyID: propertyID, branchID: dipID, value: length(),
                source: f.source, file: "index.ts", version: 23, engine: "nativescript")
        }
    }

    @Test func openingBranchDraftRetainsTheOriginalOrderedValueAndRowIdentity() throws {
        let f = try fixture(), property = try property(f)
        var draft = MiniAppsNativeValueDraft(property: property)
        #expect(draft.branchID == dipID)
        #expect(try draft.wireValue().same(as: property.opening.value))
        let oldID = draft.fields?.id
        draft.fields?.members[1].draft.text = "incomplete-"
        try draft.choose(branchID: dipID)
        #expect(draft.fields?.id == oldID)
        #expect(draft.fields?.members[1].draft.text == "incomplete-")
        #expect(throws: (any Error).self) { _ = try draft.wireValue() }
    }

    @Test func choosingAnotherUnitResetsFieldsWithoutConversionOrNumericCarry() throws {
        let f = try fixture()
        var draft = MiniAppsNativeValueDraft(property: try property(f))
        let oldID = draft.fields?.id
        try draft.choose(branchID: percentID)
        #expect(draft.branchID == percentID)
        #expect(draft.fields?.id != oldID)
        #expect(draft.fields?.members.allSatisfy { !$0.draft.isSet } == true)
        #expect(draft.fields?.members.first(where: { $0.name == "value" })?.draft.text == "")
        #expect(throws: (any Error).self) { _ = try draft.wireValue() }
        try draft.choose(branchID: dipID)
        #expect(draft.fields?.members.first(where: { $0.name == "value" })?.draft.text == "")
    }

    @Test func scalarOpeningRequiresExplicitAlternativeAndNewRequiredFields() throws {
        let f = try fixture(scalarOpening: true)
        var draft = MiniAppsNativeValueDraft(property: try property(f))
        #expect(draft.branchID == nil)
        #expect(draft.fields == nil)
        #expect(throws: (any Error).self) { _ = try draft.wireValue() }
        try draft.choose(branchID: percentID)
        #expect(draft.fields?.isSet == true)
        #expect(draft.fields?.members.first(where: { $0.name == "value" })?.draft.text == "")
        #expect(throws: (any Error).self) { _ = try draft.wireValue() }
    }

    @Test func unknownAlternativeDoesNotDiscardTheCurrentDraft() throws {
        let f = try fixture()
        var draft = MiniAppsNativeValueDraft(property: try property(f))
        let identity = draft.fields?.id
        #expect(throws: Snapshot.Failure.unknownAlternative) { try draft.choose(branchID: "unknown") }
        #expect(draft.fields?.id == identity)
        #expect(draft.branchID == dipID)
        #expect(try draft.wireValue().same(as: length()))
    }

    @Test(arguments: ["schema", "payload"])
    func exactUnicodeFormsArePreservedAcrossTheOriginalValueTransport(_ mutation: String) throws {
        let f = try fixture(), snapshot = try snapshot(f)
        let note = "é e\u{301} שלום 😀"
        let value = Value(kind: "record", members: try #require(length("px", 2).members)
            + [.init(name: "note", value: scalar(.string(note)))])
        let request = try snapshot.editRequest(propertyID: propertyID, branchID: pxID, value: value,
            source: f.source, file: "index.ts", version: 23, engine: "nativescript")
        let encoded = try JSONEncoder().encode(request)
        let runtime = try JSONDecoder().decode(RuntimeJSONValue.self, from: encoded)
        let roundtrip = try JSONDecoder().decode(Value.self,
            from: JSONSerialization.data(withJSONObject: try #require(object(request)["value"])))
        #expect(roundtrip.same(as: value))
        #expect(encoded.count > 0)
        if mutation == "payload" {
            guard case .object(let body) = runtime else {
                Issue.record("The original transport must decode the edit object.")
                return
            }
            #expect(body["value"] != nil)
        } else {
            let typed = try value.validatedRuntimeValue(schema: property(f).branches[1].schema)
            guard case .object(let body) = typed else {
                Issue.record("The original value must remain a record.")
                return
            }
            guard case .string(let actual) = body["note"] else {
                Issue.record("The exact note must remain text.")
                return
            }
            #expect(actual.utf8.elementsEqual(note.utf8))
        }
    }

    @Test func aDeclaredArrayAlternativeUsesTheSameOriginalRowDraftAndValueValidation() throws {
        var f = try fixture()
        var property = try #require(f.metadata["property"] as? [String: Any])
        let items = [length("dip", 1), length("dip", 2)]
        let schema: [String: Any] = ["kind": "array", "type": "Dip[]", "items": [schema("dip", type: "Dip")]]
        property["branches"] = [["id": dipID, "type": "Dip[]", "documentation": "", "provenance": origin, "schema": schema]]
        property["opening"] = ["kind": "branch", "branchID": dipID, "value": try object(Value(kind: "array", items: items))]
        let oldLength = try #require(property["length"] as? Int)
        let start = try #require(property["start"] as? Int)
        let expression = "[{unit:\"dip\",value:1},{unit:\"dip\",value:2}]"
        f.source = (f.source as NSString).replacingCharacters(in: .init(location: start, length: oldLength), with: expression)
        property["length"] = expression.utf16.count
        property["expectedText"] = expression
        var context = try #require(f.metadata["context"] as? [String: Any])
        context["sourceSHA256"] = digest(f.source)
        var selection = try #require(context["selection"] as? [String: Any])
        selection["length"] = try #require(selection["length"] as? Int) + expression.utf16.count - oldLength
        context["selection"] = selection
        f.metadata["context"] = context
        f.metadata["property"] = property
        var draft = MiniAppsNativeValueDraft(property: try self.property(f))
        let firstID = draft.fields?.items.first?.id
        draft.fields?.addRow()
        #expect(draft.fields?.items.count == 3)
        #expect(draft.fields?.items.first?.id == firstID)
        #expect(throws: (any Error).self) { _ = try draft.wireValue() }
        draft.fields?.items.removeLast()
        #expect(try draft.wireValue().items?.count == 2)
    }
}
