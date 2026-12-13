import Foundation
import Dispatch
import Testing
@testable import HanlinScriptDeviceServices
#if canImport(TabularData)
import TabularData

@Suite(.serialized)
struct HanlinAppleTabularPreviewAccountingTests {
    @Test(arguments: [0, 1, 2, 3, 4, Int.max])
    func limitedCostsKeepEveryNativeTypeAndMissingValue(_ limit: Int) throws {
        let frame = Self.mixedFrame()
        // Five scalar columns cost 65 each. The five UTF-8 string bytes
        // conservatively cost 33; two Data bytes cost seven after base64.
        let expected = [365, 35, 331]
        let limited = try HanlinAppleTabularService.rowByteUpperBounds(frame, limit: limit)
        let complete = try HanlinAppleTabularService.rowByteUpperBounds(frame)
        #expect(limited == Array(expected.prefix(limit)))
        #expect(complete == expected)
        #expect(frame.shape.rows == 3 && frame.shape.columns == 7)
    }

    @Test(arguments: [0, 1, 200, Int.max])
    func emptyNativeColumnsKeepZeroRowAccounting(_ limit: Int) throws {
        let frame = DataFrame(columns: [
            Column<Int>(name: "integer", contents: [Int?]()).eraseToAnyColumn(),
            Column<String>(name: "שלום", contents: [String?]()).eraseToAnyColumn()
        ])
        try HanlinAppleTabularService.validate(frame)
        let limited = try HanlinAppleTabularService.rowByteUpperBounds(frame, limit: limit)
        let complete = try HanlinAppleTabularService.rowByteUpperBounds(frame)
        try HanlinAppleTabularService.requireOutputBudget(frame, limit: limit)
        #expect(limited.isEmpty && complete.isEmpty)
        #expect(frame.columns.map(\.name) == ["integer", "שלום"])
    }

    @Test(arguments: [1, 2, 1_000])
    func servicePreviewKeepsExactScalarsAndActualMetadata(_ limit: Int) async throws {
        let table = Self.mixedTable()
        let original = table
        let result = try await HanlinAppleTabularService().execute(
            .init(operation: .inspect, input: .init(table: table), rowLimit: limit))
        let expected = HanlinTabularTable(columns: table.columns.map {
            .init(name: $0.name, type: $0.type, values: Array($0.values.prefix(limit)))
        })
        #expect(result.table == expected)
        #expect(result.rowCount == 3)
        #expect(result.returnedRowCount == min(3, limit))
        #expect(result.truncated == (limit < 3))
        #expect(result.csv == nil)
        #expect(table == original)
    }

    @Test
    func oneRowPreviewDoesNotAuthorizeOversizedFullCSV() async throws {
        let table = Self.largeTailTable()
        let result = try await HanlinAppleTabularService().execute(
            .init(operation: .inspect, input: .init(table: table), rowLimit: 1))
        #expect(result.table?.columns.first?.values == ["small"])
        #expect(result.rowCount == 4 && result.returnedRowCount == 1 && result.truncated == true)
        await Self.expectCode("conservative_serialized_output_byte_limit") {
            _ = try await HanlinAppleTabularService().execute(
                .init(operation: .exportCSV, input: .init(table: table), rowLimit: 1))
        }
    }

    @Test(arguments: [2, 3, 4, 1_000])
    func previewByteGuardStillCountsEveryReturnedLargeCell(_ limit: Int) async throws {
        let request = HanlinTabularRequest(
            operation: .inspect, input: .init(table: Self.largeTailTable()), rowLimit: limit)
        if limit >= 4 {
            await Self.expectCode("conservative_serialized_output_byte_limit") {
                _ = try await HanlinAppleTabularService().execute(request)
            }
        } else {
            let result = try await HanlinAppleTabularService().execute(request)
            #expect(result.rowCount == 4 && result.returnedRowCount == limit && result.truncated == true)
            #expect(result.table?.columns.first?.values.count == limit)
            let values = try #require(result.table?.columns.first?.values)
            let last = try #require(values.last ?? nil)
            #expect(last.utf8.count == 1_024 * 1_024)
        }
    }

    @Test(arguments: [false, true])
    func joinStillChargesLargeTailOnEitherCompleteInput(_ largeOnRight: Bool) async {
        let large = HanlinTabularInput(table: .init(columns: [
            .init(name: "id", type: .integer, values: ["1", "2"]),
            .init(name: "payload", type: .string,
                  values: ["small", String(repeating: "x", count: 1_024 * 1_024)])
        ]))
        let repeated = HanlinTabularInput(table: .init(columns: [
            .init(name: "id", type: .integer, values: ["1", "2", "1"])
        ]))
        await Self.expectCode("conservative_join_output_byte_limit") {
            _ = try await HanlinAppleTabularService().execute(.init(
                operation: .join, input: largeOnRight ? repeated : large,
                right: largeOnRight ? large : repeated,
                join: .init(leftColumn: "id", rightColumn: "id"), rowLimit: 1))
        }
    }

