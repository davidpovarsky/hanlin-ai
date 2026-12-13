import Foundation
#if canImport(TabularData)
import TabularData
#endif

/// One stateless adapter over Apple's DataFrame. Resource authority belongs to
/// the original Host; neither JSON input nor a returned correlation grants IO.
public struct HanlinAppleTabularService: Sendable {
    public init() {}

    public func execute(_ request: HanlinTabularRequest, input: HanlinAppleResourceInput? = nil,
                        rightInput: HanlinAppleResourceInput? = nil) async throws -> HanlinTabularResult {
        try Task.checkCancellation()
        let request = try request.validated(externalInput: input != nil, externalRightInput: rightInput != nil)
        if request.operation == .capabilities {
            var result = HanlinTabularResult(operation: .capabilities)
            result.capabilities = Self.capabilities
            return result
        }
        #if canImport(TabularData)
        if #available(macOS 12.3, iOS 15.4, *) {
            return try native(request, input: input, rightInput: rightInput)
        }
        #endif
        throw HanlinTabularRequest.invalid("original_TabularData_unavailable")
    }

    static var capabilities: HanlinTabularCapabilities {
        var available = false
        #if canImport(TabularData)
        if #available(macOS 12.3, iOS 15.4, *) { available = true }
        #endif
        return .init(apiAvailable: available, minimumIOSVersion: "15.4", minimumMacOSVersion: "12.3",
            maximumInputBytes: HanlinTabularLimits.maximumInputBytes, maximumRows: HanlinTabularLimits.maximumRows,
            maximumColumns: HanlinTabularLimits.maximumColumns, maximumCells: HanlinTabularLimits.maximumCells,
            operations: HanlinTabularOperation.allCases,
            scalarEncoding: "typedColumnScalarStrings;JSONNullIsMissing;integerIsExactInt64;dateIsUnixSeconds;dataIsBase64;floatingSpecials=nan,+infinity,-infinity",
            unavailableReason: available ? nil : "public_TabularData_framework_unavailable")
    }
}

