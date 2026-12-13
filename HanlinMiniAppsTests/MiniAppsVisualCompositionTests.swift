import Foundation
import CryptoKit
import Testing
@testable import HanlinMiniApps

@Suite("Studio original component composition proposals")
struct MiniAppsVisualCompositionTests {
    private let componentID = String(repeating: "a", count: 64)
    private let propertyID = String(repeating: "b", count: 64)
    private let candidateID = String(repeating: "c", count: 64)
    private let detailID = String(repeating: "f", count: 64)

    private func source(_ kind: String = "self-closing") -> String {
        "import {Stack} from '@hanlin/expo-ui';\nconst emoji = \"😀\"; const café = \"saved\"; const view = "
            + (kind == "children" ? "<Stack>kept {/* comment */}</Stack>;" : "<Stack/>;")
    }

    private func digest(_ value: String) -> String {
        SHA256.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    // Protocol fixtures test production DTOs and existing source guards only.
    // Real import/compiler behavior is exercised by the original-service tests.
    private func fixture(_ kind: String = "self-closing", textRequired: Bool = false) -> [String: Any] {
        let text = source(kind) as NSString
        let selected = text.range(of: kind == "children" ? "<Stack>kept {/* comment */}</Stack>" : "<Stack/>")
        let anchor = kind == "children" ? text.range(of: "</Stack>").location : text.range(of: "/>").location
        let provenance: [String: Any] = [
            "packageName": "@hanlin/expo-ui", "packageVersion": "1.0.0-fixture",
            "declarationFile": "tooling/node_modules/@hanlin/expo-ui/index.d.ts",
            "sha256": String(repeating: "d", count: 64)
        ]
        let context: [String: Any] = [
            "schemaVersion": 1, "file": "App.tsx", "version": 9, "engine": "expo",
            "sourceSHA256": digest(source(kind)), "compilerVersion": "original-fixture-compiler",
            "manifestSHA256": String(repeating: "d", count: 64), "appleTypesSHA256": String(repeating: "e", count: 64),
            "status": "supported", "unsupportedProperties": [], "properties": [],
            "selection": ["kind": "expo-jsx", "name": "Stack", "start": selected.location,
                          "length": selected.length, "provenance": provenance]
        ]
        var bindings = context
        bindings["properties"] = [[
            "id": propertyID, "name": "title", "type": "string", "documentation": "",
            "start": NSMaxRange(text.range(of: "<Stack")), "length": 0, "expectedText": "", "provenance": provenance,
            "candidates": [["id": candidateID, "name": "café", "type": "string", "kind": "value", "replacement": "={café}"]]
        ]]
        let slot: [String: Any] = [
            "start": anchor, "length": kind == "children" ? 0 : 2,
            "expectedText": kind == "children" ? "" : "/>", "kind": kind,
            "closingText": kind == "children" ? "" : "</Stack>"
        ]
        var detail: [String: Any] = [
            "id": detailID, "componentID": componentID, "status": "supported", "localName": "Child",
            "importOperation": "TypeScript.codefix.createImportAdder.addImportFromExportedSymbol",
            "imports": [["start": text.range(of: "Stack").location, "length": 0, "expectedText": "", "replacement": "Child, "]],
            "anchor": slot,
            "fields": ["schemaVersion": 1, "status": "supported", "bindings": bindings, "unsupportedProperties": [],
                       "capabilities": [["propertyID": propertyID, "required": true, "literalKinds": ["string"],
                                         "broadLiteralKinds": ["string"], "choices": []]]]
        ]
        if textRequired {
            detail["content"] = ["required": true, "acceptsText": true, "type": "string", "provenance": provenance]
        }
        return [
            "schemaVersion": 1, "status": "supported", "context": context,
            "catalog": ["moduleName": "@hanlin/expo-ui", "provenance": provenance],
            "components": [["id": componentID, "name": "Child", "type": "(props: {title: string}) => JSX.Element",
                            "documentation": "Original component", "provenance": provenance]],
            "anchor": slot, "detail": detail
        ]
    }

    private func decode(_ value: [String: Any]) throws -> MiniAppsVisualComposition {
        try JSONDecoder().decode(MiniAppsVisualComposition.self, from: JSONSerialization.data(withJSONObject: value))
    }

    private func response(_ value: [String: Any]) throws -> MiniAppsVisualComposition.Response {
        try JSONDecoder().decode(MiniAppsVisualComposition.Response.self, from: JSONSerialization.data(withJSONObject: value))
    }

    private func proposed(_ kind: String = "self-closing", binding: Bool = false) throws -> [String: Any] {
        let snapshot = fixture(kind)
        let detail = try #require(snapshot["detail"] as? [String: Any])
        let imports = try #require(detail["imports"] as? [[String: Any]])
        let firstImport = try #require(imports.first)
        var child = try #require(detail["anchor"] as? [String: Any])
        let anchor = try #require(child["start"] as? Int)
        let childLength = try #require(child["length"] as? Int)
        let importStart = try #require(firstImport["start"] as? Int)
        let replacement = (kind == "children" ? "\n" : ">\n")
            + (binding ? "<Child title={café}/>" : "<Child title={\"שלום😀\"}/>")
            + "\n" + (kind == "children" ? "" : "</Stack>")
        child["replacement"] = replacement
        var next = (source(kind) as NSString).replacingCharacters(
            in: NSRange(location: anchor, length: childLength), with: replacement)
        next = (next as NSString).replacingCharacters(in: NSRange(location: importStart, length: 0), with: "Child, ")
        let end = anchor + childLength
        let delta = "Child, ".utf16.count + replacement.utf16.count - childLength
        var input: [String: Any] = ["propertyID": propertyID, "mode": binding ? "binding" : "literal"]
        if binding { input["candidateID"] = candidateID }
        else { input["literalKind"] = "string"; input["value"] = "שלום😀" }
        return ["visualComposition": snapshot, "visualCompositionEdit": [
            "schemaVersion": 1, "status": "proposed", "componentID": componentID, "detailID": detailID,
            "inputs": [input], "importOperation": try #require(detail["importOperation"] as? String), "imports": imports, "childChange": child,
            "caret": anchor + "Child, ".utf16.count + (kind == "children" ? 1 : 2) + 1,
            "source": next, "sourceSHA256": digest(next), "start": importStart, "length": end - importStart,
            "expectedText": (source(kind) as NSString).substring(with: NSRange(location: importStart, length: end - importStart)),
            "replacement": (next as NSString).substring(with: NSRange(location: importStart, length: end + delta - importStart))
        ]]
    }

    private func validate(_ payload: [String: Any], kind: String = "self-closing", binding: Bool = false) throws -> (source: String, caret: Int) {
        let snapshot = try decode(fixture(kind))
        return try snapshot.validatedProposal(response(payload), componentID: componentID,
            values: [propertyID: binding ? .binding(candidateID) : .literal(.string("שלום😀"))], content: nil,
            source: source(kind), file: "App.tsx", version: 9, engine: "expo")
    }

    @Test(arguments: ["literal", "binding"])
    func requestCarriesOnlyOriginalIdentitiesAndExplicitRequiredValues(mode: String) throws {
        let snapshot = try decode(fixture())
        let input: MiniAppsVisualComposition.Input = mode == "binding" ? .binding(candidateID) : .literal(.string("שלום😀"))
        let request = try snapshot.editRequest(componentID: componentID, values: [propertyID: input], content: nil,
            source: source(), file: "App.tsx", version: 9, engine: "expo")
        let json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(request)) as? [String: Any])
        #expect(Set(json.keys) == Set(["schemaVersion", "version", "sourceSHA256", "manifestSHA256",
                                     "appleTypesSHA256", "componentID", "detailID", "inputs"]))
        let field = try #require((json["inputs"] as? [[String: Any]])?.first)
        #expect(Set(field.keys) == Set(mode == "binding"
            ? ["propertyID", "mode", "candidateID"] : ["propertyID", "mode", "literalKind", "value"]))
        #expect(json["sourceSHA256"] as? String == digest(source()))
    }

    @Test(arguments: ["missing", "extra", "wrongType", "candidate", "content"])
    func requiredValuesCannotBeOmittedOrReplacedWithArbitraryCode(difference: String) throws {
        let snapshot = try decode(fixture())
        var values: [String: MiniAppsVisualComposition.Input] = [propertyID: .literal(.string("x"))]
        switch difference {
        case "missing": values = [:]
        case "extra": values["unknown"] = .literal(.string("x"))
        case "wrongType": values[propertyID] = .literal(.number(42))
        case "candidate": values[propertyID] = .binding("execute()")
        default: break
        }
        #expect(throws: MiniAppsVisualComposition.Failure.invalidValue) {
            try snapshot.editRequest(componentID: componentID, values: values,
                content: difference == "content" ? "unsupported" : nil,
                source: source(), file: "App.tsx", version: 9, engine: "expo")
        }
    }

    @Test(arguments: ["self-closing", "children"], [false, true])
    func importAndChildEditsPreserveUTF16AndExistingContent(kind: String, binding: Bool) throws {
        let payload = try proposed(kind, binding: binding)
        let result = try validate(payload, kind: kind, binding: binding)
        let proposal = try #require(payload["visualCompositionEdit"] as? [String: Any])
        #expect(result.source.utf8.elementsEqual((try #require(proposal["source"] as? String)).utf8))
        #expect(result.caret == proposal["caret"] as? Int)
        #expect(result.source.contains("const emoji = \"😀\"; const café = \"saved\";"))
        #expect(result.source.contains("import {Child, Stack}"))
        if kind == "children" { #expect(result.source.contains("kept {/* comment */}")) }
    }

    @Test(arguments: ["catalog", "duplicateComponent", "optionalField", "insideImport", "badSpan", "operation"])
    func invalidMetadataCannotReachTheOriginalApplyTransaction(difference: String) throws {
        var payload = fixture()
        var detail = try #require(payload["detail"] as? [String: Any])
        switch difference {
        case "catalog":
            var catalog = try #require(payload["catalog"] as? [String: Any])
            catalog["moduleName"] = "../foreign"; payload["catalog"] = catalog
        case "duplicateComponent":
            var components = try #require(payload["components"] as? [[String: Any]])
            components.append(components[0]); payload["components"] = components
        case "optionalField":
            var fields = try #require(detail["fields"] as? [String: Any])
            var capabilities = try #require(fields["capabilities"] as? [[String: Any]])
            capabilities[0]["required"] = false; fields["capabilities"] = capabilities; detail["fields"] = fields
        case "insideImport":
            var imports = try #require(detail["imports"] as? [[String: Any]])
            imports[0]["start"] = (source() as NSString).range(of: "<Stack").location + 1; detail["imports"] = imports
        case "badSpan":
            var anchor = try #require(payload["anchor"] as? [String: Any])
            anchor["start"] = (source() as NSString).range(of: "😀").location + 1
            payload["anchor"] = anchor; detail["anchor"] = anchor
        default: detail["importOperation"] = "custom import generator"
        }
        payload["detail"] = detail
        let snapshot = try decode(payload)
        #expect(throws: MiniAppsVisualComposition.Failure.invalidSnapshot) {
            try snapshot.validatedDetail(componentID: componentID, source: source(), file: "App.tsx", version: 9, engine: "expo")
        }
    }

    @Test(arguments: ["source", "file", "version"])
    func compositionRetainsExactOriginalSourceAndRevisionGuards(difference: String) throws {
        let snapshot = try decode(fixture())
        #expect(throws: MiniAppsVisualBindings.Failure.staleSource) {
            try snapshot.editRequest(componentID: componentID, values: [propertyID: .literal(.string("x"))], content: nil,
                source: difference == "source" ? source().replacingOccurrences(of: "é", with: "e\u{301}") : source(),
                file: difference == "file" ? "Other.tsx" : "App.tsx",
                version: difference == "version" ? 10 : 9, engine: "expo")
        }
    }

    @Test(arguments: ["compiler", "sdk", "component", "detail"])
    func changedOriginalAuthorityInvalidatesAProposal(difference: String) throws {
        var payload = try proposed()
        var snapshot = try #require(payload["visualComposition"] as? [String: Any])
        switch difference {
        case "compiler", "sdk":
            var context = try #require(snapshot["context"] as? [String: Any])
            context[difference == "compiler" ? "compilerVersion" : "manifestSHA256"] = difference == "compiler" ? "new" : String(repeating: "0", count: 64)
            snapshot["context"] = context
        case "component":
            var components = try #require(snapshot["components"] as? [[String: Any]])
            components[0]["type"] = "(props: unknown) => JSX.Element"; snapshot["components"] = components
        default:
            var detail = try #require(snapshot["detail"] as? [String: Any])
            detail["localName"] = "Other"; snapshot["detail"] = detail
        }
        payload["visualComposition"] = snapshot
        #expect(throws: MiniAppsVisualComposition.Failure.staleSource) { try validate(payload) }
    }

    @Test(arguments: ["span", "hash", "caret", "echo", "child", "import", "outside"])
    func proposalMustMatchEveryImportChildAndBoundedSpan(difference: String) throws {
        var payload = try proposed()
        var proposal = try #require(payload["visualCompositionEdit"] as? [String: Any])
        switch difference {
        case "span": proposal["length"] = (proposal["length"] as! Int) + 1
        case "hash": proposal["sourceSHA256"] = String(repeating: "0", count: 64)
        case "caret": proposal["caret"] = (proposal["caret"] as! Int) + 1
        case "echo":
            var inputs = try #require(proposal["inputs"] as? [[String: Any]])
            inputs[0]["value"] = "tampered"; proposal["inputs"] = inputs
        case "child":
            var child = try #require(proposal["childChange"] as? [String: Any])
            child["start"] = (child["start"] as! Int) + 1; proposal["childChange"] = child
        case "import":
            var imports = try #require(proposal["imports"] as? [[String: Any]])
            imports[0]["replacement"] = "execute();"; proposal["imports"] = imports
        default:
            let next = (proposal["source"] as! String) + " execute();"
            proposal["source"] = next; proposal["sourceSHA256"] = digest(next)
        }
        payload["visualCompositionEdit"] = proposal
        #expect(throws: MiniAppsVisualComposition.Failure.invalidProposal) { try validate(payload) }
    }

    @Test(arguments: ["prefix", "closing", "nameBoundary"])
    func childIdentityCannotBeChangedInsideAnOtherwiseValidEdit(difference: String) throws {
        var payload = try proposed()
        var proposal = try #require(payload["visualCompositionEdit"] as? [String: Any])
        var child = try #require(proposal["childChange"] as? [String: Any])
        switch difference {
        case "prefix": child["replacement"] = "execute();" + (child["replacement"] as! String)
        case "closing": child["closingText"] = "</Other>"
        default: child["replacement"] = (child["replacement"] as! String).replacingOccurrences(of: "<Child ", with: "<ChildForeign ")
        }
        proposal["childChange"] = child; payload["visualCompositionEdit"] = proposal
        #expect(throws: MiniAppsVisualComposition.Failure.invalidProposal) { try validate(payload) }
    }

    @Test func requiredTextIsExplicitAndPreservesUnicodeBytes() throws {
        let snapshot = try decode(fixture(textRequired: true))
        #expect(throws: MiniAppsVisualComposition.Failure.invalidValue) {
            try snapshot.editRequest(componentID: componentID, values: [propertyID: .literal(.string("title"))], content: nil,
                source: source(), file: "App.tsx", version: 9, engine: "expo")
        }
        let text = "שלום e\u{301} 😀"
        let request = try snapshot.editRequest(componentID: componentID, values: [propertyID: .literal(.string("title"))],
            content: text, source: source(), file: "App.tsx", version: 9, engine: "expo")
        #expect(request.content?.utf8.elementsEqual(text.utf8) == true)
    }

    @Test func originalCompilerRejectionRemainsVisibleWithoutAnEdit() throws {
        let payload: [String: Any] = ["visualComposition": fixture(), "visualCompositionEdit": [
            "schemaVersion": 1, "status": "rejected", "code": "MINIAPP_COMPOSITION_NEW_DIAGNOSTICS",
            "message": "Original compiler error"
        ]]
        #expect(throws: MiniAppsVisualComposition.Failure.rejected("Original compiler error")) { try validate(payload) }
    }

    @Test func emptyAndUnsupportedCatalogsAreDistinct() throws {
        var payload = fixture()
        payload["components"] = []; payload.removeValue(forKey: "detail")
        let empty = try decode(payload)
        #expect(try empty.validatedComponents(source: source(), file: "App.tsx", version: 9, engine: "expo").isEmpty)
        payload["status"] = "unsupported"; payload["reason"] = "Original children type is unavailable."
        let unsupported = try decode(payload)
        #expect(throws: MiniAppsVisualComposition.Failure.unavailable("Original children type is unavailable.")) {
            try unsupported.validatedComponents(source: source(), file: "App.tsx", version: 9, engine: "expo")
        }
    }
}
