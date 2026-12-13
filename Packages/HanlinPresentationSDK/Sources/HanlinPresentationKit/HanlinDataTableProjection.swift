import Foundation

/// Display metadata only. The caller retains its original cell payloads and renderer.
public enum HanlinDataTableValue: Hashable, Sendable {
    case empty
    case string(String)
    case number(Double)
    case bool(Bool)
}

public struct HanlinDataTableCell: Hashable, Sendable {
    public let sortValue: HanlinDataTableValue
    public let searchText: String

    /// Supply only text actually available for display, never an encoded node or action payload.
    public init(_ sortValue: HanlinDataTableValue, searchText: String? = nil) {
        if case let .number(value) = sortValue, !value.isFinite {
            self.sortValue = .empty
        } else {
            self.sortValue = sortValue
        }
        if let searchText {
            self.searchText = searchText
        } else {
            switch self.sortValue {
            case .empty: self.searchText = ""
            case let .string(value): self.searchText = value
            case let .number(value): self.searchText = PresentationValue.number(value).displayText
            case let .bool(value): self.searchText = value ? "true" : "false"
            }
        }
    }

    /// Composite values require the original renderer's explicit visible-text mapping.
    /// In particular, this does not use PresentationValue.displayText for objects/arrays.
    public init(scalar: PresentationValue) {
        switch scalar {
        case let .string(value): self.init(.string(value))
        case let .number(value): self.init(.number(value))
        case let .bool(value): self.init(.bool(value))
        case .null, .array, .object: self.init(.empty)
        }
    }

    public static let empty = Self(.empty)
}

public struct HanlinDataTableColumn: Identifiable, Hashable, Sendable {
    public let id: String
    public let title: String
    /// Position in the caller's original source, never a sorted or paged position.
    public let sourceIndex: Int

    public init(id: String, title: String, sourceIndex: Int) {
        self.id = id
        self.title = title
        self.sourceIndex = sourceIndex
    }
}

public struct HanlinDataTableRow: Identifiable, Hashable, Sendable {
    public let id: String
    /// Position in the caller's original source. Stable across local UI operations.
    public let sourceIndex: Int
    /// Metadata in the supplied columns' order. An absent trailing cell is empty.
    public let cells: [HanlinDataTableCell]

    public init(id: String, sourceIndex: Int, cells: [HanlinDataTableCell]) {
        self.id = id
        self.sourceIndex = sourceIndex
        self.cells = cells
    }
}

public struct HanlinDataTableSort: Hashable, Sendable {
    public enum Direction: Hashable, Sendable { case ascending, descending }

    public let columnID: String
    public let direction: Direction

    public init(columnID: String, direction: Direction) {
        self.columnID = columnID
        self.direction = direction
    }
}

public enum HanlinDataTableValidationError: Equatable, Sendable {
    case invalidColumnIdentity
    case invalidRowIdentity
    case cellsWithoutColumns
}

/// A pure, local projection. No source rows, cell payloads or tool actions are rewritten.
/// Equal values retain input order in either direction; empty values always follow values.
public struct HanlinDataTableProjection: Equatable, Sendable {
    public let rows: [HanlinDataTableRow]
    public let totalRowCount: Int
    public let filteredRowCount: Int
    public let pageIndex: Int
    public let pageCount: Int
    public let pageSize: Int
    /// Zero-based range in the filtered/sorted result, not in the caller's source.
    public let visibleRange: Range<Int>
    public let sort: HanlinDataTableSort?
    public let validationError: HanlinDataTableValidationError?

