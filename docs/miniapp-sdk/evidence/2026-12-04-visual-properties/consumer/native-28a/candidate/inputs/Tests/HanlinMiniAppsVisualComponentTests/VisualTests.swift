import Foundation
import Testing
@testable import HanlinMiniAppsVisualComponent

@MainActor
@Suite("MiniApps visual source boundary")
struct MiniAppsStudioVisualEditTests {
    // Controlled protocol inputs exercise the real consumer boundary. They are
    // not an installed SDK, TypeScript producer, preview or app acceptance.
    private struct Fixture {
        let source: String
        var document: [String: Any]
    }

    private func fixture(
        source: String = "// 😀 e\u{301}\nconst view = <Label title=\"before\" />;\n",
        literal: String = "\"before\"", value: Any = "before", kind: String = "string",
        choices: [Any]? = nil, start: Int? = nil, propertyName: String = "title"
    ) -> Fixture {
        let text = source as NSString
        let range = NSRange(location: start ?? text.range(of: literal).location, length: literal.utf16.count)
        let opening = text.range(of: "<Label")
        let closing = text.range(of: "/>")
        let provenance: [String: Any] = [
            "packageName": "fixture-sdk", "packageVersion": "0.0.0-fixture",
            "declarationFile": "fixtures/label.d.ts", "sha256": String(repeating: "a", count: 64)
        ]
        var property: [String: Any] = [
            "id": "property-1", "name": propertyName, "type": kind, "documentation": "",
            "literalKind": kind, "value": value, "start": range.location, "length": range.length,
            "expectedText": literal, "provenance": provenance
        ]
        if let choices { property["choices"] = choices }
        return Fixture(source: source, document: [
            "version": 7, "file": "App.tsx", "compilerVersion": "protocol-fixture",
            "completions": [], "display": "", "documentation": "", "signature": "",
            "diagnostics": [], "documentationURL": "https://www.typescriptlang.org/docs/",
            "manifestSHA256": String(repeating: "b", count: 64),
            "appleTypesSHA256": String(repeating: "c", count: 64),
            "visual": [
                "schemaVersion": 1, "engine": "expo",
                "sourceSHA256": MiniAppsEditorInspection.sourceDigest(source), "status": "supported",
                "selection": ["kind": "expo-jsx", "name": "Label", "start": opening.location,
                              "length": NSMaxRange(closing) - opening.location, "provenance": provenance],
                "properties": [property], "unsupportedProperties": []
            ]
        ])
    }

    private func decode(_ value: [String: Any]) throws -> MiniAppsEditorInspection {
        try JSONDecoder().decode(MiniAppsEditorInspection.self, from: JSONSerialization.data(withJSONObject: value))
    }

    private func response(_ fixture: Fixture, replacement: String) -> [String: Any] {
        let visual = fixture.document["visual"] as! [String: Any]
        let property = (visual["properties"] as! [[String: Any]])[0]
        let start = property["start"] as! Int
        let length = property["length"] as! Int
        let source = (fixture.source as NSString).replacingCharacters(
            in: NSRange(location: start, length: length), with: replacement)
        var result = fixture.document
        result["visualEdit"] = [
            "schemaVersion": 1, "status": "proposed", "source": source,
            "sourceSHA256": MiniAppsEditorInspection.sourceDigest(source),
            "start": start, "length": length, "expectedText": property["expectedText"]!,
            "replacement": replacement
        ]
        return result
    }

    @Test func oldInspectionWithoutVisualFieldsRetainsOriginalCompletionContract() throws {
        var old = fixture().document
        old.removeValue(forKey: "visual")
        old.removeValue(forKey: "manifestSHA256")
        old.removeValue(forKey: "appleTypesSHA256")
        let value = try decode(old)
        #expect(value.version == 7)
        #expect(value.file == "App.tsx")
        #expect(value.visual == nil)
        #expect(value.visualEdit == nil)
        #expect(value.manifestSHA256 == nil)
        #expect(value.completions.isEmpty)
    }

    @Test func exactUTF16LiteralProposalPreservesUnicodeAndAllOtherSource() throws {
        let input = fixture()
        let inspection = try decode(input.document)
        let property = try #require(inspection.visual?.properties.first)
        let replacement = "\"שלום 😀\""
        let proposal = try decode(response(input, replacement: replacement))
        let accepted = try inspection.validatedVisualProposal(proposal, property: property,
                                                              source: input.source, engine: "expo")
        let expected = "// 😀 e\u{301}\nconst view = <Label title=\"שלום 😀\" />;\n"
        #expect(accepted.source.utf8.elementsEqual(expected.utf8))
        #expect(accepted.caret == property.start + replacement.utf16.count)
        let request = try inspection.visualEditRequest(property: property, value: .string("שלום 😀"),
                                                       source: input.source, engine: "expo")
        guard case .object(let arguments) = request else { Issue.record("Expected the original editor request object"); return }
        #expect(arguments["schemaVersion"] == .number(1))
        #expect(arguments["propertyID"] == .string(property.id))
        #expect(arguments["value"] == .string("שלום 😀"))
        #expect(arguments["sourceSHA256"] == .string(MiniAppsEditorInspection.sourceDigest(input.source)))
    }

