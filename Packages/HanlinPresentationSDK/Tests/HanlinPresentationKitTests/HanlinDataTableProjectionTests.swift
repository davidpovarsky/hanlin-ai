import Foundation
import Testing
@testable import HanlinPresentationKit

@Suite struct HanlinDataTableProjectionTests {
    private let columns = [HanlinDataTableColumn(id: "value", title: "Value", sourceIndex: 4)]
    private let locale = Locale(identifier: "en_US_POSIX")

    @Test func signedFractionalNumbersSortNumericallyAndTiesKeepInputOrder() {
        let rows = makeRows([.number(10), .number(-2.5), .number(2), .number(-10),
                             .number(0), .number(-0.0), .number(2)])
        let ascending = project(rows, direction: .ascending)
        #expect(ascending.rows.map(\.id) == ["3", "1", "4", "5", "2", "6", "0"])
        let descending = project(rows, direction: .descending)
        #expect(descending.rows.map(\.id) == ["0", "2", "6", "4", "5", "1", "3"])
        #expect(rows.map(\.sourceIndex) == Array(100..<107))
        #expect(rows[0].cells[0].sortValue == .number(10))
    }

    @Test func nullMissingAndNonfiniteValuesStayLastInBothDirections() {
        var rows = makeRows([.empty, .number(10), .number(.nan), .number(2),
                             .number(.infinity), .number(-.infinity)])
        rows.append(.init(id: "missing", sourceIndex: 300, cells: []))
        #expect(project(rows, direction: .ascending).rows.map(\.id)
            == ["3", "1", "0", "2", "4", "5", "missing"])
        #expect(project(rows, direction: .descending).rows.map(\.id)
            == ["1", "3", "0", "2", "4", "5", "missing"])
        #expect(rows[2].cells[0] == .empty)
        #expect(rows[4].cells[0].searchText.isEmpty)
    }

    @Test func textSortIsNaturalAndFoldedEqualTextRemainsStable() {
        let rows = makeRows([.string("café"), .string("CAFE"), .string("item10"), .string("item2")])
        #expect(project(rows, direction: .ascending).rows.map(\.id) == ["0", "1", "3", "2"])
        #expect(project(rows, direction: .descending).rows.map(\.id) == ["2", "3", "0", "1"])
    }

    @Test func mixedTypesHaveConsistentOrderingWithoutStringifyingNumbers() {
        let rows = makeRows([.string("2"), .bool(true), .number(10), .bool(false), .empty, .number(2)])
        #expect(project(rows, direction: .ascending).rows.map(\.id) == ["5", "2", "3", "1", "0", "4"])
        #expect(project(rows, direction: .descending).rows.map(\.id) == ["0", "1", "3", "2", "5", "4"])
    }

    @Test func unicodeSearchSupportsHebrewNiqqudAccentsWidthAndEmoji() throws {
        let rows = makeRows([.string("שָׁלוֹם café ＡＢＣ 👩🏽‍💻"), .string("שלום אחר"), .string("Other Café")])
        for identifier in ["en_US", "he_IL"] {
            let result = HanlinDataTableProjection(columns: columns, rows: rows,
                query: "שלום CAFE abc 👩🏽‍💻", locale: Locale(identifier: identifier))
            #expect(result.rows.map(\.id) == ["0"])
            let matched = try #require(result.rows.first)
            #expect(matched.cells[0].searchText == "שָׁלוֹם café ＡＢＣ 👩🏽‍💻")
        }
        #expect(HanlinDataTableProjection(columns: columns, rows: rows, query: "\n \t ").rows == rows)
    }

    @Test func queryTermsCanMatchDifferentCellsAndNeverMatchHiddenPayloadJSON() {
        let twoColumns = columns + [.init(id: "detail", title: "Detail", sourceIndex: 9)]
        let secretPayload: PresentationValue = .object(["action": .string("private_dispatch_name")])
        let rows = [HanlinDataTableRow(id: "real", sourceIndex: 7, cells: [
            .init(.string("ירושלים")), .init(.string("North office"))
        ]), .init(id: "opaque", sourceIndex: 8, cells: [
            .init(scalar: secretPayload), .init(scalar: .array([.string("hidden_array_value")]))
        ])]
        #expect(HanlinDataTableProjection(columns: twoColumns, rows: rows,
            query: "OFFICE ירושלים", locale: locale).rows.map(\.id) == ["real"])
        for query in ["private_dispatch_name", "action", "hidden_array_value"] {
            #expect(HanlinDataTableProjection(columns: twoColumns, rows: rows,
                query: query, locale: locale).rows.isEmpty)
        }
        #expect(rows[1].cells.allSatisfy { $0 == .empty })
    }

    @Test func allRowsRemainReachableAcrossPagesWithOriginalIdentityAndIndices() {
        let rows = (0..<101).map { index in
            HanlinDataTableRow(id: "source-\(index)", sourceIndex: 1000 + index,
                cells: [.init(.number(Double(100 - index)))])
        }
        var visited: [HanlinDataTableRow] = []
        for page in 0..<6 {
            let result = HanlinDataTableProjection(columns: columns, rows: rows,
                sort: .init(columnID: "value", direction: .ascending), pageIndex: page, pageSize: 20)
            #expect(result.totalRowCount == 101 && result.filteredRowCount == 101)
            #expect(result.pageCount == 6 && result.pageIndex == page)
            #expect(result.rows.count == (page == 5 ? 1 : 20))
            visited += result.rows
        }
        #expect(visited == Array(rows.reversed()))
        #expect(Set(visited.map(\.id)).count == rows.count)
        #expect(visited.first?.sourceIndex == 1100 && visited.last?.sourceIndex == 1000)
    }

    @Test func filteredAndChangedDataClampPagesWithoutDroppingLastRow() {
        let rows = makeRows([.string("keep A"), .string("other"), .string("keep B"), .string("keep C")])
        let result = HanlinDataTableProjection(columns: columns, rows: rows,
            query: "keep", pageIndex: Int.max, pageSize: 2, locale: locale)
        #expect(result.totalRowCount == 4 && result.filteredRowCount == 3)
        #expect(result.pageIndex == 1 && result.pageCount == 2)
        #expect(result.visibleRange == 2..<3 && result.rows.map(\.id) == ["3"])
        let changed = HanlinDataTableProjection(columns: columns, rows: Array(rows.prefix(1)),
            query: "keep", pageIndex: result.pageIndex, pageSize: 2, locale: locale)
        #expect(changed.pageIndex == 0 && changed.pageCount == 1 && changed.rows == Array(rows.prefix(1)))
    }

    @Test func paginationHandlesEmptyNegativeAndExtremeInputsWithoutOverflow() {
        let rows = makeRows([.number(2), .number(10), .number(100)])
        let huge = HanlinDataTableProjection(columns: columns, rows: rows, pageIndex: Int.max, pageSize: Int.max)
        #expect(huge.rows == rows && huge.pageCount == 1 && huge.pageIndex == 0)
        let invalidSize = HanlinDataTableProjection(columns: columns, rows: rows, pageIndex: -10, pageSize: Int.min)
        #expect(invalidSize.pageSize == 1 && invalidSize.rows == Array(rows.prefix(1)))
        let empty = HanlinDataTableProjection(columns: columns, rows: rows, query: "not present", pageIndex: Int.max)
        #expect(empty.rows.isEmpty && empty.pageIndex == 0 && empty.pageCount == 0 && empty.visibleRange.isEmpty)
        #expect(HanlinDataTableProjection(columns: [], rows: []).validationError == nil)
    }

    @Test func removedSortColumnRestoresInputOrderAndRaggedRowsRemainPresent() {
        let rows = [HanlinDataTableRow(id: "tail", sourceIndex: 900, cells: []),
                    .init(id: "head", sourceIndex: 2, cells: [.init(.number(3))])]
        let result = HanlinDataTableProjection(columns: columns, rows: rows,
            sort: .init(columnID: "removed", direction: .descending))
        #expect(result.sort == nil && result.rows == rows)
        #expect(result.validationError == nil && result.totalRowCount == 2)
    }

    @Test func invalidIdentitiesAndUnrenderableExtraCellsAreExplicitErrors() {
        let row = HanlinDataTableRow(id: "row", sourceIndex: 0, cells: [.init(.string("visible"))])
        let invalidRows: [[HanlinDataTableRow]] = [
            [row, row],
            [row, .init(id: "different", sourceIndex: 0, cells: [])],
            [.init(id: "", sourceIndex: 0, cells: [])],
            [.init(id: "negative", sourceIndex: -1, cells: [])],
            [.init(id: "overflow", sourceIndex: Int.max, cells: [])]
        ]
        for rows in invalidRows {
            let result = HanlinDataTableProjection(columns: columns, rows: rows)
            #expect(result.validationError == .invalidRowIdentity && result.rows.isEmpty)
            #expect(result.totalRowCount == rows.count)
        }
        #expect(HanlinDataTableProjection(columns: columns + columns, rows: [row]).validationError == .invalidColumnIdentity)
        #expect(HanlinDataTableProjection(columns: [], rows: [row]).validationError == .cellsWithoutColumns)
        #expect(HanlinDataTableProjection(columns: columns, rows: [
            .init(id: "extra", sourceIndex: 0, cells: [.empty, .init(.string("must not disappear"))])
        ]).validationError == .cellsWithoutColumns)
    }

    private func makeRows(_ values: [HanlinDataTableValue]) -> [HanlinDataTableRow] {
        values.enumerated().map { offset, value in
            .init(id: String(offset), sourceIndex: 100 + offset, cells: [.init(value)])
        }
    }

    private func project(_ rows: [HanlinDataTableRow], direction: HanlinDataTableSort.Direction) -> HanlinDataTableProjection {
        .init(columns: columns, rows: rows, sort: .init(columnID: "value", direction: direction), locale: locale)
    }
}
