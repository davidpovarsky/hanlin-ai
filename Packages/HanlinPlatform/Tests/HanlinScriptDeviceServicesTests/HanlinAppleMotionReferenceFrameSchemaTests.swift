import Foundation
import Testing
import HanlinScriptDeviceServices

@Suite("Motion reference-frame schema")
struct HanlinAppleMotionReferenceFrameSchemaTests {
    @Test(arguments: [HanlinMotionSensor.pedometer, .deviceMotion])
    func referenceFrameSchemaMatchesPublicAdmission(_ sensor: HanlinMotionSensor) throws {
        let descriptor = try #require(HanlinAppleCapabilityCatalog.descriptor(for: "motion.capture"))
        let schema = try descriptor.requestSchemaObject()
        let condition = try #require(schema["if"] as? [String: Any])
        #expect(condition["required"] as? [String] == ["referenceFrame"])
        let consequence = try #require(schema["then"] as? [String: Any])
        let consequenceProperties = try #require(consequence["properties"] as? [String: Any])
        let sensorRule = try #require(consequenceProperties["sensor"] as? [String: Any])
        #expect(sensorRule["const"] as? String == HanlinMotionSensor.deviceMotion.rawValue)
        let required = try #require(schema["required"] as? [String])
        #expect(Set(required) == ["operation", "sensor", "durationSeconds", "intervalSeconds"])
        let properties = try #require(schema["properties"] as? [String: Any])
        let sensorSchema = try #require(properties["sensor"] as? [String: Any])
        #expect(sensorSchema["enum"] as? [String] == HanlinMotionSensor.allCases.map(\.rawValue))

        var request = HanlinMotionRequest(operation: .capture)
        request.sensor = sensor
        request.durationSeconds = 1
        request.intervalSeconds = 0.02
        request.referenceFrame = .xArbitraryZVertical
        let withFrame = String(decoding: try JSONEncoder().encode(request), as: UTF8.self)
        if sensor == .deviceMotion {
            let decoded = try HanlinMotionRequest.decode(withFrame)
            #expect(decoded.referenceFrame == .xArbitraryZVertical)
        } else {
            #expect(throws: HanlinAppleMotionError.invalidRequest("reference_frame_requires_device_motion")) {
                try HanlinMotionRequest.decode(withFrame)
            }
        }

        request.referenceFrame = nil
        let withoutFrame = String(decoding: try JSONEncoder().encode(request), as: UTF8.self)
        let decoded = try HanlinMotionRequest.decode(withoutFrame)
        #expect(decoded.sensor == sensor)
        #expect(decoded.referenceFrame == nil)
        #expect(decoded.durationSeconds == 1 && decoded.intervalSeconds == 0.02)
    }
}
