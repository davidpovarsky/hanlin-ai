import Foundation
import CryptoKit
import Testing
@testable import HanlinMiniApps

@Suite("Studio component outline selection")
struct MiniAppsComponentOutlineTests {
    private let source = "const before = \"😀\"; const view = <Group><Label title=\"é\"/></Group>;"

    private func fixture(_ source: String? = nil) -> [String: Any] {
        let text = source ?? self.source
        let original = text as NSString
        let outerStart = original.range(of: "<Group>").location
        let childStart = original.range(of: "<Label").location
        let childEnd = original.range(of: "/>").location + 2
        let outerEnd = original.range(of: "</Group>").location + "</Group>".utf16.count
        let shared: [String: Any] = [
            "kind": "expo-jsx", "packageName": "@outline/components",
            "packageVersion": "1.0.0-fixture", "unsupportedPropertyCount": 0
        ]
        var outer = shared
        outer.merge(["id": String(repeating: "a", count: 64), "name": "Group",
                     "start": outerStart, "length": outerEnd - outerStart,
                     "selectionStart": outerStart + 1, "editablePropertyCount": 0]) { _, value in value }
        var child = shared
        child.merge(["id": String(repeating: "b", count: 64), "name": "Label",
                     "start": childStart, "length": childEnd - childStart,
                     "selectionStart": childStart + 1, "editablePropertyCount": 1,
                     "parentID": outer["id"]!]) { _, value in value }
        return [
            "schemaVersion": 1, "file": "App.tsx", "version": 7, "engine": "expo",
            "sourceSHA256": digest(text), "status": "supported", "unsupportedNodeCount": 0,
            "nodes": [outer, child]
        ]
    }

    private func decode(_ value: [String: Any]) throws -> MiniAppsComponentOutline {
        try JSONDecoder().decode(MiniAppsComponentOutline.self, from: JSONSerialization.data(withJSONObject: value))
    }

    private func digest(_ text: String) -> String {
        SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    @Test func nativeTreeAndCaretKeepTheOriginalUnicodeSource() throws {
        let value = try decode(fixture())
        let tree = try value.tree(source: source, file: "App.tsx", version: 7, engine: "expo")
        #expect(tree.count == 1)
        #expect(tree[0].entry.name == "Group")
        let child = try #require(tree[0].children?.first)
        #expect(child.entry.name == "Label")
        let selected = try value.selection(for: child.id, source: source, file: "App.tsx", version: 7, engine: "expo")
        #expect(selected.location == (source as NSString).range(of: "Label").location)
        #expect(selected.length == 0)
        #expect(source.utf8.elementsEqual(self.source.utf8))
    }

    @Test func searchKeepsMatchingDescendantsAndTheirParents() throws {
        let value = try decode(fixture())
        let tree = try value.tree(source: source, file: "App.tsx", version: 7, engine: "expo")
        let match = try #require(tree[0].matching("label"))
        #expect(match.entry.name == "Group")
        #expect(match.children?.map(\.entry.name) == ["Label"])
        #expect(tree[0].matching("absent") == nil)
        #expect(tree[0].matching("   ")?.children?.count == 1)
    }

    @Test(arguments: ["source", "file", "version", "engine"])
    func staleSnapshotsCannotMoveTheCaret(difference: String) throws {
        let value = try decode(fixture())
        let changedSource = difference == "source" ? source.replacingOccurrences(of: "é", with: "e\u{301}") : source
        #expect(throws: MiniAppsComponentOutline.Failure.staleSource) {
            try value.selection(for: String(repeating: "b", count: 64),
                source: changedSource, file: difference == "file" ? "Other.tsx" : "App.tsx",
                version: difference == "version" ? 8 : 7,
                engine: difference == "engine" ? "nativescript" : "expo")
        }
    }

    @Test func canonicallyEqualFileNamesStillUseExactBytes() throws {
        var payload = fixture()
        payload["file"] = "é.tsx"
        let value = try decode(payload)
        #expect(throws: MiniAppsComponentOutline.Failure.staleSource) {
            try value.tree(source: source, file: "e\u{301}.tsx", version: 7, engine: "expo")
        }
    }

    @Test(arguments: ["negative", "overflow", "caretOutside", "surrogate", "duplicate", "parent",
                      "cycle", "wrongKind", "negativeCount", "missingParent"])
    func malformedNavigationCannotSelectUnrelatedSource(fault: String) throws {
        var payload = fixture()
        var entries = try #require(payload["nodes"] as? [[String: Any]])
        switch fault {
        case "negative": entries[1]["start"] = -1
        case "overflow": entries[1]["length"] = Int.max
        case "caretOutside": entries[1]["selectionStart"] = source.utf16.count
        case "surrogate":
            let location = (source as NSString).range(of: "😀").location
            entries[0]["start"] = location + 1
            entries[0]["selectionStart"] = location + 1
            entries[0]["length"] = 1
        case "duplicate": entries[1]["id"] = entries[0]["id"]
        case "parent": entries[1]["parentID"] = String(repeating: "c", count: 64)
        case "cycle": entries[0]["parentID"] = entries[1]["id"]
        case "wrongKind": entries[1]["kind"] = "nativescript-property"
        case "negativeCount": entries[1]["editablePropertyCount"] = -1
        case "missingParent": entries[1].removeValue(forKey: "parentID")
        default: Issue.record("Unexpected test parameter")
        }
        payload["nodes"] = entries
        let value = try decode(payload)
        #expect(throws: MiniAppsComponentOutline.Failure.invalidOutline) {
            try value.tree(source: source, file: "App.tsx", version: 7, engine: "expo")
        }
    }

    @Test func missingComponentCannotMoveTheCaret() throws {
        let value = try decode(fixture())
        #expect(throws: MiniAppsComponentOutline.Failure.unknownComponent) {
            try value.selection(for: String(repeating: "c", count: 64),
                source: source, file: "App.tsx", version: 7, engine: "expo")
        }
    }

    @Test func unsupportedAndEmptyResultsRemainDifferent() throws {
        var payload = fixture()
        payload["nodes"] = []
        let empty = try decode(payload)
        #expect(try empty.tree(source: source, file: "App.tsx", version: 7, engine: "expo").isEmpty)
        payload["status"] = "unsupported"
        let unsupported = try decode(payload)
        #expect(throws: MiniAppsComponentOutline.Failure.unavailable) {
            try unsupported.tree(source: source, file: "App.tsx", version: 7, engine: "expo")
        }
    }

    @Test func nativeScriptAssignmentsAreAFlatSourceList() throws {
        let text = "view.padding = 8;\nview.text = \"שלום\";"
        var payload = fixture()
        payload["engine"] = "nativescript"
        payload["sourceSHA256"] = digest(text)
        payload["file"] = "index.ts"
        payload["nodes"] = [
            ["id": String(repeating: "a", count: 64), "kind": "nativescript-property",
             "name": "StackLayout", "start": 0, "length": 16, "selectionStart": 5,
             "packageName": "@outline/components", "packageVersion": "1.0.0-fixture",
             "editablePropertyCount": 1, "unsupportedPropertyCount": 0]
        ]
        let value = try decode(payload)
        #expect(try value.selection(for: String(repeating: "a", count: 64),
            source: text, file: "index.ts", version: 7, engine: "nativescript").location == 5)
    }
}
