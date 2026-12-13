import Foundation
import Testing
@testable import HanlinScriptDeviceServices
#if canImport(TabularData)
import TabularData
import CryptoKit
#endif

@Suite(.serialized)
struct HanlinAppleTabularTests {
    @Test(arguments: [
        #"{"operation":"unknown"}"#,
        #"{"operation":"capabilities","path":"/etc/passwd"}"#,
        #"{"operation":"inspect","input":null}"#,
        #"{"operation":"inspect","input":{}}"#,
        #"{"operation":"inspect","input":{"url":"file:///tmp/a.csv"}}"#,
        #"{"operation":"inspect","input":{"csvBase64":"?"}}"#,
        #"{"operation":"inspect","input":{"table":{"columns":[]}}}"#,
        #"{"operation":"inspect","input":{"table":{"columns":[{"name":"x","type":"integer","values":["1"]},{"name":"x","type":"integer","values":["2"]}]}}}"#,
        #"{"operation":"inspect","input":{"table":{"columns":[{"name":"x","type":"integer","values":["1"]},{"name":"y","type":"integer","values":[]}]}}}"#,
        #"{"operation":"inspect","input":{"csvBase64":"YQoxCg==","table":{"columns":[{"name":"a","type":"integer","values":["1"]}]}}}"#,
        #"{"operation":"inspect","input":{"csvBase64":"YQoxCg=="},"rowLimit":0}"#,
        #"{"operation":"filter","input":{"csvBase64":"YQoxCg=="},"filter":{"column":"a","comparison":"equal"}}"#,
        #"{"operation":"filter","input":{"csvBase64":"YQoxCg=="},"filter":{"column":"a","comparison":"is_missing","value":"1"}}"#,
        #"{"operation":"inspect","input":{"csvBase64":"YQoxCg=="},"ascending":true}"#
    ])
    func invalidWireContractsStopBeforeResourceAccess(_ json: String) {
        #expect(throws: (any Error).self) { try HanlinTabularRequest.decode(json) }
    }

    @Test
    func capabilitiesAndCatalogExposeAllOperationsWithoutFileAccess() async throws {
        let result = try await HanlinAppleTabularService().execute(.init(operation: .capabilities))
        #expect(result.capabilities?.operations.count == 11)
        #expect(result.table == nil && result.csv == nil)
        let descriptors = HanlinAppleCapabilityCatalog.tabularOperations
        #expect(descriptors.count == 11)
        for operation in HanlinTabularOperation.allCases {
            let descriptor = try #require(descriptors.first { $0.operationID == "tabular." + operation.rawValue })
            let properties = try #require(try descriptor.requestSchemaObject()["properties"] as? [String: Any])
            #expect(properties["path"] == nil && properties["url"] == nil)
            #expect((properties["input"] != nil) == (operation != .capabilities))
            #expect(descriptor.exposure["builtinTool"] == "notExposed")
            #expect(!descriptor.mayRequestSystemPermission)
        }
    }

    @Test
    func cancellationStopsBeforeNativeCSVRead() async {
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await HanlinAppleTabularService().execute(.init(operation: .inspect, input: .init()),
                                                                input: .data(Data("x\n1\n".utf8)))
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }

