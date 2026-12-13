#if canImport(SwiftUI)
import SwiftUI
import HanlinLocalization
import HanlinPresentationKit

/// A shared native table for the original rich renderers. Cell content and action
/// authority remain with the caller; searching, sorting and paging are local UI.
@MainActor
public struct HanlinDataTable<CellContent: View>: View {
    private let columns: [HanlinDataTableColumn]
    private let rows: [HanlinDataTableRow]
    private let pageSize: Int
    private let editorialStyle: Bool
    private let selectedRowID: String?
    private let onSelectRow: ((HanlinDataTableRow) -> Void)?
    private let cellContent: (HanlinDataTableRow, HanlinDataTableColumn) -> CellContent

    @Environment(\.locale) private var locale
    @ScaledMetric(relativeTo: .body) private var columnWidth = 180.0
    @State private var query = ""
    @State private var sort: HanlinDataTableSort?
    @State private var pageIndex = 0
    @State private var cache: CachedProjection?

    /// Row selection is opt-in and uses its own button. It never intercepts a
    /// nested cell button, text selection, field edit, or the renderer's action.
    public init(
        columns: [HanlinDataTableColumn],
        rows: [HanlinDataTableRow],
        pageSize: Int = 20,
        selectedRowID: String? = nil,
        onSelectRow: ((HanlinDataTableRow) -> Void)? = nil,
        editorialStyle: Bool = false,
        @ViewBuilder cellContent: @escaping (HanlinDataTableRow, HanlinDataTableColumn) -> CellContent
    ) {
        self.columns = columns
        self.rows = rows
        self.pageSize = pageSize
        self.editorialStyle = editorialStyle
        self.selectedRowID = selectedRowID
        self.onSelectRow = onSelectRow
        self.cellContent = cellContent
    }

