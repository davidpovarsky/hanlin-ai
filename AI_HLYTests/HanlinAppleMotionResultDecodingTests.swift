import Foundation
import Testing
import HanlinAgentActivityCore
import HanlinLocalization
import HanlinScriptDeviceServices
@testable import AI_Hanlin

@MainActor
@Suite("Original Motion result decoding and presentation", .serialized)
struct HanlinAppleMotionResultDecodingTests {
    @Test(arguments: ["completed", "noData", "partial", "cancelled", "interrupted", "native_future_status", "", "Partial"])
    func completionStatesKeepOriginalCardAndBodySemantics(_ status: String) throws {
        let json = try Self.resultJSON(status: status)
        let block = try Self.card(json)
        let expectedIncomplete: Bool
        let expectedBody: String
        switch status {
        case "partial", "cancelled", "interrupted":
            expectedIncomplete = true
            expectedBody = "Motion capture ended before completion. Actual observations are retained."
        case "noData":
            expectedIncomplete = false
            expectedBody = "No motion measurements were received."
        default:
            expectedIncomplete = false
            expectedBody = "Native motion response received."
        }
        #expect(AppleNativeTool.motionResultIsIncomplete(json) == expectedIncomplete)
        #expect(block.type == (expectedIncomplete ? .error : .keyValueList))
        #expect(block.body == RuntimeL10n.string(expectedBody))
        #expect(block.keyValues.map(\.key) == [RuntimeL10n.string("Status")])
        #expect(block.keyValues.map(\.value) == [status])
        Self.assertOriginalCardAndCopy(block, json: json)
    }

    @Test(arguments: ["completed", "noData", "partial", "native_future_status"])
    func nativeFailureTextKeepsPrecedenceWithoutChangingStatusClassification(_ status: String) throws {
        let description = "Fixture native failure · שגיאה 🌍"
        let json = try Self.resultJSON(status: status, fields: [
            "failure": ["domain": "MotionPresentationFixture", "code": -27, "description": description]
        ])
        let block = try Self.card(json)
        #expect(block.body == description)
        #expect(block.type == (status == "partial" ? .error : .keyValueList))
        #expect(AppleNativeTool.motionResultIsIncomplete(json) == (status == "partial"))
        #expect(block.keyValues.first?.value == status)
        Self.assertOriginalCardAndCopy(block, json: json)
    }

