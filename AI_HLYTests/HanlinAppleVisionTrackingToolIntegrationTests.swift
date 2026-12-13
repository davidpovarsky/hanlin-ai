import Foundation
import Testing
import HanlinPlatformContracts
import HanlinScriptDeviceServices
@testable import AI_Hanlin

private actor TrackingAttachmentReadProbe {
    var reads = 0
    func read() -> Data { reads += 1; return Data([1]) }
}

@MainActor
private final class TrackingProgressPresentationProbe {
    var messages: [String] = []
}

@Suite("Original Vision tracking Tool integration")
@MainActor
struct HanlinAppleVisionTrackingToolIntegrationTests {
    private var parameters: HanlinObject<HanlinJSONValue> {
        ["initialBounds": .object(["x": .number(0.25), "y": .number(0.375),
                                  "width": .number(0.25), "height": .number(0.25)])]
    }

    @Test func orderedFrameHandlesAreNotReducedToOneImage() throws {
        let handles = try AppleNativeTool.validateVisionTrackingInputs(operationID: "vision.track_object",
            parameters: parameters, attachments: .array([.string("frame-b"), .string("frame-a"), .string("frame-b")]),
            singleImage: nil, comparisonImage: nil)
        #expect(handles == ["frame-b", "frame-a", "frame-b"])
    }

    @Test(arguments: ["single", "comparison", "mixed", "empty", "wrongOperation", "budget"])
    func rejectedFramesNeverReachAnAttachmentResolver(_ example: String) async throws {
        var fields: HanlinObject<HanlinJSONValue> = [
            "operationID": .string("vision.track_object"), "parameters": .object(parameters),
            "inputAttachments": .array([.string("frame-a")])
        ]
        switch example {
        case "single": fields["imageAttachment"] = .string("single-image")
        case "comparison": fields["comparisonImageAttachment"] = .string("comparison")
        case "mixed":
            var request = parameters; request["inputsBase64"] = .array([.string("AQ==")])
            fields["parameters"] = .object(request)
        case "empty": fields["inputAttachments"] = .array([])
        case "wrongOperation":
            fields["operationID"] = .string("vision.recognize_text")
            fields["parameters"] = .object([:])
            fields["imageAttachment"] = .string("single-image")
        default:
            var request = parameters; request["budget"] = .object(["maximumFrameCount": .number(1000)])
            fields["parameters"] = .object(request)
        }
        let probe = TrackingAttachmentReadProbe()
        let context = NativeToolExecutionContext(localeIdentifier: "en",
            attachmentResolver: { _ in await probe.read() })
        let json = String(decoding: try HanlinJSONValue.object(fields).canonicalJSONData(limits: .unbounded), as: UTF8.self)
        let result = await AppleNativeTool(kind: .vision).execute(argumentsJSON: json, context: context)
        #expect(result.isError)
        #expect(await probe.reads == 0)
    }

    @Test func composerPreservesModelBoundsAndExplicitZero() throws {
        var request = parameters
        try AppleNativeTool.applyVisionTrackingComposer(configuration: [
            "trackingInitialX": .number(0), "trackingInitialHeight": .number(0.2),
            "minimumConfidence": .number(0), "maximumImageDimension": .number(1)
        ], parameters: &request)
        guard case let .object(rect)? = request["initialBounds"] else {
            Issue.record("Original bounds were lost"); return
        }
        #expect(rect["x"] == .number(0) && rect["y"] == .number(0.375))
        #expect(rect["width"] == .number(0.25) && rect["height"] == .number(0.2))
        #expect(request["minimumConfidence"] == .number(0) && request["maximumImageDimension"] == nil)
        let json = String(decoding: try HanlinJSONValue.object(request).canonicalJSONData(limits: .unbounded), as: UTF8.self)
        _ = try HanlinAppleVisionTrackingHostRequest.decode(
            operationID: "vision.track_object", parametersJSON: json, inputCount: 2)
    }

    @Test func trackingCardsPreserveLostAndMissingNativeStates() throws {
        // Constructed presentation fixture; this is not a native tracker run.
        let blocks = try AppleNativeTool.visionTrackingResultBlocks(json: resultFixture)
        let children = try #require(blocks.first?.children)
        #expect(children.count == 2 && children.map(\.id) == ["vision-tracking-frame-0", "vision-tracking-frame-1"])
        #expect(children[0].keyValues.count == 7 && children[1].keyValues.count == 2)
        #expect(children[1].body?.isEmpty == false)
        #expect(children.allSatisfy { $0.embeddedImageBase64 == nil && $0.file == nil && $0.actions.isEmpty })
        #expect(!blocks.contains { $0.type == .error })
    }

    @Test(arguments: ["partial", "reordered", "duplicate"])
    func incompleteOrReorderedSequenceCannotBecomeSuccess(_ example: String) throws {
        var value = try #require(JSONSerialization.jsonObject(with: Data(resultFixture.utf8)) as? [String: Any])
        if example == "partial" {
            value["completedFrames"] = 1
        } else {
            var frames = try #require(value["frames"] as? [[String: Any]])
            if example == "reordered" { frames.reverse() } else { frames[1]["index"] = 0 }
            value["frames"] = frames
        }
        let json = String(decoding: try JSONSerialization.data(withJSONObject: value), as: UTF8.self)
        #expect(throws: (any Error).self) { _ = try AppleNativeTool.visionTrackingResultBlocks(json: json) }
    }

    @Test func progressOnlyDisplaysActualCompletedFrameCounts() {
        let probe = TrackingProgressPresentationProbe()
        for event in [#"{"completedFrames":1,"totalFrames":2}"#,
                      #"{"completedFrames":3,"totalFrames":2}"#,
                      #"{"completedFrames":-1,"totalFrames":2}"#,
                      #"{"completedFrames":1}"#, #"{"estimatedPercent":50}"#] {
            AppleNativeTool.deliverVisionTrackingProgress(event) { probe.messages.append($0) }
        }
        #expect(probe.messages.count == 1)
        #expect(probe.messages[0].contains("1") && probe.messages[0].contains("2"))
        #expect(!probe.messages[0].contains("%"))
    }

    @Test func installedVisionToolExposesTrackingAndOriginalImageOperations() throws {
        let function = try #require(AppleNativeTool(kind: .vision).openAIToolSchema()["function"] as? [String: Any])
        let envelope = try #require(function["parameters"] as? [String: Any])
        let properties = try #require(envelope["properties"] as? [String: Any])
        let operation = try #require(properties["operationID"] as? [String: Any])
        let ids = try #require(operation["enum"] as? [String])
        #expect(ids.contains("vision.track_object") && ids.contains("vision.recognize_text"))
        #expect(properties["inputAttachments"] != nil && properties["imageAttachment"] != nil)
    }

    private var resultFixture: String {
        let image = #"{"pixelWidth":256,"pixelHeight":256,"orientation":1,"originalPixelWidth":256,"originalPixelHeight":256,"wasDownsampled":false}"#
        return #"{"operation":"track_object","requestRevision":2,"minimumConfidence":0.5,"totalFrames":2,"completedFrames":2,"frames":[{"index":0,"status":"lost","image":\#(image),"observation":{"id":"11111111-1111-4111-8111-111111111111","kind":"trackedObject","confidence":0,"bounds":{"x":0.1,"y":0.2,"width":0.3,"height":0.4}}},{"index":1,"status":"missing","image":\#(image)}],"warnings":[]}"#
    }
}
