#if canImport(CoreImage) && canImport(ImageIO) && canImport(CoreText) && canImport(Darwin)
import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import Testing
@testable import HanlinScriptDeviceServices

@Suite("Original Image input admission", .serialized)
struct HanlinAppleImageInputAdmissionTests {
    @Test(arguments: ["readZero", "totalZero", "overheadZero", "negative", "expansionOverflow", "additionOverflow"])
    func invalidTrustedPoliciesFailAtTheOriginalDecoder(_ example: String) {
        let budget: HanlinAppleImageInputBudget
        switch example {
        case "readZero": budget = .init(maximumInputByteCount: 0)
        case "totalZero": budget = .init(maximumTotalInputByteCount: 0)
        case "overheadZero": budget = .init(maximumRequestOverheadByteCount: 0)
        case "negative": budget = .init(maximumInputByteCount: -1)
        case "expansionOverflow": budget = .init(maximumTotalInputByteCount: Int.max)
        default: budget = .init(maximumRequestOverheadByteCount: Int.max)
        }
        let reason = example.hasSuffix("Overflow")
            ? "image_input_budget_arithmetic_overflow" : "image_positive_input_budget_required"
        expectFailure(reason) {
            _ = try HanlinImageOperationRequest.decode(#"{"operation":"capabilities"}"#, inputBudget: budget)
        }
    }

    @Test(arguments: [false, true])
    func wireAdmissionPrecedesParsingAndCountsUTF8(_ unicode: Bool) throws {
        let budget = HanlinAppleImageInputBudget(maximumInputByteCount: 1,
            maximumTotalInputByteCount: 3, maximumRequestOverheadByteCount: 32)
        let maximum = try budget.maximumRequestByteCount()
        let valid = #"{"operation":"capabilities"}"#
        let exact = valid + String(repeating: " ", count: maximum - valid.utf8.count)
        let admitted = try HanlinImageOperationRequest.decode(exact, inputBudget: budget)
        #expect(admitted.operation == .capabilities)
        let invalid = unicode ? String(repeating: "א", count: maximum / 2 + 1) : exact + " "
        #expect(invalid.utf8.count > maximum)
        expectFailure("image_request_byte_limit_exceeded") {
            _ = try HanlinImageOperationRequest.decode(invalid, inputBudget: budget)
        }
    }

    @Test(arguments: [1, 2, 3, 4])
    func actualBase64ByteCountsRespectPaddingAtTheBoundary(_ count: Int) throws {
        let data = Data(repeating: 0xFF, count: count)
        let exactBudget = HanlinAppleImageInputBudget(maximumInputByteCount: count,
            maximumTotalInputByteCount: count)
        let request = HanlinImageOperationRequest(operation: .metadata, imageBase64: data.base64EncodedString())
        let admitted = try HanlinImageOperationRequest.decode(json(request), inputBudget: exactBudget)
        #expect(admitted.imageBase64 == request.imageBase64)
        var oversized = request
        oversized.imageBase64 = Data(repeating: 0xFF, count: count + 1).base64EncodedString()
        expectFailure("image_input_byte_limit_exceeded") {
            try oversized.validate(inputBudget: exactBudget)
        }
        // Existing Foundation validity is retained; no canonical re-encoding rule is added.
        let noncanonical = HanlinImageOperationRequest(operation: .metadata, imageBase64: "YR==")
        #expect(Data(base64Encoded: "YR==") == Data([0x61]))
        try noncanonical.validate(inputBudget: exactBudget)
    }

    @Test(arguments: ["", "%%", "YQ==\n"])
    func originalInvalidBase64RemainsInvalid(_ encoded: String) {
        let request = HanlinImageOperationRequest(operation: .metadata, imageBase64: encoded)
        expectFailure("image_invalid_image_base64") { try request.validate() }
    }

    @Test(arguments: ["inputBudget", "maximumInputByteCount", "maximumTotalInputByteCount", "maximumRequestByteCount"])
    func modelJSONCannotChangeTrustedInputPolicy(_ key: String) {
        let raw = "{\"operation\":\"capabilities\",\"" + key + "\":999999999}"
        expectFailure("image_unknown_null_or_inapplicable_field") {
            _ = try HanlinImageOperationRequest.decode(raw)
        }
    }

    @Test func oversizedInlineOverlayFailsBeforeAnExternalFileIsOpened() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let missing = directory.appendingPathComponent("not-created.png")
        var request = HanlinImageOperationRequest(operation: .render)
        var edit = HanlinAppleImageEdit(kind: .composite)
        edit.rect = .init(x: 0, y: 0, width: 1, height: 1)
        edit.overlayImageBase64 = String(repeating: "A", count: 128)
        request.edits = [edit]
        let budget = HanlinAppleImageInputBudget(maximumInputByteCount: 3, maximumTotalInputByteCount: 4)
        await expectAsyncFailure("image_input_byte_limit_exceeded") {
            _ = try await HanlinAppleImageService().execute(request, input: .fileURL(missing), inputBudget: budget)
        }
        #expect(!FileManager.default.fileExists(atPath: missing.path))
    }

