import Foundation
import Testing
@testable import HanlinScriptDeviceServices
#if canImport(Vision) && canImport(ImageIO) && canImport(CoreImage) && canImport(CoreGraphics)
import Vision
import ImageIO
import CoreGraphics
import CoreML
#endif

@Suite("Original Vision object tracking", .serialized)
struct HanlinAppleVisionTrackingTests {
    @Test(arguments: [false, true])
    func wireAdmissionPrecedesParsingAndCountsUTF8(multibyte: Bool) throws {
        let budget = HanlinAppleVisionTrackingBudget(maximumFrameCount: 1,
            maximumFrameBytes: 1, maximumTotalFrameBytes: 1)
        let limit = try budget.requestJSONByteLimit()
        // Deliberately malformed JSON: its error must come from admission, not parsing.
        let json = multibyte ? String(repeating: "א", count: limit / 2 + 1)
                             : String(repeating: "x", count: limit + 1)
        #expect(json.utf8.count > limit)
        if multibyte { #expect(json.count < limit) }
        do {
            _ = try HanlinAppleVisionTrackingRequest.decode(json, budget: budget)
            Issue.record("Oversized wire input reached the decoder")
        } catch let HanlinAppleDeviceServiceError.invalidRequest(reason) {
            #expect(reason == "vision_tracking_request_wire_byte_budget")
        } catch { Issue.record("JSON parsing ran before byte admission: \(error)") }
    }

    @Test(arguments: [false, true])
    func wireBoundaryAcceptsFoundationJSONAndRejectsNextByte(escapeSlashes: Bool) throws {
        let budget = HanlinAppleVisionTrackingBudget(maximumFrameCount: 2,
            maximumFrameBytes: 3, maximumTotalFrameBytes: 6)
        let input = HanlinAppleVisionTrackingRequest(initialBounds: Self.initialBounds(orientation: 1),
            inputsBase64: [Data([255, 255, 255]).base64EncodedString(), Data([255]).base64EncodedString()])
        let encoder = JSONEncoder()
        if !escapeSlashes { encoder.outputFormatting = [.withoutEscapingSlashes] }
        let encoded = String(decoding: try encoder.encode(input), as: UTF8.self)
        #expect(encoded.contains(escapeSlashes ? "\\/" : "/"))
        let limit = try budget.requestJSONByteLimit()
        let padding = try #require(limit >= encoded.utf8.count ? limit - encoded.utf8.count : nil)
        let boundary = encoded + String(repeating: " ", count: padding)
        #expect(boundary.utf8.count == limit)
        let decoded = try HanlinAppleVisionTrackingRequest.decode(boundary, budget: budget)
        #expect(decoded.inputsBase64 == input.inputsBase64)
        do {
            _ = try HanlinAppleVisionTrackingRequest.decode(boundary + " ", budget: budget)
            Issue.record("One byte beyond the wire boundary was accepted")
        } catch let HanlinAppleDeviceServiceError.invalidRequest(reason) {
            #expect(reason == "vision_tracking_request_wire_byte_budget")
        } catch { Issue.record("Expected wire admission failure: \(error)") }
    }

    @Test
    func wireBudgetArithmeticRejectsOverflowAndKeepsSmallAggregateBounded() throws {
        for budget in [HanlinAppleVisionTrackingBudget(maximumFrameCount: 1,
                           maximumFrameBytes: Int.max, maximumTotalFrameBytes: Int.max),
                       .init(maximumFrameCount: Int.max, maximumFrameBytes: 1,
                             maximumTotalFrameBytes: Int.max)] {
            do {
                _ = try HanlinAppleVisionTrackingRequest.decode("{", budget: budget)
                Issue.record("An unrepresentable trusted wire budget was accepted")
            } catch let HanlinAppleDeviceServiceError.invalidRequest(reason) {
                #expect(reason == "vision_tracking_invalid_budget")
            } catch { Issue.record("Budget overflow must be rejected before JSON parsing: \(error)") }
        }
        // The per-frame product may overflow while the aggregate still imposes a small limit.
        let bounded = HanlinAppleVisionTrackingBudget(maximumFrameCount: 2,
            maximumFrameBytes: Int.max, maximumTotalFrameBytes: 4)
        let limit = try bounded.requestJSONByteLimit()
        #expect(limit < 8_192)
        let valid = #"{"operation":"track_object","inputsBase64":["AA=="],"initialBounds":{"x":0,"y":0,"width":1,"height":1}}"#
        #expect(try HanlinAppleVisionTrackingRequest.decode(valid, budget: bounded).inputsBase64 == ["AA=="])
        #expect(throws: (any Error).self) { try bounded.validateWireByteCount(-1) }
    }

    @Test(arguments: ["unknown", "null", "boundsKey", "boundsOutside", "revision", "orientationCount",
                      "orientationValue", "empty", "invalidBase64", "confidence"])
    func closedRequestRejectsInvalidChoices(choice: String) throws {
        var value: [String: Any] = ["operation": "track_object", "inputsBase64": ["AA=="],
                                    "initialBounds": ["x": 0.25, "y": 0.375, "width": 0.25, "height": 0.25]]
        switch choice {
        case "unknown": value["sessionID"] = "not-a-session"
        case "null": value["orientations"] = NSNull()
        case "boundsKey": value["initialBounds"] = ["x": 0, "y": 0, "width": 1, "height": 1, "extra": 0]
        case "boundsOutside": value["initialBounds"] = ["x": 0.9, "y": 0, "width": 0.2, "height": 1]
        case "revision": value["revision"] = 1
        case "orientationCount": value["orientations"] = [1, 6]
        case "orientationValue": value["orientations"] = [9]
        case "empty": value["inputsBase64"] = [String]()
        case "invalidBase64": value["inputsBase64"] = ["!!!!"]
        case "confidence": value["minimumConfidence"] = 1.01
        default: Issue.record("Unknown test choice")
        }
        let json = String(decoding: try JSONSerialization.data(withJSONObject: value), as: UTF8.self)
        #expect(throws: (any Error).self) { try HanlinAppleVisionTrackingRequest.decode(json) }
    }

    @Test
    func trustedBudgetAndAllExternalShapesAreCheckedBeforeLeases() throws {
        let request = HanlinAppleVisionTrackingRequest(initialBounds: Self.initialBounds(orientation: 1))
        let missing = URL(fileURLWithPath: "/does-not-exist/hanlin-tracking-frame.tiff")
        do {
            try request.validateResources([.fileURL(missing), .fileURL(URL(string: "https://example.invalid/frame")!)], budget: .standard)
            Issue.record("Remote URL must fail in preflight, before reading the preceding missing file")
        } catch {
            #expect(String(describing: error).contains("requires_authorized_image_file"))
        }
        #expect(throws: (any Error).self) { try request.validate(externalInputCount: 1, budget: .init(maximumFrameCount: 0)) }
        #expect(throws: (any Error).self) { try request.validate(externalInputCount: 121) }
        #expect(throws: (any Error).self) {
            try request.validateResources([.data(Data([1, 2])), .data(Data([3, 4]))], budget: .init(maximumTotalFrameBytes: 3))
        }
        #expect(throws: (any Error).self) {
            try HanlinAppleVisionTrackingRequest(initialBounds: request.initialBounds, inputsBase64: ["AA=="])
                .validate(externalInputCount: 1)
        }
        let valid = #"{"operation":"track_object","inputsBase64":["AA==","AQ=="],"orientations":[null,8],"initialBounds":{"x":0,"y":0,"width":1,"height":1}}"#
        #expect(try HanlinAppleVisionTrackingRequest.decode(valid).orientations == [nil, 8])
        #expect(HanlinAppleVisionTrackingStatus.classify(confidence: nil, minimumConfidence: 0) == .missing)
        #expect(HanlinAppleVisionTrackingStatus.classify(confidence: 0, minimumConfidence: 0) == .lost)
        #expect(HanlinAppleVisionTrackingStatus.classify(confidence: 0.4, minimumConfidence: 0.5) == .lost)
        #expect(HanlinAppleVisionTrackingStatus.classify(confidence: 0.5, minimumConfidence: 0.5) == .tracked)
    }

    @Test
    func catalogDescribesActualClosedRequestAndNativeOutcomes() throws {
        let descriptor = try #require(HanlinAppleCapabilityCatalog.visionTrackingDescriptors.first)
        #expect(descriptor.operationID == "vision.track_object" && descriptor.minimumIOSVersion == "18.0")
        let request = try #require(try JSONSerialization.jsonObject(with: Data(descriptor.requestSchemaJSON.utf8)) as? [String: Any])
        let properties = try #require(request["properties"] as? [String: Any])
        #expect(Set(properties.keys) == ["operation", "inputsBase64", "initialBounds", "orientations", "revision", "minimumConfidence"])
        #expect(request["additionalProperties"] as? Bool == false)
        let response = try #require(try JSONSerialization.jsonObject(with: Data(descriptor.responseSchemaJSON.utf8)) as? [String: Any])
        let definitions = try #require(response["$defs"] as? [String: Any])
        let frame = try #require(definitions["HanlinAppleVisionTrackingFrame"] as? [String: Any])
        let variants = try #require(frame["oneOf"] as? [[String: Any]])
        #expect(variants.count == 2)
        #expect(variants[0]["required"] as? [String] == ["index", "status", "image", "observation"])
        #expect(variants[1]["required"] as? [String] == ["index", "status", "image"])
        #expect(HanlinVisionOperation.allCases.count == 20)
    }

    #if canImport(Vision) && canImport(ImageIO) && canImport(CoreImage) && canImport(CoreGraphics)
    @available(macOS 15.0, iOS 18.0, tvOS 18.0, visionOS 2.0, watchOS 27.0, *)
    @Test(arguments: [1, 6, 8, 60])
    func actualMovingTextureMatchesNativeAndPreservesOrientation(choice: Int) async throws {
        let orientation = choice == 60 ? 6 : choice
        let data = try (0..<4).map { try Self.frame(x: 64 + $0 * 8, orientation: choice == 60 ? 1 : orientation) }
        var options = HanlinAppleVisionTrackingRequest(initialBounds: Self.initialBounds(orientation: orientation))
        if choice == 60 { options.orientations = Array(repeating: orientation, count: data.count) }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("hanlin-tracking-test-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let files = try data.enumerated().map { index, bytes in
            let url = directory.appendingPathComponent("frame-\(index).tiff")
            try bytes.write(to: url)
            return url
        }
        let inputs: [HanlinAppleResourceInput]
        if choice == 1 {
            options.inputsBase64 = data.map { $0.base64EncodedString() }
            inputs = []
        } else {
            inputs = choice == 8 ? files.map { .fileURL($0) } : data.map { .data($0) }
        }
        let log = ProgressLog()
        let result = try await HanlinAppleVisionService().trackObject(options, inputs: inputs, progress: { log.append($0.completedFrames) })
        #expect(result.requestRevision == 2 && result.totalFrames == 4 && result.completedFrames == 4)
        #expect(log.values == [1, 2, 3, 4])
        #expect(result.frames.map(\.index) == [0, 1, 2, 3])
        let seed = options.initialBounds
        let native = TrackObjectRequest(detectedObject: DetectedObjectObservation(boundingBox:
            .init(x: seed.x, y: 1 - seed.y - seed.height, width: seed.width, height: seed.height)), .revision2)
        #if targetEnvironment(simulator)
        for (stage, devices) in (native as any VisionRequest).supportedComputeStageDevices {
            if let cpu = devices.first(where: { if case .cpu = $0 { return true }; return false }) { native.setComputeDevice(cpu, for: stage) }
        }
        #endif
        for index in data.indices {
            let source = try #require(CGImageSourceCreateWithData(data[index] as CFData, nil))
            let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
            let nativeResult = try await native.perform(on: image, orientation: CGImagePropertyOrientation(rawValue: UInt32(orientation))!)
            let expected = try #require(nativeResult)
            let actual = try #require(result.frames[index].observation)
            let bounds = try #require(actual.bounds)
            let expectedBounds = expected.boundingBox.verticallyFlipped().cgRect
            #expect(abs(actual.confidence - Double(expected.confidence)) < 0.00001)
            #expect(abs(bounds.x - expectedBounds.minX) < 0.00001 && abs(bounds.y - expectedBounds.minY) < 0.00001)
            #expect(abs(bounds.width - expectedBounds.width) < 0.00001 && abs(bounds.height - expectedBounds.height) < 0.00001)
            #expect(result.frames[index].status == .tracked && actual.confidence > 0)
            #expect(actual.kind == "trackedObject" && result.frames[index].image.orientation == orientation)
            #expect(!result.frames[index].image.wasDownsampled)
            #expect(try Data(contentsOf: files[index]) == data[index])
        }
        let first = try #require(result.frames.first?.observation?.bounds)
        let last = try #require(result.frames.last?.observation?.bounds)
        if orientation == 1 { #expect(last.x - first.x > 0.04) }
        if orientation == 6 { #expect(last.y - first.y > 0.04) }
        if orientation == 8 { #expect(first.y - last.y > 0.04) }
        let target = Self.initialBounds(orientation: orientation, x: 88.0 / 256)
        #expect(abs(last.x - target.x) < 0.05 && abs(last.y - target.y) < 0.05)
        Attachment.record(Array(data[0]), named: "tracking-first-\(choice).tiff")
        Attachment.record(Array(data[3]), named: "tracking-last-\(choice).tiff")
        Attachment.record(String(decoding: try JSONEncoder().encode(result), as: UTF8.self), named: "tracking-result-\(choice).json")
    }

    @available(macOS 15.0, iOS 18.0, tvOS 18.0, visionOS 2.0, watchOS 27.0, *)
    @Test
    func actualEncodedAndPixelAdmissionRejectsBeforeTracking() async throws {
        let data = try Self.frame(x: 64)
        let request = HanlinAppleVisionTrackingRequest(initialBounds: Self.initialBounds(orientation: 1))
        for (budget, message) in [(HanlinAppleVisionTrackingBudget(maximumFrameBytes: data.count - 1), "encoded_byte_budget"),
                                  (.init(maximumPixelDimension: 128), "pixel_budget"),
                                  (.init(maximumPixelsPerFrame: 65_535), "pixel_budget")] {
            do {
                _ = try await HanlinAppleVisionService().trackObject(request, inputs: [.data(data)], budget: budget)
                Issue.record("Oversized frame was admitted")
            } catch { #expect(String(describing: error).contains(message)) }
        }
    }

    @available(macOS 15.0, iOS 18.0, tvOS 18.0, visionOS 2.0, watchOS 27.0, *)
    @Test(arguments: [false, true])
    func remainingAggregateBudgetAppliesBeforeNextFileSnapshot(exhausted: Bool) async throws {
        let first = try Self.frame(x: 64), second = try Self.frame(x: 72)
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("hanlin-tracking-remaining-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let firstURL = directory.appendingPathComponent("first.tiff")
        let secondURL = directory.appendingPathComponent("second.tiff")
        try first.write(to: firstURL)
        try second.write(to: secondURL)
        let nextURL = exhausted ? directory.appendingPathComponent("missing.tiff") : secondURL
        let totalBudget = exhausted ? first.count : first.count + second.count - 1
        let request = HanlinAppleVisionTrackingRequest(initialBounds: Self.initialBounds(orientation: 1))
        let progress = ProgressLog()
        do {
            _ = try await HanlinAppleVisionService().trackObject(request,
                inputs: [.fileURL(firstURL), .fileURL(nextURL)],
                budget: .init(maximumTotalFrameBytes: totalBudget),
                progress: { progress.append($0.completedFrames) })
            Issue.record("The second frame exceeded the invocation's remaining encoded-byte budget")
        } catch let HanlinAppleDeviceServiceError.invalidRequest(reason) {
            // Partial admission must reach the original bounded-copy check;
            // exhaustion must be rejected before even opening the missing file.
            #expect(reason == (exhausted ? "vision_tracking_encoded_byte_budget" : "apple_resource_byte_limit_exceeded"))
        } catch {
            Issue.record("Expected byte admission after the first real native frame: \(error)")
        }
        #expect(progress.values == [1])
        #expect(try Data(contentsOf: firstURL) == first)
        #expect(try Data(contentsOf: secondURL) == second)
    }

    @available(macOS 15.0, iOS 18.0, tvOS 18.0, visionOS 2.0, watchOS 27.0, *)
    @Test
    func asyncFrameProgressIsOrderedAndJoinedBeforeReturning() async throws {
        let first = try Self.frame(x: 64)
        let second = try Self.frame(x: 72)
        let request = HanlinAppleVisionTrackingRequest(initialBounds: Self.initialBounds(orientation: 1))
        let receiver = AsyncProgressLog()
        let result = try await HanlinAppleVisionService().trackObject(request,
            inputs: [.data(first), .data(second)], streamingProgress: { event in
                await receiver.receive(event.completedFrames)
            })
        let started = await receiver.started
        let completed = await receiver.completed
        #expect(result.completedFrames == 2 && result.frames.map(\.index) == [0, 1])
        #expect(started == [1, 2] && completed == [1, 2])
    }

    @available(macOS 15.0, iOS 18.0, tvOS 18.0, visionOS 2.0, watchOS 27.0, *)
    @Test
    func cancellationFromAwaitedFrameReceiverCannotReadTheNextSource() async throws {
        let first = try Self.frame(x: 64)
        let missing = FileManager.default.temporaryDirectory
            .appendingPathComponent("hanlin-tracking-async-cancel-" + UUID().uuidString + ".missing")
        let request = HanlinAppleVisionTrackingRequest(initialBounds: Self.initialBounds(orientation: 1))
        let receiver = AsyncProgressLog()
        do {
            _ = try await HanlinAppleVisionService().trackObject(request,
                inputs: [.data(first), .fileURL(missing)], streamingProgress: { event in
                    await receiver.receive(event.completedFrames)
                    withUnsafeCurrentTask { $0?.cancel() }
                })
            Issue.record("Cancellation from the original awaited receiver returned a result")
        } catch { #expect(error is CancellationError) }
        let started = await receiver.started
        let completed = await receiver.completed
        #expect(started == [1] && completed == [1])
    }

    @available(macOS 15.0, iOS 18.0, tvOS 18.0, visionOS 2.0, watchOS 27.0, *)
    @Test
    func cancellationBeforeAndAfterRealFirstFrameCannotReadNextSource() async throws {
        let data = try Self.frame(x: 64)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("hanlin-tracking-cancel-" + UUID().uuidString + ".tiff")
        try data.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        let missing = url.appendingPathExtension("missing")
        let request = HanlinAppleVisionTrackingRequest(initialBounds: Self.initialBounds(orientation: 1))
        let cancelled = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await HanlinAppleVisionService().trackObject(request, inputs: [.fileURL(missing)])
        }
        do { _ = try await cancelled.value; Issue.record("Cancelled call returned success") }
        catch { #expect(error is CancellationError) }
        let log = ProgressLog()
        do {
            _ = try await HanlinAppleVisionService().trackObject(request, inputs: [.fileURL(url), .fileURL(missing)], progress: {
                log.append($0.completedFrames)
                withUnsafeCurrentTask { $0?.cancel() }
            })
            Issue.record("Cancelled native sequence returned success")
        } catch { #expect(error is CancellationError) }
        #expect(log.values == [1])
        #expect(try Data(contentsOf: url) == data)
    }

    @available(macOS 15.0, iOS 18.0, tvOS 18.0, visionOS 2.0, watchOS 27.0, *)
    @Test
    func malformedAndMultiframeInputsHaveNoSyntheticObservation() async throws {
        let single = try Self.frame(x: 64)
        let source = try #require(CGImageSourceCreateWithData(single as CFData, nil))
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        let bytes = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(bytes, "public.tiff" as CFString, 2, nil))
        CGImageDestinationAddImage(destination, image, nil)
        CGImageDestinationAddImage(destination, image, nil)
        #expect(CGImageDestinationFinalize(destination))
        let request = HanlinAppleVisionTrackingRequest(initialBounds: Self.initialBounds(orientation: 1))
        for data in [Data([0, 1, 2, 3]), bytes as Data] {
            do {
                _ = try await HanlinAppleVisionService().trackObject(request, inputs: [.data(data)])
                Issue.record("Malformed or multiframe data returned tracking results")
            } catch { #expect(String(describing: error).contains("requires_one_decodable_image")) }
        }
    }

    private static func frame(x: Int, orientation: Int = 1) throws -> Data {
        let context = try #require(CGContext(data: nil, width: 256, height: 256, bitsPerComponent: 8, bytesPerRow: 0,
                                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(CGColor(gray: 0.12, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 256, height: 256))
        for row in 0..<8 {
            for column in 0..<8 {
                let code = (row * 37 + column * 19 + row * column * 11) % 13
                context.setFillColor(CGColor(red: CGFloat(code % 3) / 2,
                                             green: CGFloat((code + 1) % 5) / 4,
                                             blue: CGFloat((code + 2) % 7) / 6, alpha: 1))
                context.fill(CGRect(x: x + column * 8, y: 96 + row * 8, width: 8, height: 8))
            }
        }
        let image = try #require(context.makeImage())
        let data = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(data, "public.tiff" as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, [kCGImagePropertyOrientation: orientation] as CFDictionary)
        #expect(CGImageDestinationFinalize(destination))
        return data as Data
    }
    #endif

    private static func initialBounds(orientation: Int, x: Double = 0.25) -> HanlinAppleVisionRect {
        switch orientation {
        case 6: .init(x: 0.375, y: x, width: 0.25, height: 0.25)
        case 8: .init(x: 0.375, y: 1 - x - 0.25, width: 0.25, height: 0.25)
        default: .init(x: x, y: 0.375, width: 0.25, height: 0.25)
        }
    }

    private actor AsyncProgressLog {
        var started: [Int] = []
        var completed: [Int] = []
        func receive(_ frame: Int) async {
            started.append(frame)
            await Task.yield()
            completed.append(frame)
        }
    }

    private final class ProgressLog: @unchecked Sendable {
        private let lock = NSLock()
        private var entries: [Int] = []
        var values: [Int] { lock.lock(); defer { lock.unlock() }; return entries }
        func append(_ value: Int) { lock.lock(); defer { lock.unlock() }; entries.append(value) }
    }
}
