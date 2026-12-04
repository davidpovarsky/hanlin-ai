import Foundation
import CryptoKit
import Testing
@testable import HanlinMiniApps

@Suite("Studio original direct-child source edits")
struct MiniAppsVisualStructureTests {
    private let parentID = String(repeating: "a", count: 64)
    private let firstID = String(repeating: "b", count: 64)
    private let secondID = String(repeating: "c", count: 64)
    private let nestedID = String(repeating: "d", count: 64)
    private let barrierID = String(repeating: "e", count: 64)
    private let structureID = String(repeating: "f", count: 64)
    private let first = "<Leaf label=\"é\"/>"
    private let nested = "<Leaf label=\"e\u{301} 😀\"/>"
    private var second: String { "<Stack>" + nested + "</Stack>" }
    private let separator = "\r\n\t  "
    private let header = "// שלום 😀 e\u{301}\r\nconst view = "
    private let opening = "<Stack label=\"parent\">"
    private let footer = ";\nconst tail = \"preserved\";\n"

    private func digest(_ value: String) -> String {
        SHA256.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    // These are protocol fixtures for complete production DTOs. Original
    // compiler/AST provenance and actual disk behavior are separate gates.
    private func fixture(mode: String = "full", barrier: Bool = false,
                         identical: Bool = false) -> (source: String, value: [String: Any]) {
        let secondSource = identical ? first : second
        let gap = barrier ? "{/* keep 😀 */}" : separator
        let body = mode == "full" ? "\r\n  " + first + gap + secondSource + "\r\n" : "\r\n "
        let parent = mode == "self-closing" ? "<Stack/>" : opening + body + "</Stack>"
        let source = header + parent + footer
        let parentStart = header.utf16.count
        let bodyStart = mode == "self-closing" ? parentStart + parent.utf16.count - 2 : parentStart + opening.utf16.count
        let bodyText = mode == "self-closing" ? "" : body
        let provenance: [String: Any] = [
            "packageName": "@hanlin/expo-ui", "packageVersion": "1.0.0-fixture",
            "declarationFile": "tooling/node_modules/@hanlin/expo-ui/index.d.ts",
            "sha256": String(repeating: "9", count: 64)
        ]
        func entry(_ id: String, _ name: String, _ start: Int, _ text: String, _ owner: String?) -> [String: Any] {
            var result: [String: Any] = [
                "id": id, "kind": "expo-jsx", "name": name, "start": start, "length": text.utf16.count,
                "selectionStart": start + 1, "packageName": "@hanlin/expo-ui",
                "packageVersion": "1.0.0-fixture", "editablePropertyCount": 1, "unsupportedPropertyCount": 0
            ]
            if let owner { result["parentID"] = owner }
            return result
        }
        var nodes = [entry(parentID, "Stack", parentStart, parent, nil)]
        var rows: [[String: Any]] = []
        if mode == "full" {
            let firstStart = bodyStart + "\r\n  ".utf16.count
            let secondStart = firstStart + first.utf16.count + gap.utf16.count
            nodes.append(entry(firstID, "Leaf", firstStart, first, parentID))
            nodes.append(entry(secondID, identical ? "Leaf" : "Stack", secondStart, secondSource, parentID))
            if !identical { nodes.append(entry(nestedID, "Leaf", secondStart + "<Stack>".utf16.count, nested, secondID)) }
            var a: [String: Any] = ["id": firstID, "kind": "component", "name": "Leaf",
                "start": firstStart, "length": first.utf16.count, "expectedText": first]
            var b: [String: Any] = ["id": secondID, "kind": "component", "name": identical ? "Leaf" : "Stack",
                "start": secondStart, "length": secondSource.utf16.count, "expectedText": secondSource]
            if !barrier { a["nextID"] = secondID; b["previousID"] = firstID }
            rows.append(a)
            if barrier {
                rows.append(["id": barrierID, "kind": "barrier", "reasonCode": "COMMENT_CHILD",
                    "start": firstStart + first.utf16.count, "length": gap.utf16.count, "expectedText": gap])
            }
            rows.append(b)
        }
        let context: [String: Any] = [
            "schemaVersion": 1, "file": "App.tsx", "version": 17, "engine": "expo",
            "sourceSHA256": digest(source), "compilerVersion": "original-fixture-compiler",
            "manifestSHA256": String(repeating: "6", count: 64), "appleTypesSHA256": String(repeating: "7", count: 64),
            "status": "supported", "properties": [], "unsupportedProperties": [],
            "selection": ["kind": "expo-jsx", "name": "Stack", "start": parentStart,
                          "length": parent.utf16.count, "provenance": provenance]
        ]
        let outline: [String: Any] = [
            "schemaVersion": 1, "file": "App.tsx", "version": 17, "engine": "expo",
            "sourceSHA256": digest(source), "status": "supported", "nodes": nodes, "unsupportedNodeCount": 0
        ]
        return (source, [
            "schemaVersion": 1, "status": "supported", "id": structureID, "parentID": parentID,
            "context": context, "outline": outline, "rows": rows,
            "slot": ["start": bodyStart, "length": bodyText.utf16.count, "expectedText": bodyText,
                     "type": "OriginalChildNode", "provenance": provenance,
                     "kind": mode == "self-closing" ? "self-closing" : "children"]
        ])
    }

    private func decode<T: Decodable>(_ value: [String: Any], as type: T.Type) throws -> T {
        try JSONDecoder().decode(type, from: JSONSerialization.data(withJSONObject: value, options: [.sortedKeys]))
    }

    private func preview(_ value: [String: Any], source: String, child: String,
                         action: MiniAppsVisualStructure.Action) throws -> MiniAppsVisualStructure.Change {
        try decode(value, as: MiniAppsVisualStructure.self).preview(childID: child, action: action,
            source: source, file: "App.tsx", version: 17, engine: "expo")
    }

    private func response(_ action: MiniAppsVisualStructure.Action) -> [String: Any] {
        let original = fixture(), text = original.source as NSString
        let removed = action == .remove
        let expected = removed ? second : first + separator + second
        let span = text.range(of: expected)
        let replacement = removed ? "" : second + separator + first
        let proposed = text.replacingCharacters(in: span, with: replacement)
        let caret = removed ? header.utf16.count + 1
            : action == .moveUp ? span.location + 1 : span.location + second.utf16.count + separator.utf16.count + 1
        var proposal: [String: Any] = [
            "schemaVersion": 1, "status": "proposed", "structureID": structureID, "parentID": parentID,
            "childID": action == .moveDown ? firstID : secondID, "action": action.rawValue,
            "start": span.location, "length": span.length, "expectedText": expected, "replacement": replacement,
            "caret": caret, "source": proposed, "sourceSHA256": digest(proposed)
        ]
        if !removed { proposal["neighborID"] = action == .moveUp ? firstID : secondID }
        return ["visualStructure": original.value, "visualStructureEdit": proposal]
    }

    private func validate(_ value: [String: Any], action: MiniAppsVisualStructure.Action = .moveUp)
        throws -> (source: String, caret: Int) {
        let original = fixture(), snapshot = try decode(original.value, as: MiniAppsVisualStructure.self)
        return try snapshot.validatedProposal(decode(value, as: MiniAppsVisualStructure.Response.self),
            childID: action == .moveDown ? firstID : secondID, action: action, source: original.source,
            file: "App.tsx", version: 17, engine: "expo")
    }

    @Test(arguments: [MiniAppsVisualStructure.Action.moveUp, .moveDown])
    func exactMovePreservesUnicodeAndSeparator(_ action: MiniAppsVisualStructure.Action) throws {
        let original = fixture(), target = action == .moveUp ? secondID : firstID
        let change = try preview(original.value, source: original.source, child: target, action: action)
        #expect(Array(change.expectedText.utf8) == Array((first + separator + second).utf8))
        #expect(Array(change.replacement.utf8) == Array((second + separator + first).utf8))
        let result = try validate(response(action), action: action)
        let expected = (original.source as NSString).replacingOccurrences(of: first + separator + second,
                                                                         with: second + separator + first)
        #expect(Array(result.source.utf8) == Array(expected.utf8))
        #expect(result.caret == change.caret)
        #expect(result.source.hasPrefix(header + opening + "\r\n  "))
        #expect(result.source.hasSuffix("\r\n</Stack>" + footer))
    }

    @Test func removeDeletesOnlyTheSelectedNestedSource() throws {
        let original = fixture()
        let change = try preview(original.value, source: original.source, child: secondID, action: .remove)
        #expect(Array(change.expectedText.utf8) == Array(second.utf8))
        #expect(change.replacement.isEmpty)
        let result = try validate(response(.remove), action: .remove)
        #expect(Array(result.source.utf8) == Array((header + opening + "\r\n  " + first + separator + "\r\n</Stack>" + footer).utf8))
        #expect(result.caret == header.utf16.count + 1)
    }

    @Test func requestContainsOnlyOriginalIdentitiesAndExplicitAction() throws {
        let original = fixture(), snapshot = try decode(original.value, as: MiniAppsVisualStructure.self)
        let request = try snapshot.editRequest(childID: secondID, action: .moveUp,
            source: original.source, file: "App.tsx", version: 17, engine: "expo")
        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(request)) as! [String: Any]
        #expect(Set(json.keys) == Set(["schemaVersion", "version", "sourceSHA256", "manifestSHA256",
            "appleTypesSHA256", "structureID", "parentID", "childID", "action", "neighborID"]))
        #expect(json["childID"] as? String == secondID)
        #expect(json["neighborID"] as? String == firstID)
        #expect(json["action"] as? String == "move-up")
        #expect(json["sourceSHA256"] as? String == digest(original.source))
    }

    @Test(arguments: ["source", "file", "version", "engine", "canonical"])
    func changedOpeningContextCannotProduceAnEdit(_ mutation: String) throws {
        let original = fixture(), snapshot = try decode(original.value, as: MiniAppsVisualStructure.self)
        let text = mutation == "source" ? original.source + " "
            : mutation == "canonical" ? original.source.precomposedStringWithCanonicalMapping : original.source
        #expect(throws: Error.self) {
            try snapshot.editRequest(childID: secondID, action: .remove, source: text,
                file: mutation == "file" ? "Other.tsx" : "App.tsx",
                version: mutation == "version" ? 18 : 17, engine: mutation == "engine" ? "nativescript" : "expo")
        }
    }

    @Test(arguments: ["duplicateID", "parentID", "nestedAsDirect", "span", "barrierNeighbor",
                      "barrierKind", "slotText", "provenance", "unicodeBoundary", "missingParent"])
    func malformedOriginalMetadataDoesNotGrantActions(_ mutation: String) throws {
        let original = fixture(barrier: mutation.hasPrefix("barrier"))
        var value = original.value
        var rows = value["rows"] as! [[String: Any]]
        var outline = value["outline"] as! [String: Any]
        var nodes = outline["nodes"] as! [[String: Any]]
        var slot = value["slot"] as! [String: Any]
        switch mutation {
        case "duplicateID": rows[1]["id"] = firstID
        case "parentID": value["parentID"] = firstID
        case "nestedAsDirect":
            let entry = nodes.first { $0["id"] as? String == nestedID }!
            rows[1]["id"] = nestedID; rows[1]["name"] = "Leaf"
            rows[1]["start"] = entry["start"]; rows[1]["length"] = entry["length"]
            rows[1]["expectedText"] = nested; rows[0]["nextID"] = nestedID
        case "span": rows[0]["start"] = (rows[0]["start"] as! Int) + 1
        case "barrierNeighbor": rows[0]["nextID"] = secondID
        case "barrierKind": rows[1]["reasonCode"] = "EXECUTABLE_CHILD"
        case "slotText": slot["expectedText"] = (slot["expectedText"] as! String) + " "
        case "provenance":
            var origin = slot["provenance"] as! [String: Any]; origin["sha256"] = "bad"; slot["provenance"] = origin
        case "unicodeBoundary":
            rows[1]["start"] = (original.source as NSString).range(of: "😀", options: .backwards).location + 1
            rows[1]["length"] = 1
        case "missingParent": nodes.removeFirst()
        default: Issue.record("Unknown fixture mutation")
        }
        outline["nodes"] = nodes; value["outline"] = outline; value["slot"] = slot; value["rows"] = rows
        let snapshot = try decode(value, as: MiniAppsVisualStructure.self)
        #expect(throws: Error.self) {
            try snapshot.validatedRows(source: original.source, file: "App.tsx", version: 17, engine: "expo")
        }
    }

    @Test(arguments: MiniAppsVisualStructure.Action.allCases)
    func opaqueChildrenAreReadOnlyForEveryAction(_ action: MiniAppsVisualStructure.Action) throws {
        let original = fixture(barrier: true), snapshot = try decode(original.value, as: MiniAppsVisualStructure.self)
        let rows = try snapshot.validatedRows(source: original.source, file: "App.tsx", version: 17, engine: "expo")
        #expect(rows[1].kind == "barrier")
        #expect(!rows[1].allows(action))
        #expect(rows[0].nextID == nil)
        #expect(rows[2].previousID == nil)
        #expect(throws: MiniAppsVisualStructure.Failure.invalidAction) {
            try snapshot.preview(childID: barrierID, action: action, source: original.source,
                file: "App.tsx", version: 17, engine: "expo")
        }
    }

    @Test(arguments: ["first-up", "last-down", "across-barrier"])
    func directChildMovementBoundariesAreEnforced(_ boundary: String) throws {
        let original = fixture(barrier: boundary == "across-barrier")
        let child = boundary == "last-down" ? secondID : firstID
        let action: MiniAppsVisualStructure.Action = boundary == "first-up" ? .moveUp : .moveDown
        #expect(throws: MiniAppsVisualStructure.Failure.invalidAction) {
            try preview(original.value, source: original.source, child: child, action: action)
        }
    }

    @Test(arguments: ["source", "digest", "start", "length", "expected", "replacement", "caret",
                      "action", "unknownAction", "child", "neighbor", "parent", "identity", "canonical"])
    func proposalMustBeTheExactRequestedSingleSpan(_ mutation: String) throws {
        var value = response(.moveUp), proposal = value["visualStructureEdit"] as! [String: Any]
        switch mutation {
        case "source":
            let source = (proposal["source"] as! String) + "\nexecuteSomething();"
            proposal["source"] = source; proposal["sourceSHA256"] = digest(source)
        case "digest": proposal["sourceSHA256"] = String(repeating: "0", count: 64)
        case "start": proposal["start"] = (proposal["start"] as! Int) + 1
        case "length": proposal["length"] = (proposal["length"] as! Int) - 1
        case "expected": proposal["expectedText"] = ""
        case "replacement": proposal["replacement"] = (proposal["replacement"] as! String) + " "
        case "caret": proposal["caret"] = (proposal["caret"] as! Int) + 1
        case "action": proposal["action"] = "remove"
        case "unknownAction": proposal["action"] = "duplicate"
        case "child": proposal["childID"] = firstID
        case "neighbor": proposal["neighborID"] = secondID
        case "parent": proposal["parentID"] = firstID
        case "identity": proposal["structureID"] = String(repeating: "0", count: 64)
        case "canonical": proposal["expectedText"] = (proposal["expectedText"] as! String).precomposedStringWithCanonicalMapping
        default: Issue.record("Unknown fixture mutation")
        }
        value["visualStructureEdit"] = proposal
        #expect(throws: Error.self) { try validate(value) }
    }

    @Test(arguments: ["compiler", "manifest", "appleTypes", "selectionDeclaration", "outlineMetadata", "rowSource"])
    func returnedSnapshotCannotRebaseTheOpeningMetadata(_ mutation: String) throws {
        var value = response(.moveUp), snapshot = value["visualStructure"] as! [String: Any]
        var context = snapshot["context"] as! [String: Any]
        switch mutation {
        case "compiler": context["compilerVersion"] = "different"
        case "manifest": context["manifestSHA256"] = String(repeating: "0", count: 64)
        case "appleTypes": context["appleTypesSHA256"] = String(repeating: "0", count: 64)
        case "selectionDeclaration":
            var selection = context["selection"] as! [String: Any]
            var origin = selection["provenance"] as! [String: Any]
            origin["sha256"] = String(repeating: "0", count: 64)
            selection["provenance"] = origin; context["selection"] = selection
        case "outlineMetadata":
            var outline = snapshot["outline"] as! [String: Any], nodes = outline["nodes"] as! [[String: Any]]
            nodes[0]["editablePropertyCount"] = 2
            outline["nodes"] = nodes; snapshot["outline"] = outline
        case "rowSource":
            var rows = snapshot["rows"] as! [[String: Any]]
            rows[0]["expectedText"] = (rows[0]["expectedText"] as! String).decomposedStringWithCanonicalMapping
            snapshot["rows"] = rows
        default: Issue.record("Unknown fixture mutation")
        }
        snapshot["context"] = context; value["visualStructure"] = snapshot
        #expect(throws: Error.self) { try validate(value) }
    }

    @Test func originalCompilerRejectionRemainsVisibleWithoutASourceMutation() throws {
        let payload: [String: Any] = ["visualStructure": fixture().value, "visualStructureEdit": [
            "schemaVersion": 1, "status": "rejected", "code": "MINIAPP_STRUCTURE_NEW_DIAGNOSTICS",
            "message": "The original parent requires children."
        ]]
        #expect(throws: MiniAppsVisualStructure.Failure.rejected("The original parent requires children.")) {
            try validate(payload)
        }
    }

    @Test(arguments: ["self-closing", "empty", "unsupported"])
    func emptyAndUnsupportedParentsRemainDistinct(_ mode: String) throws {
        var original = fixture(mode: mode)
        if mode == "unsupported" {
            original.value["status"] = "unsupported"
            original.value["reason"] = "Original children type unavailable."
            let snapshot = try decode(original.value, as: MiniAppsVisualStructure.self)
            #expect(throws: MiniAppsVisualStructure.Failure.unavailable("Original children type unavailable.")) {
                try snapshot.validatedRows(source: original.source, file: "App.tsx", version: 17, engine: "expo")
            }
        } else {
            let snapshot = try decode(original.value, as: MiniAppsVisualStructure.self)
            #expect(try snapshot.validatedRows(source: original.source, file: "App.tsx", version: 17, engine: "expo").isEmpty)
            #expect(throws: MiniAppsVisualStructure.Failure.invalidAction) {
                try snapshot.editRequest(childID: firstID, action: .remove, source: original.source,
                    file: "App.tsx", version: 17, engine: "expo")
            }
        }
    }

    @Test func identicalSourceIsAnUnchangedResult() throws {
        let original = fixture(identical: true)
        #expect(throws: MiniAppsVisualStructure.Failure.unchanged) {
            try preview(original.value, source: original.source, child: secondID, action: .moveUp)
        }
    }
}