    #if canImport(TabularData)
    @Test
    func nativeCSVPreservesExactIntegersQuotedHebrewNewlinesAndOriginalFile() async throws {
        let csv = "id,name,score,note\n9007199254740993,\"שלום, עולם\",1.5,\"first\nsecond\"\n-9223372036854775808,\"בדיקה\",,\"quote \"\"value\"\"\"\n"
        let bytes = Data(csv.utf8)
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("hanlin-tabular-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: root) }
        let file = root.appendingPathComponent("authorized.csv"); try bytes.write(to: file)
        let input = HanlinTabularInput(csvOptions: .init(columnTypes: ["id": .integer, "name": .string, "score": .double, "note": .string]))
        let result = try await HanlinAppleTabularService().execute(.init(operation: .inspect, input: input), input: .fileURL(file))
        #expect(result.rowCount == 2 && result.truncated == false)
        #expect(try values(result, "id") == ["9007199254740993", "-9223372036854775808"])
        #expect(try values(result, "name") == ["שלום, עולם", "בדיקה"])
        #expect(try values(result, "score") == ["1.5", nil])
        #expect(try values(result, "note") == ["first\nsecond", "quote \"value\""])
        let after = try Data(contentsOf: file); #expect(after == bytes)
        print("TABULAR_SOURCE_RECEIPT bytes=\(bytes.count) sha256=\(SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()) originalUnchanged=\(after == bytes)")
    }

    @Test
    func nativeTypedColumnsKeepEveryTypeAndDistinguishNullFromEmptyString() async throws {
        let table = HanlinTabularTable(columns: [
            .init(name: "integer", type: .integer, values: ["9223372036854775807", "-9223372036854775808"]),
            .init(name: "boolean", type: .boolean, values: ["true", "false"]),
            .init(name: "float", type: .float, values: ["1.5", "+infinity"]),
            .init(name: "double", type: .double, values: ["-0.0", "nan"]),
            .init(name: "date", type: .date, values: ["1796342400.125", nil]),
            .init(name: "string", type: .string, values: ["", nil]),
            .init(name: "data", type: .data, values: ["AAEC", ""])
        ])
        let result = try await run(.init(operation: .inspect, input: .init(table: table)))
        #expect(result.table == table)
        let json = try JSONEncoder().encode(result.table!)
        let roundTrip = try JSONDecoder().decode(HanlinTabularTable.self, from: json)
        #expect(roundTrip == table)
        let noNilCSV = HanlinTabularInput(csvBase64: Data("text\n\"\"\n".utf8).base64EncodedString(),
            csvOptions: .init(columnTypes: ["text": .string], nilEncodings: []))
        let literalEmpty = try await run(.init(operation: .inspect, input: noNilCSV))
        #expect(try values(literalEmpty, "text") == [""])
    }

    @Test
    func nativeSelectionFilterAndSortKeepExactIntegerOrdering() async throws {
        let table = HanlinTabularTable(columns: [
            .init(name: "id", type: .integer, values: ["9007199254740993", "9007199254740992", "9007199254740994"]),
            .init(name: "text", type: .string, values: ["א", "ב", "אב"])
        ])
        let input = HanlinTabularInput(table: table)
        let selected = try await run(.init(operation: .select, input: input, columns: ["text", "id"]))
        #expect(selected.table?.columns.map(\.name) == ["text", "id"])
        let filtered = try await run(.init(operation: .filter, input: input,
            filter: .init(column: "id", comparison: .greater, value: "9007199254740992")))
        #expect(try values(filtered, "id") == ["9007199254740993", "9007199254740994"])
        let sorted = try await run(.init(operation: .sort, input: input, column: "id", ascending: false))
        #expect(try values(sorted, "id") == ["9007199254740994", "9007199254740993", "9007199254740992"])
        let contains = try await run(.init(operation: .filter, input: input, filter: .init(column: "text", comparison: .contains, value: "א")))
        #expect(try values(contains, "text") == ["א", "אב"])
    }

    @Test
    func nativeMissingValueTransformsRetainInputAndExplicitNullSemantics() async throws {
        let original = sample()
        let input = HanlinTabularInput(table: original)
        let filled = try await run(.init(operation: .fillMissing, input: input, column: "score", value: "7.5"))
        #expect(try values(filled, "score") == ["10.0", "7.5", "30.0"])
        let dropped = try await run(.init(operation: .dropMissing, input: input, columns: ["score"]))
        #expect(try values(dropped, "id") == ["1", "3"])
        let missing = try await run(.init(operation: .filter, input: input, filter: .init(column: "score", comparison: .isMissing)))
        #expect(try values(missing, "id") == ["2"])
        let notEqual = try await run(.init(operation: .filter, input: input, filter: .init(column: "score", comparison: .notEqual, value: "10")))
        #expect(try values(notEqual, "id") == ["3"])
        #expect(input.table == original)
    }

    @Test
    func nativeGroupingCountsRetainTheMissingGroup() async throws {
        let input = HanlinTabularInput(table: .init(columns: [.init(name: "group", type: .string, values: ["a", "b", "a", nil])]))
        let result = try await run(.init(operation: .groupCounts, input: input, column: "group"))
        let grouped = Dictionary(uniqueKeysWithValues: zip(try values(result, "group"), try values(result, "count")))
        #expect(grouped["a"] == "2" && grouped["b"] == "1")
        #expect(grouped[nil] == "1")
        #expect(result.rowCount == 3)
    }

    @Test(arguments: HanlinTabularJoinKind.allCases)
    func nativeJoinKindsReturnActualMatchedAndUnmatchedRows(_ kind: HanlinTabularJoinKind) async throws {
        let left = HanlinTabularInput(table: .init(columns: [
            .init(name: "id", type: .integer, values: ["1", "2"]), .init(name: "leftValue", type: .string, values: ["L1", "L2"])]))
        let right = HanlinTabularInput(table: .init(columns: [
            .init(name: "id", type: .integer, values: ["2", "3"]), .init(name: "rightValue", type: .string, values: ["R2", "R3"])]))
        let result = try await run(.init(operation: .join, input: left, right: right, join: .init(leftColumn: "id", rightColumn: "id", kind: kind)))
        let nativeKinds: [HanlinTabularJoinKind: JoinKind] = [.inner: .inner, .left: .left, .right: .right, .full: .full]
        let originalLeft: DataFrame = ["id": [1, 2], "leftValue": ["L1", "L2"]]
        let originalRight: DataFrame = ["id": [2, 3], "rightValue": ["R2", "R3"]]
        let original = originalLeft.joined(originalRight, on: (left: "id", right: "id"), kind: nativeKinds[kind]!)
        let leftName = try #require(original.columns.first { $0.compactMap { $0 as? String }.contains("L2") }).name
        let rightName = try #require(original.columns.first { $0.compactMap { $0 as? String }.contains("R2") }).name
        let expected: [HanlinTabularJoinKind: Int] = [.inner: 1, .left: 2, .right: 2, .full: 3]
        #expect(result.rowCount == expected[kind])
        #expect(result.table?.columns.map(\.name) == original.columns.map(\.name))
        #expect(try values(result, leftName).contains("L2"))
        #expect(try values(result, rightName).contains("R2"))
        if kind == .left || kind == .full { #expect(try values(result, rightName).contains(nil)) }
        if kind == .right || kind == .full { #expect(try values(result, leftName).contains(nil)) }
        print("TABULAR_NATIVE_JOIN kind=\(kind.rawValue) columns=\(original.columns.map(\.name)) rows=\(original.shape.rows)")
    }

    @Test
    func nativeNullJoinBehaviorIsPreservedWithoutAssumingSQLSemantics() async throws {
        let leftNative: DataFrame = ["key": [nil, "x"], "left": ["L0", "L1"]]
        let rightNative: DataFrame = ["key": [nil, "x"], "right": ["R0", "R1"]]
        let native = leftNative.joined(rightNative, on: (left: "key", right: "key"), kind: .inner)
        let left = HanlinTabularInput(table: .init(columns: [.init(name: "key", type: .string, values: [nil, "x"]), .init(name: "left", type: .string, values: ["L0", "L1"])]))
        let right = HanlinTabularInput(table: .init(columns: [.init(name: "key", type: .string, values: [nil, "x"]), .init(name: "right", type: .string, values: ["R0", "R1"])]))
        let result = try await run(.init(operation: .join, input: left, right: right, join: .init(leftColumn: "key", rightColumn: "key")))
        let leftName = try #require(native.columns.first { $0.compactMap { $0 as? String }.contains("L1") }).name
        #expect(result.rowCount == native.shape.rows)
        #expect(Set(try values(result, leftName)) == Set(native[leftName, String.self].map { $0 }))
        print("TABULAR_NATIVE_NULL_JOIN rows=\(native.shape.rows)")
    }

    @Test
    func statisticsUseNativeSummaryAndKeepExactIntegerExtrema() async throws {
        let input = HanlinTabularInput(table: .init(columns: [
            .init(name: "d", type: .double, values: ["1", "2", nil, "3"]),
            .init(name: "i", type: .integer, values: ["9007199254740993", nil, "9223372036854775807", nil]),
            .init(name: "empty", type: .double, values: [nil, nil, nil, nil])]))
        let result = try await run(.init(operation: .statistics, input: input))
        let double = try #require(result.statistics?.first { $0.column == "d" })
        let original = Column<Double>(name: "d", contents: [1, 2, nil, 3]).numericSummary()
        #expect(double.presentCount == 3 && double.missingCount == 1)
        #expect(double.values["mean"] == String(original.mean))
        #expect(double.values["standardDeviation"] == String(original.standardDeviation))
        let integer = try #require(result.statistics?.first { $0.column == "i" })
        #expect(integer.values["exactIntegerMinimum"] == "9007199254740993")
        #expect(integer.values["exactIntegerMaximum"] == "9223372036854775807")
        #expect(integer.nativePrecision.contains("Double"))
        let empty = try #require(result.statistics?.first { $0.column == "empty" })
        #expect(empty.presentCount == 0 && empty.missingCount == 4)
        print("TABULAR_NATIVE_EMPTY_SUMMARY \(empty.values)")
    }

    @Test
    func nativeCSVExportContainsFullTableBeyondPreviewAndRoundTripsDatesAndNulls() async throws {
        let table = HanlinTabularTable(columns: [
            .init(name: "id", type: .integer, values: ["9007199254740993", "2", "3"]),
            .init(name: "text", type: .string, values: ["שלום, עולם", "line\nnext", nil]),
            .init(name: "date", type: .date, values: ["1796342400.125", nil, "0.0"])
        ])
        let exported = try await run(.init(operation: .exportCSV, input: .init(table: table), rowLimit: 1,
            exportOptions: .init(nilEncoding: "MISSING", newline: "\r\n")))
        #expect(exported.rowCount == 3 && exported.returnedRowCount == 1 && exported.truncated == true)
        let artifact = try #require(exported.csv)
        let bytes = try #require(Data(base64Encoded: artifact.dataBase64))
        #expect(artifact.rowCount == 3 && artifact.byteCount == bytes.count)
        #expect(String(decoding: bytes, as: UTF8.self).contains("\r\n"))
        let imported = try await run(.init(operation: .inspect, input: .init(csvBase64: artifact.dataBase64,
            csvOptions: .init(columnTypes: ["id": .integer, "text": .string, "date": .date], nilEncodings: ["MISSING"], dateEncoding: .unixSeconds))))
        #expect(imported.table == table)
        print("TABULAR_NATIVE_EXPORT bytes=\(bytes.count) rows=\(artifact.rowCount) preview=\(exported.returnedRowCount!)")
    }

    @Test
    func invalidScalarsColumnsAndJoinExpansionFailBeforeNativePreconditions() async throws {
        for column in [HanlinTabularColumn(name: "x", type: .integer, values: ["9223372036854775808"]),
                       .init(name: "x", type: .integer, values: ["01"]),
                       .init(name: "x", type: .boolean, values: ["yes"]),
                       .init(name: "x", type: .date, values: ["nan"]),
                       .init(name: "x", type: .data, values: ["!"])] {
            await #expect(throws: (any Error).self) { try await run(.init(operation: .inspect, input: .init(table: .init(columns: [column])))) }
        }
        for operation in [HanlinTabularOperation.sort, .groupCounts, .fillMissing] {
            await #expect(throws: (any Error).self) {
                try await run(.init(operation: operation, input: .init(table: sample()), column: "missing", value: operation == .fillMissing ? "0" : nil))
            }
        }
        let many = HanlinTabularInput(table: .init(columns: [.init(name: "id", type: .integer, values: Array(repeating: "1", count: 101))]))
        await #expect(throws: (any Error).self) {
            try await run(.init(operation: .join, input: many, right: many, join: .init(leftColumn: "id", rightColumn: "id")))
        }
        let namedCount = HanlinTabularInput(table: .init(columns: [.init(name: "count", type: .integer, values: ["1"])]))
        await #expect(throws: (any Error).self) { try await run(.init(operation: .groupCounts, input: namedCount, column: "count")) }
        let collision = HanlinTabularInput(table: sample())
        await #expect(throws: (any Error).self) { try await run(.init(operation: .join, input: collision, right: collision, join: .init(leftColumn: "id", rightColumn: "id"))) }
        let largeCell = HanlinTabularInput(table: .init(columns: [.init(name: "id", type: .integer, values: ["1"]),
            .init(name: "large", type: .string, values: [String(repeating: "x", count: 1_024 * 1_024)])]))
        let repeated = HanlinTabularInput(table: .init(columns: [.init(name: "id", type: .integer, values: Array(repeating: "1", count: 25))]))
        await #expect(throws: (any Error).self) { try await run(.init(operation: .join, input: largeCell, right: repeated, join: .init(leftColumn: "id", rightColumn: "id"))) }
    }

    @Test
    func nativeMalformedCSVAndOverflowRowsAreNotSuccessfulEmptyOrPartialResults() async throws {
        let malformed = Data("a,b\n1,2,3\n".utf8)
        await #expect(throws: (any Error).self) {
            try await HanlinAppleTabularService().execute(.init(operation: .inspect, input: .init()), input: .data(malformed))
        }
        let tooMany = Data(("id\n" + String(repeating: "1\n", count: HanlinTabularLimits.maximumRows + 1)).utf8)
        await #expect(throws: (any Error).self) {
            try await HanlinAppleTabularService().execute(.init(operation: .inspect, input: .init(), rowLimit: 1), input: .data(tooMany))
        }
        let oversized = Data(repeating: 32, count: HanlinTabularLimits.maximumInputBytes + 1)
        await #expect(throws: (any Error).self) {
            try await HanlinAppleTabularService().execute(.init(operation: .inspect, input: .init()), input: .data(oversized))
        }
    }

    @Test
    func declaredIntegerCSVUsesNativeStringDecodeAndNativeColumnTransformForFullInt64() async throws {
        let bytes = Data("id\n-9223372036854775808\n9223372036854775807\n".utf8)
        do {
            let native = try DataFrame(csvData: bytes, types: ["id": .integer])
            #expect(Array(native["id", Int.self]) == [Int.min, Int.max])
            print("TABULAR_DIRECT_CSV_INT64_MIN native_integer_decoder_supported")
        } catch {
            #expect(error is CSVReadingError)
            print("TABULAR_DIRECT_CSV_INT64_MIN native_integer_decoder_error=\(error)")
        }
        let result = try await run(.init(operation: .inspect, input: .init(csvBase64: bytes.base64EncodedString(),
            csvOptions: .init(columnTypes: ["id": .integer]))))
        #expect(try values(result, "id") == ["-9223372036854775808", "9223372036854775807"])
        let outside = HanlinTabularInput(csvBase64: Data("id\n9223372036854775808\n".utf8).base64EncodedString(),
            csvOptions: .init(columnTypes: ["id": .integer]))
        await #expect(throws: (any Error).self) { try await run(.init(operation: .inspect, input: outside)) }
        for value in [" 1", "1 ", "\t1"] {
            let input = HanlinTabularInput(csvBase64: Data("id\n\"\(value)\"\n".utf8).base64EncodedString(),
                csvOptions: .init(columnTypes: ["id": .integer]))
            do {
                _ = try await run(.init(operation: .inspect, input: input))
                Issue.record("Declared integer scalar with surrounding whitespace must fail")
            } catch HanlinAppleDeviceServiceError.invalidRequest(let message) {
                #expect(message.contains("declared_csv_integer_out_of_Int64_at_row_0_column_id"))
            }
        }
        let noncanonicalCSV = HanlinTabularInput(csvBase64: Data("id\n+001\n-0\n".utf8).base64EncodedString(),
            csvOptions: .init(columnTypes: ["id": .integer]))
        let canonical = try await run(.init(operation: .inspect, input: noncanonicalCSV))
        #expect(try values(canonical, "id") == ["1", "0"])
    }

    @Test
    func emptyNativeTablesPreserveColumnsAndGenuineEmptyResults() async throws {
        let input = HanlinTabularInput(csvBase64: Data("value\n".utf8).base64EncodedString(),
            csvOptions: .init(columnTypes: ["value": .double]))
        let result = try await run(.init(operation: .inspect, input: input))
        #expect(result.rowCount == 0 && result.returnedRowCount == 0 && result.truncated == false)
        #expect(try values(result, "value").isEmpty)
        let statistics = try await run(.init(operation: .statistics, input: .init(table: result.table)))
        #expect(statistics.statistics?.first?.presentCount == 0)
        #expect(statistics.statistics?.first?.missingCount == 0)
        let exported = try await run(.init(operation: .exportCSV, input: .init(table: result.table)))
        #expect(exported.csv?.rowCount == 0)
        let grouped = try await run(.init(operation: .groupCounts, input: .init(table: .init(columns: [
            .init(name: "group", type: .string, values: [])])), column: "group"))
        #expect(grouped.rowCount == 0)
        #expect(grouped.table?.columns.map(\.name) == ["group", "count"])
    }

    private func run(_ request: HanlinTabularRequest) async throws -> HanlinTabularResult {
        try await HanlinAppleTabularService().execute(request)
    }
    private func values(_ result: HanlinTabularResult, _ name: String) throws -> [String?] {
        try #require(result.table?.columns.first { $0.name == name }).values
    }
    private func sample() -> HanlinTabularTable {
        .init(columns: [.init(name: "id", type: .integer, values: ["1", "2", "3"]),
                        .init(name: "score", type: .double, values: ["10.0", nil, "30.0"]),
                        .init(name: "group", type: .string, values: ["a", "b", nil])])
    }
    #endif
}
