import Foundation

public enum HanlinTabularOperation: String, Codable, CaseIterable, Sendable {
    case capabilities, inspect, select, filter, sort, join, statistics
    case dropMissing = "drop_missing", fillMissing = "fill_missing"
    case groupCounts = "group_counts", exportCSV = "export_csv"
}

/// The column type, not JSON's number type, determines each non-null scalar.
/// Scalar strings preserve Int64, native floating-point special values and dates.
public enum HanlinTabularType: String, Codable, CaseIterable, Sendable {
    case integer, boolean, float, double, date, string, data
}
public enum HanlinTabularDateEncoding: String, Codable, Sendable {
    case iso8601, unixSeconds = "unix_seconds"
}
public struct HanlinTabularColumn: Codable, Sendable, Equatable {
    public var name: String
    public var type: HanlinTabularType
    public var values: [String?]
    public init(name: String, type: HanlinTabularType, values: [String?]) {
        self.name = name; self.type = type; self.values = values
    }
}
public struct HanlinTabularTable: Codable, Sendable, Equatable {
    public var columns: [HanlinTabularColumn]
    public init(columns: [HanlinTabularColumn]) { self.columns = columns }
}
public struct HanlinTabularCSVReadingOptions: Codable, Sendable {
    public var columnTypes: [String: HanlinTabularType]?
    public var hasHeaderRow: Bool?
    public var nilEncodings: [String]?
    public var delimiter: String?
    public var dateEncoding: HanlinTabularDateEncoding?
    public init(columnTypes: [String: HanlinTabularType]? = nil, hasHeaderRow: Bool? = nil,
                nilEncodings: [String]? = nil, delimiter: String? = nil,
                dateEncoding: HanlinTabularDateEncoding? = nil) {
        self.columnTypes = columnTypes; self.hasHeaderRow = hasHeaderRow
        self.nilEncodings = nilEncodings; self.delimiter = delimiter; self.dateEncoding = dateEncoding
    }
}
public struct HanlinTabularInput: Codable, Sendable {
    public var table: HanlinTabularTable?
    public var csvBase64: String?
    public var csvOptions: HanlinTabularCSVReadingOptions?
    public init(table: HanlinTabularTable? = nil, csvBase64: String? = nil,
                csvOptions: HanlinTabularCSVReadingOptions? = nil) {
        self.table = table; self.csvBase64 = csvBase64; self.csvOptions = csvOptions
    }
}
public enum HanlinTabularComparison: String, Codable, Sendable {
    case equal, notEqual = "not_equal", less, lessOrEqual = "less_or_equal"
    case greater, greaterOrEqual = "greater_or_equal", contains
    case isMissing = "is_missing", isPresent = "is_present"
}
public struct HanlinTabularFilter: Codable, Sendable {
    public var column: String
    public var comparison: HanlinTabularComparison
    public var value: String?
    public init(column: String, comparison: HanlinTabularComparison, value: String? = nil) {
        self.column = column; self.comparison = comparison; self.value = value
    }
}
public enum HanlinTabularJoinKind: String, Codable, CaseIterable, Sendable { case inner, left, right, full }
public struct HanlinTabularJoin: Codable, Sendable {
    public var leftColumn: String
    public var rightColumn: String
    public var kind: HanlinTabularJoinKind
    public init(leftColumn: String, rightColumn: String, kind: HanlinTabularJoinKind = .inner) {
        self.leftColumn = leftColumn; self.rightColumn = rightColumn; self.kind = kind
    }
}
public struct HanlinTabularCSVWritingOptions: Codable, Sendable {
    public var includesHeader: Bool?
    public var nilEncoding: String?
    public var delimiter: String?
    public var newline: String?
    public var dateEncoding: HanlinTabularDateEncoding?
    public init(includesHeader: Bool? = nil, nilEncoding: String? = nil, delimiter: String? = nil,
                newline: String? = nil, dateEncoding: HanlinTabularDateEncoding? = nil) {
        self.includesHeader = includesHeader; self.nilEncoding = nilEncoding
        self.delimiter = delimiter; self.newline = newline; self.dateEncoding = dateEncoding
    }
}
public struct HanlinTabularRequest: Codable, Sendable {
    public var operation: HanlinTabularOperation
    public var input: HanlinTabularInput?
    public var right: HanlinTabularInput?
    public var columns: [String]?
    public var column: String?
    public var filter: HanlinTabularFilter?
    public var ascending: Bool?
    public var value: String?
    public var join: HanlinTabularJoin?
    public var rowLimit: Int?
    public var exportOptions: HanlinTabularCSVWritingOptions?
    public init(operation: HanlinTabularOperation, input: HanlinTabularInput? = nil,
                right: HanlinTabularInput? = nil, columns: [String]? = nil, column: String? = nil,
                filter: HanlinTabularFilter? = nil, ascending: Bool? = nil, value: String? = nil,
                join: HanlinTabularJoin? = nil, rowLimit: Int? = nil,
                exportOptions: HanlinTabularCSVWritingOptions? = nil) {
        self.operation = operation; self.input = input; self.right = right; self.columns = columns
        self.column = column; self.filter = filter; self.ascending = ascending; self.value = value
        self.join = join; self.rowLimit = rowLimit; self.exportOptions = exportOptions
    }

