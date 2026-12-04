import Foundation
#if canImport(TabularData)
import TabularData

@available(macOS 12.0, iOS 15.0, *)
extension HanlinAppleTabularService {
    static func filter(_ frame: DataFrame, using predicate: HanlinTabularFilter) throws -> DataFrame {
        try requireColumns([predicate.column], in: frame)
        let column = frame[predicate.column]
        if predicate.comparison == .isMissing || predicate.comparison == .isPresent {
            return try DataFrame(frame.filter { row in
                try Task.checkCancellation()
                return (row[predicate.column] == nil) == (predicate.comparison == .isMissing)
            })
        }
        let type = try type(column)
        let value = predicate.value!
        if predicate.comparison == .contains {
            guard type == .string else { throw HanlinTabularRequest.invalid("contains_requires_string_column") }
            return try DataFrame(frame.filter(on: predicate.column, String.self) { candidate in
                try Task.checkCancellation(); return candidate?.contains(value) ?? false
            })
        }
        switch type {
        case .integer: return try comparableFilter(frame, predicate, value: integer(value))
        case .float: return try comparableFilter(frame, predicate, value: float(value))
        case .double: return try comparableFilter(frame, predicate, value: double(value))
        case .date: return try comparableFilter(frame, predicate, value: date(value))
        case .string: return try comparableFilter(frame, predicate, value: value)
        case .boolean: return try equatableFilter(frame, predicate, value: boolean(value))
        case .data: return try equatableFilter(frame, predicate, value: data(value))
        }
    }
    private static func comparableFilter<T: Comparable>(_ frame: DataFrame, _ predicate: HanlinTabularFilter,
                                                         value: T) throws -> DataFrame {
        try DataFrame(frame.filter(on: predicate.column, T.self) { candidate in
            try Task.checkCancellation()
            guard let candidate else { return false }
            switch predicate.comparison {
            case .equal: return candidate == value
            case .notEqual: return candidate != value
            case .less: return candidate < value
            case .lessOrEqual: return candidate <= value
            case .greater: return candidate > value
            case .greaterOrEqual: return candidate >= value
            default: throw HanlinTabularRequest.invalid("comparison_not_supported_for_column")
            }
        })
    }
    private static func equatableFilter<T: Equatable>(_ frame: DataFrame, _ predicate: HanlinTabularFilter,
                                                       value: T) throws -> DataFrame {
        guard predicate.comparison == .equal || predicate.comparison == .notEqual else {
            throw HanlinTabularRequest.invalid("boolean_and_data_support_equality_only")
        }
        return try DataFrame(frame.filter(on: predicate.column, T.self) { candidate in
            try Task.checkCancellation()
            guard let candidate else { return false }
            return (candidate == value) == (predicate.comparison == .equal)
        })
    }
    static func sort(_ frame: DataFrame, column: String, ascending: Bool) throws -> DataFrame {
        try requireColumns([column], in: frame)
        let order: Order = ascending ? .ascending : .descending
        switch try type(frame[column]) {
        case .integer: return frame.sorted(on: column, Int.self, order: order)
        case .float: return frame.sorted(on: column, Float.self, order: order)
        case .double: return frame.sorted(on: column, Double.self, order: order)
        case .date: return frame.sorted(on: column, Date.self, order: order)
        case .string: return frame.sorted(on: column, String.self, order: order)
        case .boolean: return frame.sorted(on: column, Bool.self) { ascending ? (!$0 && $1) : ($0 && !$1) }
        case .data: throw HanlinTabularRequest.invalid("native_order_for_binary_data_not_exposed")
        }
    }
    static func fill(_ frame: inout DataFrame, column: String, with value: String) throws {
        try requireColumns([column], in: frame)
        switch try type(frame[column]) {
        case .integer: try fill(&frame, column, value: integer(value))
        case .boolean: try fill(&frame, column, value: boolean(value))
        case .float: try fill(&frame, column, value: float(value))
        case .double: try fill(&frame, column, value: double(value))
        case .date: try fill(&frame, column, value: date(value))
        case .string: try fill(&frame, column, value: value)
        case .data: try fill(&frame, column, value: data(value))
        }
    }
    private static func fill<T>(_ frame: inout DataFrame, _ column: String, value: T) throws {
        try frame.transformColumn(column) { (existing: T?) throws -> T? in
            try Task.checkCancellation(); return existing ?? value
        }
    }
    static func join(_ left: DataFrame, _ right: DataFrame, _ request: HanlinTabularJoin) throws -> DataFrame {
        try requireColumns([request.leftColumn], in: left)
        try requireColumns([request.rightColumn], in: right)
        guard try type(left[request.leftColumn]) == type(right[request.rightColumn]) else { throw HanlinTabularRequest.invalid("join_key_type_mismatch") }
        // Native joins can rename overlapping columns. This boundary admits
        // disjoint non-key names so no user-controlled suffix collision can
        // reach an unchecked native duplicate-column precondition.
        let overlaps = Set(left.columns.map(\.name)).intersection(right.columns.map(\.name))
        let allowed: Set<String> = request.leftColumn == request.rightColumn ? [request.leftColumn] : []
        guard overlaps.isSubset(of: allowed) else { throw HanlinTabularRequest.invalid("join_requires_disjoint_non_key_column_names") }
        let product = left.shape.rows.multipliedReportingOverflow(by: right.shape.rows)
        guard !product.overflow else { throw HanlinTabularRequest.invalid("join_cardinality_limit") }
        let extra: Int
        let kind: JoinKind
        switch request.kind {
        case .inner: kind = .inner; extra = 0
        case .left: kind = .left; extra = left.shape.rows
        case .right: kind = .right; extra = right.shape.rows
        case .full: kind = .full; extra = left.shape.rows + right.shape.rows
        }
        let upper = product.partialValue + extra
        let columnUpper = left.shape.columns + right.shape.columns
        guard upper <= HanlinTabularLimits.maximumRows,
              columnUpper <= HanlinTabularLimits.maximumColumns,
              upper * columnUpper <= HanlinTabularLimits.maximumCells else { throw HanlinTabularRequest.invalid("conservative_join_cardinality_limit") }
        let leftBytes = try rowByteUpperBounds(left).max() ?? 0
        let rightBytes = try rowByteUpperBounds(right).max() ?? 0
        guard (leftBytes + rightBytes) * upper + columnUpper * 1_664 <= HanlinTabularLimits.maximumOutputBytes else {
            throw HanlinTabularRequest.invalid("conservative_join_output_byte_limit")
        }
        try Task.checkCancellation()
        return left.joined(right, on: (left: request.leftColumn, right: request.rightColumn), kind: kind)
    }
    static func statistics(_ frame: DataFrame, columns requested: [String]?) throws -> [HanlinTabularNumericStatistics] {
        if let requested { try requireColumns(requested, in: frame) }
        let names = try requested ?? frame.columns.filter { [.integer, .float, .double].contains(try type($0)) }.map(\.name)
        return try names.map { name in
            try Task.checkCancellation()
            let type = try type(frame[name])
            switch type {
            case .integer:
                let column: Column<Int> = frame[name, Int.self]
                var result = numericStatistics(column.numericSummary(), name: name, type: type,
                    precision: "native_Double_summary_of_Int;integer_extrema_also_returned_exactly")
                if let minimum = column.min() { result.values["exactIntegerMinimum"] = String(minimum) }
                if let maximum = column.max() { result.values["exactIntegerMaximum"] = String(maximum) }
                return result
            case .float:
                let column: Column<Float> = frame[name, Float.self]
                return numericStatistics(column.numericSummary(), name: name, type: type, precision: "native_Float")
            case .double:
                let column: Column<Double> = frame[name, Double.self]
                return numericStatistics(column.numericSummary(), name: name, type: type, precision: "native_Double")
            default: throw HanlinTabularRequest.invalid("statistics_requires_numeric_columns")
            }
        }
    }
    private static func numericStatistics<T: BinaryFloatingPoint>(_ value: NumericSummary<T>, name: String,
                                              type: HanlinTabularType, precision: String) -> HanlinTabularNumericStatistics {
        .init(column: name, type: type, presentCount: value.someCount, missingCount: value.noneCount,
              values: ["mean": floating(value.mean), "standardDeviation": floating(value.standardDeviation),
                       "minimum": floating(value.min), "maximum": floating(value.max),
                       "median": floating(value.median), "firstQuartile": floating(value.firstQuartile),
                       "thirdQuartile": floating(value.thirdQuartile)], nativePrecision: precision)
    }
}
#endif
