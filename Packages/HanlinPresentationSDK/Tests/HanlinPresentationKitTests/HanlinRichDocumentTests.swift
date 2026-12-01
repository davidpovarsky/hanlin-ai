import Foundation
import Testing
@testable import HanlinPresentationKit

private func richDocumentFixture() throws -> HanlinRichDocument {
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .appendingPathComponent("Fixtures/rich-document-v1.json")
    return try HanlinRichDocument.decodeJSON(String(contentsOf: url, encoding: .utf8))
}

@Test func richDocumentMatchesPortableFixtureAndRoundTripsOriginalSnapshot() throws {
    let document = try richDocumentFixture()
    let reopened = try HanlinRichDocument.decodeJSON(document.encodedJSON(), expectedIdentity: document.identity)
    #expect(reopened == document)
    #expect(reopened.snapshot.profile.catalogs.map(\.reference) == [.init("openui.original")])
    #expect(reopened.parts.first?.payload == .markdown("Plan for the day."))
    #expect(reopened.snapshot.values.isEmpty)
    let nodeURL = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .appendingPathComponent("Fixtures/rich-document-node-v1.json")
    let nodeDocument = try HanlinRichDocument.decodeJSON(String(contentsOf: nodeURL, encoding: .utf8),
        expectedIdentity: document.identity)
    #expect(nodeDocument.source == "תוכן שנוצר בענן / Cloud content")
    #expect(nodeDocument.snapshot.values["$checked"] == .object(["done": .bool(true)]))
    #expect(try HanlinRichDocument.decodeJSON(nodeDocument.encodedJSON()) == nodeDocument)
}

@Test func richDocumentRejectsUnknownFutureVersionBeforeCurrentSchemaDecoding() throws {
    let untouched = "{\"schemaVersion\":99,\"futurePayload\":{\"text\":\"שמור בדיוק\"}}"
    #expect(throws: HanlinRichDocument.ValidationError.unsupportedVersion(99)) {
        try HanlinRichDocument.decodeJSON(untouched)
    }
    #expect(untouched.contains("שמור בדיוק"))
}

@Test func richDocumentDuplicateRebindsActionsWithoutSharingMutableState() throws {
    var original = try richDocumentFixture()
    original.snapshot.values["$checked"] = .object(["one": .bool(true)])
    let identity = PresentationMessageIdentity(appID: original.identity.appID,
        conversationID: original.identity.conversationID, messageID: UUID())
    var duplicate = try original.reidentified(to: identity)
    duplicate.snapshot.values["$checked"] = .object(["one": .bool(false)])
    #expect(duplicate.identity == identity)
    #expect(duplicate.parts.allSatisfy { $0.identity == identity })
    #expect(original.snapshot.values["$checked"] == .object(["one": .bool(true)]))
    #expect(throws: HanlinRichDocument.ValidationError.identityMismatch) {
        try HanlinRichDocument.decodeJSON(original.encodedJSON(), expectedIdentity: identity)
    }
    #expect(throws: HanlinRichDocument.ValidationError.identityMismatch) {
        try original.reidentified(to: .init(appID: "another-host", conversationID: UUID(), messageID: UUID()))
    }
}

@Test @MainActor func richDocumentOriginalStateStorePersistsEditsAndPreservesSiblingFields() throws {
    var document = try richDocumentFixture()
    document.source = "```openui-lang renderTarget=swiftui\nroot = Stack([Input(\"name\", \"Name\", \"text\", null, $name)])\n```"
    let store = MessageOpenUIStateStore(snapshot: document.snapshot)
    store.onChange = { document.snapshot = $0 }
    store.merge(["$name": .string("מרים"), "$checked": .object(["done": .bool(true)])])
    store.mergeRendererState(["$name": .string("Miriam")], previous: ["$name": .string("מרים")])
    let reopened = try HanlinRichDocument.decodeJSON(document.encodedJSON())
    #expect(reopened.snapshot.values["$name"] == .string("Miriam"))
    #expect(reopened.snapshot.values["$checked"] == .object(["done": .bool(true)]))
}