    @Test func implicitBooleanInsertionStillBindsTheExactOriginalSourceAndUTF16Position() throws {
        let source = "// 😀\nconst view = <Label enabled />;"
        let name = (source as NSString).range(of: "enabled")
        let input = fixture(source: source, literal: "", value: true, kind: "boolean",
                            start: NSMaxRange(name), propertyName: "enabled")
        let inspection = try decode(input.document)
        let property = try #require(inspection.visual?.properties.first)
        #expect(property.length == 0)
        #expect(property.expectedText.isEmpty)
        let proposal = try decode(response(input, replacement: "={false}"))
        let accepted = try inspection.validatedVisualProposal(proposal, property: property,
                                                              source: source, engine: "expo")
        #expect(accepted.source == "// 😀\nconst view = <Label enabled={false} />;")
        _ = try inspection.visualEditRequest(property: property, value: .boolean(false),
                                              source: source, engine: "expo")
    }

    @Test func enumChoicesAndPrimitiveKindsRejectInvalidValuesBeforeDispatch() throws {
        let input = fixture(source: "const view = <Label title=\"left\" />;", literal: "\"left\"",
                            value: "left", choices: ["left", "right"])
        let inspection = try decode(input.document)
        let property = try #require(inspection.visual?.properties.first)
        let invalidValues: [RuntimeJSONValue] = [.string("center"), .number(1), .boolean(true), .null, .object([:]), .array([])]
        for value in invalidValues {
            #expect(throws: MiniAppsEditorInspection.VisualEditFailure.invalidValue) {
                try inspection.visualEditRequest(property: property, value: value, source: input.source, engine: "expo")
            }
        }
        _ = try inspection.visualEditRequest(property: property, value: .string("right"),
                                              source: input.source, engine: "expo")
        let numericInput = fixture(source: "const view = <Label size={1} />;", literal: "1",
                                   value: 1, kind: "number", propertyName: "size")
        let numeric = try decode(numericInput.document)
        let number = try #require(numeric.visual?.properties.first)
        for value in [Double.infinity, -Double.infinity, Double.nan] {
            #expect(!number.accepts(.number(value)))
        }
    }

    @Test(arguments: ["version", "file", "compiler", "manifest", "apple", "source", "declaration"])
    func mismatchedReplyIdentityCannotApplyToTheCapturedDocument(change: String) throws {
        let input = fixture()
        let inspection = try decode(input.document)
        let property = try #require(inspection.visual?.properties.first)
        var changed = response(input, replacement: "\"after\"")
        switch change {
        case "version": changed["version"] = 8
        case "file": changed["file"] = "Other.tsx"
        case "compiler": changed["compilerVersion"] = "another-compiler"
        case "manifest": changed["manifestSHA256"] = String(repeating: "d", count: 64)
        case "apple": changed["appleTypesSHA256"] = String(repeating: "d", count: 64)
        case "source":
            var visual = changed["visual"] as! [String: Any]
            visual["sourceSHA256"] = String(repeating: "d", count: 64)
            changed["visual"] = visual
        default:
            var visual = changed["visual"] as! [String: Any]
            var properties = visual["properties"] as! [[String: Any]]
            var provenance = properties[0]["provenance"] as! [String: Any]
            provenance["sha256"] = String(repeating: "d", count: 64)
            properties[0]["provenance"] = provenance
            visual["properties"] = properties
            changed["visual"] = visual
        }
        let reply = try decode(changed)
        #expect(throws: MiniAppsEditorInspection.VisualEditFailure.staleSource) {
            try inspection.validatedVisualProposal(reply, property: property, source: input.source, engine: "expo")
        }
    }

    @Test func canonicallyEquivalentButByteDifferentCurrentSourceIsStale() throws {
        let input = fixture()
        let changed = input.source.replacingOccurrences(of: "e\u{301}", with: "é")
        #expect(input.source == changed, "This is the Swift canonical-equivalence edge case.")
        #expect(!input.source.utf8.elementsEqual(changed.utf8))
        #expect(input.source.utf16.count != changed.utf16.count)
        let inspection = try decode(input.document)
        let property = try #require(inspection.visual?.properties.first)
        let reply = try decode(response(input, replacement: "\"after\""))
        #expect(throws: MiniAppsEditorInspection.VisualEditFailure.staleSource) {
            try inspection.validatedVisualProposal(reply, property: property, source: changed, engine: "expo")
        }
    }

    @Test(arguments: ["outside-span", "canonical-equivalent-outside-span", "hash", "range", "expected-text", "missing-source"])
    func aProposedBufferCannotChangeAnythingOutsideTheAuthorizedLiteral(change: String) throws {
        let input = fixture()
        let inspection = try decode(input.document)
        let property = try #require(inspection.visual?.properties.first)
        var changed = response(input, replacement: "\"after\"")
        var edit = changed["visualEdit"] as! [String: Any]
        switch change {
        case "outside-span":
            let other = (edit["source"] as! String) + "\nrunAnotherAction();"
            edit["source"] = other
            edit["sourceSHA256"] = MiniAppsEditorInspection.sourceDigest(other)
        case "canonical-equivalent-outside-span":
            let original = edit["source"] as! String
            let other = original.replacingOccurrences(of: "e\u{301}", with: "é")
            #expect(original == other)
            #expect(!original.utf8.elementsEqual(other.utf8))
            edit["source"] = other
            edit["sourceSHA256"] = MiniAppsEditorInspection.sourceDigest(other)
        case "hash": edit["sourceSHA256"] = String(repeating: "0", count: 64)
        case "range": edit["start"] = property.start + 1
        case "expected-text": edit["expectedText"] = "other"
        default: edit.removeValue(forKey: "source")
        }
        changed["visualEdit"] = edit
        let reply = try decode(changed)
        #expect(throws: MiniAppsEditorInspection.VisualEditFailure.invalidProposal) {
            try inspection.validatedVisualProposal(reply, property: property, source: input.source, engine: "expo")
        }
    }

    @Test(arguments: ["unknown-schema", "missing-sdk", "overflow", "negative", "surrogate", "duplicate-property", "declaration-path"])
    func unsupportedMetadataAndInvalidUTF16RangesExposeNoEditableProperties(change: String) throws {
        var input = fixture()
        var visual = input.document["visual"] as! [String: Any]
        var properties = visual["properties"] as! [[String: Any]]
        switch change {
        case "unknown-schema": visual["schemaVersion"] = 2
        case "missing-sdk": input.document.removeValue(forKey: "manifestSHA256")
        case "overflow": properties[0]["start"] = Int.max; properties[0]["length"] = Int.max
        case "negative": properties[0]["start"] = -1
        case "surrogate":
            properties[0]["start"] = (input.source as NSString).range(of: "😀").location + 1
            properties[0]["length"] = 1
        case "duplicate-property": properties.append(properties[0])
        default:
            var provenance = properties[0]["provenance"] as! [String: Any]
            provenance["declarationFile"] = "../outside-sdk.d.ts"
            properties[0]["provenance"] = provenance
        }
        visual["properties"] = properties
        input.document["visual"] = visual
        let inspection = try decode(input.document)
        #expect(inspection.editableVisual(in: input.source, engine: "expo") == nil)
    }

    @Test func rejectedOriginalCompilerProposalCarriesNoApplicableSource() throws {
        let input = fixture()
        let inspection = try decode(input.document)
        let property = try #require(inspection.visual?.properties.first)
        var rejected = input.document
        rejected["visualEdit"] = ["schemaVersion": 1, "status": "rejected",
                                "code": "fixture-invalid-value", "message": "Original type rejected this value."]
        let response = try decode(rejected)
        #expect(throws: MiniAppsEditorInspection.VisualEditFailure.rejected("Original type rejected this value.")) {
            try inspection.validatedVisualProposal(response, property: property, source: input.source, engine: "expo")
        }
    }
}

