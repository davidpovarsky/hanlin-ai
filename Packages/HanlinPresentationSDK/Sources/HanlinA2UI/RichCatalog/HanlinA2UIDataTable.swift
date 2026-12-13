#if canImport(SwiftUI)
import A2UICore
import A2UISwiftUI
import HanlinLocalization
import HanlinPresentationKit
import HanlinRichUI
import SwiftUI

/// Projects display metadata only. Original Nodes remain the cell payloads, so
/// local sorting/filtering/paging never rewrites binding or action identities.
@MainActor
struct HanlinA2UIDataTableContent {
    enum Cell {
        case scalar(HanlinDataTableCell)
        case child(Node)

        var metadata: HanlinDataTableCell {
            switch self {
            case let .scalar(value): value
            case .child: .empty
            }
        }
    }

    let columns: [HanlinDataTableColumn]
    let rows: [HanlinDataTableRow]
    let cells: [[Cell]]
    let pageSize: Int

    init?(node: Node) {
        guard let rawColumns = node.array(for: "columns"),
              let rawRows = node.array(for: "rows") else { return nil }
        var columns: [HanlinDataTableColumn] = []
        for (index, value) in rawColumns.enumerated() {
            guard let column = value as? ResolvedDictionary,
                  let id = column.string(for: "id"),
                  let title = column.string(for: "title") else { return nil }
            columns.append(.init(id: id, title: title, sourceIndex: index))
        }
        var rows: [HanlinDataTableRow] = []
        var cells: [[Cell]] = []
        for (index, value) in rawRows.enumerated() {
            guard let row = value as? ResolvedDictionary,
                  let id = row.string(for: "id"),
                  let rawCells = row["cells"] as? ResolvedArray else { return nil }
            var rowCells: [Cell] = []
            for rawCell in rawCells.elements {
                guard let cell = rawCell as? ResolvedDictionary else { return nil }
                if let child = cell["child"] as? Node {
                    rowCells.append(.child(child))
                } else if cell["value"] != nil {
                    // Resolve the original scalar binding without serializing
                    // composite values, hidden fields or child action payloads.
                    let metadata: HanlinDataTableCell
                    if let value = cell.bool(for: "value") {
                        metadata = .init(.bool(value))
                    } else if let value = cell.double(for: "value") {
                        metadata = .init(.number(value))
                    } else if let value = cell.string(for: "value") {
                        metadata = .init(.string(value))
                    } else {
                        metadata = .empty
                    }
                    rowCells.append(.scalar(metadata))
                } else {
                    return nil
                }
            }
            cells.append(rowCells)
            rows.append(.init(id: id, sourceIndex: index, cells: rowCells.map(\.metadata)))
        }
        self.columns = columns
        self.rows = rows
        self.cells = cells
        pageSize = node.int(for: "pageSize") ?? 20
    }

    func cell(row: HanlinDataTableRow, column: HanlinDataTableColumn) -> Cell? {
        guard cells.indices.contains(row.sourceIndex),
              cells[row.sourceIndex].indices.contains(column.sourceIndex) else { return nil }
        return cells[row.sourceIndex][column.sourceIndex]
    }
}

@MainActor
struct HanlinA2UIDataTable: View {
    let node: Node

    var body: some View {
        if let content = HanlinA2UIDataTableContent(node: node) {
            HanlinDataTable(columns: content.columns, rows: content.rows, pageSize: content.pageSize) { row, column in
                switch content.cell(row: row, column: column) {
                case let .child(child): ComponentNodeView(node: child)
                case let .scalar(value): Text(verbatim: value.searchText)
                case nil: Text(verbatim: "")
                }
            }
        } else {
            Text("This table has invalid rows or columns.", tableName: "DataTable", bundle: HanlinLocalization.bundle)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("hanlin-a2ui-data-table-invalid")
        }
    }
}
#endif
