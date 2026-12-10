import Foundation
import HanlinPlatformContracts
import Testing

@Suite struct HanlinToolProgressEventCodableTests {
    @Test(arguments: [-0.25, 1.25])
    func typedDecodeRejectsOutOfRangeProgress(_ fraction: Double) throws {
        let seed = try makeEvent()
        let encodedSeed = try encode(seed)
        #expect(try JSONDecoder().decode(HanlinToolProgressEvent.self, from: encodedSeed) == seed)
        var object = try #require(try JSONSerialization.jsonObject(with: encodedSeed) as? [String: Any])
        object["fractionCompleted"] = fraction
        let data = try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])

        #expect(throws: (any Error).self) {
            try JSONDecoder().decode(HanlinToolProgressEvent.self, from: data)
        }
    }

    @Test(arguments: ["NaN", "Infinity", "-Infinity"])
    func configuredNonfiniteProgressIsRejected(_ token: String) throws {
        let decoder = JSONDecoder()
        decoder.nonConformingFloatDecodingStrategy = .convertFromString(
            positiveInfinity: "Infinity",
            negativeInfinity: "-Infinity",
            nan: "NaN"
        )
        let seed = try makeEvent()
        let encodedSeed = try encode(seed)
        #expect(try decoder.decode(HanlinToolProgressEvent.self, from: encodedSeed) == seed)
        var object = try #require(try JSONSerialization.jsonObject(with: encodedSeed) as? [String: Any])
        object["fractionCompleted"] = token
        let data = try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])

        #expect(throws: (any Error).self) {
            try decoder.decode(HanlinToolProgressEvent.self, from: data)
        }
    }

    @Test(arguments: [0.0, 0.375, 1.0])
    func validProgressRoundTripsWithoutWireChanges(_ fraction: Double) throws {
        let event = try makeEvent(fractionCompleted: fraction, message: "Downloading")
        let data = try encode(event)
        let decoded = try JSONDecoder().decode(HanlinToolProgressEvent.self, from: data)
        #expect(decoded == event)
        #expect(try encode(decoded) == data)

        let object = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(Set(object.keys) == Set(["invocationID", "sequence", "timestamp", "fractionCompleted", "message"]))
        #expect(object["invocationID"] as? String == "tool.progress")
        #expect((object["sequence"] as? NSNumber)?.uint64Value == 17)
        #expect((object["timestamp"] as? NSNumber)?.doubleValue == 123)
        #expect((object["fractionCompleted"] as? NSNumber)?.doubleValue == fraction)
        #expect(object["message"] as? String == "Downloading")
    }

    @Test func missingAndNullOptionalFieldsKeepTheirExistingMeaning() throws {
        let event = try makeEvent()
        let absentData = try encode(event)
        var object = try #require(try JSONSerialization.jsonObject(with: absentData) as? [String: Any])
        #expect(Set(object.keys) == Set(["invocationID", "sequence", "timestamp"]))
        let absent = try JSONDecoder().decode(HanlinToolProgressEvent.self, from: absentData)
        #expect(absent == event)
        #expect(absent.fractionCompleted == nil)
        #expect(absent.message == nil)

        object["fractionCompleted"] = NSNull()
        object["message"] = NSNull()
        let nullData = try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
        let explicitNull = try JSONDecoder().decode(HanlinToolProgressEvent.self, from: nullData)
        #expect(explicitNull == event)
        #expect(try encode(explicitNull) == absentData)
    }

    private func makeEvent(
        fractionCompleted: Double? = nil,
        message: String? = nil
    ) throws -> HanlinToolProgressEvent {
        try HanlinToolProgressEvent(
            invocationID: HanlinToolInvocationID(validating: "tool.progress"),
            sequence: 17,
            timestamp: Date(timeIntervalSinceReferenceDate: 123),
            fractionCompleted: fractionCompleted,
            message: message
        )
    }

    private func encode(_ event: HanlinToolProgressEvent) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(event)
    }
}