    public var body: some View {
        let request = ProjectionRequest(columns: columns, rows: rows, query: query,
            sort: sort, pageIndex: pageIndex, pageSize: pageSize, localeID: locale.identifier)
        // Compute once for changed inputs, never per cell. Capturing this exact
        // result in onChange avoids a first-appearance latch or a second sort.
        let projection = projection(for: request)
        content(projection)
            .onChange(of: request, initial: true) { _, current in
                if cache?.request != current {
                    cache = CachedProjection(request: current, projection: projection)
                }
                if pageIndex != projection.pageIndex { pageIndex = projection.pageIndex }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(tableText("Data table"))
            .accessibilityIdentifier("hanlin-data-table")
    }

    @ViewBuilder private func content(_ projection: HanlinDataTableProjection) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if projection.validationError != nil {
                tableText("This table has invalid rows or columns.")
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("hanlin-data-table-invalid")
            } else if editorialStyle && onSelectRow == nil && rows.count <= pageSize && !rows.isEmpty {
                editorialGrid(projection)
            } else {
                searchField
                if projection.totalRowCount == 0 {
                    tableText("No rows")
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("hanlin-data-table-empty")
                } else if projection.filteredRowCount == 0 {
                    tableText("No matching rows")
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("hanlin-data-table-no-matches")
                } else {
                    grid(projection)
                    pagination(projection)
                }
            }
        }
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            TextField(text: Binding(get: { query }, set: {
                query = $0
                pageIndex = 0
            })) {
                tableText("Search table")
            }
            .textFieldStyle(.roundedBorder)
            .autocorrectionDisabled()
            .frame(minHeight: 44)
            .accessibilityLabel(tableText("Search table"))
            .accessibilityIdentifier("hanlin-data-table-search")
            if !query.isEmpty {
                Button {
                    query = ""
                    pageIndex = 0
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .frame(minWidth: 44, minHeight: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tableText("Clear table search"))
                .accessibilityIdentifier("hanlin-data-table-clear-search")
            }
        }
    }

    private func grid(_ projection: HanlinDataTableProjection) -> some View {
        // SwiftUI.Table hides all but its first column in compact size classes.
        // Keep the original Grid so every rich cell/action stays reachable in
        // horizontally scrolling compact chat, with natural row heights.
        ScrollView(.horizontal) {
            Grid(alignment: .topLeading, horizontalSpacing: 16, verticalSpacing: 12) {
                GridRow(alignment: .top) {
                    if onSelectRow != nil {
                        tableText("Selection").fontWeight(.semibold)
                            .frame(minWidth: 44, minHeight: 44)
                    }
                    ForEach(columns) { column in
                        sortHeader(column, current: projection.sort)
                    }
                }
                Divider().gridCellColumns(columns.count + (onSelectRow == nil ? 0 : 1))
                ForEach(projection.rows) { row in
                    GridRow(alignment: .top) {
                        if let onSelectRow {
                            selectionButton(row, action: onSelectRow)
                        }
                        ForEach(columns) { column in
                            cellContent(row, column)
                                .frame(width: columnWidth, alignment: .leading)
                                .frame(minHeight: 44, alignment: .topLeading)
                                .fixedSize(horizontal: false, vertical: true)
                                .accessibilityElement(children: .contain)
                                .accessibilityLabel(columnTitle(column))
                        }
                    }
                }
            }
            .textSelection(.enabled)
        }
        .accessibilityIdentifier("hanlin-data-table-grid")
    }

    private func editorialGrid(_ projection: HanlinDataTableProjection) -> some View {
        let width = max(104, columnWidth * 0.72)
        return ScrollView(.horizontal) {
            Grid(alignment: .topLeading, horizontalSpacing: 16, verticalSpacing: 10) {
                GridRow(alignment: .top) {
                    ForEach(columns) { column in
                        columnTitle(column).font(HanlinTypography.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                            .frame(width: width, alignment: .leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Divider().gridCellColumns(columns.count)
                ForEach(projection.rows) { row in
                    GridRow(alignment: .top) {
                        ForEach(columns) { column in
                            let index = column.sourceIndex
                            let numeric = row.cells.indices.contains(index) &&
                                { if case .number = row.cells[index].sortValue { return true }; return false }()
                            cellContent(row, column)
                                .font(HanlinTypography.subheadline)
                                .monospacedDigit()
                                .frame(width: width, alignment: numeric ? .trailing : .leading)
                                .fixedSize(horizontal: false, vertical: true)
                                .accessibilityElement(children: .contain)
                                .accessibilityLabel(columnTitle(column))
                        }
                    }
                    if row.id != projection.rows.last?.id {
                        Divider().gridCellColumns(columns.count)
                    }
                }
            }
            .textSelection(.enabled)
        }
        .accessibilityIdentifier("hanlin-data-table-grid")
    }

    private func sortHeader(_ column: HanlinDataTableColumn, current: HanlinDataTableSort?) -> some View {
        let direction = current?.columnID == column.id ? current?.direction : nil
        return Button {
            if sort?.columnID != column.id {
                sort = .init(columnID: column.id, direction: .ascending)
            } else if sort?.direction == .ascending {
                sort = .init(columnID: column.id, direction: .descending)
            } else {
                sort = nil
            }
            pageIndex = 0
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                columnTitle(column).fontWeight(.semibold)
                Image(systemName: direction == .ascending ? "arrow.up"
                    : direction == .descending ? "arrow.down" : "arrow.up.arrow.down")
                    .accessibilityHidden(true)
            }
            .frame(width: columnWidth, alignment: .leading)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(columnTitle(column))
        .accessibilityValue(direction == .ascending ? tableText("Ascending")
            : direction == .descending ? tableText("Descending") : tableText("Original order"))
        .accessibilityHint(tableText("Change column sorting"))
        .accessibilityIdentifier("hanlin-data-table-sort-\(column.id)")
    }

    private func selectionButton(_ row: HanlinDataTableRow, action: @escaping (HanlinDataTableRow) -> Void) -> some View {
        Button { action(row) } label: {
            Image(systemName: selectedRowID == row.id ? "checkmark.circle.fill" : "circle")
                .frame(minWidth: 44, minHeight: 44)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Select row \(row.sourceIndex + 1)", tableName: "DataTable", bundle: HanlinLocalization.bundle))
        .accessibilityValue(selectedRowID == row.id ? tableText("Selected") : tableText("Not selected"))
        .accessibilityIdentifier("hanlin-data-table-select-\(row.id)")
    }

    private func pagination(_ projection: HanlinDataTableProjection) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Rows \(projection.visibleRange.lowerBound + 1)–\(projection.visibleRange.upperBound) of \(projection.filteredRowCount)",
                 tableName: "DataTable", bundle: HanlinLocalization.bundle)
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("hanlin-data-table-row-status")
            if projection.pageCount > 1 {
                Text("Page \(projection.pageIndex + 1) of \(projection.pageCount)", tableName: "DataTable", bundle: HanlinLocalization.bundle)
                    .font(.caption)
                    .accessibilityIdentifier("hanlin-data-table-page-status")
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) { pageButtons(projection) }
                    VStack(alignment: .leading, spacing: 8) { pageButtons(projection) }
                }
                .buttonStyle(.bordered)
            }
        }
    }

    @ViewBuilder private func pageButtons(_ projection: HanlinDataTableProjection) -> some View {
        Button { pageIndex = max(0, projection.pageIndex - 1) } label: {
            Label { tableText("Previous page") } icon: { Image(systemName: "chevron.backward") }
                .frame(minHeight: 44)
        }
        .disabled(projection.pageIndex == 0)
        .accessibilityIdentifier("hanlin-data-table-previous")
        Button { pageIndex = min(projection.pageCount - 1, projection.pageIndex + 1) } label: {
            Label { tableText("Next page") } icon: { Image(systemName: "chevron.forward") }
                .frame(minHeight: 44)
        }
        .disabled(projection.pageIndex + 1 == projection.pageCount)
        .accessibilityIdentifier("hanlin-data-table-next")
    }

    private func columnTitle(_ column: HanlinDataTableColumn) -> Text {
        if column.title.isEmpty {
            Text("Column \(column.sourceIndex + 1)", tableName: "DataTable", bundle: HanlinLocalization.bundle)
        } else {
            Text(verbatim: column.title)
        }
    }

    private func tableText(_ key: LocalizedStringKey) -> Text {
        Text(key, tableName: "DataTable", bundle: HanlinLocalization.bundle)
    }

    private func projection(for request: ProjectionRequest) -> HanlinDataTableProjection {
        if let cache, cache.request == request { return cache.projection }
        return request.project()
    }

    private struct ProjectionRequest: Equatable {
        let columns: [HanlinDataTableColumn]
        let rows: [HanlinDataTableRow]
        let query: String
        let sort: HanlinDataTableSort?
        let pageIndex: Int
        let pageSize: Int
        let localeID: String

        func project() -> HanlinDataTableProjection {
            .init(columns: columns, rows: rows, query: query, sort: sort,
                  pageIndex: pageIndex, pageSize: pageSize, locale: Locale(identifier: localeID))
        }
    }

    private struct CachedProjection {
        let request: ProjectionRequest
        let projection: HanlinDataTableProjection
    }
}
#endif
