import Foundation
import HanlinLocalization
import HanlinScriptDeviceServices

extension AppleNativeTool {
    static func tabularRowItems(_ table: HanlinTabularTable) throws -> [NativeUIListItem] {
        guard let first = table.columns.first else { return [] }
        let count = first.values.count
        guard table.columns.count <= HanlinTabularLimits.maximumColumns,
              count <= HanlinTabularLimits.maximumPreviewRows,
              count * table.columns.count <= HanlinTabularLimits.maximumPreviewCells,
              table.columns.allSatisfy({ $0.values.count == count }) else {
            throw HanlinHostServiceError.invalidRequest("Native table preview has an invalid shape.")
        }
        return (0..<count).map { row in
            let values = table.columns.map { column in
                let value: String
                if let cell = column.values[row] {
                    value = cell.isEmpty ? RuntimeL10n.appleNative("Empty text") : cell
                } else {
                    value = RuntimeL10n.appleNative("Missing value")
                }
                return column.name + ": " + value
            }.joined(separator: "\n")
            return .init(id: "tabular-row-\(row)",
                title: RuntimeL10n.appleNative("Row") + " \(row + 1)",
                body: values)
        }
    }

    static func tabularPresentationBlocks(_ result: HanlinTabularResult) throws -> [NativeUIBlock] {
        var children: [NativeUIBlock] = []
        var metrics: [NativeUIKeyValue] = []
        if let count = result.rowCount {
            metrics.append(.init(id: "total", key: RuntimeL10n.appleNative("Total rows"), value: String(count)))
        }
        if let count = result.returnedRowCount {
            metrics.append(.init(id: "returned", key: RuntimeL10n.appleNative("Returned rows"), value: String(count)))
        }
        if let table = result.table {
            metrics.append(.init(id: "columns", key: RuntimeL10n.appleNative("Columns"), value: String(table.columns.count)))
            let items = try tabularRowItems(table)
            children.append(.init(id: "tabular-rows", type: .card, title: RuntimeL10n.appleNative("Table preview"),
                body: items.isEmpty ? RuntimeL10n.appleNative("No rows") : nil,
                items: items, compactItemLimit: 4,
                preferredExpandedPresentation: .fullScreen, allowsExpansion: true))
            children.append(.init(id: "tabular-columns", type: .keyValueList, title: RuntimeL10n.appleNative("Column types"),
                keyValues: table.columns.map { .init(id: $0.name, key: $0.name, value: RuntimeL10n.appleNative("tabular.type." + $0.type.rawValue)) },
                compactItemLimit: 4, allowsExpansion: true))
        }
        if let capabilities = result.capabilities {
            metrics.append(.init(id: "available", key: RuntimeL10n.appleNative("Available"),
                value: RuntimeL10n.string(capabilities.apiAvailable ? "Yes" : "No")))
            metrics.append(.init(id: "max-rows", key: RuntimeL10n.appleNative("Maximum input rows"),
                value: String(capabilities.maximumRows)))
            metrics.append(.init(id: "max-bytes", key: RuntimeL10n.appleNative("Maximum input size"),
                value: ByteCountFormatter.string(fromByteCount: Int64(capabilities.maximumInputBytes), countStyle: .file)))
            children.append(.init(id: "tabular-operations", type: .card, title: RuntimeL10n.appleNative("Table operations"),
                items: capabilities.operations.map { .init(id: $0.rawValue,
                    title: RuntimeL10n.appleNative("tabular.operation." + $0.rawValue)) },
                compactItemLimit: 4, allowsExpansion: true))
            if let reason = capabilities.unavailableReason {
                children.append(.init(type: .text, body: reason))
            }
        }
        for statistic in result.statistics ?? [] {
            var values: [NativeUIKeyValue] = [
                .init(id: "present", key: RuntimeL10n.appleNative("Present values"), value: String(statistic.presentCount)),
                .init(id: "missing", key: RuntimeL10n.appleNative("Missing values"), value: String(statistic.missingCount))
            ]
            values += statistic.values.keys.sorted().map {
                .init(id: $0, key: RuntimeL10n.appleNative("tabular.stat." + $0), value: statistic.values[$0] ?? "")
            }
            let precision: String
            switch statistic.nativePrecision {
            case "native_Double_summary_of_Int;integer_extrema_also_returned_exactly":
                precision = RuntimeL10n.appleNative("Integer summaries may round large values. Exact integer minimum and maximum are shown separately.")
            case "native_Float":
                precision = RuntimeL10n.appleNative("Calculated using native single-precision arithmetic.")
            case "native_Double":
                precision = RuntimeL10n.appleNative("Calculated using native double-precision arithmetic.")
            default:
                precision = RuntimeL10n.appleNative("Precision details are included in the complete result.")
            }
            children.append(.init(id: "tabular-statistics-" + statistic.column, type: .keyValueList,
                title: statistic.column, footnote: precision,
                keyValues: values, compactItemLimit: 5, allowsExpansion: true))
        }
        var footnotes = result.warnings ?? []
        if result.truncated == true {
            footnotes.insert(RuntimeL10n.appleNative("The preview contains part of the result. CSV export includes the complete admitted table."), at: 0)
        }
        return [.init(id: "tabular-result", type: .card, title: RuntimeL10n.appleNative("Tabular data"),
            subtitle: RuntimeL10n.appleNative("tabular.operation." + result.operation.rawValue),
            footnote: footnotes.isEmpty ? nil : footnotes.joined(separator: "\n"),
            systemImage: "tablecells", keyValues: metrics, children: children,
            compactItemLimit: 4, preferredExpandedPresentation: .fullScreen, allowsExpansion: true)]
    }

    func tabularResultBlocks(json: String) async throws -> [NativeUIBlock] {
        let result = try JSONDecoder().decode(HanlinTabularResult.self, from: Data(json.utf8))
        var blocks = try Self.tabularPresentationBlocks(result)
        if let csv = result.csv {
            guard csv.mediaType == "text/csv", csv.filenameExtension == "csv",
                  csv.byteCount >= 0, csv.byteCount <= HanlinTabularLimits.maximumOutputBytes,
                  let bytes = Data(base64Encoded: csv.dataBase64), bytes.count == csv.byteCount else {
                throw HanlinHostServiceError.invalidRequest("Native CSV artifact metadata does not match its bytes.")
            }
            try Task.checkCancellation()
            guard let file = try await retainArtifact(
                ["dataBase64": csv.dataBase64, "mimeType": csv.mediaType], fallbackFileName: "table.csv") else {
                throw HanlinHostServiceError.invalidRequest("The original file service did not retain the CSV artifact.")
            }
            blocks.append(.init(id: "tabular-csv", type: .card, title: RuntimeL10n.appleNative("Exported CSV"),
                subtitle: String(csv.rowCount) + " " + RuntimeL10n.appleNative("rows"),
                systemImage: "tablecells", keyValues: [
                    .init(key: RuntimeL10n.appleNative("File size"),
                        value: ByteCountFormatter.string(fromByteCount: Int64(csv.byteCount), countStyle: .file))
                ], file: file))
        }
        return blocks
    }
}