    public static func decode(_ json: String, externalInput: Bool = false,
                              externalRightInput: Bool = false) throws -> Self {
        guard let bytes = json.data(using: .utf8), bytes.count <= HanlinTabularLimits.maximumRequestBytes,
              let object = try JSONSerialization.jsonObject(with: bytes) as? [String: Any] else {
            throw invalid("request_object_required_or_too_large")
        }
        try keys(object, allowed: ["operation", "input", "right", "columns", "column", "filter", "ascending", "value", "join", "rowLimit", "exportOptions"])
        for key in ["input", "right"] {
            if let source = object[key] as? [String: Any] {
                try keys(source, allowed: ["table", "csvBase64", "csvOptions"])
                if let table = source["table"] as? [String: Any] {
                    try keys(table, allowed: ["columns"])
                    if let columns = table["columns"] as? [[String: Any]] {
                        for column in columns { try keys(column, allowed: ["name", "type", "values"]) }
                    }
                }
                if let options = source["csvOptions"] as? [String: Any] {
                    try keys(options, allowed: ["columnTypes", "hasHeaderRow", "nilEncodings", "delimiter", "dateEncoding"])
                }
            }
        }
        if let filter = object["filter"] as? [String: Any] { try keys(filter, allowed: ["column", "comparison", "value"]) }
        if let join = object["join"] as? [String: Any] { try keys(join, allowed: ["leftColumn", "rightColumn", "kind"]) }
        if let options = object["exportOptions"] as? [String: Any] {
            try keys(options, allowed: ["includesHeader", "nilEncoding", "delimiter", "newline", "dateEncoding"])
        }
        return try JSONDecoder().decode(Self.self, from: bytes)
            .validated(externalInput: externalInput, externalRightInput: externalRightInput)
    }

