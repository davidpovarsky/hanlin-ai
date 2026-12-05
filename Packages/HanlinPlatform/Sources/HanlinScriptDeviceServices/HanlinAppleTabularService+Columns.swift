import Foundation
#if canImport(TabularData)
import TabularData

@available(macOS 12.0, iOS 15.0, *)
extension HanlinAppleTabularService {
    static func frame(_ table: HanlinTabularTable) throws -> DataFrame {
        try HanlinTabularRequest.validateTable(table)
        let columns = try table.columns.map { column -> AnyColumn in
            try Task.checkCancellation()
            switch column.type {
            case .integer: return try nativeColumn(column, parse: integer)
            case .boolean: return try nativeColumn(column, parse: boolean)
            case .float: return try nativeColumn(column, parse: float)
            case .double: return try nativeColumn(column, parse: double)
            case .date: return try nativeColumn(column, parse: date)
            case .string: return try nativeColumn(column, parse: { $0 })
            case .data: return try nativeColumn(column, parse: data)
            }
        }
        let frame = DataFrame(columns: columns)
        try validate(frame)
        return frame
    }
    private static func nativeColumn<T>(_ column: HanlinTabularColumn,
                                         parse: (String) throws -> T) throws -> AnyColumn {
        let values: [T?] = try column.values.map { try $0.map(parse) }
        return Column<T>(name: column.name, contents: values).eraseToAnyColumn()
    }
    static func type(_ column: AnyColumn) throws -> HanlinTabularType {
        switch column.wrappedElementType {
        case is Int.Type: return .integer
        case is Bool.Type: return .boolean
        case is Float.Type: return .float
        case is Double.Type: return .double
        case is Date.Type: return .date
        case is String.Type: return .string
        case is Data.Type: return .data
        default: throw HanlinTabularRequest.invalid("unsupported_native_column_type")
        }
    }
    static func table(_ frame: DataFrame, limit: Int) throws -> HanlinTabularTable {
        let columns = try frame.columns.map { column -> HanlinTabularColumn in
            try Task.checkCancellation()
            let type = try type(column)
            let values: [String?]
            switch type {
            case .integer: values = encoded(column, as: Int.self, limit: limit) { String($0) }
            case .boolean: values = encoded(column, as: Bool.self, limit: limit) { $0 ? "true" : "false" }
            case .float: values = encoded(column, as: Float.self, limit: limit, format: floating)
            case .double: values = encoded(column, as: Double.self, limit: limit, format: floating)
            case .date: values = encoded(column, as: Date.self, limit: limit) { floating($0.timeIntervalSince1970) }
            case .string: values = encoded(column, as: String.self, limit: limit) { $0 }
            case .data: values = encoded(column, as: Data.self, limit: limit) { $0.base64EncodedString() }
            }
            return .init(name: column.name, type: type, values: values)
        }
        return .init(columns: columns)
    }
    private static func encoded<T>(_ column: AnyColumn, as type: T.Type, limit: Int,
                                   format: (T) -> String) -> [String?] {
        // Every call follows the exact wrappedElementType check above. No
        // untrusted name/type reaches assumingType's native precondition.
        column.assumingType(type).prefix(limit).map { $0.map(format) }
    }
    static func integer(_ value: String) throws -> Int {
        guard let exact = Int64(value), String(exact) == value, let native = Int(exactly: exact) else {
            throw HanlinTabularRequest.invalid("integer_requires_canonical_Int64_scalar")
        }
        return native
    }
    static func boolean(_ value: String) throws -> Bool {
        switch value {
        case "true": return true
        case "false": return false
        default: throw HanlinTabularRequest.invalid("boolean_scalar_requires_true_or_false")
        }
    }
    static func double(_ value: String) throws -> Double {
        switch value {
        case "nan": return .nan
        case "+infinity": return .infinity
        case "-infinity": return -.infinity
        default:
            guard let number = Double(value), number.isFinite else { throw HanlinTabularRequest.invalid("double_scalar") }
            return number
        }
    }
    static func float(_ value: String) throws -> Float {
        switch value {
        case "nan": return .nan
        case "+infinity": return .infinity
        case "-infinity": return -.infinity
        default:
            guard let number = Float(value), number.isFinite else { throw HanlinTabularRequest.invalid("float_scalar") }
            return number
        }
    }
    static func date(_ value: String) throws -> Date {
        guard let seconds = Double(value), seconds.isFinite,
              (-62_135_596_800...253_402_300_799).contains(seconds) else {
            throw HanlinTabularRequest.invalid("date_requires_unix_seconds_in_years_0001_to_9999")
        }
        return Date(timeIntervalSince1970: seconds)
    }
    static func data(_ value: String) throws -> Data {
        guard let data = Data(base64Encoded: value), data.base64EncodedString() == value else {
            throw HanlinTabularRequest.invalid("data_requires_canonical_base64")
        }
        return data
    }
    static func floating<T: BinaryFloatingPoint>(_ value: T) -> String {
        if value.isNaN { return "nan" }
        if value == .infinity { return "+infinity" }
        if value == -.infinity { return "-infinity" }
        return String(describing: value)
    }

    // This is admission accounting, not a replacement table or CSV engine.
    // In particular, a bounded row count alone cannot admit a join that repeats
    // a large string thousands of times before serialization can reject it.
    static func rowByteUpperBounds(_ frame: DataFrame) throws -> [Int] {
        try rowByteUpperBounds(frame, limit: frame.shape.rows)
    }
    static func rowByteUpperBounds(_ frame: DataFrame, limit: Int) throws -> [Int] {
        // Bound the preview before allocating costs or visiting native cells.
        // Range.prefix retains the original nonnegative-limit precondition and
        // clamps an oversized limit without allocating for omitted rows.
        let rowCount = (0..<frame.shape.rows).prefix(limit).count
        var costs = Array(repeating: 0, count: rowCount)
        for column in frame.columns {
            try Task.checkCancellation()
            for index in 0..<rowCount {
                let cost: Int
                if let value = column[index] {
                    if let string = value as? String { cost = string.utf8.count * 6 + 2 }
                    else if let data = value as? Data { cost = ((data.count + 2) / 3) * 4 + 2 }
                    else { cost = 64 }
                } else { cost = 4 }
                costs[index] += cost + 1
            }
        }
        return costs
    }
    static func requireOutputBudget(_ frame: DataFrame, limit: Int) throws {
        let overhead = frame.columns.reduce(128) { $0 + $1.name.utf8.count * 6 + 128 }
        let bytes = try rowByteUpperBounds(frame, limit: limit).reduce(overhead, +)
        guard bytes <= HanlinTabularLimits.maximumOutputBytes else { throw HanlinTabularRequest.invalid("conservative_serialized_output_byte_limit") }
    }
}
#endif
