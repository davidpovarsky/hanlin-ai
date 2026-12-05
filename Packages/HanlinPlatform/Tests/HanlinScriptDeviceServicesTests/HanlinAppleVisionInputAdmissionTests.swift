import Foundation
import Testing
@testable import HanlinScriptDeviceServices
#if canImport(Vision) && canImport(ImageIO) && canImport(CoreImage) && canImport(CoreText)
import Vision
import ImageIO
import CoreGraphics
import CoreText
#endif

@Suite("Original Vision input admission", .serialized)
struct HanlinAppleVisionInputAdmissionTests {
    @Test(arguments: ["readZero", "totalZero", "overheadZero", "negative",
                      "expansionOverflow", "paddingOverflow", "additionOverflow"])
    func invalidTrustedPoliciesFailBeforeJSONParsing(_ example: String) {
        let budget: HanlinAppleVisionInputBudget
        switch example {
        case "readZero": budget = .init(maximumInputByteCount: 0)
        case "totalZero": budget = .init(maximumTotalInputByteCount: 0)
        case "overheadZero": budget = .init(maximumRequestOverheadByteCount: 0)
        case "negative": budget = .init(maximumInputByteCount: -1)
        case "expansionOverflow": budget = .init(maximumTotalInputByteCount: Int.max)
        case "paddingOverflow": budget = .init(maximumTotalInputByteCount: (Int.max / 4) * 3)
        default: budget = .init(maximumRequestOverheadByteCount: Int.max)
        }
        let reason = example.hasSuffix("Overflow")
            ? "vision_input_budget_arithmetic_overflow" : "vision_positive_input_budget_required"
        expectFailure(reason) { _ = try HanlinVisionOperationRequest.decode("not-json", inputBudget: budget) }
    }

