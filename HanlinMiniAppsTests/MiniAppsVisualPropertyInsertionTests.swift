import Foundation
import CryptoKit
import Testing
@testable import HanlinMiniApps

@Suite("Studio missing typed property proposals")
struct MiniAppsVisualPropertyInsertionTests {
    private let source = "const emoji = \"😀\"; const café = \"next\"; const view = <Label/>;"
    private let propertyID = String(repeating: "a", count: 64)
    private let candidateID = String(repeating: "b", count: 64)

    private func digest(_ value: String) -> String {
        SHA256.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    // Protocol fixtures exercise the actual production DTO and its existing
    // binding validator. They are not compiler, SwiftUI or device execution.
    private func fixture() -> [String: Any] {
        let text = source as NSString
        let selected = text.range(of: "<Label/>")
        let anchor = NSMaxRange(text.range(of: "<Label"))
        let provenance: [String: Any] = [
            "packageName": "@property-insertion/components", "packageVersion": "1.0.0-fixture",
            "declarationFile": "tooling/node_modules/@property-insertion/components/index.d.ts",
            "sha256": String(repeating: "c", count: 64)
        ]
        let bindings: [String: Any] = [
            "schemaVersion": 1, "file": "App.tsx", "version": 9, "engine": "expo",
            "sourceSHA256": digest(source), "compilerVersion": "original-fixture-compiler",
            "manifestSHA256": String(repeating: "d", count: 64), "appleTypesSHA256": String(repeating: "e", count: 64),
            "status": "supported", "unsupportedProperties": [],
            "selection": ["kind": "expo-jsx", "name": "Label", "start": selected.location,
                          "length": selected.length, "provenance": provenance],
            "properties": [[
                "id": propertyID, "name": "title", "type": "string | undefined", "documentation": "",
                "start": anchor, "length": 0, "expectedText": "", "provenance": provenance,
                "candidates": [["id": candidateID, "name": "café", "type": "string", "kind": "value", "replacement": "={café}"]]
            ]]
        ]
        return [
            "schemaVersion": 1, "status": "supported", "bindings": bindings, "unsupportedProperties": [],
            "capabilities": [["propertyID": propertyID, "required": false, "literalKinds": ["string"],
                              "broadLiteralKinds": ["string"], "choices": []]]
        ]
    }

    private func decode(_ value: [String: Any]) throws -> MiniAppsVisualPropertyInsertion {
        try JSONDecoder().decode(MiniAppsVisualPropertyInsertion.self, from: JSONSerialization.data(withJSONObject: value))
    }

    private func response(_ value: [String: Any]) throws -> MiniAppsVisualPropertyInsertion.Response {
        try JSONDecoder().decode(MiniAppsVisualPropertyInsertion.Response.self, from: JSONSerialization.data(withJSONObject: value))
    }

    private func proposed(mode: String = "literal", value: String = "new") throws -> [String: Any] {
        let payload = fixture()
        let bindings = try #require(payload["bindings"] as? [String: Any])
        let property = try #require((bindings["properties"] as? [[String: Any]])?.first)
        let anchor = try #require(property["start"] as? Int)
        let replacement = mode == "binding" ? " title={café}" : " title={\"" + value + "\"}"
        let next = (source as NSString).replacingCharacters(in: NSRange(location: anchor, length: 0), with: replacement)
        var proposal: [String: Any] = [
            "schemaVersion": 1, "status": "proposed", "propertyID": propertyID, "mode": mode,
            "source": next, "sourceSHA256": digest(next), "start": anchor, "length": 0,
            "expectedText": "", "replacement": replacement
        ]
        if mode == "binding" { proposal["candidateID"] = candidateID }
        else { proposal["literalKind"] = "string"; proposal["value"] = value }
        return ["visualPropertyInsertion": payload, "visualPropertyInsertionEdit": proposal]
    }

    @Test(arguments: ["literal", "binding"])
    func requestContainsOnlyTheChosenModeAndSourceIdentities(mode: String) throws {
        let snapshot = try decode(fixture())
        let input: MiniAppsVisualPropertyInsertion.Input = mode == "binding" ? .binding(candidateID) : .literal(.string("שלום"))
        let request = try snapshot.editRequest(propertyID: propertyID, input: input,
            source: source, file: "App.tsx", version: 9, engine: "expo")
        let json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(request)) as? [String: Any])
        let common = ["schemaVersion", "version", "sourceSHA256", "manifestSHA256", "appleTypesSHA256", "propertyID", "mode"]
        #expect(Set(json.keys) == Set(common + (mode == "binding" ? ["candidateID"] : ["literalKind", "value"])))
        #expect(json["sourceSHA256"] as? String == digest(source))
        #expect(source.utf8.elementsEqual(self.source.utf8))
    }

    @Test(arguments: ["string", "finiteNumber", "boolean", "enum", "invalidEnum", "infiniteNumber"])
    func literalsMustSatisfyTheOriginalCapability(kind: String) throws {
        var payload = fixture()
        let value: MiniAppsVisualPropertyInsertion.Literal
        var capability: [String: Any] = ["propertyID": propertyID, "required": true]
        switch kind {
        case "finiteNumber", "infiniteNumber":
            capability["literalKinds"] = ["number"]; capability["broadLiteralKinds"] = ["number"]; capability["choices"] = []
            value = .number(kind == "finiteNumber" ? -2.5 : .infinity)
        case "boolean":
            capability["literalKinds"] = ["boolean"]; capability["broadLiteralKinds"] = []; capability["choices"] = [false, true]
            value = .boolean(false)
        case "enum", "invalidEnum":
            capability["literalKinds"] = ["string"]; capability["broadLiteralKinds"] = []; capability["choices"] = ["compact", "expanded"]
            value = .string(kind == "enum" ? "compact" : "other")
        default:
            capability["literalKinds"] = ["string"]; capability["broadLiteralKinds"] = ["string"]; capability["choices"] = []
            value = .string("שלום 😀")
        }
        payload["capabilities"] = [capability]
        var metadata = try #require(payload["bindings"] as? [String: Any])
        var properties = try #require(metadata["properties"] as? [[String: Any]])
        properties[0]["type"] = kind == "enum" || kind == "invalidEnum" ? "\"compact\" | \"expanded\"" : value.kind
        if value.kind != "string" { properties[0]["candidates"] = [] }
        metadata["properties"] = properties; payload["bindings"] = metadata
        let snapshot = try decode(payload)
        if kind == "invalidEnum" || kind == "infiniteNumber" {
            #expect(throws: MiniAppsVisualPropertyInsertion.Failure.invalidValue) {
                try snapshot.editRequest(propertyID: propertyID, input: .literal(value),
                    source: source, file: "App.tsx", version: 9, engine: "expo")
            }
        } else {
            let request = try snapshot.editRequest(propertyID: propertyID, input: .literal(value),
                source: source, file: "App.tsx", version: 9, engine: "expo")
            #expect(request.literalKind == value.kind)
            #expect(request.value == value)
        }
    }

    @Test(arguments: ["literal", "binding"])
    func oneOriginalPrinterProposalPreservesUTF16AndUnicode(mode: String) throws {
        let snapshot = try decode(fixture())
        let input: MiniAppsVisualPropertyInsertion.Input = mode == "binding" ? .binding(candidateID) : .literal(.string("שלום😀"))
        let next = try snapshot.validatedProposal(response(proposed(mode: mode, value: "שלום😀")),
            propertyID: propertyID, input: input, source: source, file: "App.tsx", version: 9, engine: "expo")
        let anchor = NSMaxRange((source as NSString).range(of: "<Label"))
        let replacement = mode == "binding" ? " title={café}" : " title={\"שלום😀\"}"
        let expected = (source as NSString).replacingCharacters(in: NSRange(location: anchor, length: 0), with: replacement)
        #expect(next.source.utf8.elementsEqual(expected.utf8))
        #expect(next.caret == anchor + replacement.utf16.count)
    }

    @Test(arguments: ["missingCapability", "duplicateCapability", "invalidKind", "invalidChoice", "children", "nonzeroSpan"])
    func invalidInsertionMetadataCannotReachApply(difference: String) throws {
        var payload = fixture()
        var bindings = try #require(payload["bindings"] as? [String: Any])
        var properties = try #require(bindings["properties"] as? [[String: Any]])
        var capabilities = try #require(payload["capabilities"] as? [[String: Any]])
        switch difference {
        case "missingCapability": capabilities = []
        case "duplicateCapability": capabilities.append(capabilities[0])
        case "invalidKind": capabilities[0]["literalKinds"] = ["object"]
        case "invalidChoice": capabilities[0]["choices"] = [42]
        case "children": properties[0]["name"] = "children"
        default: properties[0]["length"] = 1
        }
        bindings["properties"] = properties; payload["bindings"] = bindings; payload["capabilities"] = capabilities
        let snapshot = try decode(payload)
        #expect(throws: (any Error).self) {
            try snapshot.editRequest(propertyID: propertyID, input: .literal(.string("value")),
                source: source, file: "App.tsx", version: 9, engine: "expo")
        }
    }

    @Test(arguments: ["property", "candidate"])
    func unknownIdentifiersCannotIntroduceCode(difference: String) throws {
        let snapshot = try decode(fixture())
        #expect(throws: MiniAppsVisualPropertyInsertion.Failure.invalidValue) {
            try snapshot.editRequest(propertyID: difference == "property" ? "invented" : propertyID,
                input: .binding(difference == "candidate" ? "execute()" : candidateID),
                source: source, file: "App.tsx", version: 9, engine: "expo")
        }
    }

    @Test(arguments: ["span", "length", "outside", "hash", "bindingText", "echo", "kind"])
    func proposalCannotBroadenTheSingleInsertionOrChangeItsInput(difference: String) throws {
        let literal = difference == "echo" || difference == "kind"
        var payload = try proposed(mode: literal ? "literal" : "binding")
        var proposal = try #require(payload["visualPropertyInsertionEdit"] as? [String: Any])
        switch difference {
        case "span": proposal["start"] = (proposal["start"] as! Int) + 1
        case "length": proposal["length"] = 1
        case "outside":
            let changed = (proposal["source"] as! String) + " execute();"
            proposal["source"] = changed; proposal["sourceSHA256"] = digest(changed)
        case "hash": proposal["sourceSHA256"] = String(repeating: "0", count: 64)
        case "bindingText":
            let replacement = " title={execute()}"
            let next = (source as NSString).replacingCharacters(
                in: NSRange(location: proposal["start"] as! Int, length: 0), with: replacement)
            proposal["replacement"] = replacement; proposal["source"] = next; proposal["sourceSHA256"] = digest(next)
        case "echo": proposal["value"] = "tampered"
        default: proposal["literalKind"] = "number"
        }
        payload["visualPropertyInsertionEdit"] = proposal
        let snapshot = try decode(fixture())
        #expect(throws: MiniAppsVisualPropertyInsertion.Failure.invalidProposal) {
            try snapshot.validatedProposal(response(payload), propertyID: propertyID,
                input: literal ? .literal(.string("new")) : .binding(candidateID),
                source: source, file: "App.tsx", version: 9, engine: "expo")
        }
    }

    @Test(arguments: ["source", "file", "version"])
    func originalSourceGuardStillAppliesToInsertion(difference: String) throws {
        let snapshot = try decode(fixture())
        #expect(throws: MiniAppsVisualBindings.Failure.staleSource) {
            try snapshot.editRequest(propertyID: propertyID, input: .literal(.string("value")),
                source: difference == "source" ? source.replacingOccurrences(of: "é", with: "e\u{301}") : source,
                file: difference == "file" ? "Other.tsx" : "App.tsx",
                version: difference == "version" ? 10 : 9, engine: "expo")
        }
    }

    @Test(arguments: ["compiler", "required", "type"])
    func changedOriginalAuthorityCannotReuseAnInsertion(difference: String) throws {
        var payload = try proposed()
        var reply = try #require(payload["visualPropertyInsertion"] as? [String: Any])
        var bindings = try #require(reply["bindings"] as? [String: Any])
        var capabilities = try #require(reply["capabilities"] as? [[String: Any]])
        switch difference {
        case "compiler": bindings["compilerVersion"] = "changed"
        case "required": capabilities[0]["required"] = true
        default:
            var properties = try #require(bindings["properties"] as? [[String: Any]])
            properties[0]["type"] = "number"; bindings["properties"] = properties
        }
        reply["bindings"] = bindings; reply["capabilities"] = capabilities; payload["visualPropertyInsertion"] = reply
        let snapshot = try decode(fixture())
        #expect(throws: MiniAppsVisualPropertyInsertion.Failure.staleSource) {
            try snapshot.validatedProposal(response(payload), propertyID: propertyID, input: .literal(.string("new")),
                source: source, file: "App.tsx", version: 9, engine: "expo")
        }
    }

    @Test func originalCompilerRejectionRemainsVisible() throws {
        let snapshot = try decode(fixture())
        let payload: [String: Any] = ["visualPropertyInsertion": fixture(), "visualPropertyInsertionEdit": [
            "schemaVersion": 1, "status": "rejected", "code": "MINIAPP_PROPERTY_NEW_DIAGNOSTICS", "message": "Original compiler error"
        ]]
        #expect(throws: MiniAppsVisualPropertyInsertion.Failure.rejected("Original compiler error")) {
            try snapshot.validatedProposal(response(payload), propertyID: propertyID, input: .literal(.string("new")),
                source: source, file: "App.tsx", version: 9, engine: "expo")
        }
    }

    @Test func emptyAndUnsupportedSelectionsAreDistinct() throws {
        var payload = fixture()
        var bindings = try #require(payload["bindings"] as? [String: Any])
        bindings["properties"] = []; payload["bindings"] = bindings; payload["capabilities"] = []
        let empty = try decode(payload)
        #expect(try empty.validatedItems(source: source, file: "App.tsx", version: 9, engine: "expo").isEmpty)
        payload["status"] = "unsupported"; payload["reason"] = "Resolve duplicate attributes."
        let unsupported = try decode(payload)
        #expect(throws: MiniAppsVisualPropertyInsertion.Failure.unavailable("Resolve duplicate attributes.")) {
            try unsupported.validatedItems(source: source, file: "App.tsx", version: 9, engine: "expo")
        }
    }
}
