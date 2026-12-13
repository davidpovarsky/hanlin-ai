import Foundation
import Testing
@testable import HanlinScriptDeviceServices

@Suite("Original Vision tracking Host admission")
struct HanlinAppleVisionTrackingHostBindingTests {
    private let bounds: [String: Double] = ["x": 0.25, "y": 0.375, "width": 0.25, "height": 0.25]

    private func json(_ extra: [String: Any] = [:]) throws -> String {
        var value: [String: Any] = ["initialBounds": bounds]
        value.merge(extra) { _, new in new }
        return String(decoding: try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys]), as: UTF8.self)
    }

    @Test(arguments: [1, 2, 120])
    func externalFramesKeepTheEntireAdmittedCount(_ count: Int) throws {
        let request = try HanlinAppleVisionTrackingHostRequest.decode(
            operationID: "vision.track_object", parametersJSON: json(), inputCount: count)
        #expect(request.operation == .trackObject && request.inputsBase64 == nil)
        #expect(request.initialBounds.x == 0.25 && request.initialBounds.y == 0.375)
        try request.validate(externalInputCount: count)
    }

    @Test func inlineOrderAndOrientationMetadataRemainOriginal() throws {
        // Admission fixtures only: these bytes are deliberately not decoded images.
        let first = Data([1, 2, 3]).base64EncodedString()
        let second = Data([4, 5, 6]).base64EncodedString()
        let request = try HanlinAppleVisionTrackingHostRequest.decode(operationID: "vision.track_object",
            parametersJSON: json(["inputsBase64": [first, second],
                "orientations": [6, NSNull()], "minimumConfidence": 0.0]), inputCount: 0)
        #expect(request.inputsBase64 == [first, second])
        #expect(request.orientations?.count == 2 && request.orientations?[0] == 6 && request.orientations?[1] == nil)
        #expect(request.minimumConfidence == 0)
    }

    @Test(arguments: ["budget", "fileURL", "inputAttachments", "imageBase64",
                      "comparisonImageBase64", "session", "ownerID", "resourceGrant"])
    func serializedAuthorityAndWrongOperationInputsAreRejected(_ key: String) throws {
        let input = try json([key: "not-an-authorized-resource"])
        #expect(throws: (any Error).self) {
            _ = try HanlinAppleVisionTrackingHostRequest.decode(
                operationID: "vision.track_object", parametersJSON: input, inputCount: 1)
        }
    }

    @Test(arguments: [-1, 0, 121])
    func invalidExternalCountsFailBeforeAResourceCanBeRead(_ count: Int) throws {
        let input = try json()
        #expect(throws: (any Error).self) {
            _ = try HanlinAppleVisionTrackingHostRequest.decode(
                operationID: "vision.track_object", parametersJSON: input, inputCount: count)
        }
    }

    @Test func operationMismatchAndMixedSourcesAreRejected() throws {
        let mismatched = try json(["operation": "recognize_text"])
        let inline = try json(["inputsBase64": [Data([1]).base64EncodedString()]])
        let empty = try json(["inputsBase64": [String]()])
        let malformed = try json(["inputsBase64": ["!"]])
        for (operation, input, count) in [
            ("vision.recognize_text", try json(), 1), ("vision.track_object", mismatched, 1),
            ("vision.track_object", inline, 1), ("vision.track_object", empty, 0),
            ("vision.track_object", malformed, 0)
        ] {
            #expect(throws: (any Error).self) {
                _ = try HanlinAppleVisionTrackingHostRequest.decode(
                    operationID: operation, parametersJSON: input, inputCount: count)
            }
        }
    }

    @Test(arguments: [false, true])
    func originalTrustedWireLimitPrecedesHostParsing(_ multibyte: Bool) throws {
        let budget = HanlinAppleVisionTrackingBudget(maximumFrameCount: 1,
            maximumFrameBytes: 1, maximumTotalFrameBytes: 1)
        let limit = try budget.requestJSONByteLimit()
        let input = multibyte ? String(repeating: "א", count: limit / 2 + 1)
                             : String(repeating: "x", count: limit + 1)
        do {
            _ = try HanlinAppleVisionTrackingHostRequest.decode(operationID: "vision.track_object",
                parametersJSON: input, inputCount: 1, budget: budget)
            Issue.record("An oversized malformed request reached parsing")
        } catch let HanlinAppleDeviceServiceError.invalidRequest(reason) {
            #expect(reason == "vision_tracking_request_wire_byte_budget")
        } catch { Issue.record("Unexpected parser error before native byte admission: \(error)") }
    }

    @Test func compatibilityBytesUseTheOriginalAggregateBudgetWithoutAdvancingOnFailure() throws {
        let budget = HanlinAppleVisionTrackingBudget(maximumFrameCount: 3,
            maximumFrameBytes: 4, maximumTotalFrameBytes: 6)
        var total = 0
        try HanlinAppleVisionTrackingHostRequest.admitResourceBytes(4, totalBytes: &total, budget: budget)
        #expect(total == 4)
        #expect(throws: (any Error).self) {
            try HanlinAppleVisionTrackingHostRequest.admitResourceBytes(3, totalBytes: &total, budget: budget)
        }
        #expect(total == 4)
        try HanlinAppleVisionTrackingHostRequest.admitResourceBytes(2, totalBytes: &total, budget: budget)
        #expect(total == 6)
        #expect(throws: (any Error).self) {
            try HanlinAppleVisionTrackingHostRequest.admitResourceBytes(1, totalBytes: &total, budget: budget)
        }
        #expect(total == 6)
    }
}