    @Test
    func nativeCSVStillExportsRowsBeyondMaximumPreview() async throws {
        let count = 1_001
        let integers = Array(0..<count)
        let labels = integers.map { "row-\($0)" }
        let table = HanlinTabularTable(columns: [
            .init(name: "number", type: .integer, values: integers.map { String($0) }),
            .init(name: "label", type: .string, values: labels.map { Optional($0) })
        ])
        let native = DataFrame(columns: [
            Column<Int>(name: "number", contents: integers.map { Optional($0) }).eraseToAnyColumn(),
            Column<String>(name: "label", contents: labels.map { Optional($0) }).eraseToAnyColumn()
        ])
        let expected = try native.csvRepresentation(options: CSVWritingOptions())
        let result = try await HanlinAppleTabularService().execute(
            .init(operation: .exportCSV, input: .init(table: table), rowLimit: 1))
        let artifact = try #require(result.csv)
        let actual = try #require(Data(base64Encoded: artifact.dataBase64))
        #expect(actual == expected)
        #expect(artifact.byteCount == actual.count && artifact.rowCount == count)
        #expect(result.rowCount == count && result.returnedRowCount == 1 && result.truncated == true)
        #expect(result.table?.columns.first?.values == ["0"])
        #expect(table.columns.first?.values.last == "1000")
    }

    @Test(arguments: ["9223372036854775808", "invalid", "01"])
    func invalidOmittedTailStillFailsOriginalInputValidation(_ value: String) async {
        let table = HanlinTabularTable(columns: [
            .init(name: "integer", type: .integer, values: ["1", value])
        ])
        await Self.expectCode("integer_requires_canonical_Int64_scalar") {
            _ = try await HanlinAppleTabularService().execute(
                .init(operation: .inspect, input: .init(table: table), rowLimit: 1))
        }
    }

    @Test(arguments: [0, -1, Int.min, 1_001, Int.max])
    func invalidPublicRowLimitsRetainOriginalError(_ limit: Int) async {
        await Self.expectCode("row_limit") {
            _ = try await HanlinAppleTabularService().execute(
                .init(operation: .inspect, input: .init(table: Self.mixedTable()), rowLimit: limit))
        }
    }

    @Test(arguments: [0, 1, 3])
    func cancellationStillPrecedesEveryFullOrLimitedColumnWalk(_ limit: Int) async {
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            let frame = Self.mixedFrame()
            if limit == 3 {
                _ = try HanlinAppleTabularService.rowByteUpperBounds(frame)
            } else {
                _ = try HanlinAppleTabularService.rowByteUpperBounds(frame, limit: limit)
            }
            try HanlinAppleTabularService.requireOutputBudget(frame, limit: limit)
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }

    @Test
    func boundedAccountingDiagnosticBenchmark() throws {
        let frame = Self.benchmarkFrame()
        try HanlinAppleTabularService.validate(frame)
        try HanlinAppleTabularService.requireOutputBudget(frame, limit: frame.shape.rows)
        let limits = [1, 200, 1_000, 10_000]
        var rows: [[String: Any]] = []
        for limit in limits {
            // Warm both paths. The reference uses the retained production
            // full-frame helper, not a copied accounting implementation.
            let reference = try HanlinAppleTabularService.rowByteUpperBounds(frame).prefix(limit).reduce(0, +)
            let current = try HanlinAppleTabularService.rowByteUpperBounds(frame, limit: limit).reduce(0, +)
            #expect(reference == current)
            var completeDurations: [UInt64] = []
            var limitedDurations: [UInt64] = []
            var checksum = 0
            for sample in 0..<5 {
                func complete() throws -> (UInt64, Int) {
                    let start = DispatchTime.now().uptimeNanoseconds
                    let sum = try HanlinAppleTabularService.rowByteUpperBounds(frame).prefix(limit).reduce(0, +)
                    return (DispatchTime.now().uptimeNanoseconds - start, sum)
                }
                func limited() throws -> (UInt64, Int) {
                    let start = DispatchTime.now().uptimeNanoseconds
                    let sum = try HanlinAppleTabularService.rowByteUpperBounds(frame, limit: limit).reduce(0, +)
                    return (DispatchTime.now().uptimeNanoseconds - start, sum)
                }
                let full: (UInt64, Int)
                let bounded: (UInt64, Int)
                if sample.isMultiple(of: 2) {
                    full = try complete(); bounded = try limited()
                } else {
                    bounded = try limited(); full = try complete()
                }
                #expect(full.1 == reference && bounded.1 == reference)
                completeDurations.append(full.0); limitedDurations.append(bounded.0)
                checksum += full.1 + bounded.1
            }
            rows.append([
                "limit": limit,
                "fullAccountingNanoseconds": completeDurations,
                "limitedAccountingNanoseconds": limitedDurations,
                "checksum": checksum,
                "equalCost": reference
            ])
        }
        let report: [String: Any] = [
            "kind": "diagnostic_same_process_accounting_only",
            "rows": frame.shape.rows,
            "columns": frame.shape.columns,
            "cells": frame.shape.rows * frame.shape.columns,
            "warmupsPerPathPerLimit": 1,
            "samplesPerPathPerLimit": 5,
            "alternatingOrder": true,
            "monotonicClock": "DispatchTime.uptimeNanoseconds",
            "thresholdAsserted": false,
            "baseline": "retained production full-row helper then prefix",
            "os": ProcessInfo.processInfo.operatingSystemVersionString,
            "measurements": rows
        ]
        let data = try JSONSerialization.data(withJSONObject: report, options: [.sortedKeys])
        print("TABULAR_PREVIEW_ACCOUNTING_BENCHMARK " + String(decoding: data, as: UTF8.self))
    }

