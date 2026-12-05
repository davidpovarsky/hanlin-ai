import Foundation
import CryptoKit
import Testing
@testable import HanlinMiniApps

@Suite("Studio typed binding proposals")
struct MiniAppsVisualBindingsTests {
    private let source = "const emoji = \"😀\"; const café = \"next\"; const view = <Label title=\"é\"/>;"
    private let propertyID = String(repeating: "a", count: 64)
    private let candidateID = String(repeating: "b", count: 64)

    private func digest(_ value: String) -> String {
        SHA256.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    private func fixture() -> [String: Any] {
        let text = source as NSString
        let selected = text.range(of: "<Label title=\"é\"/>")
        let span = text.range(of: "\"é\"")
        let provenance: [String: Any] = [
            "packageName": "@bindings/components", "packageVersion": "1.0.0-fixture",
            "declarationFile": "tooling/node_modules/@bindings/components/index.d.ts",
            "sha256": String(repeating: "c", count: 64)
        ]
        return [
            "schemaVersion": 1, "file": "App.tsx", "version": 7, "engine": "expo",
            "sourceSHA256": digest(source), "compilerVersion": "original-fixture-compiler",
            "manifestSHA256": String(repeating: "d", count: 64), "appleTypesSHA256": String(repeating: "e", count: 64),
            "status": "supported", "unsupportedProperties": [],
            "selection": ["kind": "expo-jsx", "name": "Label", "start": selected.location,
                          "length": selected.length, "provenance": provenance],
            "properties": [[
                "id": propertyID, "name": "title", "type": "string | undefined", "documentation": "",
                "start": span.location, "length": span.length, "expectedText": "\"é\"", "provenance": provenance,
                "candidates": [["id": candidateID, "name": "café", "type": "string", "kind": "value", "replacement": "{café}"]]
            ]]
        ]
    }

    private func decode(_ value: [String: Any]) throws -> MiniAppsVisualBindings {
        try JSONDecoder().decode(MiniAppsVisualBindings.self, from: JSONSerialization.data(withJSONObject: value))
    }

    private func response(_ value: [String: Any]) throws -> MiniAppsVisualBindings.Response {
        try JSONDecoder().decode(MiniAppsVisualBindings.Response.self, from: JSONSerialization.data(withJSONObject: value))
    }

    private func proposed(snapshot: [String: Any]? = nil, text: String? = nil) throws -> [String: Any] {
        let original = text ?? source
        let payload = snapshot ?? fixture()
        let properties = try #require(payload["properties"] as? [[String: Any]])
        let property = try #require(properties.first)
        let candidates = try #require(property["candidates"] as? [[String: Any]])
        let candidate = try #require(candidates.first)
        let replacement = try #require(candidate["replacement"] as? String)
        let range = NSRange(location: try #require(property["start"] as? Int),
                            length: try #require(property["length"] as? Int))
        let next = (original as NSString).replacingCharacters(in: range, with: replacement)
        return ["visualBindings": payload, "visualBindingEdit": [
            "schemaVersion": 1, "status": "proposed", "propertyID": propertyID, "candidateID": candidateID,
            "source": next, "sourceSHA256": digest(next), "start": range.location, "length": range.length,
            "expectedText": property["expectedText"]!, "replacement": replacement
        ]]
    }

    @Test func requestContainsOnlySnapshotIdentitiesAndNeverChangesSource() throws {
        let snapshot = try decode(fixture())
        let request = try snapshot.editRequest(propertyID: propertyID, candidateID: candidateID,
            source: source, file: "App.tsx", version: 7, engine: "expo")
        let json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(request)) as? [String: Any])
        #expect(Set(json.keys) == Set(["schemaVersion", "version", "sourceSHA256", "manifestSHA256",
                                      "appleTypesSHA256", "propertyID", "candidateID"]))
        #expect(json["sourceSHA256"] as? String == digest(source))
        #expect(source.utf8.elementsEqual(self.source.utf8))
    }

    @Test func exactPrinterProposalKeepsUnicodeAndUTF16Caret() throws {
        let snapshot = try decode(fixture())
        let next = try snapshot.validatedProposal(response(proposed()), propertyID: propertyID, candidateID: candidateID,
            source: source, file: "App.tsx", version: 7, engine: "expo")
        let span = (source as NSString).range(of: "\"é\"")
        let expected = (source as NSString).replacingCharacters(in: span, with: "{café}")
        #expect(next.source.utf8.elementsEqual(expected.utf8))
        #expect(next.caret == span.location + "{café}".utf16.count)
    }

    @Test(arguments: ["source", "file", "version", "engine"])
    func staleSourceCannotRequestBinding(difference: String) throws {
        let snapshot = try decode(fixture())
        #expect(throws: MiniAppsVisualBindings.Failure.staleSource) {
            try snapshot.editRequest(propertyID: propertyID, candidateID: candidateID,
                source: difference == "source" ? source.replacingOccurrences(of: "é", with: "e\u{301}") : source,
                file: difference == "file" ? "Other.tsx" : "App.tsx",
                version: difference == "version" ? 8 : 7,
                engine: difference == "engine" ? "nativescript" : "expo")
        }
    }

    @Test(arguments: ["property", "candidate"])
    func unknownIdentitiesCannotSupplyAnExpression(difference: String) throws {
        let snapshot = try decode(fixture())
        #expect(throws: MiniAppsVisualBindings.Failure.unknownBinding) {
            try snapshot.editRequest(propertyID: difference == "property" ? "unknown" : propertyID,
                candidateID: difference == "candidate" ? "danger()" : candidateID,
                source: source, file: "App.tsx", version: 7, engine: "expo")
        }
    }

    @Test(arguments: ["duplicateProperty", "duplicateCandidate", "overflow", "surrogate", "path", "digest", "wrongKind"])
    func incompleteOrInvalidMetadataCannotReachApply(fault: String) throws {
        var payload = fixture()
        var properties = try #require(payload["properties"] as? [[String: Any]])
        switch fault {
        case "duplicateProperty": properties.append(properties[0])
        case "duplicateCandidate":
            var candidates = try #require(properties[0]["candidates"] as? [[String: Any]])
            candidates.append(candidates[0]); properties[0]["candidates"] = candidates
        case "overflow": properties[0]["length"] = Int.max
        case "surrogate":
            properties[0]["start"] = (source as NSString).range(of: "😀").location + 1
            properties[0]["length"] = 1
        case "path":
            var provenance = try #require(properties[0]["provenance"] as? [String: Any])
            provenance["declarationFile"] = "../outside/index.d.ts"; properties[0]["provenance"] = provenance
        case "digest": payload["manifestSHA256"] = "incomplete"
        case "wrongKind":
            var selection = try #require(payload["selection"] as? [String: Any])
            selection["kind"] = "nativescript-property"; payload["selection"] = selection
        default: Issue.record("Unexpected test parameter")
        }
        payload["properties"] = properties
        let snapshot = try decode(payload)
        #expect(throws: MiniAppsVisualBindings.Failure.invalidSnapshot) {
            try snapshot.validatedProperties(source: source, file: "App.tsx", version: 7, engine: "expo")
        }
    }

    @Test(arguments: ["candidate", "replacement", "unrelatedSource", "expectedBytes", "digest", "span"])
    func responseCannotBroadenTheExactOriginalSpan(fault: String) throws {
        let snapshot = try decode(fixture())
        var payload = try proposed()
        var edit = try #require(payload["visualBindingEdit"] as? [String: Any])
        switch fault {
        case "candidate": edit["candidateID"] = String(repeating: "f", count: 64)
        case "replacement": edit["replacement"] = "{danger()}"
        case "unrelatedSource": edit["source"] = source + "\ndanger();"
        case "expectedBytes": edit["expectedText"] = "\"e\u{301}\""
        case "digest": edit["sourceSHA256"] = String(repeating: "0", count: 64)
        case "span": edit["length"] = Int.max
        default: Issue.record("Unexpected test parameter")
        }
        payload["visualBindingEdit"] = edit
        let reply = try response(payload)
        #expect(throws: MiniAppsVisualBindings.Failure.invalidProposal) {
            try snapshot.validatedProposal(reply, propertyID: propertyID, candidateID: candidateID,
                source: source, file: "App.tsx", version: 7, engine: "expo")
        }
    }

    @Test(arguments: ["compiler", "manifest", "appleTypes", "declaration", "candidateBytes"])
    func changedAuthorityCannotReuseAProposal(fault: String) throws {
        let snapshot = try decode(fixture())
        var payload = try proposed()
        var authority = try #require(payload["visualBindings"] as? [String: Any])
        switch fault {
        case "compiler": authority["compilerVersion"] = "other-compiler"
        case "manifest": authority["manifestSHA256"] = String(repeating: "0", count: 64)
        case "appleTypes": authority["appleTypesSHA256"] = String(repeating: "0", count: 64)
        case "declaration":
            var properties = try #require(authority["properties"] as? [[String: Any]])
            var provenance = try #require(properties[0]["provenance"] as? [String: Any])
            provenance["sha256"] = String(repeating: "0", count: 64)
            properties[0]["provenance"] = provenance; authority["properties"] = properties
        case "candidateBytes":
            var properties = try #require(authority["properties"] as? [[String: Any]])
            var candidates = try #require(properties[0]["candidates"] as? [[String: Any]])
            candidates[0]["name"] = "cafe\u{301}"
            properties[0]["candidates"] = candidates; authority["properties"] = properties
        default: Issue.record("Unexpected test parameter")
        }
        payload["visualBindings"] = authority
        let reply = try response(payload)
        #expect(throws: MiniAppsVisualBindings.Failure.staleSource) {
            try snapshot.validatedProposal(reply, propertyID: propertyID, candidateID: candidateID,
                source: source, file: "App.tsx", version: 7, engine: "expo")
        }
    }

    @Test func compilerRejectionRemainsARejection() throws {
        let snapshot = try decode(fixture())
        let reply = try response(["visualBindings": fixture(), "visualBindingEdit": [
            "schemaVersion": 1, "status": "rejected", "code": "MINIAPP_BINDING_NEW_DIAGNOSTICS",
            "message": "Original compiler rejected the reference."
        ]])
        #expect(throws: MiniAppsVisualBindings.Failure.rejected("Original compiler rejected the reference.")) {
            try snapshot.validatedProposal(reply, propertyID: propertyID, candidateID: candidateID,
                source: source, file: "App.tsx", version: 7, engine: "expo")
        }
    }

    @Test func unsupportedAndEmptySelectionsRemainDistinct() throws {
        var payload = fixture()
        payload["properties"] = []
        let empty = try decode(payload)
        #expect(try empty.validatedProperties(source: source, file: "App.tsx", version: 7, engine: "expo").isEmpty)
        payload["status"] = "unsupported"
        let unavailable = try decode(payload)
        #expect(throws: MiniAppsVisualBindings.Failure.unavailable) {
            try unavailable.validatedProperties(source: source, file: "App.tsx", version: 7, engine: "expo")
        }
    }

    @Test(arguments: ["nativescript", "implicit"])
    func originalAssignmentAndImplicitAttributePrintersStayUnchanged(style: String) throws {
        let native = style == "nativescript"
        let text = native ? "layout.padding = 1;" : "<Label enabled/>";
        let file = native ? "index.ts" : "App.tsx"
        let engine = native ? "nativescript" : "expo"
        let replacement = native ? "next" : "={enabled}"
        let range = native ? (text as NSString).range(of: "1")
            : NSRange(location: (text as NSString).range(of: "enabled").location + "enabled".utf16.count, length: 0)
        var payload = fixture()
        payload["file"] = file; payload["engine"] = engine; payload["sourceSHA256"] = digest(text)
        var selection = try #require(payload["selection"] as? [String: Any])
        selection["kind"] = native ? "nativescript-property" : "expo-jsx"
        selection["start"] = 0; selection["length"] = native ? text.utf16.count - 1 : text.utf16.count
        payload["selection"] = selection
        var properties = try #require(payload["properties"] as? [[String: Any]])
        properties[0]["start"] = range.location; properties[0]["length"] = range.length
        properties[0]["expectedText"] = native ? "1" : ""
        var candidates = try #require(properties[0]["candidates"] as? [[String: Any]])
        candidates[0]["replacement"] = replacement; properties[0]["candidates"] = candidates
        payload["properties"] = properties
        let snapshot = try decode(payload)
        let reply = try response(proposed(snapshot: payload, text: text))
        let next = try snapshot.validatedProposal(reply, propertyID: propertyID, candidateID: candidateID,
            source: text, file: file, version: 7, engine: engine)
        #expect(next.source == (native ? "layout.padding = next;" : "<Label enabled={enabled}/>"))
        #expect(next.caret == range.location + replacement.utf16.count)
    }
}