    @Test(arguments: [false, true])
    func nativeMetadataAcceptsExactlyAdmittedBytesAndPreservesTheSource(_ file: Bool) async throws {
        let data = try nativePNG()
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appendingPathComponent("source.png")
        try data.write(to: source)
        let input: HanlinAppleResourceInput = file ? .fileURL(source) : .data(data)
        let budget = HanlinAppleImageInputBudget(maximumInputByteCount: data.count,
            maximumTotalInputByteCount: data.count)
        let result = try await HanlinAppleImageService().execute(.init(operation: .metadata),
            input: input, inputBudget: budget)
        #expect(result.operation == .metadata)
        #expect(result.input?.pixelWidth == 16 && result.input?.pixelHeight == 12)
        #expect(result.output == nil)
        let after = try Data(contentsOf: source)
        #expect(after == data)
    }

    @Test(arguments: [false, true])
    func oversizedPrimaryUsesTheOriginalBoundedResourcePath(_ file: Bool) async throws {
        let data = try nativePNG()
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appendingPathComponent("source.png")
        try data.write(to: source)
        let input: HanlinAppleResourceInput = file ? .fileURL(source) : .data(data)
        let budget = HanlinAppleImageInputBudget(maximumInputByteCount: data.count - 1,
            maximumTotalInputByteCount: data.count * 2)
        await expectAsyncFailure("apple_resource_byte_limit_exceeded") {
            _ = try await HanlinAppleImageService().execute(.init(operation: .metadata),
                input: input, inputBudget: budget)
        }
        let after = try Data(contentsOf: source)
        #expect(after == data)
    }

    @Test(arguments: ["data", "file", "inline"])
    func repeatedCompositesChargeEachActualRead(_ mode: String) async throws {
        let data = try nativePNG()
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appendingPathComponent("source.png")
        let rejectedOutput = directory.appendingPathComponent("must-not-publish.png")
        try data.write(to: source)
        var request = HanlinImageOperationRequest(operation: .render)
        var edit = HanlinAppleImageEdit(kind: .composite)
        edit.rect = .init(x: 0, y: 0, width: 16, height: 12)
        edit.opacity = 0.5
        if mode == "inline" { edit.overlayImageBase64 = data.base64EncodedString() }
        else { edit.overlayInputIndex = 0 }
        request.edits = [edit, edit]
        let overlays: [HanlinAppleResourceInput] = mode == "inline" ? []
            : [mode == "file" ? .fileURL(source) : .data(data)]
        let exact = HanlinAppleImageInputBudget(maximumInputByteCount: data.count,
            maximumTotalInputByteCount: data.count * 3)
        let result = try await HanlinAppleImageService().execute(request, input: .data(data),
            overlayInputs: overlays, inputBudget: exact)
        let artifact = try #require(result.output)
        #expect(artifact.pixelWidth == 16 && artifact.pixelHeight == 12)
        let encoded = try #require(artifact.dataBase64)
        let bytes = try #require(Data(base64Encoded: encoded))
        let native = try #require(CGImageSourceCreateWithData(bytes as CFData, nil))
        #expect(CGImageSourceGetCount(native) == 1)
        #expect(artifact.byteCount == bytes.count)
        let short = HanlinAppleImageInputBudget(maximumInputByteCount: data.count,
            maximumTotalInputByteCount: data.count * 3 - 1)
        let expected = mode == "inline" ? "image_total_input_byte_limit_exceeded" : "apple_resource_byte_limit_exceeded"
        await expectAsyncFailure(expected) {
            _ = try await HanlinAppleImageService().execute(request, input: .data(data),
                overlayInputs: overlays, outputURL: rejectedOutput, inputBudget: short)
        }
        #expect(!FileManager.default.fileExists(atPath: rejectedOutput.path))
        let after = try Data(contentsOf: source)
        #expect(after == data)
    }