    @Test
    func capabilitiesAndCaptureKeepFieldOrderUnitsAndOriginalValues() throws {
        let json = try Self.resultJSON(fields: [
            "capabilities": [
                "observedAt": "2026-12-04T00:00:00Z",
                "platform": "Presentation fixture",
                "frameworkPresent": false,
                "usageDescriptionPresent": false,
                "sensors": [
                    ["sensor": "accelerometer", "availability": "available",
                     "authorization": "notExposedByNativeAPI"],
                    ["sensor": "gyroscope", "availability": "unavailable",
                     "authorization": "denied"]
                ],
                "attitudeReferenceFrames": []
            ],
            "capture": [
                "sensor": "accelerometer",
                "startedAt": "2026-12-04T00:00:00Z",
                "endedAt": "2026-12-04T00:00:02Z",
                "requestedDurationSeconds": 2.0,
                "requestedIntervalSeconds": 0.02,
                "elapsedSeconds": 1.75,
                "cadenceControl": "fixture",
                "configuredNativeIntervalAtStartSeconds": 0.025,
                "configuredNativeIntervalAtEndSeconds": 0.025,
                "observedSampleCount": 17,
                "samplesIncluded": false,
                "meanObservedIntervalSeconds": 0.03,
                "stopReason": "fixture_stop",
                "nativeStopRequested": true
            ]
        ])
        let block = try Self.card(json)
        let keys = ["Status", "Platform", "Accelerometer", "Gyroscope", "Sensor",
                    "Observed samples", "Elapsed time", "Requested interval",
                    "Stopped because", "Mean observed interval"]
        #expect(block.keyValues.map(\.key) == keys.map { RuntimeL10n.string($0) })
        #expect(block.keyValues.map(\.value) == [
            "completed", "Presentation fixture", "available · notExposedByNativeAPI",
            "unavailable · denied", RuntimeL10n.string("Accelerometer"), "17",
            Double(1.75).formatted() + " s", Double(0.02).formatted() + " s",
            "fixture_stop", Double(0.03).formatted() + " s"
        ])
        Self.assertOriginalCardAndCopy(block, json: json)
    }

    @Test
    func directPedometerKeepsExactIntegerTextAndPrecedence() throws {
        let exactSteps = "9007199254740993"
        let direct = Self.pedometer(steps: exactSteps, distance: nil)
        let latest = Self.pedometer(steps: "7", distance: 42)
        let json = try Self.resultJSON(fields: [
            "pedometer": direct,
            "latestSample": Self.sample(sensor: "pedometer", values: ["pedometer": latest])
        ])
        let block = try Self.card(json)
        #expect(Self.value("Steps", in: block) == exactSteps)
        #expect(Self.value("Distance", in: block) == nil)
        #expect(block.keyValues.count == 2)
        Self.assertOriginalCardAndCopy(block, json: json)
    }

    @Test
    func latestPedometerFallbackPreservesActualZeroMetrics() throws {
        let json = try Self.resultJSON(fields: [
            "latestSample": Self.sample(sensor: "pedometer", values: [
                "pedometer": Self.pedometer(steps: "0", distance: 0)
            ])
        ])
        let block = try Self.card(json)
        #expect(Self.value("Steps", in: block) == "0")
        #expect(Self.value("Distance", in: block) == Double(0).formatted() + " m")
        #expect(block.keyValues.count == 3)
        Self.assertOriginalCardAndCopy(block, json: json)
    }

    @Test(arguments: [true, false])
    func latestVectorsAndAltitudePreserveZeroAndNativeFallback(_ hasRelativeAltitude: Bool) throws {
        var altitude: [String: Any] = ["absoluteAltitudeMeters": 100.5]
        if hasRelativeAltitude { altitude["relativeAltitudeMeters"] = 0.0 }
        let json = try Self.resultJSON(fields: [
            "latestSample": Self.sample(sensor: "deviceMotion", values: [
                "accelerationG": ["x": 1.25, "y": -2.5, "z": 0.0],
                "rotationRateRadiansPerSecond": ["x": 0.0, "y": 2.0, "z": -3.0],
                "altitude": altitude
            ])
        ])
        let block = try Self.card(json)
        #expect(Self.value("Acceleration", in: block) ==
            "x: " + Double(1.25).formatted() + ", y: " + Double(-2.5).formatted() +
            ", z: " + Double(0).formatted() + " g")
        #expect(Self.value("Rotation rate", in: block) ==
            "x: " + Double(0).formatted() + ", y: " + Double(2).formatted() +
            ", z: " + Double(-3).formatted() + " rad/s")
        let expectedAltitude: Double = hasRelativeAltitude ? 0 : 100.5
        #expect(Self.value("Altitude", in: block) == expectedAltitude.formatted() + " m")
        #expect(block.keyValues.count == 4)
        Self.assertOriginalCardAndCopy(block, json: json)
    }

    @Test
    func boundedSamplePayloadStaysInOriginalCopyWithoutExtraCards() throws {
        let samples = (0..<512).map { index in
            Self.sample(sensor: "accelerometer", values: [
                "timestampSecondsSinceBoot": Double(index) * 0.02,
                "accelerationG": ["x": Double(index), "y": 0.0, "z": 1.0]
            ])
        }
        let json = try Self.resultJSON(fields: ["samples": samples])
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let original = try decoder.decode(HanlinMotionResult.self, from: Data(json.utf8))
        #expect(original.samples.count == 512)
        let block = try Self.card(json)
        #expect(block.keyValues.count == 1)
        #expect(block.items.isEmpty && block.children.isEmpty)
        Self.assertOriginalCardAndCopy(block, json: json)
        // This is a bounded DTO fixture, not a native sensor or timing benchmark.
    }

    @Test(arguments: [
        "not-json",
        "{}",
        "[]",
        #"{"operation":"future_operation","completionStatus":"completed","samples":[]}"#
    ])
    func malformedResultsKeepThrowAndConservativeRawClassification(_ json: String) {
        #expect(AppleNativeTool.motionResultIsIncomplete(json))
        do {
            _ = try AppleNativeTool.motionResultBlocks(json: json)
            Issue.record("The original result decoder must reject this malformed fixture.")
        } catch {
            #expect(error is DecodingError)
        }
    }

    @Test
    func originalUnicodeAndWhitespaceAreCopiedWithoutReencoding() throws {
        let json = " \n\t" + """
        {
          "operation": "capture",
          "completionStatus": "מצב_חדש_🌍",
          "samples": []
        }
        """ + "\n "
        let block = try Self.card(json)
        #expect(block.type == .keyValueList)
        #expect(block.keyValues.first?.value == "מצב_חדש_🌍")
        #expect(!AppleNativeTool.motionResultIsIncomplete(json))
        Self.assertOriginalCardAndCopy(block, json: json)
    }

    private static func card(_ json: String) throws -> NativeUIBlock {
        let blocks = try AppleNativeTool.motionResultBlocks(json: json)
        try #require(blocks.count == 1)
        return try #require(blocks.first)
    }

    private static func assertOriginalCardAndCopy(_ block: NativeUIBlock, json: String) {
        #expect(block.title == RuntimeL10n.string("Motion and fitness"))
        #expect(block.systemImage == "sensor.fill")
        #expect(block.allowsExpansion == true)
        #expect(block.url == nil && block.file == nil)
        #expect(block.items.isEmpty && block.children.isEmpty)
        #expect(block.actions.count == 1)
        #expect(block.actions.first?.type == .copyText)
        #expect(block.actions.first?.title == RuntimeL10n.string("Copy response"))
        #expect(block.actions.first?.systemImage == "doc.on.doc")
        #expect(block.actions.first?.text == json)
        #expect(block.actions.first?.url == nil && block.actions.first?.file == nil)
    }

    private static func value(_ key: String, in block: NativeUIBlock) -> String? {
        block.keyValues.first { $0.key == RuntimeL10n.string(key) }?.value
    }

    private static func resultJSON(status: String = "completed",
                                   fields: [String: Any] = [:]) throws -> String {
        var object: [String: Any] = [
            "operation": "capture", "completionStatus": status, "samples": []
        ]
        for (key, value) in fields { object[key] = value }
        let data = try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
        return String(decoding: data, as: UTF8.self)
    }

    private static func sample(sensor: String, values: [String: Any]) -> [String: Any] {
        var result: [String: Any] = [
            "sensor": sensor, "observedAt": "2026-12-04T00:00:00Z"
        ]
        for (key, value) in values { result[key] = value }
        return result
    }

    private static func pedometer(steps: String, distance: Double?) -> [String: Any] {
        var result: [String: Any] = [
            "startDate": "2026-12-04T00:00:00Z",
            "endDate": "2026-12-04T00:00:02Z",
            "startTimestampSecondsSince1970": 1_796_342_400.125,
            "endTimestampSecondsSince1970": 1_796_342_402.625,
            "numberOfSteps": steps
        ]
        if let distance { result["distanceMeters"] = distance }
        return result
    }
}