    func validated(externalInput: Bool, externalRightInput: Bool) throws -> Self {
        if let rowLimit, !(1...HanlinTabularLimits.maximumPreviewRows).contains(rowLimit) { throw Self.invalid("row_limit") }
        let supplied: Set<String> = Set([
            input != nil ? "input" : nil, right != nil ? "right" : nil,
            columns != nil ? "columns" : nil, column != nil ? "column" : nil,
            filter != nil ? "filter" : nil, ascending != nil ? "ascending" : nil,
            value != nil ? "value" : nil, join != nil ? "join" : nil,
            rowLimit != nil ? "rowLimit" : nil, exportOptions != nil ? "exportOptions" : nil
        ].compactMap { $0 })
        var allowed: Set<String> = operation == .capabilities ? [] : ["input", "rowLimit"]
        switch operation {
        case .select, .dropMissing, .statistics: allowed.insert("columns")
        case .filter: allowed.insert("filter")
        case .sort: allowed.formUnion(["column", "ascending"])
        case .fillMissing: allowed.formUnion(["column", "value"])
        case .groupCounts: allowed.insert("column")
        case .join: allowed.formUnion(["right", "join"])
        case .exportCSV: allowed.insert("exportOptions")
        default: break
        }
        guard supplied.isSubset(of: allowed) else { throw Self.invalid("irrelevant_operation_fields") }
        if operation == .capabilities {
            guard !externalInput, !externalRightInput else { throw Self.invalid("capabilities_does_not_read_resources") }
            return self
        }
        guard let input else { throw Self.invalid("input_required") }
        try Self.validate(input, external: externalInput)
        if operation == .join {
            guard let right, let join else { throw Self.invalid("join_right_and_keys_required") }
            try Self.validate(right, external: externalRightInput)
            try Self.name(join.leftColumn); try Self.name(join.rightColumn)
        } else if externalRightInput { throw Self.invalid("unexpected_right_resource") }
        if let columns {
            guard !columns.isEmpty, columns.count <= HanlinTabularLimits.maximumColumns,
                  Set(columns).count == columns.count else { throw Self.invalid("unique_columns_required") }
            try columns.forEach(Self.name)
        }
        if operation == .select, columns == nil { throw Self.invalid("columns_required") }
        if [.sort, .fillMissing, .groupCounts].contains(operation) {
            guard let column else { throw Self.invalid("column_required") }; try Self.name(column)
        }
        if operation == .fillMissing, value == nil { throw Self.invalid("non_null_fill_value_required") }
        if let value, value.utf8.count > HanlinTabularLimits.maximumScalarBytes { throw Self.invalid("scalar_byte_limit") }
        if operation == .filter {
            guard let filter else { throw Self.invalid("filter_required") }; try Self.name(filter.column)
            let missingTest = filter.comparison == .isMissing || filter.comparison == .isPresent
            guard missingTest == (filter.value == nil) else { throw Self.invalid("filter_value_requirement") }
            if let value = filter.value, value.utf8.count > HanlinTabularLimits.maximumScalarBytes { throw Self.invalid("scalar_byte_limit") }
        }
        if let options = exportOptions {
            if let delimiter = options.delimiter { try Self.delimiter(delimiter) }
            if let newline = options.newline, !["\n", "\r\n"].contains(newline) { throw Self.invalid("csv_newline") }
            if let nilEncoding = options.nilEncoding, nilEncoding.utf8.count > 64 { throw Self.invalid("nil_encoding_size") }
        }
        return self
    }

