import Foundation
import Testing
@testable import HanlinScriptDeviceServices

@Suite("Shared Health request and catalog contracts")
struct HanlinAppleHealthContractTests {
    @Test func discoveryIsMinimalAndMutationOperationsAreAbsent() throws {
        let request = try HanlinHealthRequest.decode(#"{"operation":"capabilities"}"#)
        #expect(request.operation == .capabilities)
        let expected: Set<String> = ["capabilities", "types", "authorization_status", "request_authorization",
            "sources", "units", "query_samples", "query_changes", "query_statistics", "query_statistics_collection",
            "read_characteristics", "activity_summaries", "workouts"]
        #expect(Set(HanlinHealthOperation.allCases.map(\.rawValue)) == expected)
        let entries = HanlinAppleCapabilityCatalog.search(.init(family: "health"))
        #expect(Set(entries.map(\.operationID)) == Set(expected.map { "health." + $0 }))
        #expect(entries.allSatisfy { $0.verification["device"] == "NOT_RUN" && $0.verification["E2E"] == "NOT_RUN" })
        #expect(entries.filter(\.mayRequestSystemPermission).map(\.operationID) == ["health.request_authorization"])
    }

    @Test(arguments: [
        #"{"operation":"capabilities","typeIdentifier":"HKQuantityTypeIdentifierStepCount"}"#,
        #"{"operation":"types","kind":null}"#,
        #"{"operation":"request_authorization","typeIdentifiers":[]}"#,
        #"{"operation":"request_authorization","typeIdentifiers":["HKQuantityTypeIdentifierStepCount"],"writeTypeIdentifiers":["HKQuantityTypeIdentifierStepCount"]}"#,
        #"{"operation":"write_samples","samples":[]}"#,
        #"{"operation":"query_samples","typeIdentifier":"HKQuantityTypeIdentifierStepCount","query":{"startDate":"2026-12-01T00:00:00Z","endDate":"2026-12-02T00:00:00Z"}}"#,
        #"{"operation":"query_samples","typeIdentifier":"HKQuantityTypeIdentifierStepCount","query":{"startDate":"2026-12-01T00:00:00Z","endDate":"2026-12-02T00:00:00Z","limit":1,"predicate":"TRUEPREDICATE"}}"#,
        #"{"operation":"query_samples","typeIdentifier":"HKQuantityTypeIdentifierStepCount","query":{"startDate":"2026-12-01T00:00:00Z","endDate":"2026-12-02T00:00:00Z","limit":1,"sourceBundleIdentifiers":null}}"#,
        #"{"operation":"query_changes","typeIdentifier":"HKQuantityTypeIdentifierStepCount","query":{"startDate":"2026-12-01T00:00:00Z","endDate":"2026-12-02T00:00:00Z","limit":1,"sort":"startAscending"}}"#,
        #"{"operation":"query_statistics","typeIdentifier":"HKQuantityTypeIdentifierStepCount","statistics":["sum"],"query":{"startDate":"2026-12-01T00:00:00Z","endDate":"2026-12-02T00:00:00Z","limit":1}}"#,
        #"{"operation":"query_statistics_collection","typeIdentifier":"HKQuantityTypeIdentifierStepCount","statistics":["sum"],"query":{"startDate":"2026-12-01T00:00:00Z","endDate":"2026-12-02T00:00:00Z"}}"#,
        #"{"operation":"activity_summaries","calendar":{"timeZoneIdentifier":"UTC","identity":"substitute"},"query":{"startDate":"2026-12-01T00:00:00Z","endDate":"2026-12-02T00:00:00Z"}}"#,
        #"{"operation":"query_samples","typeIdentifier":"HKQuantityTypeIdentifierStepCount","query":{"startDate":"2026-12-02T00:00:00Z","endDate":"2026-12-01T00:00:00Z","limit":1}}"#
    ])
    func malformedAndWrongOperationFieldsAreRejected(_ json: String) {
        #expect(throws: (any Error).self) { _ = try HanlinHealthRequest.decode(json) }
    }

    @Test func swiftCallersReceiveTheSameOperationValidation() throws {
        var request = HanlinHealthRequest(operation: .capabilities)
        request.typeIdentifier = "HKQuantityTypeIdentifierStepCount"
        #expect(throws: HanlinAppleHealthError.invalidRequest("wrong_operation_parameter")) { try request.validate() }
        request = .init(operation: .querySamples)
        request.typeIdentifier = "HKQuantityTypeIdentifierStepCount"
        request.query = .init(startDate: Date(timeIntervalSince1970: 100), endDate: Date(timeIntervalSince1970: 200), limit: 501)
        try request.validate()
        request.query?.limit = 10_000
        try request.validate()
        request.query?.limit = 0
        #expect(throws: (any Error).self) { try request.validate() }
        request.query?.limit = 9_007_199_254_740_992
        #expect(throws: (any Error).self) { try request.validate() }
    }

    @Test func sourceSelectionRejectsEmptyDuplicateAndConflictingIdentities() {
        for sources in [[], [""], ["com.example.a", "com.example.a"], [" com.example.a"]] {
            var request = HanlinHealthRequest(operation: .querySamples)
            request.typeIdentifier = "HKQuantityTypeIdentifierStepCount"
            request.query = .init(startDate: Date(timeIntervalSince1970: 100), endDate: Date(timeIntervalSince1970: 200),
                limit: 1, sourceBundleIdentifiers: sources)
            #expect(throws: (any Error).self) { try request.validate() }
        }
        var query = HanlinHealthQuery(startDate: Date(timeIntervalSince1970: 100), endDate: Date(timeIntervalSince1970: 200),
            limit: 1, sourceBundleIdentifiers: ["com.example.a"], onlyCurrentAppSource: true)
        #expect(throws: (any Error).self) { try query.validate() }
        query.onlyCurrentAppSource = false
        #expect(throws: Never.self) { try query.validate() }
    }

    @Test func datesRetainFractionalInstantsThroughTheWireAndResultEncoder() throws {
        let request = try HanlinHealthRequest.decode(#"{"operation":"query_samples","typeIdentifier":"HKQuantityTypeIdentifierStepCount","query":{"startDate":"2026-12-01T00:00:00.123456Z","endDate":"2026-12-01T00:00:01.654321Z","limit":1}}"#)
        let query = try #require(request.query)
        let instant = HanlinHealthInstant(query.startDate)
        let encoder = JSONEncoder(); encoder.dateEncodingStrategy = .iso8601
        let decoded = try JSONDecoder().decode(HanlinHealthInstant.self, from: encoder.encode(instant))
        #expect(decoded.timestampSecondsSince1970 == query.startDate.timeIntervalSince1970)
        #expect(decoded.iso8601.contains(".123"))
        let fraction = query.startDate.timeIntervalSince1970 - floor(query.startDate.timeIntervalSince1970)
        #expect(abs(fraction - 0.123456) < 0.000001)
        #expect(abs(query.endDate.timeIntervalSince(query.startDate) - 1.530865) < 0.000001)
        let offsetRequest = try HanlinHealthRequest.decode(#"{"operation":"query_samples","typeIdentifier":"HKQuantityTypeIdentifierStepCount","query":{"startDate":"2026-12-01T02:00:00.123456+02:00","endDate":"2026-12-01T02:00:01.654321+02:00","limit":1}}"#)
        #expect(offsetRequest.query?.startDate == query.startDate)
        for date in [Date(timeIntervalSince1970: .nan), Date(timeIntervalSince1970: .infinity),
                     Date(timeIntervalSince1970: 253_402_300_800)] {
            #expect(throws: (any Error).self) { try HanlinHealthRequest.validateDate(date) }
        }
    }

    @Test func calendarIntervalsUseExplicitNativeTimeZoneAndCallerBucketLimit() throws {
        let calendar = HanlinHealthCalendar(timeZoneIdentifier: "America/Los_Angeles")
        let native = try calendar.native()
        let start = try #require(native.date(from: DateComponents(year: 2026, month: 3, day: 8)))
        let next = try #require(native.date(byAdding: .day, value: 1, to: start))
        #expect(next.timeIntervalSince(start) == 23 * 3_600)
        var interval = HanlinHealthCollectionInterval(anchorDate: start, calendar: calendar, unit: .day, maximumBucketCount: 2)
        try interval.validate()
        interval.maximumBucketCount = 0
        #expect(throws: (any Error).self) { try interval.validate() }
        interval.maximumBucketCount = 2; interval.count = 0
        #expect(throws: (any Error).self) { try interval.validate() }
        #expect(throws: (any Error).self) { _ = try HanlinHealthCalendar(timeZoneIdentifier: "not/a/timezone").native() }
    }

    @Test func originalSchemaGeneratorHasClosedReachableHealthDefinitions() throws {
        let entries = HanlinAppleCapabilityCatalog.search(.init(family: "health"))
        for entry in entries {
            let request = try #require(JSONSerialization.jsonObject(with: Data(entry.requestSchemaJSON.utf8)) as? [String: Any])
            #expect(request["additionalProperties"] as? Bool == false)
            let response = try #require(JSONSerialization.jsonObject(with: Data(entry.responseSchemaJSON.utf8)) as? [String: Any])
            let definitions = try #require(response["$defs"] as? [String: Any])
            #expect(definitions["HanlinHealthSample"] != nil && definitions["HanlinHealthResult"] != nil)
            #expect(entry.examples.contains { $0.consumer == "expo" && $0.code.contains("hostServices.apple.invoke") })
            #expect(entry.examples.contains { $0.consumer == "nativescript" && $0.code.contains("createHostServices") })
        }
        let typescript = try HanlinAppleCapabilityCatalog.typeScriptDeclarations()
        #expect(typescript.contains("export type HanlinHealthSample ="))
        #expect(typescript.contains("\"quantitySeriesObservationCount\"?: string"))
        #expect(typescript.contains("\"health.query_statistics_collection\""))
        #expect(!typescript.contains("\"health.write_samples\""))
    }
}