    @Test(arguments: [false, true])
    func exactWireBoundaryAndUTF8AreCheckedBeforeDataOrJSON(_ unicode: Bool) throws {
        let budget = HanlinAppleVisionInputBudget(maximumInputByteCount: 4,
            maximumTotalInputByteCount: 8, maximumRequestOverheadByteCount: 16)
        let maximum = try budget.maximumRequestByteCount()
        #expect(maximum == 32)
        try budget.validateWireByteCount(maximum)
        let oversized = unicode ? String(repeating: "\u{05D0}", count: maximum / 2 + 1)
            : String(repeating: "x", count: maximum + 1)
        if unicode { #expect(oversized.count < maximum && oversized.utf8.count > maximum) }
        expectFailure("vision_request_byte_limit_exceeded") {
            _ = try HanlinVisionOperationRequest.decode(oversized, inputBudget: budget)
        }
        do {
            _ = try HanlinVisionOperationRequest.decode(String(repeating: " ", count: maximum), inputBudget: budget)
            Issue.record("Malformed JSON at the admitted boundary must still fail native decoding")
        } catch let error as HanlinAppleDeviceServiceError {
            #expect(error != .invalidRequest("vision_request_byte_limit_exceeded"))
        } catch {
            // The unchanged Foundation decoder rejected admitted malformed JSON.
        }
    }

    @Test(arguments: ["vision", "tracking"])
    func mixedToolEnvelopePreservesBothOriginalCeilings(_ largerFamily: String) throws {
        let vision = HanlinAppleVisionInputBudget(maximumInputByteCount: 1,
            maximumTotalInputByteCount: 1,
            maximumRequestOverheadByteCount: largerFamily == "vision" ? 8_192 : 16)
        let tracking = HanlinAppleVisionTrackingBudget(maximumFrameCount: 1,
            maximumFrameBytes: 1, maximumTotalFrameBytes: 1)
        let visionLimit = try vision.maximumRequestByteCount()
        let trackingLimit = try tracking.requestJSONByteLimit()
        #expect((visionLimit > trackingLimit) == (largerFamily == "vision"))
        let maximum = max(visionLimit, trackingLimit)
        try vision.validateToolEnvelopeWireByteCount(0, trackingBudget: tracking)
        try vision.validateToolEnvelopeWireByteCount(visionLimit, trackingBudget: tracking)
        try vision.validateToolEnvelopeWireByteCount(trackingLimit, trackingBudget: tracking)
        try vision.validateToolEnvelopeWireByteCount(maximum, trackingBudget: tracking)
        for rejected in [-1, maximum + 1] {
            expectFailure("vision_request_byte_limit_exceeded") {
                try vision.validateToolEnvelopeWireByteCount(rejected, trackingBudget: tracking)
            }
        }
        if largerFamily == "tracking" {
            expectFailure("vision_request_byte_limit_exceeded") { try vision.validateWireByteCount(maximum) }
        } else {
            expectFailure("vision_tracking_request_wire_byte_budget") { try tracking.validateWireByteCount(maximum) }
        }
    }

    @Test(arguments: ["vision", "tracking", "trackingOverflow"])
    func mixedToolEnvelopeCannotHideAnInvalidFamilyPolicy(_ invalidFamily: String) {
        let vision = invalidFamily == "vision"
            ? HanlinAppleVisionInputBudget(maximumRequestOverheadByteCount: 0) : .standard
        let tracking: HanlinAppleVisionTrackingBudget
        switch invalidFamily {
        case "tracking": tracking = .init(maximumFrameCount: 0)
        case "trackingOverflow": tracking = .init(maximumFrameCount: Int.max,
            maximumFrameBytes: Int.max, maximumTotalFrameBytes: Int.max)
        default: tracking = .standard
        }
        expectFailure(invalidFamily == "vision" ? "vision_positive_input_budget_required"
            : "vision_tracking_invalid_budget") {
            try vision.validateToolEnvelopeWireByteCount(0, trackingBudget: tracking)
        }
    }

    @Test(arguments: [false, true])
    func typedPrimaryAndComparisonStringsAreAdmittedWithoutDecoding(_ comparison: Bool) {
        let budget = HanlinAppleVisionInputBudget(maximumInputByteCount: 3, maximumTotalInputByteCount: 6)
        var request = HanlinVisionOperationRequest(operation: comparison ? .compareImages : .recognizeText,
            imageBase64: comparison ? "QUJD" : "QUJDRA==")
        if comparison { request.comparisonImageBase64 = "QUJDRA==" }
        expectFailure("vision_input_byte_limit_exceeded") { try request.validate(inputBudget: budget) }
    }

    @Test(arguments: [1, 2, 3, 4])
    func actualBase64SizesRespectNativePadding(_ count: Int) throws {
        let budget = HanlinAppleVisionInputBudget(maximumInputByteCount: count,
            maximumTotalInputByteCount: count * 2)
        var admission = try HanlinAppleVisionInputAdmission(budget: budget)
        let bytes = Data(repeating: 41, count: count)
        let actual = try admission.inlineData(bytes.base64EncodedString())
        #expect(actual == bytes)
        #expect(admission.consumedByteCount == 0)
        try admission.recordByteCount(actual.count)
        #expect(admission.consumedByteCount == count)
        expectFailure("vision_input_byte_limit_exceeded") {
            _ = try admission.inlineData(Data(repeating: 41, count: count + 1).base64EncodedString())
        }
    }

    @Test(arguments: ["", "%%", "YQ==\n"])
    func originalInvalidBase64SemanticsArePreserved(_ encoded: String) async throws {
        #if canImport(Vision) && canImport(ImageIO) && canImport(CoreImage)
        await expectAsyncFailure(encoded.isEmpty ? "empty_vision_image" : "invalid_vision_image_base64") {
            _ = try await HanlinAppleVisionService().execute(.init(operation: .rectangles, imageBase64: encoded),
                inputBudget: .init(maximumInputByteCount: 16, maximumTotalInputByteCount: 16))
        }
        #else
        let admission = try HanlinAppleVisionInputAdmission(budget: .standard)
        expectFailure("invalid_vision_image_base64") { _ = try admission.inlineData(encoded) }
        #endif
    }

    @Test(arguments: ["inputBudget", "maximumInputByteCount", "maximumTotalInputByteCount",
                      "maximumRequestByteCount", "consumedByteCount"])
    func requestJSONCannotGrantTrustedPolicy(_ key: String) throws {
        let object: [String: Any] = ["operation": "supported_symbologies", key: Int.max]
        let data = try JSONSerialization.data(withJSONObject: object)
        let json = try #require(String(data: data, encoding: .utf8))
        #expect(throws: (any Error).self) { try HanlinVisionOperationRequest.decode(json) }
    }

    #if canImport(Vision) && canImport(ImageIO) && canImport(CoreImage) && canImport(CoreText)
    @Test(arguments: ["data", "file", "inline"])
    func nativePrimaryAcceptsExactBytesAndPreservesOrientationAndSource(_ mode: String) async throws {
        let source = try nativePNG()
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("original.png")
        try source.write(to: url)
        var request = HanlinVisionOperationRequest(operation: .rectangles,
            imageBase64: mode == "inline" ? source.base64EncodedString() : nil)
        request.orientation = 6
        let input: HanlinAppleVisionInput? = mode == "inline" ? nil
            : (mode == "file" ? .fileURL(url) : .data(source))
        let result = try await HanlinAppleVisionService().execute(request, input: input,
            inputBudget: .init(maximumInputByteCount: source.count, maximumTotalInputByteCount: source.count))
        #expect(result.operation == .rectangles && result.requestRevision != nil)
        #expect(result.image?.orientation == 6)
        #expect(result.image?.pixelWidth == 128 && result.image?.pixelHeight == 192)
        #expect(result.image?.wasDownsampled == false)
        let after = try Data(contentsOf: url)
        #expect(after == source)
    }

    @Test(arguments: [false, true])
    func oversizedExternalInputUsesTheOriginalBoundedSnapshot(_ file: Bool) async throws {
        let source = try nativePNG()
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("original.png")
        try source.write(to: url)
        await expectAsyncFailure("apple_resource_byte_limit_exceeded") {
            _ = try await HanlinAppleVisionService().execute(.init(operation: .rectangles),
                input: file ? .fileURL(url) : .data(source),
                inputBudget: .init(maximumInputByteCount: source.count - 1,
                    maximumTotalInputByteCount: source.count * 2))
        }
        let after = try Data(contentsOf: url)
        #expect(after == source)
    }

    @Test(arguments: ["data", "file", "inline"])
    func comparisonChargesRepeatedReadsAndPassesTheRemainingBudget(_ mode: String) async throws {
        let source = try nativePNG()
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("original.png")
        try source.write(to: url)
        var request = HanlinVisionOperationRequest(operation: .compareImages,
            imageBase64: mode == "inline" ? source.base64EncodedString() : nil)
        if mode == "inline" { request.comparisonImageBase64 = source.base64EncodedString() }
        let input: HanlinAppleVisionInput? = mode == "inline" ? nil
            : (mode == "file" ? .fileURL(url) : .data(source))
        let exact = HanlinAppleVisionInputBudget(maximumInputByteCount: source.count,
            maximumTotalInputByteCount: source.count * 2)
        let service = HanlinAppleVisionService()
        let result = try await service.execute(request, input: input, comparisonInput: input, inputBudget: exact)
        #expect(result.operation == .compareImages && result.distance == 0)
        await expectAsyncFailure(mode == "inline" ? "vision_total_input_byte_limit_exceeded" : "apple_resource_byte_limit_exceeded") {
            _ = try await service.execute(request, input: input, comparisonInput: input,
                inputBudget: .init(maximumInputByteCount: source.count,
                    maximumTotalInputByteCount: source.count * 2 - 1))
        }
        let after = try Data(contentsOf: url)
        #expect(after == source)
    }

    @Test
    func exhaustedAggregateRejectsBeforeOpeningTheComparisonFile() async throws {
        let source = try nativePNG()
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let missing = directory.appendingPathComponent("must-not-be-opened.png")
        await expectAsyncFailure("vision_total_input_byte_limit_exceeded") {
            _ = try await HanlinAppleVisionService().execute(.init(operation: .compareImages),
                input: .data(source), comparisonInput: .fileURL(missing),
                inputBudget: .init(maximumInputByteCount: source.count, maximumTotalInputByteCount: source.count))
        }
        #expect(!FileManager.default.fileExists(atPath: missing.path))
    }

    #if !os(watchOS)
    @Test(arguments: ["data", "file", "inline"])
    func documentRecognitionUsesTheSameAdmittedNativeImage(_ mode: String) async throws {
        let source = try Self.documentFixture()
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("document.png")
        try source.write(to: url)
        var request = HanlinVisionOperationRequest(operation: .recognizeDocument,
            imageBase64: mode == "inline" ? source.base64EncodedString() : nil)
        request.recognitionLanguages = ["en-US"]
        request.usesLanguageCorrection = false
        let input: HanlinAppleVisionInput? = mode == "inline" ? nil
            : (mode == "file" ? .fileURL(url) : .data(source))
        let result = try await HanlinAppleVisionService().execute(request, input: input,
            inputBudget: .init(maximumInputByteCount: source.count, maximumTotalInputByteCount: source.count))
        #expect(result.operation == .recognizeDocument && result.requestRevision == 1)
        #expect(result.text?.contains("Inventory Report") == true)
        #expect(result.documents?.isEmpty == false)
        await expectAsyncFailure(mode == "inline" ? "vision_input_byte_limit_exceeded" : "apple_resource_byte_limit_exceeded") {
            _ = try await HanlinAppleVisionService().execute(request, input: input,
                inputBudget: .init(maximumInputByteCount: source.count - 1,
                    maximumTotalInputByteCount: source.count))
        }
        let after = try Data(contentsOf: url)
        #expect(after == source)
    }
    #endif

    @Test(arguments: [false, true])
    func cancellationPrecedesTheNextNativePreparation(_ beforeFirst: Bool) async throws {
        let source = try nativePNG()
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let missing = directory.appendingPathComponent("must-not-be-opened.png")
        let task = Task {
            if beforeFirst {
                withUnsafeCurrentTask { $0?.cancel() }
                _ = try await HanlinAppleVisionService().execute(.init(operation: .rectangles), input: .fileURL(missing),
                    inputBudget: .init(maximumInputByteCount: source.count, maximumTotalInputByteCount: source.count))
            } else {
                var admission = try HanlinAppleVisionInputAdmission(budget: .init(maximumInputByteCount: source.count,
                    maximumTotalInputByteCount: source.count * 2))
                let cancellation = HanlinAppleVisionCancellation()
                let prepared = try HanlinAppleVisionService.prepare(input: .data(source), base64: nil,
                    orientation: nil, maximumDimension: nil, admission: &admission, cancellation: cancellation)
                defer { prepared.resource.cleanup() }
                #expect(admission.consumedByteCount == source.count)
                cancellation.cancel()
                _ = try HanlinAppleVisionService.prepare(input: .fileURL(missing), base64: nil,
                    orientation: nil, maximumDimension: nil, admission: &admission, cancellation: cancellation)
            }
        }
        do {
            try await task.value
            Issue.record("Cancelled Vision work must not open the next input or return a result")
        } catch is CancellationError {}
    }

    @Test
    func independentNativeCallsDoNotShareTheirInputLedger() async throws {
        let source = try nativePNG()
        let budget = HanlinAppleVisionInputBudget(maximumInputByteCount: source.count,
            maximumTotalInputByteCount: source.count)
        let service = HanlinAppleVisionService()
        async let first = service.execute(.init(operation: .rectangles), input: .data(source), inputBudget: budget)
        async let second = service.execute(.init(operation: .rectangles), input: .data(source), inputBudget: budget)
        let results = try await [first, second]
        #expect(results.count == 2 && results.allSatisfy { $0.image?.pixelWidth == 192 })
    }

    @Test
    func originalPublicFunctionSignaturesStillForwardToTheStandardPolicy() async throws {
        let decode: (String, Bool, Bool) throws -> HanlinVisionOperationRequest = HanlinVisionOperationRequest.decode
        let request = try decode(#"{"operation":"supported_symbologies"}"#, false, false)
        let validate: (Bool, Bool) throws -> Void = request.validate
        try validate(false, false)
        let service = HanlinAppleVisionService()
        let execute: (HanlinVisionOperationRequest, HanlinAppleVisionInput?, HanlinAppleVisionInput?) async throws -> HanlinVisionOperationResult = service.execute
        let result = try await execute(request, nil, nil)
        #expect(result.operation == .supportedSymbologies && result.supportedSymbologies?.isEmpty == false)
        #expect(HanlinAppleVisionInputBudget.standard.maximumInputByteCount == 67_108_864)
        #expect(HanlinAppleVisionInputBudget.standard.maximumTotalInputByteCount == 134_217_728)
    }

    private func nativePNG() throws -> Data {
        let context = try #require(CGContext(data: nil, width: 192, height: 128, bitsPerComponent: 8,
            bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 192, height: 128))
        for index in 0..<8 {
            context.setFillColor(CGColor(red: CGFloat(index) / 8, green: 0.4, blue: 0.8, alpha: 1))
            context.fill(CGRect(x: CGFloat(12 + index * 20), y: CGFloat(12 + (index % 3) * 20), width: 14, height: 60))
        }
        let image = try #require(context.makeImage())
        let bytes = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(bytes, "public.png" as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        #expect(CGImageDestinationFinalize(destination))
        return bytes as Data
    }

    private func temporaryDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("hanlin-vision-admission-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    /// Actual CoreText glyphs and CoreGraphics grid, encoded by ImageIO.
    /// The expected text/cells are never injected into the native observation.
    private static func documentFixture(orientation: Int = 1) throws -> Data {
        let bitmap = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue)
        let context = try #require(CGContext(data: nil, width: 1280, height: 900, bitsPerComponent: 8,
            bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: bitmap.rawValue))
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 1280, height: 900))
        context.setStrokeColor(CGColor(gray: 0, alpha: 1))
        context.setLineWidth(3)
        for x in [80, 500, 800, 1200] {
            context.move(to: CGPoint(x: CGFloat(x), y: 290)); context.addLine(to: CGPoint(x: CGFloat(x), y: 650))
        }
        for y in [290, 410, 530, 650] {
            context.move(to: CGPoint(x: 80, y: CGFloat(y))); context.addLine(to: CGPoint(x: 1200, y: CGFloat(y)))
        }
        context.strokePath()
        func draw(_ text: String, x: CGFloat, y: CGFloat, size: CGFloat = 42) {
            let attributes: [NSAttributedString.Key: Any] = [
                NSAttributedString.Key(kCTFontAttributeName as String): CTFontCreateWithName("Helvetica" as CFString, size, nil),
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 0, alpha: 1)
            ]
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes) as CFAttributedString)
            context.textPosition = CGPoint(x: x, y: y)
            CTLineDraw(line, context)
        }
        draw("Inventory Report", x: 80, y: 760, size: 54)
        let values = [["Product", "Count", "Color"], ["Apples", "12", "Red"], ["Pears", "7", "Green"]]
        for (row, texts) in values.enumerated() {
            for (column, text) in texts.enumerated() {
                draw(text, x: CGFloat([110, 530, 830][column]), y: CGFloat(570 - row * 120))
            }
        }
        draw("Native document analysis.", x: 80, y: 200, size: 32)
        draw("1. Keep the original image.", x: 80, y: 140, size: 32)
        draw("2. Read every table cell.", x: 80, y: 90, size: 32)
        var image = try #require(context.makeImage())
        if orientation == 6 {
            let rotated = try #require(CGContext(data: nil, width: 900, height: 1280, bitsPerComponent: 8,
                bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: bitmap.rawValue))
            rotated.translateBy(x: 900, y: 0)
            rotated.rotate(by: .pi / 2)
            rotated.draw(image, in: CGRect(x: 0, y: 0, width: 1280, height: 900))
            image = try #require(rotated.makeImage())
        }
        let bytes = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(bytes, "public.png" as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        #expect(CGImageDestinationFinalize(destination))
        return bytes as Data
    }
    #endif

    private func expectFailure(_ reason: String, operation: () throws -> Void) {
        do { try operation(); Issue.record("Expected original admission failure: \(reason)") }
        catch let error as HanlinAppleDeviceServiceError { #expect(error == .invalidRequest(reason)) }
        catch { Issue.record("Unexpected error for \(reason): \(String(describing: error))") }
    }

    private func expectAsyncFailure(_ reason: String, operation: () async throws -> Void) async {
        do { try await operation(); Issue.record("Expected original admission failure: \(reason)") }
        catch let error as HanlinAppleDeviceServiceError { #expect(error == .invalidRequest(reason)) }
        catch { Issue.record("Unexpected error for \(reason): \(String(describing: error))") }
    }
}