    private static func validate(_ input: HanlinTabularInput, external: Bool) throws {
        guard [input.table != nil, input.csvBase64 != nil, external].filter({ $0 }).count == 1 else { throw invalid("exactly_one_table_csv_or_authorized_input_required") }
        if let table = input.table {
            guard input.csvOptions == nil else { throw invalid("csv_options_require_csv_input") }
            try validateTable(table)
        }
        if let base64 = input.csvBase64 { _ = try csvBytes(base64) }
        if let options = input.csvOptions {
            if let delimiter = options.delimiter { try Self.delimiter(delimiter) }
            if let types = options.columnTypes {
                guard types.count <= HanlinTabularLimits.maximumColumns else { throw invalid("column_limit") }
                try types.keys.forEach(Self.name)
            }
            if let encodings = options.nilEncodings {
                guard encodings.count <= 32, Set(encodings).count == encodings.count,
                      encodings.allSatisfy({ $0.utf8.count <= 64 }) else { throw invalid("nil_encodings") }
            }
        }
    }
    static func validateTable(_ table: HanlinTabularTable) throws {
        guard !table.columns.isEmpty, table.columns.count <= HanlinTabularLimits.maximumColumns,
              Set(table.columns.map(\.name)).count == table.columns.count else { throw invalid("table_unique_columns_required") }
        let rows = table.columns[0].values.count
        guard rows <= HanlinTabularLimits.maximumRows,
              rows * table.columns.count <= HanlinTabularLimits.maximumCells,
              table.columns.allSatisfy({ $0.values.count == rows }) else { throw invalid("table_shape_or_cell_limit") }
        var bytes = 0
        for column in table.columns {
            try name(column.name)
            for value in column.values.compactMap({ $0 }) {
                guard value.utf8.count <= HanlinTabularLimits.maximumScalarBytes else { throw invalid("scalar_byte_limit") }
                bytes += value.utf8.count
                guard bytes <= HanlinTabularLimits.maximumInputBytes else { throw invalid("input_byte_limit") }
            }
        }
    }
    static func csvBytes(_ base64: String) throws -> Data {
        guard base64.utf8.count <= ((HanlinTabularLimits.maximumInputBytes + 2) / 3) * 4,
              let data = Data(base64Encoded: base64), data.count <= HanlinTabularLimits.maximumInputBytes else { throw invalid("csv_base64_or_byte_limit") }
        return data
    }
    static func name(_ name: String) throws {
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              name.utf8.count <= 256, !name.contains("\0") else { throw invalid("column_name") }
    }
    static func delimiter(_ value: String) throws {
        guard value.utf8.count == 1, let byte = value.utf8.first,
              byte >= 0x20 || byte == 9, ![UInt8(34), 92, 127].contains(byte) else { throw invalid("csv_delimiter") }
    }
    private static func keys(_ object: [String: Any], allowed: Set<String>) throws {
        guard Set(object.keys).isSubset(of: allowed), !object.values.contains(where: { $0 is NSNull }) else { throw invalid("unknown_or_null_field") }
    }
    static func invalid(_ detail: String) -> HanlinAppleDeviceServiceError { .invalidRequest("tabular_" + detail) }
}

public enum HanlinTabularLimits {
    public static let maximumInputBytes = 8 * 1_024 * 1_024
    public static let maximumRequestBytes = 16 * 1_024 * 1_024
    public static let maximumOutputBytes = 16 * 1_024 * 1_024
    public static let maximumScalarBytes = 1 * 1_024 * 1_024
    public static let maximumRows = 10_000
    public static let maximumColumns = 128
    public static let maximumCells = 250_000
    public static let maximumPreviewRows = 1_000
    public static let maximumPreviewCells = 100_000
}
public struct HanlinTabularCapabilities: Codable, Sendable {
    public var apiAvailable: Bool
    public var minimumIOSVersion: String
    public var minimumMacOSVersion: String
    public var maximumInputBytes: Int
    public var maximumRows: Int
    public var maximumColumns: Int
    public var maximumCells: Int
    public var operations: [HanlinTabularOperation]
    public var scalarEncoding: String
    public var unavailableReason: String?
}
public struct HanlinTabularNumericStatistics: Codable, Sendable {
    public var column: String
    public var type: HanlinTabularType
    public var presentCount: Int
    public var missingCount: Int
    public var values: [String: String]
    public var nativePrecision: String
}
public struct HanlinTabularCSVArtifact: Codable, Sendable {
    public var dataBase64: String
    public var byteCount: Int
    public var mediaType: String
    public var filenameExtension: String
    public var rowCount: Int
}
public struct HanlinTabularResult: Codable, Sendable {
    public var operation: HanlinTabularOperation
    public var capabilities: HanlinTabularCapabilities?
    public var table: HanlinTabularTable?
    public var rowCount: Int?
    public var returnedRowCount: Int?
    public var truncated: Bool?
    public var statistics: [HanlinTabularNumericStatistics]?
    public var csv: HanlinTabularCSVArtifact?
    public var warnings: [String]?
    public init(operation: HanlinTabularOperation) { self.operation = operation }
}