    private static func mixedFrame() -> DataFrame {
        DataFrame(columns: [
            Column<Int>(name: "integer", contents: [Int.max, nil, Int.min]).eraseToAnyColumn(),
            Column<Bool>(name: "boolean", contents: [true, nil, false]).eraseToAnyColumn(),
            Column<Float>(name: "float", contents: [.infinity, nil, -.infinity]).eraseToAnyColumn(),
            Column<Double>(name: "double", contents: [.nan, nil, -0.0]).eraseToAnyColumn(),
            Column<Date>(name: "date", contents: [
                Date(timeIntervalSince1970: 1_796_342_400.125), nil, Date(timeIntervalSince1970: 0)
            ]).eraseToAnyColumn(),
            Column<String>(name: "string", contents: ["ש\n\\\"", nil, ""]).eraseToAnyColumn(),
            Column<Data>(name: "data", contents: [Data([0, 255]), nil, Data()]).eraseToAnyColumn()
        ])
    }

    private static func mixedTable() -> HanlinTabularTable {
        .init(columns: [
            .init(name: "integer", type: .integer, values: ["9223372036854775807", nil, "-9223372036854775808"]),
            .init(name: "boolean", type: .boolean, values: ["true", nil, "false"]),
            .init(name: "float", type: .float, values: ["+infinity", nil, "-infinity"]),
            .init(name: "double", type: .double, values: ["nan", nil, "-0.0"]),
            .init(name: "date", type: .date, values: ["1796342400.125", nil, "0.0"]),
            .init(name: "string", type: .string, values: ["ש\n\\\"", nil, ""]),
            .init(name: "data", type: .data, values: ["AP8=", nil, ""])
        ])
    }

    private static func largeTailTable() -> HanlinTabularTable {
        .init(columns: [.init(name: "value", type: .string, values: [
            "small",
            String(repeating: "x", count: 1_024 * 1_024),
            String(repeating: "x", count: 1_024 * 1_024),
            String(repeating: "x", count: 1_024 * 1_024)
        ])])
    }

    private static func benchmarkFrame() -> DataFrame {
        let count = 10_000
        var columns: [AnyColumn] = []
        for index in 0..<25 {
            let name = "column\(index)"
            switch index % 7 {
            case 0: columns.append(Column<Int>(name: name, contents: (0..<count).map { Optional($0) }).eraseToAnyColumn())
            case 1: columns.append(Column<Bool>(name: name, contents: (0..<count).map {
                $0.isMultiple(of: 97) ? nil : Optional($0.isMultiple(of: 2))
            }).eraseToAnyColumn())
            case 2: columns.append(Column<Float>(name: name, contents: Array(repeating: Optional(1.25), count: count)).eraseToAnyColumn())
            case 3: columns.append(Column<Double>(name: name, contents: Array(repeating: Optional(2.5), count: count)).eraseToAnyColumn())
            case 4: columns.append(Column<Date>(name: name, contents: Array(repeating: Optional(Date(timeIntervalSince1970: 1_796_342_400.125)), count: count)).eraseToAnyColumn())
            case 5: columns.append(Column<String>(name: name, contents: Array(repeating: Optional("שלום"), count: count)).eraseToAnyColumn())
            default: columns.append(Column<Data>(name: name, contents: Array(repeating: Optional(Data(repeating: 7, count: 16)), count: count)).eraseToAnyColumn())
            }
        }
        return DataFrame(columns: columns)
    }

    private static func expectCode(_ code: String, _ operation: () async throws -> Void) async {
        do {
            try await operation()
            Issue.record("Expected original tabular error \(code)")
        } catch HanlinAppleDeviceServiceError.invalidRequest(let detail) {
            #expect(detail == "tabular_" + code)
        } catch {
            Issue.record("Unexpected error while expecting \(code): \(error)")
        }
    }
}
#endif