    @Test func exhaustedAggregateRejectsBeforeOpeningTheNextFile() async throws {
        let data = try nativePNG()
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let missing = directory.appendingPathComponent("never-opened.png")
        let output = directory.appendingPathComponent("never-published.png")
        var request = HanlinImageOperationRequest(operation: .render)
        var first = HanlinAppleImageEdit(kind: .composite)
        first.rect = .init(x: 0, y: 0, width: 16, height: 12)
        first.overlayInputIndex = 0
        var second = first
        second.overlayInputIndex = 1
        request.edits = [first, second]
        let budget = HanlinAppleImageInputBudget(maximumInputByteCount: data.count,
            maximumTotalInputByteCount: data.count * 2)
        await expectAsyncFailure("image_total_input_byte_limit_exceeded") {
            _ = try await HanlinAppleImageService().execute(request, input: .data(data),
                overlayInputs: [.data(data), .fileURL(missing)], outputURL: output, inputBudget: budget)
        }
        #expect(!FileManager.default.fileExists(atPath: missing.path))
        #expect(!FileManager.default.fileExists(atPath: output.path))
    }

    @Test func originalEntryPointSignaturesStillUseTheStandardPolicy() async throws {
        let service = HanlinAppleImageService()
        let decode: (String, Bool, Int) throws -> HanlinImageOperationRequest = HanlinImageOperationRequest.decode
        let execute: (HanlinImageOperationRequest, HanlinAppleResourceInput?, [HanlinAppleResourceInput], URL?)
            async throws -> HanlinImageOperationResult = service.execute
        let request = try decode(#"{"operation":"metadata"}"#, true, 0)
        let validate: (Bool, Int) throws -> Void = request.validate
        try validate(true, 0)
        let result = try await execute(request, .data(nativePNG()), [], nil)
        #expect(result.input?.pixelWidth == 16 && result.input?.pixelHeight == 12)
        #expect(HanlinAppleImageInputBudget.standard.maximumInputByteCount == 67_108_864)
        #expect(HanlinAppleImageInputBudget.standard.maximumTotalInputByteCount == 134_217_728)
        // A resource-count check must not construct Set(0..<Int.max).
        expectFailure("image_unused_or_missing_authorized_overlay") {
            try request.validate(externalImageProvided: true, externalOverlayCount: Int.max)
        }
    }

    @Test func cancellationStillPrecedesAResourceRead() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let missing = directory.appendingPathComponent("never-opened.png")
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await HanlinAppleImageService().execute(.init(operation: .metadata),
                input: .fileURL(missing), inputBudget: .init(maximumInputByteCount: 1, maximumTotalInputByteCount: 1))
        }
        do { _ = try await task.value; Issue.record("The cancelled call must not open its resource.") }
        catch is CancellationError { }
        catch { Issue.record("Expected original cancellation, got \(error)") }
        #expect(!FileManager.default.fileExists(atPath: missing.path))
    }

    private func json(_ request: HanlinImageOperationRequest) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.withoutEscapingSlashes]
        return String(decoding: try encoder.encode(request), as: UTF8.self)
    }

    private func expectFailure(_ reason: String, operation: () throws -> Void) {
        do { try operation(); Issue.record("Expected original admission error \(reason)") }
        catch HanlinAppleDeviceServiceError.invalidRequest(let actual) { #expect(actual == reason) }
        catch { Issue.record("Unexpected error for \(reason): \(error)") }
    }

    private func expectAsyncFailure(_ reason: String, operation: () async throws -> Void) async {
        do { try await operation(); Issue.record("Expected original admission error \(reason)") }
        catch HanlinAppleDeviceServiceError.invalidRequest(let actual) { #expect(actual == reason) }
        catch { Issue.record("Unexpected error for \(reason): \(error)") }
    }

    private func temporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("hanlin-image-admission-test-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func nativePNG() throws -> Data {
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
        let context = try #require(CGContext(data: nil, width: 16, height: 12, bitsPerComponent: 8,
            bytesPerRow: 16 * 4, space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        for y in 0..<12 {
            for x in 0..<16 {
                context.setFillColor(CGColor(red: Double(x) / 15, green: Double(y) / 11,
                    blue: (x + y) % 2 == 0 ? 0.2 : 0.8, alpha: 1))
                context.fill(CGRect(x: x, y: y, width: 1, height: 1))
            }
        }
        let image = try #require(context.makeImage())
        let data = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(data,
            UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        #expect(CGImageDestinationFinalize(destination))
        return data as Data
    }
}
#endif