extension MiniAppsStudioVisualEditTests {
    @Test func enumChoicesUseExactJavaScriptStringsRatherThanCanonicalEquivalence() throws {
        let decomposed = "e\u{301}"
        let composed = "é"
        #expect(decomposed == composed)
        #expect(!decomposed.utf8.elementsEqual(composed.utf8))
        let input = fixture(source: "const view = <Label title=\"\(decomposed)\" />;",
                            literal: "\"\(decomposed)\"", value: decomposed, choices: [decomposed])
        let inspection = try decode(input.document)
        let property = try #require(inspection.visual?.properties.first)
        #expect(property.accepts(.string(decomposed)))
        #expect(!property.accepts(.string(composed)),
                "JavaScript string enum choices distinguish the original code points.")
        #expect(throws: MiniAppsEditorInspection.VisualEditFailure.invalidValue) {
            try inspection.visualEditRequest(property: property, value: .string(composed),
                                              source: input.source, engine: "expo")
        }
    }
}

extension MiniAppsStudioVisualEditTests {
    @Test func currentValueAndPickerChoiceIdentityPreserveExactUnicode() throws {
        let decomposed = "e\u{301}"
        let composed = "é"
        let input = fixture(source: "const view = <Label title=\"\(composed)\" />;",
                            literal: "\"\(composed)\"", value: composed,
                            choices: [decomposed, composed])
        let inspection = try decode(input.document)
        let property = try #require(inspection.visual?.properties.first)
        #expect(property.isSameValue(.string(composed)))
        #expect(!property.isSameValue(.string(decomposed)),
                "A distinct exact string value must leave Apply enabled.")
        #expect(property.choices?.firstIndex(where: property.isSameValue) == 1,
                "The native Picker uses an index so canonically equivalent values keep distinct identities.")
        #expect(property.accepts(.string(decomposed)))
        #expect(property.accepts(.string(composed)))
    }
}