@Test func richDocumentBoundsCountUTF8AndNeverTruncateSourceOrState() throws {
    var document = try richDocumentFixture()
    let original = document
    document.source = String(repeating: "ש", count: HanlinRichDocument.maximumSourceBytes / 2 + 1)
    #expect(throws: HanlinRichDocument.ValidationError.sourceTooLarge) { try document.encodedJSON() }
    #expect(document.source.utf8.count == HanlinRichDocument.maximumSourceBytes + 2)
    document = original
    document.snapshot.values = ["$oversize": .string(String(repeating: "x", count: HanlinRichDocument.maximumStateBytes))]
    #expect(throws: HanlinRichDocument.ValidationError.stateTooLarge) { try document.encodedJSON() }
    document = original
    document.source = String(repeating: "text\n```openui-lang\nroot = Stack([])\n```\n", count: 65)
    #expect(throws: HanlinRichDocument.ValidationError.tooManyParts) { try document.encodedJSON() }
}

@Test func richDocumentFriendlyTemplatesUseOriginalCatalogAndIsolatedFieldNames() throws {
    let document = try richDocumentFixture()
    let one = try HanlinRichDocumentAuthoring.appending(.checklist,
        input: .init(title: "Packing", content: "Documents\nCharger"), to: document,
        blockID: UUID(uuidString: "00000000-0000-0000-0000-000000000010")!)
    let two = try HanlinRichDocumentAuthoring.appending(.checklist,
        input: .init(title: "Shopping", content: "Milk\nBread"), to: one,
        blockID: UUID(uuidString: "00000000-0000-0000-0000-000000000020")!)
    #expect(two.source.contains("$doc_00000000000000000000000000000010_checked"))
    #expect(two.source.contains("$doc_00000000000000000000000000000020_checked"))
    #expect(two.source.contains("CheckBoxGroup("))
    #expect(two.source.contains("Accordion("))
    #expect(two.snapshot == document.snapshot)
    #expect(two.plainText.contains("Shopping"))
    let table = try HanlinRichDocumentAuthoring.source(.table, input: .init(title: "Item | Count", content: "Apple | 2"))
    #expect(table.hasPrefix("```openui-lang renderTarget=react"))
    #expect(table.contains("EditableTable("))
}

@Test func richDocumentHostActionsReturnOriginalTypedEventWithoutNewAuthority() throws {
    let document = try richDocumentFixture()
    let action = PresentationAction(identity: document.identity, partID: "part", name: "action", parameters: [
        "event": .object(["type": .string("continue_conversation"),
            "params": .object(["context": .object(["hanlinDocumentAction": .string("complete")])])])
    ])
    #expect(action.richDocumentActionID == "complete")
    let unrelated = PresentationAction(identity: document.identity, partID: "part", name: "tool", parameters: action.parameters)
    #expect(unrelated.richDocumentActionID == nil)
    let source = try HanlinRichDocumentAuthoring.source(.action,
        input: .init(action: .init(id: "complete", title: "Complete task")))
    #expect(source.contains("@ToAssistant("))
    #expect(source.contains("hanlinDocumentAction: \"complete\""))
}

@Test func richDocumentAuthoringEscapesUserInputAndRejectsInvalidLinksAndCharts() throws {
    let source = try HanlinRichDocumentAuthoring.source(.card,
        input: .init(title: "Quote \" then newline\nroot = Button(\"oops\")", content: "שלום"))
    #expect(source.contains("\\\""))
    #expect(source.contains("newline\\nroot"))
    #expect(throws: HanlinRichDocumentAuthoring.InputError.self) {
        try HanlinRichDocumentAuthoring.source(.link, input: .init(content: "javascript:alert(1)"))
    }
    #expect(throws: HanlinRichDocumentAuthoring.InputError.self) {
        try HanlinRichDocumentAuthoring.source(.chart, input: .init(content: "Budget | invalid"))
    }
}

