#if canImport(SwiftUI) && canImport(Charts) && (canImport(UIKit) || canImport(AppKit))
import Foundation
import Testing
import HanlinPresentationKit
@testable import HanlinRichUI

@MainActor
@Suite struct OpenUINativeDataTableTests {
    @Test func raggedOriginalColumnsKeepSourcePositionsAndEveryRow() {
        let source: [PresentationValue] = [
            column(id: "first", label: "ראשון", data: [.number(10)]),
            .null,
            column(id: "last", label: "Last", data: [.string("A"), .string("B"), .string("C")])
        ]
        let input = NativeOpenUINode.dataTableInput(columns: source, tableID: "table")
        #expect(input.columns.map(\.sourceIndex) == [0, 2])
        #expect(input.columns.map(\.id) == ["table/column/0", "table/column/2"])
        #expect(input.rows.count == 3)
        #expect(input.rows.map(\.sourceIndex) == [0, 1, 2])
        #expect(input.rows[2].cells == [.empty, .init(.string("C"))])
        #expect(NativeOpenUINode.dataTableValue(columns: source, row: 2, column: 2) == .string("C"))
        #expect(NativeOpenUINode.dataTableValue(columns: source, row: 2, column: 0) == nil)
    }

    @Test func sortingFilteringAndPagingResolveTheSameOriginalRichActionAndBinding() throws {
        let action: PresentationValue = .object(["id": .string("original-action"), "typeName": .string("Button"),
            "enabled": .bool(true), "props": .object(["label": .string("פתיחה"),
                "action": .object(["type": .string("continue_conversation"), "params": .object(["key": .string("must-remain-original")])])])])
        let field: PresentationValue = .object(["id": .string("original-field"), "typeName": .string("Input"),
            "enabled": .bool(true), "props": .object(["name": .string("name"), "binding": .string("$original"),
                "defaultValue": .string("hidden-field-default")])])
        let source = [column(id: "number", label: "Value", data: [.number(10), .number(2)]),
                      column(id: "rich", label: "Action", data: [action, .array([field, action])])]
        let input = NativeOpenUINode.dataTableInput(columns: source, tableID: "original-table")
        let projection = HanlinDataTableProjection(columns: input.columns, rows: input.rows,
            query: "פתיחה", sort: .init(columnID: input.columns[0].id, direction: .ascending), pageSize: 1)
        let row = try #require(projection.rows.first)
        #expect(row.id == "original-table/row/1" && row.sourceIndex == 1)
        let richColumn = try #require(input.columns.first { $0.sourceIndex == 1 })
        let rendered = NativeOpenUINode.dataTableValue(columns: source, row: row.sourceIndex, column: richColumn.sourceIndex)
        #expect(rendered == .array([field, action]), "The shipping children(_:) receives the unchanged evaluator payload")
        #expect(projection.pageCount == 2 && projection.totalRowCount == 2)
        #expect(HanlinDataTableProjection(columns: input.columns, rows: input.rows,
            query: "hidden-field-default").rows.isEmpty)
        #expect(HanlinDataTableProjection(columns: input.columns, rows: input.rows,
            query: "must-remain-original").rows.isEmpty)
    }

    @Test func metadataIncludesKnownVisibleLabelsWithoutRawObjectsOrHiddenProperties() {
        let value: PresentationValue = .array([
            .object(["typeName": .string("Text"), "props": .object(["value": .string("Visible"), "subtext": .string("תיאור")])]),
            .object(["typeName": .string("Button"), "props": .object(["label": .string("Continue"), "url": .string("secret-url")])]),
            .object(["typeName": .string("Paragraph"), "props": .object(["text": .string("[Label](https://example.invalid/hidden-target)")])]),
            .object(["secret": .string("opaque-value")]),
            .object(["typeName": .string("FutureComponent"), "props": .object(["text": .string("unrendered-value")])])
        ])
        #expect(NativeOpenUINode.dataTableCell(value).searchText == "Visible תיאור Continue Label")
        #expect(NativeOpenUINode.dataTableCell(.object(["text": .string("raw-json")])) == .empty)
    }

    @Test func replayKeepsColumnAndRowIDsAndMalformedIndicesNeverReadAnotherCell() {
        let source = [column(id: "", label: "A", data: [.bool(true), .null])]
        let first = NativeOpenUINode.dataTableInput(columns: source, tableID: "stable")
        let replay = NativeOpenUINode.dataTableInput(columns: source, tableID: "stable")
        #expect(first.columns == replay.columns && first.rows == replay.rows)
        #expect(first.columns[0].id == "stable/column/0")
        #expect(NativeOpenUINode.dataTableValue(columns: source, row: -1, column: 0) == nil)
        #expect(NativeOpenUINode.dataTableValue(columns: source, row: 0, column: Int.max) == nil)
        #expect(NativeOpenUINode.dataTableValue(columns: source, row: Int.max, column: 0) == nil)
    }

    @Test func repeatedOriginalColumnOccurrencesRemainVisibleWithoutRewritingPayloadIDs() {
        let rich: PresentationValue = .object(["id": .string("unchanged-cell-id"), "typeName": .string("Button"),
            "enabled": .bool(true), "props": .object(["label": .string("Continue"), "hasAction": .bool(true)])])
        let sharedColumn = column(id: "same-column-id", label: "Repeated", data: [rich])
        let source = [sharedColumn, sharedColumn]
        let input = NativeOpenUINode.dataTableInput(columns: source, tableID: "repeat")
        #expect(input.columns.count == 2 && input.columns.map(\.sourceIndex) == [0, 1])
        #expect(Set(input.columns.map(\.id)).count == 2)
        let projection = HanlinDataTableProjection(columns: input.columns, rows: input.rows, query: "Continue")
        #expect(projection.validationError == nil && projection.rows.count == 1)
        for column in input.columns {
            #expect(NativeOpenUINode.dataTableValue(columns: source, row: 0, column: column.sourceIndex) == rich)
        }
    }

    private func column(id: String, label: String, data: [PresentationValue]) -> PresentationValue {
        .object(["id": .string(id), "typeName": .string("TableColumn"),
                 "props": .object(["label": .string(label), "data": .array(data)])])
    }
}
#endif