    public init(
        columns: [HanlinDataTableColumn],
        rows sourceRows: [HanlinDataTableRow],
        query: String = "",
        sort requestedSort: HanlinDataTableSort? = nil,
        pageIndex requestedPage: Int = 0,
        pageSize requestedSize: Int = 20,
        locale: Locale = .current
    ) {
        totalRowCount = sourceRows.count
        pageSize = max(1, requestedSize)
        let error = Self.validate(columns: columns, rows: sourceRows)
        validationError = error
        guard error == nil else {
            rows = []
            filteredRowCount = 0
            pageIndex = 0
            pageCount = 0
            visibleRange = 0..<0
            sort = nil
            return
        }

        let terms = query.split(whereSeparator: \.isWhitespace).map(String.init)
        var matching = sourceRows.enumerated().filter { _, row in
            guard !terms.isEmpty else { return true }
            let text = row.cells.map(\.searchText).joined(separator: "\n")
            // Foundation's folded string retains Hebrew niqqud. Its native
            // diacritic-insensitive search handles those marks without changing
            // source text, grapheme clusters or emoji modifiers.
            return terms.allSatisfy {
                text.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: locale) != nil
            }
        }
        let columnOffset = requestedSort.flatMap { sorting in
            columns.firstIndex { $0.id == sorting.columnID }
        }
        if let requestedSort, let columnOffset {
            sort = requestedSort
            matching.sort { lhs, rhs in
                let left = lhs.element.cells.indices.contains(columnOffset)
                    ? lhs.element.cells[columnOffset].sortValue : .empty
                let right = rhs.element.cells.indices.contains(columnOffset)
                    ? rhs.element.cells[columnOffset].sortValue : .empty
                // Handle empties before reversing the value comparison.
                if left == .empty || right == .empty {
                    if left == right { return lhs.offset < rhs.offset }
                    return right == .empty
                }
                let order = Self.compare(left, right, locale: locale)
                if order == .orderedSame { return lhs.offset < rhs.offset }
                return requestedSort.direction == .ascending
                    ? order == .orderedAscending : order == .orderedDescending
            }
        } else {
            // A removed column restores canonical order without retaining a stale sort index.
            sort = nil
        }

        filteredRowCount = matching.count
        pageCount = matching.isEmpty ? 0 : 1 + (matching.count - 1) / pageSize
        pageIndex = min(max(0, requestedPage), max(0, pageCount - 1))
        let start = pageIndex * pageSize
        let end = start + min(pageSize, matching.count - start)
        visibleRange = start..<end
        rows = matching[start..<end].map(\.element)
    }

    private static func validate(
        columns: [HanlinDataTableColumn], rows: [HanlinDataTableRow]
    ) -> HanlinDataTableValidationError? {
        var columnIDs = Set<String>(), columnIndices = Set<Int>()
        for column in columns {
            guard !column.id.isEmpty, column.sourceIndex >= 0, column.sourceIndex < Int.max,
                  columnIDs.insert(column.id).inserted,
                  columnIndices.insert(column.sourceIndex).inserted else {
                return .invalidColumnIdentity
            }
        }
        var rowIDs = Set<String>(), rowIndices = Set<Int>()
        for row in rows {
            guard !row.id.isEmpty, row.sourceIndex >= 0, row.sourceIndex < Int.max,
                  rowIDs.insert(row.id).inserted,
                  rowIndices.insert(row.sourceIndex).inserted else {
                return .invalidRowIdentity
            }
            // Extra cells have no rendering column; do not silently hide their data.
            guard row.cells.count <= columns.count else { return .cellsWithoutColumns }
        }
        if columns.isEmpty && !rows.isEmpty { return .cellsWithoutColumns }
        return nil
    }

    private static func compare(
        _ lhs: HanlinDataTableValue, _ rhs: HanlinDataTableValue, locale: Locale
    ) -> ComparisonResult {
        switch (lhs, rhs) {
        case let (.number(left), .number(right)):
            return left == right ? .orderedSame : left < right ? .orderedAscending : .orderedDescending
        case let (.bool(left), .bool(right)):
            return left == right ? .orderedSame : left ? .orderedDescending : .orderedAscending
        case let (.string(left), .string(right)):
            return left.compare(right, options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive, .numeric], locale: locale)
        default:
            // A deterministic total order for mixed scalar columns. Native numbers
            // never become strings, so signed/fractional values sort numerically.
            let left = rank(lhs), right = rank(rhs)
            return left == right ? .orderedSame : left < right ? .orderedAscending : .orderedDescending
        }
    }

    private static func rank(_ value: HanlinDataTableValue) -> Int {
        switch value {
        case .number: 0
        case .bool: 1
        case .string: 2
        case .empty: 3
        }
    }
}