#if canImport(TabularData)
@available(macOS 12.0, iOS 15.0, *)
extension HanlinAppleTabularService {
    private func native(_ request: HanlinTabularRequest, input: HanlinAppleResourceInput?,
                        rightInput: HanlinAppleResourceInput?) throws -> HanlinTabularResult {
        var frame = try Self.frame(request.input!, external: input)
        var result = HanlinTabularResult(operation: request.operation)
        switch request.operation {
        case .capabilities: preconditionFailure("Capabilities returned before native dispatch")
        case .inspect: break
        case .select:
            try Self.requireColumns(request.columns!, in: frame)
            frame = frame.selecting(columnNames: request.columns!)
        case .filter: frame = try Self.filter(frame, using: request.filter!)
        case .sort: frame = try Self.sort(frame, column: request.column!, ascending: request.ascending ?? true)
        case .dropMissing:
            let names = request.columns ?? frame.columns.map(\.name)
            try Self.requireColumns(names, in: frame)
            frame = try DataFrame(frame.filter { row in
                try Task.checkCancellation()
                return names.allSatisfy { row[$0] != nil }
            })
        case .fillMissing: try Self.fill(&frame, column: request.column!, with: request.value!)
        case .groupCounts:
            try Self.requireColumns([request.column!], in: frame)
            // Apple's result names the aggregate "count". Do not feed a
            // duplicate result-column precondition to the native initializer.
            guard request.column != "count" else { throw HanlinTabularRequest.invalid("group_key_conflicts_with_native_count_column") }
            frame = frame.grouped(by: request.column!).counts()
        case .join:
            let right = try Self.frame(request.right!, external: rightInput)
            frame = try Self.join(frame, right, request.join!)
        case .statistics:
            result.statistics = try Self.statistics(frame, columns: request.columns)
        case .exportCSV:
            try Self.requireOutputBudget(frame, limit: frame.shape.rows)
            var options = CSVWritingOptions()
            options.includesHeader = request.exportOptions?.includesHeader ?? true
            options.nilEncoding = request.exportOptions?.nilEncoding ?? ""
            options.delimiter = Character(request.exportOptions?.delimiter ?? ",")
            options.newline = request.exportOptions?.newline ?? "\n"
            let encoding = request.exportOptions?.dateEncoding ?? .unixSeconds
            if #available(macOS 12.3, iOS 15.4, *) {
                if encoding == .unixSeconds { options.dateFormatter = { Self.floating($0.timeIntervalSince1970) } }
                else {
                    let formatter = ISO8601DateFormatter()
                    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
                    options.dateFormatter = { formatter.string(from: $0) }
                    result.warnings = ["iso8601_export_uses_Foundation_formatter_precision;use_unix_seconds_for_native_Date_roundtrip"]
                }
            } else {
                throw HanlinTabularRequest.invalid("csv_export_requires_iOS_15_4_or_macOS_12_3_date_formatter")
            }
            let bytes = try frame.csvRepresentation(options: options)
            guard bytes.count <= HanlinTabularLimits.maximumOutputBytes else { throw HanlinTabularRequest.invalid("export_byte_limit") }
            result.csv = .init(dataBase64: bytes.base64EncodedString(), byteCount: bytes.count,
                               mediaType: "text/csv", filenameExtension: "csv", rowCount: frame.shape.rows)
        }
        try Self.validate(frame)
        try Task.checkCancellation()
        let limit = request.rowLimit ?? 200
        guard min(frame.shape.rows, limit) * frame.shape.columns <= HanlinTabularLimits.maximumPreviewCells else { throw HanlinTabularRequest.invalid("preview_cell_limit") }
        try Self.requireOutputBudget(frame, limit: limit)
        result.table = try Self.table(frame, limit: limit)
        result.rowCount = frame.shape.rows
        result.returnedRowCount = min(frame.shape.rows, limit)
        result.truncated = frame.shape.rows > limit
        return result
    }

    static func frame(_ input: HanlinTabularInput, external: HanlinAppleResourceInput?) throws -> DataFrame {
        try Task.checkCancellation()
        if let table = input.table { return try frame(table) }
        let bytes: Data
        if let external {
            let snapshot: HanlinAppleResourceSnapshot
            do {
                snapshot = try HanlinAppleResourceAccess.snapshot(external,
                    maximumByteCount: HanlinTabularLimits.maximumInputBytes,
                    checkCancellation: { try Task.checkCancellation() })
            } catch HanlinAppleDeviceServiceError.invalidRequest("apple_resource_byte_limit_exceeded") {
                throw HanlinTabularRequest.invalid("input_byte_limit")
            }
            defer { snapshot.cleanup() }
            switch snapshot.input {
            case .data(let data): bytes = data
            case .fileURL(let url):
                let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize
                guard let size, size <= HanlinTabularLimits.maximumInputBytes else { throw HanlinTabularRequest.invalid("input_byte_limit") }
                bytes = try Data(contentsOf: url, options: .mappedIfSafe)
            }
        } else { bytes = try HanlinTabularRequest.csvBytes(input.csvBase64!) }
        guard bytes.count <= HanlinTabularLimits.maximumInputBytes else { throw HanlinTabularRequest.invalid("input_byte_limit") }
        var options = CSVReadingOptions(hasHeaderRow: input.csvOptions?.hasHeaderRow ?? true,
                                        delimiter: Character(input.csvOptions?.delimiter ?? ","))
        if let nilEncodings = input.csvOptions?.nilEncodings { options.nilEncodings = Set(nilEncodings) }
        let encoding = input.csvOptions?.dateEncoding ?? .iso8601
        if encoding == .unixSeconds {
            options.dateParsers = [{ value in try? Self.date(value) }]
        } else {
            let fractional = ISO8601DateFormatter(); fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            let plain = ISO8601DateFormatter(); plain.formatOptions = [.withInternetDateTime]
            options.dateParsers = [{ fractional.date(from: $0) ?? plain.date(from: $0) }]
        }
        let declaredTypes = input.csvOptions?.columnTypes ?? [:]
        let types = declaredTypes.mapValues { type -> CSVType in
            switch type {
            // The installed native CSV integer decoder rejects Int64.min.
            // Native CSV string decoding followed by native column transform
            // preserves the full declared integer range without parsing CSV.
            case .integer: .string
            case .boolean: .boolean
            case .float: .float
            case .double: .double
            case .date: .date
            case .string: .string
            case .data: .data
            }
        }
        // Native row admission asks for one overflow row, then rejects it.
        // The returned table never silently substitutes a truncated input.
        var frame = try DataFrame(csvData: bytes, rows: 0..<(HanlinTabularLimits.maximumRows + 1), types: types, options: options)
        try validate(frame)
        for name in declaredTypes.keys.sorted() where declaredTypes[name] == .integer {
            try requireColumns([name], in: frame)
            guard frame.containsColumn(name, String.self) else { throw HanlinTabularRequest.invalid("native_csv_integer_source_type") }
            var row = 0
            try frame.transformColumn(name) { (value: String?) throws -> Int? in
                defer { row += 1 }
                try Task.checkCancellation()
                guard let value else { return nil }
                guard let exact = Int64(value), let integer = Int(exactly: exact) else {
                    throw HanlinTabularRequest.invalid("declared_csv_integer_out_of_Int64_at_row_\(row)_column_\(name)")
                }
                return integer
            }
        }
        try Task.checkCancellation()
        return frame
    }

    static func validate(_ frame: DataFrame) throws {
        guard frame.shape.rows <= HanlinTabularLimits.maximumRows,
              (1...HanlinTabularLimits.maximumColumns).contains(frame.shape.columns),
              frame.shape.rows * frame.shape.columns <= HanlinTabularLimits.maximumCells,
              Set(frame.columns.map(\.name)).count == frame.shape.columns else { throw HanlinTabularRequest.invalid("native_shape_or_cell_limit") }
        for column in frame.columns {
            try HanlinTabularRequest.name(column.name)
            _ = try type(column)
        }
    }
    static func requireColumns(_ names: [String], in frame: DataFrame) throws {
        guard names.allSatisfy({ frame.indexOfColumn($0) != nil }) else { throw HanlinTabularRequest.invalid("unknown_column") }
    }
}
#endif
