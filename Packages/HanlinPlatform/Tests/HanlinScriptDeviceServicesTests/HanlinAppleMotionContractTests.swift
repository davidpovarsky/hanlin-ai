import Foundation
import Testing
@testable import HanlinScriptDeviceServices

/// Contract/lifetime tests. Values created here are wire fixtures, never evidence
/// that an Apple sensor produced measurements. Device acceptance is a separate suite.
@Suite("Apple motion wire and bounded handoff contracts")
struct HanlinAppleMotionContractTests {
    @Test func captureRequiresAnExplicitFinitePolicy() throws {
        let request = try HanlinMotionRequest.decode(#"{"operation":"capture","sensor":"accelerometer","durationSeconds":2,"intervalSeconds":0.02,"includeSamples":false}"#)
        #expect(request.sensor == .accelerometer && request.durationSeconds == 2 && request.includeSamples == false)
        #expect(throws: (any Error).self) { try HanlinMotionRequest.decode(#"{"operation":"capture","sensor":"accelerometer"}"#) }
        #expect(throws: (any Error).self) { try HanlinMotionRequest.decode(#"{"operation":"capture","sensor":"accelerometer","durationSeconds":0,"intervalSeconds":0.02}"#) }
        #expect(throws: (any Error).self) { try HanlinMotionRequest.decode(#"{"operation":"capture","sensor":"accelerometer","durationSeconds":1,"intervalSeconds":-1}"#) }
        var swift = HanlinMotionRequest(operation: .capture)
        swift.sensor = .accelerometer; swift.durationSeconds = .infinity; swift.intervalSeconds = 0.02
        #expect(throws: (any Error).self) { try swift.validate() }
        swift.durationSeconds = 1; swift.intervalSeconds = .nan
        #expect(throws: (any Error).self) { try swift.validate() }
    }

    @Test(arguments: [
        #"{"operation":"capabilities","durationSeconds":1}"#,
        #"{"operation":"authorization_status","sensor":"pedometer"}"#,
        #"{"operation":"capabilities","sensor":null}"#,
        #"{"operation":"capture","sensor":"accelerometer","durationSeconds":1,"intervalSeconds":0.02,"includeSamples":null}"#,
        #"{"operation":"capture","sensor":"accelerometer","durationSeconds":1,"intervalSeconds":0.02,"referenceFrame":"xTrueNorthZVertical"}"#,
        #"{"operation":"capture","sensor":"accelerometer","durationSeconds":1,"intervalSeconds":0.02,"maximumSampleCount":0}"#,
        #"{"operation":"capture","sensor":"accelerometer","durationSeconds":1,"intervalSeconds":0.02,"maximumSampleCount":9007199254740992}"#,
        #"{"operation":"capture","sensor":"accelerometer","durationSeconds":1,"intervalSeconds":0.02,"maximumSampleCount":1.5}"#,
        #"{"operation":"capture","sensor":"madeUpSensor","durationSeconds":1,"intervalSeconds":0.02}"#,
        #"{"operation":"capture","sensor":"gyroscope","durationSeconds":1,"intervalSeconds":0.02,"nativePath":"/tmp/input"}"#
    ])
    func rejectsAmbiguousOrWrongOperationParameters(_ input: String) {
        #expect(throws: (any Error).self) { try HanlinMotionRequest.decode(input) }
    }

    @Test func pedometerDatesRequireTimeZonesAndOrderedInstants() throws {
        let request = try HanlinMotionRequest.decode(#"{"operation":"query_pedometer","startDate":"2026-12-01T08:00:00.125+02:00","endDate":"2026-12-01T06:10:00.625Z","timeoutSeconds":10}"#)
        #expect(try #require(request.endDate).timeIntervalSince(try #require(request.startDate)) == 600.5)
        for input in [
            #"{"operation":"query_pedometer","startDate":"2026-12-01T08:00:00","endDate":"2026-12-01T09:00:00Z","timeoutSeconds":10}"#,
            #"{"operation":"query_pedometer","startDate":"2026-12-01T09:00:00Z","endDate":"2026-12-01T08:00:00Z","timeoutSeconds":10}"#,
            #"{"operation":"query_pedometer","startDate":"2026-12-01T08:00:00Z","endDate":"2026-12-01T09:00:00Z"}"#
        ] { #expect(throws: (any Error).self) { try HanlinMotionRequest.decode(input) } }
    }

    @Test func timingUsesRepresentabilityRatherThanAnArbitraryProductLimit() throws {
        #expect(try HanlinMotionRequest.nanoseconds(0.05) == 50_000_000)
        #expect(try HanlinMotionRequest.nanoseconds(172_800) == 172_800_000_000_000)
        #expect(throws: (any Error).self) { try HanlinMotionRequest.nanoseconds(Double(UInt64.max)) }
        #expect(throws: (any Error).self) { try HanlinMotionRequest.nanoseconds(-0.01) }
    }

    @Test func typedSwiftRequestsRejectWrongOperationFields() throws {
        var request = HanlinMotionRequest(operation: .capabilities)
        request.durationSeconds = 1
        #expect(throws: (any Error).self) { try request.validate() }
        request = HanlinMotionRequest(operation: .capture)
        request.sensor = .deviceMotion; request.durationSeconds = 1; request.intervalSeconds = 0.05
        request.referenceFrame = .xMagneticNorthZVertical
        try request.validate()
    }

    @Test func exactCountsAndSubsecondNativeInstantsSurviveTheOriginalDateEncoding() throws {
        let value = HanlinMotionPedometerValue(startDate: .init(timeIntervalSince1970: 1_000.125),
            endDate: .init(timeIntervalSince1970: 1_010.625), startTimestampSecondsSince1970: 1_000.125,
            endTimestampSecondsSince1970: 1_010.625, numberOfSteps: "9007199254740993", distanceMeters: nil,
            floorsAscended: nil, floorsDescended: nil, currentPaceSecondsPerMeter: nil,
            currentCadenceStepsPerSecond: nil, averageActivePaceSecondsPerMeter: nil)
        let encoder = JSONEncoder(); encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(value)
        let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601
        let wire = try decoder.decode(HanlinMotionPedometerValue.self, from: data)
        #expect(wire.numberOfSteps == "9007199254740993")
        #expect(wire.startTimestampSecondsSince1970 == 1_000.125 && wire.endTimestampSecondsSince1970 == 1_010.625)
        #expect(wire.distanceMeters == nil && wire.floorsAscended == nil)
        let object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(object["distanceMeters"] == nil)
    }

    @Test func callbackHandoffIsBoundedAndRejectsLateValues() throws {
        let buffer = HanlinMotionCallbackBuffer()
        for i in 1...1_000 {
            buffer.offer(sample: .init(sensor: .accelerometer, observedAt: Date(), timestampSecondsSinceBoot: Double(i)), failure: nil)
        }
        #expect(buffer.replacedSampleCount() == 999)
        #expect(buffer.takeLatest()?.timestampSecondsSinceBoot == 1_000)
        #expect(buffer.takeLatest() == nil)
        buffer.close()
        buffer.offer(sample: .init(sensor: .accelerometer, observedAt: Date(), timestampSecondsSinceBoot: 1_001),
            failure: .init(NSError(domain: "ContractFixture", code: 17)))
        #expect(buffer.takeLatest() == nil && buffer.failure() == nil)
        #expect(buffer.replacedSampleCount() == 999)
    }

    @Test func callbackFailureRetainsNativeDomainCodeAndObservedData() throws {
        let buffer = HanlinMotionCallbackBuffer()
        let error = NSError(domain: "ContractFixtureNativeError", code: 106,
            userInfo: [NSLocalizedDescriptionKey: "A controlled callback error"])
        buffer.offer(sample: .init(sensor: .gyroscope, observedAt: Date(), timestampSecondsSinceBoot: 42.25), failure: .init(error))
        #expect(buffer.takeLatest()?.timestampSecondsSinceBoot == 42.25)
        let failure = try #require(buffer.failure())
        #expect(failure.domain == error.domain && failure.code == error.code && failure.description == error.localizedDescription)
    }

    @Test @MainActor func aCaptureLeaseStopsExactlyOnceAndKeepsItsTerminalSample() throws {
        var stops = 0
        let sample = HanlinMotionSample(sensor: .accelerometer, observedAt: Date(), timestampSecondsSinceBoot: 1.25)
        let lease = HanlinMotionNativeCapture(readSample: { sample }, stopNative: { stops += 1 })
        lease.stop(reason: "cancelled")
        lease.stop(reason: "durationReached")
        #expect(stops == 1 && lease.stopReason == "cancelled")
        #expect(lease.takeLatest() == sample && lease.takeLatest() == nil)
        #expect(lease.stoppedAt != nil && lease.stoppedInstant != nil)
    }

    @Test func originalCatalogAndTypeGeneratorExposeEveryMotionContract() throws {
        let entries = HanlinAppleCapabilityCatalog.search(.init(family: "motion"))
        #expect(Set(entries.map(\.operationID)) == Set(HanlinMotionOperation.allCases.map { "motion." + $0.rawValue }))
        #expect(entries.allSatisfy { $0.frameworks == ["CoreMotion"] && $0.verification["device"] == "NOT_RUN" })
        let capture = try #require(entries.first { $0.operationID == "motion.capture" })
        let schema = try #require(JSONSerialization.jsonObject(with: Data(capture.requestSchemaJSON.utf8)) as? [String: Any])
        #expect(Set(schema["required"] as? [String] ?? []) == ["operation", "sensor", "durationSeconds", "intervalSeconds"])
        #expect(schema["additionalProperties"] as? Bool == false)
        let declarations = try HanlinAppleCapabilityCatalog.typeScriptDeclarations()
        #expect(declarations.contains("\"motion.capture\": { parameters:"))
        #expect(declarations.contains("export type HanlinMotionSample ="))
        #expect(declarations.contains("startTimestampSecondsSince1970: number"))
        #expect(declarations.contains("numberOfSteps: string"))
    }
}