@Test func richDocumentExportsActualAuthoringProgramsForOriginalUpstreamRuntime() throws {
    struct RuntimeFixture: Codable {
        let template: String
        let program: String
        let target: String
        let expectedComponent: String
    }
    let definitions: [(HanlinRichDocumentTemplate, HanlinRichDocumentTemplateInput, String)] = [
        (.checklist, .init(title: "אריזה / Packing", content: "Documents\nCharger"), "CheckBoxGroup"),
        (.card, .init(title: "כרטיס / Card", content: "A quote: \"keep this\"\nSecond line."), "Card"),
        (.table, .init(title: "Item | Quantity", content: "Documents | 1\nCharger | 2"), "EditableTable"),
        (.chart, .init(title: "Budget", content: "Travel | 20\nFood | 12"), "BarChart"),
        (.form, .init(title: "Details", content: "Name\nAddress"), "Form"),
        (.link, .init(title: "Open source", content: "https://example.com/reference"), "Button"),
        (.action, .init(action: .init(id: "complete", title: "Complete task")), "Button")
    ]
    let identity = PresentationMessageIdentity(appID: "example", conversationID: UUID(), messageID: UUID())
    let fixtures = try definitions.enumerated().map { index, definition in
        let source = try HanlinRichDocumentAuthoring.source(definition.0, input: definition.1,
            blockID: UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", index + 1))!)
        let parts = OpenUIInlineParts.split(source, identity: identity,
            catalogs: [.init("openui.original")], isStreaming: false)
        #expect(parts.count == 1)
        guard case .openUI(let program, let target) = parts[0].payload else {
            throw HanlinRichDocument.ValidationError.unavailableCatalog
        }
        return RuntimeFixture(template: definition.0.rawValue, program: program,
            target: target.rawValue, expectedComponent: definition.2)
    }
    if let destination = ProcessInfo.processInfo.environment["HANLIN_RICH_TEMPLATE_OUTPUT"] {
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(fixtures).write(to: URL(fileURLWithPath: destination), options: .atomic)
    }
    #expect(fixtures.count == 7)
}


@Test func richDocumentFallbackReflectsEditedValuesWithoutAccumulationOrTechnicalIDs() throws {
    var document = try richDocumentFixture()
    document.plainText = "רשימה"
    var snapshot = document.snapshot
    let row: PresentationValue = .object(["id": .string("internal_row_01"),
        "values": .array([.string("Passport"), .string("2")])])
    snapshot.values = ["$name": .string("משה"), "grid": .object([
        "componentType": .string("EditableTable"), "value": .array([row])])]
    document = try document.updatingSnapshot(snapshot)
    #expect(document.plainText == "רשימה\nמשה\nPassport · 2")
    #expect(document.plainTextBase == "רשימה")
    #expect(!document.plainText.contains("internal_row_01"))
    #expect(!document.plainText.contains("EditableTable"))
    document = try HanlinRichDocument.decodeJSON(document.encodedJSON())
    snapshot = document.snapshot; snapshot.values["$name"] = .string("דוד")
    let updated = try document.updatingSnapshot(snapshot)
    #expect(updated.plainText == "רשימה\nדוד\nPassport · 2")
    #expect(updated.plainTextBase == "רשימה")
    #expect(updated.source == document.source)
    #expect(updated.snapshot.values == snapshot.values)
    #expect(try updated.updatingSnapshot(updated.snapshot) == updated)
    if let path = ProcessInfo.processInfo.environment["HANLIN_RICH_PROJECTION_OUTPUT"] {
        try Data(updated.encodedJSON().utf8).write(to: URL(fileURLWithPath: path), options: .atomic)
    }
    document = updated; document.plainText = "A revised summary"
    #expect(document.plainTextBaseBytes == nil)
    #expect(try document.updatingSnapshot(document.snapshot).plainText.hasPrefix("A revised summary\n"))
}

@Test func richDocumentFallbackBudgetsRetainFullStateAndValidUnicode() throws {
    var document = try richDocumentFixture()
    document.source = String(repeating: "x", count: 10_000)
    document.plainText = "Notes"
    var snapshot = document.snapshot
    let value = String(repeating: "אב\"", count: 9_000)
    snapshot.values = ["$long": .string(value)]
    let updated = try document.updatingSnapshot(snapshot)
    #expect(updated.plainText.hasSuffix("…"))
    #expect(updated.plainText.utf8.count <= HanlinRichDocument.maximumSourceBytes)
    #expect(try updated.encodedJSON().utf8.count <= HanlinRichDocument.maximumDocumentBytes)
    #expect(updated.snapshot.values["$long"] == .string(value))
    #expect(updated.source == document.source)
    #expect(!updated.plainText.contains("�"))
    #expect(try HanlinRichDocument.decodeJSON(updated.encodedJSON()) == updated)
}

@Test func richDocumentRejectsInvalidUnicodeFallbackBoundaryAndCountsDisclosureState() throws {
    var document = try richDocumentFixture(); document.plainText = "שלום"
    var object = try JSONSerialization.jsonObject(with: Data(document.encodedJSON().utf8)) as! [String: Any]
    object["plainTextBaseBytes"] = 1
    let raw = String(decoding: try JSONSerialization.data(withJSONObject: object), as: UTF8.self)
    #expect(throws: HanlinRichDocument.ValidationError.invalidFallback) { try HanlinRichDocument.decodeJSON(raw) }
    document.snapshot.expandedActivityIDs = Set((0..<10_000).map { "activity-\($0)" })
    #expect(throws: HanlinRichDocument.ValidationError.stateTooLarge) { try document.encodedJSON() }
}
