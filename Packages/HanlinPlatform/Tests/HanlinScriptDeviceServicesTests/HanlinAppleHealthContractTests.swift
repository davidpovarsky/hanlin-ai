import Foundation
import Testing
@testable import HanlinScriptDeviceServices

@Suite("Shared Health request and catalog contracts")
struct HanlinAppleHealthContractTests {
    @Test func discoveryIsMinimalAndOnlyImplementedOperationsAreExposed() throws {
        let request = try HanlinHealthRequest.decode(#"{"operation":"capabilities"}"#)
        #expect(request.operation == .capabilities)
        let expected: Set<String> = ["capabilities", "types", "authorization_status", "request_authorization",
            "sources", "units", "query_samples", "query_changes", "query_statistics", "query_statistics_collection",
            "read_characteristics", "activity_summaries", "workouts", "write_samples", "delete_own_samples"]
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
        #"{"operation":"request_authorization","typeIdentifiers":["HKQuantityTypeIdentifierStepCount"],"writeTypeIdentifiers":null}"#,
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
        #expect(typescript.contains("\"health.write_samples\"") && typescript.contains("\"health.delete_own_samples\""))
        #expect(!typescript.contains("\"health.schedule_workout\""))
    }
}

/// Pure request/schema checks. No Health store, authorization prompt or mutation.
@Suite("Shared Health mutation wire contracts")
struct HanlinAppleHealthMutationContractTests {
    @Test func explicitReadAndSharingTypeSetsRemainSeparate() throws {
        let writeOnly = try HanlinHealthRequest.decode(#"{"operation":"request_authorization","writeTypeIdentifiers":["HKQuantityTypeIdentifierDietaryWater"]}"#)
        #expect(writeOnly.typeIdentifiers == nil)
        #expect(writeOnly.writeTypeIdentifiers == ["HKQuantityTypeIdentifierDietaryWater"])
        let both = try HanlinHealthRequest.decode(#"{"operation":"authorization_status","typeIdentifiers":["HKQuantityTypeIdentifierStepCount"],"writeTypeIdentifiers":["HKCategoryTypeIdentifierMindfulSession"]}"#)
        #expect(both.typeIdentifiers == ["HKQuantityTypeIdentifierStepCount"])
        #expect(both.writeTypeIdentifiers == ["HKCategoryTypeIdentifierMindfulSession"])
        for json in [#"{"operation":"request_authorization"}"#,
                     #"{"operation":"request_authorization","writeTypeIdentifiers":[]}"#,
                     #"{"operation":"authorization_status","writeTypeIdentifiers":["x","x"]}"#] {
            #expect(throws: (any Error).self) { _ = try HanlinHealthRequest.decode(json) }
        }
    }

    @Test func quantityAndCategoryWritesRequireExactlyTheirOwnFields() throws {
        let quantity = try HanlinHealthRequest.decode(#"{"operation":"write_samples","requestID":"caller-correlation","samples":[{"typeIdentifier":"HKQuantityTypeIdentifierDietaryWater","startDate":"2026-12-01T10:00:00.123456Z","endDate":"2026-12-01T10:01:00.654321Z","value":0,"unitID":"milliliter","metadata":{"wasUserEntered":true,"foodType":"Water","timeZoneIdentifier":"UTC"}}]}"#)
        #expect(quantity.samples?.first?.value == 0)
        #expect(quantity.samples?.first?.categoryValue == nil && quantity.requestID == "caller-correlation")
        let written = try #require(quantity.samples?.first)
        #expect(abs(written.endDate.timeIntervalSince(written.startDate) - 60.530865) < 0.000001)
        let category = try HanlinHealthRequest.decode(#"{"operation":"write_samples","samples":[{"typeIdentifier":"HKCategoryTypeIdentifierMindfulSession","startDate":"2026-12-01T10:00:00Z","endDate":"2026-12-01T10:01:00Z","categoryValue":0}]}"#)
        #expect(category.samples?.first?.value == nil && category.samples?.first?.unitID == nil)
        #expect(category.samples?.first?.categoryValue == 0)
    }

    @Test(arguments: [
        #""source":{"bundleIdentifier":"com.other.app"},"value":1,"unitID":"milliliter""#,
        #""device":{"name":"pretend"},"value":1,"unitID":"milliliter""#,
        #""id":"A1B2C3D4-1111-2222-3333-123456789ABC","value":1,"unitID":"milliliter""#,
        #""value":1,"unitID":"preferred""#,
        #""value":1"#,
        #""value":1,"unitID":"milliliter","categoryValue":0"#,
        #""categoryValue":0,"unitID":"milliliter""#,
        #""categoryValue":1.5"#,
        #""value":null,"unitID":"milliliter""#,
        #""value":1,"unitID":"milliliter","metadata":{"syncIdentifier":"replace-me"}"#,
        #""value":1,"unitID":"milliliter","metadata":{"wasUserEntered":1}"#,
        #""value":1,"unitID":"milliliter","metadata":{"foodType":" "}"#,
        #""value":1,"unitID":"milliliter","metadata":{"timeZoneIdentifier":"not/a/timezone"}"#
    ])
    func malformedSampleIdentityValuesAndMetadataFailBeforeNativeWork(_ fields: String) {
        let json = #"{"operation":"write_samples","samples":[{"typeIdentifier":"HKQuantityTypeIdentifierDietaryWater","startDate":"2026-12-01T10:00:00Z","endDate":"2026-12-01T10:01:00Z",\#(fields)}]}"#
        #expect(throws: (any Error).self) { _ = try HanlinHealthRequest.decode(json) }
    }

    @Test func typedWritesRejectNonfiniteAndReversedDatesWithoutProductQuotas() throws {
        let start = Date(timeIntervalSince1970: 1_000)
        var sample = HanlinHealthWriteSample(typeIdentifier: "HKQuantityTypeIdentifierDietaryWater",
            startDate: start, endDate: start, value: 0, unitID: .milliliter)
        try sample.validate()
        sample.value = .infinity
        #expect(throws: (any Error).self) { try sample.validate() }
        sample.value = .nan
        #expect(throws: (any Error).self) { try sample.validate() }
        sample.value = 0; sample.endDate = start.addingTimeInterval(-1)
        #expect(throws: (any Error).self) { try sample.validate() }
        sample.endDate = start; sample.startDate = Date(timeIntervalSince1970: .nan)
        #expect(throws: (any Error).self) { try sample.validate() }
    }

    @Test func deletionRequiresDistinctCanonicalUUIDsAndCannotAcceptPredicates() throws {
        let id = "A1B2C3D4-1111-2222-3333-123456789ABC"
        var request = HanlinHealthRequest(operation: .deleteOwnSamples)
        request.typeIdentifier = "HKQuantityTypeIdentifierDietaryWater"; request.sampleIDs = [id]
        try request.validate()
        #expect(try HanlinHealthRequest.canonicalSampleIDs([id.lowercased()]).map(\.uuidString) == [id])
        for ids in [[], ["not-a-uuid"], [id, id.lowercased()]] {
            request.sampleIDs = ids
            #expect(throws: (any Error).self) { try request.validate() }
        }
        for extra in [#""predicate":"TRUEPREDICATE""#, #""sourceBundleIdentifiers":["com.other.app"]"#,
                      #""query":{"startDate":"2026-12-01T00:00:00Z","endDate":"2026-12-02T00:00:00Z"}"#] {
            let json = #"{"operation":"delete_own_samples","typeIdentifier":"HKQuantityTypeIdentifierDietaryWater","sampleIDs":["\#(id)"],\#(extra)}"#
            #expect(throws: (any Error).self) { _ = try HanlinHealthRequest.decode(json) }
        }
    }

    @Test func mutationCatalogUsesOriginalEffectsClosedTypesAndContextMetadata() throws {
        let entries = HanlinAppleCapabilityCatalog.search(.init(family: "health"))
        for (identifier, effect) in [("health.write_samples", "write"), ("health.delete_own_samples", "delete")] {
            let entry = try #require(entries.first { $0.operationID == identifier })
            #expect(entry.sideEffect == effect && !entry.mayRequestSystemPermission)
            #expect(entry.allowedContexts.sorted() == ["appIntent", "mainApplication"])
            #expect(entry.usageDescriptions == ["NSHealthUpdateUsageDescription"])
            let response = try #require(JSONSerialization.jsonObject(with: Data(entry.responseSchemaJSON.utf8)) as? [String: Any])
            let definitions = try #require(response["$defs"] as? [String: Any])
            #expect(definitions["HanlinHealthMutationReceipt"] != nil && definitions["HanlinHealthNativeFailure"] != nil)
        }
        let typescript = try HanlinAppleCapabilityCatalog.typeScriptDeclarations()
        #expect(typescript.contains("export type HanlinHealthWriteSample ="))
        #expect(typescript.contains("\"mutationReceipt\"?: HanlinHealthMutationReceipt"))
        #expect(typescript.contains("\"requestedSharingTypeIdentifiers\": Array<string>"))
        #expect(typescript.contains("\"confirmedDeletedCount\"?: string"))
        #expect(!entries.contains { $0.operationID == "health.schedule_workout" })
    }
}
