import Foundation
import Testing
@testable import HanlinScriptDeviceServices
#if canImport(PDFKit) && canImport(CoreGraphics) && canImport(CoreText) && canImport(ImageIO)
import PDFKit
import CoreGraphics
import CoreText
import ImageIO
#endif

@Suite("Original PDF input admission")
struct HanlinApplePDFInputAdmissionTests {
    @Test(arguments: ["readZero", "totalZero", "countZero", "overheadZero", "negative",
                      "expansionOverflow", "paddingOverflow", "additionOverflow"])
    func invalidTrustedPoliciesFailBeforeJSONParsing(_ example: String) {
        let budget: HanlinApplePDFInputBudget
        switch example {
        case "readZero": budget = .init(maximumInputByteCount: 0)
        case "totalZero": budget = .init(maximumTotalInputByteCount: 0)
        case "countZero": budget = .init(maximumInputCount: 0)
        case "overheadZero": budget = .init(maximumRequestOverheadByteCount: 0)
        case "negative": budget = .init(maximumInputByteCount: -1)
        case "expansionOverflow": budget = .init(maximumTotalInputByteCount: Int.max)
        case "paddingOverflow": budget = .init(maximumInputCount: Int.max)
        default: budget = .init(maximumRequestOverheadByteCount: Int.max)
        }
        let reason = example.hasSuffix("Overflow")
            ? "pdf_input_budget_arithmetic_overflow" : "pdf_positive_input_budget_required"
        expectFailure(reason) { _ = try HanlinPDFOperationRequest.decode("not-json", inputBudget: budget) }
    }

    @Test(arguments: [false, true])
    func exactWireBoundaryAndUTF8AreCheckedBeforeDataOrJSON(_ unicode: Bool) throws {
        let budget = HanlinApplePDFInputBudget(maximumInputByteCount: 4,
            maximumTotalInputByteCount: 8, maximumInputCount: 2, maximumRequestOverheadByteCount: 16)
        let maximum = try budget.maximumRequestByteCount()
        #expect(maximum == 32)
        try budget.validateWireByteCount(maximum)
        let oversized = unicode ? String(repeating: "\u{05D0}", count: maximum / 2 + 1)
            : String(repeating: "x", count: maximum + 1)
        if unicode { #expect(oversized.count < maximum && oversized.utf8.count > maximum) }
        expectFailure("pdf_request_byte_limit_exceeded") {
            _ = try HanlinPDFOperationRequest.decode(oversized, inputBudget: budget)
        }
        do {
            _ = try HanlinPDFOperationRequest.decode(String(repeating: " ", count: maximum), inputBudget: budget)
            Issue.record("Malformed JSON at the admitted boundary must still fail native decoding")
        } catch let error as HanlinAppleDeviceServiceError {
            #expect(error != .invalidRequest("pdf_request_byte_limit_exceeded"))
        } catch {
            // The original Foundation decoder, not the byte guard, rejected it.
        }
    }

    @Test(arguments: [false, true])
    func inputCountIsBoundedForInlineAndExternalRequests(_ inline: Bool) throws {
        let budget = HanlinApplePDFInputBudget(maximumInputCount: 2)
        let request = HanlinPDFOperationRequest(operation: .merge,
            inputsBase64: inline ? ["AA==", "AA==", "AA=="] : nil)
        expectFailure("pdf_input_count_limit_exceeded") {
            try request.validate(externalInputCount: inline ? 0 : 3, inputBudget: budget)
        }
        #expect(HanlinApplePDFInputBudget.standard.maximumInputCount == 64)
        #expect(HanlinApplePDFInputBudget.standard.maximumInputByteCount == 134_217_728)
        #expect(HanlinApplePDFInputBudget.standard.maximumTotalInputByteCount == 268_435_456)
    }

    @Test(arguments: [1, 2, 3, 4])
    func actualBase64SizesRespectNativePadding(_ count: Int) throws {
        let budget = HanlinApplePDFInputBudget(maximumInputByteCount: count,
            maximumTotalInputByteCount: count * 2, maximumInputCount: 2)
        var admission = try HanlinApplePDFInputAdmission(budget: budget)
        let data = Data(repeating: 41, count: count)
        let actual = try admission.inlineData(data.base64EncodedString())
        #expect(actual == data)
        #expect(admission.consumedByteCount == 0)
        try admission.recordByteCount(actual.count)
        #expect(admission.consumedByteCount == count)
        expectFailure("pdf_input_byte_limit_exceeded") {
            _ = try admission.inlineData(Data(repeating: 41, count: count + 1).base64EncodedString())
        }
    }

    @Test(arguments: ["", "%%", "YQ==\n"])
    func originalInvalidBase64SemanticsArePreserved(_ encoded: String) async throws {
        #if canImport(PDFKit)
        await expectAsyncFailure(encoded.isEmpty ? "pdf_input_count" : "invalid_pdf_input_base64") {
            _ = try await HanlinApplePDFService().execute(.init(operation: .info, inputsBase64: [encoded]),
                inputBudget: .init(maximumInputByteCount: 16, maximumTotalInputByteCount: 16))
        }
        #else
        let admission = try HanlinApplePDFInputAdmission(budget: .standard)
        expectFailure("invalid_pdf_input_base64") { _ = try admission.inlineData(encoded) }
        #endif
    }

    @Test(arguments: ["inputBudget", "maximumInputByteCount", "maximumTotalInputByteCount",
                      "maximumInputCount", "maximumRequestByteCount"])
    func requestJSONCannotGrantTrustedPolicy(_ key: String) throws {
        let object: [String: Any] = ["operation": "info", "inputsBase64": ["AA=="], key: Int.max]
        let data = try JSONSerialization.data(withJSONObject: object)
        let json = try #require(String(data: data, encoding: .utf8))
        #expect(throws: (any Error).self) { try HanlinPDFOperationRequest.decode(json) }
    }

    #if canImport(PDFKit) && canImport(CoreGraphics) && canImport(CoreText) && canImport(ImageIO)
    @Test(arguments: ["data", "file", "inline"])
    func nativeInfoAcceptsExactBytesAndLeavesOriginalUnchanged(_ mode: String) async throws {
        let source = try nativePDF()
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("original.pdf")
        try source.write(to: url)
        let budget = HanlinApplePDFInputBudget(maximumInputByteCount: source.count,
            maximumTotalInputByteCount: source.count, maximumInputCount: 1)
        let request = HanlinPDFOperationRequest(operation: .info,
            inputsBase64: mode == "inline" ? [source.base64EncodedString()] : nil)
        let inputs: [HanlinAppleResourceInput] = mode == "inline" ? []
            : [mode == "file" ? .fileURL(url) : .data(source)]
        let result = try await HanlinApplePDFService().execute(request, inputs: inputs, inputBudget: budget)
        #expect(result.inputDocuments.count == 1 && result.inputDocuments.first?.pageCount == 1)
        #expect(result.pages.map(\.pageNumber) == [1])
        #expect(result.artifacts.isEmpty)
        let after = try Data(contentsOf: url)
        #expect(after == source)
    }

    @Test(arguments: [false, true])
    func oversizedExternalInputUsesTheOriginalBoundedSnapshot(_ file: Bool) async throws {
        let source = try nativePDF()
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("original.pdf")
        try source.write(to: url)
        let budget = HanlinApplePDFInputBudget(maximumInputByteCount: source.count - 1,
            maximumTotalInputByteCount: source.count * 2)
        await expectAsyncFailure("apple_resource_byte_limit_exceeded") {
            _ = try await HanlinApplePDFService().execute(.init(operation: .info),
                inputs: [file ? .fileURL(url) : .data(source)], inputBudget: budget)
        }
        let after = try Data(contentsOf: url)
        #expect(after == source)
    }

    @Test(arguments: ["data", "file", "inline"])
    func mergeChargesRepeatedInputsAndPassesRemainingBytesToTheOriginalReader(_ mode: String) async throws {
        let source = try nativePDF()
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("original.pdf")
        try source.write(to: url)
        let request = HanlinPDFOperationRequest(operation: .merge,
            inputsBase64: mode == "inline" ? [source.base64EncodedString(), source.base64EncodedString()] : nil)
        let value: HanlinAppleResourceInput = mode == "file" ? .fileURL(url) : .data(source)
        let inputs: [HanlinAppleResourceInput] = mode == "inline" ? [] : [value, value]
        let exact = HanlinApplePDFInputBudget(maximumInputByteCount: source.count,
            maximumTotalInputByteCount: source.count * 2, maximumInputCount: 2)
        let service = HanlinApplePDFService()
        let result = try await service.execute(request, inputs: inputs, inputBudget: exact)
        let document = try #require(PDFDocument(data: artifactData(result)))
        #expect(document.pageCount == 2)
        #expect(document.page(at: 0)?.string?.contains("ADMISSION") == true)
        #expect(document.page(at: 1)?.string?.contains("ADMISSION") == true)
        let insufficient = HanlinApplePDFInputBudget(maximumInputByteCount: source.count,
            maximumTotalInputByteCount: source.count * 2 - 1, maximumInputCount: 2)
        await expectAsyncFailure(mode == "inline" ? "pdf_total_input_byte_limit_exceeded" : "apple_resource_byte_limit_exceeded") {
            _ = try await service.execute(request, inputs: inputs, inputBudget: insufficient)
        }
        let after = try Data(contentsOf: url)
        #expect(after == source)
    }

    @Test
    func exhaustedAggregateRejectsBeforeOpeningTheNextFile() async throws {
        let source = try nativePDF()
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let missing = directory.appendingPathComponent("must-not-be-opened.pdf")
        let budget = HanlinApplePDFInputBudget(maximumInputByteCount: source.count,
            maximumTotalInputByteCount: source.count, maximumInputCount: 2)
        await expectAsyncFailure("pdf_total_input_byte_limit_exceeded") {
            _ = try await HanlinApplePDFService().execute(.init(operation: .merge),
                inputs: [.data(source), .fileURL(missing)], inputBudget: budget)
        }
        #expect(!FileManager.default.fileExists(atPath: missing.path))
    }

    @Test(arguments: [false, true])
    func imageToPDFUsesTheSameActualInputAdmission(_ inline: Bool) async throws {
        let image = try nativePNG()
        var request = HanlinPDFOperationRequest(operation: .createFromImages,
            inputsBase64: inline ? [image.base64EncodedString(), image.base64EncodedString()] : nil)
        request.imagePageSize = .init(width: 16, height: 12)
        let inputs: [HanlinAppleResourceInput] = inline ? [] : [.data(image), .data(image)]
        let budget = HanlinApplePDFInputBudget(maximumInputByteCount: image.count,
            maximumTotalInputByteCount: image.count * 2, maximumInputCount: 2)
        let result = try await HanlinApplePDFService().execute(request, inputs: inputs, inputBudget: budget)
        let document = try #require(PDFDocument(data: artifactData(result)))
        #expect(document.pageCount == 2)
        #expect(document.page(at: 0)?.bounds(for: .mediaBox).size == CGSize(width: 16, height: 12))
        #expect(result.artifacts.first?.pageCount == 2)
    }

    @Test(arguments: [false, true])
    func cancellationPrecedesTheNextNativeDecodeOrSnapshot(_ beforeFirst: Bool) async throws {
        let source = try nativePDF()
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let missing = directory.appendingPathComponent("must-not-be-opened.pdf")
        let task = Task {
            if beforeFirst { withUnsafeCurrentTask { $0?.cancel() } }
            return try await HanlinApplePDFService().execute(.init(operation: .merge),
                inputs: [.data(source), .fileURL(missing)], progress: { progress in
                    if progress.stage == "readingInputs" && progress.completed == 1 {
                        withUnsafeCurrentTask { $0?.cancel() }
                    }
                }, inputBudget: .init(maximumInputByteCount: source.count,
                    maximumTotalInputByteCount: source.count * 2, maximumInputCount: 2))
        }
        do {
            _ = try await task.value
            Issue.record("Cancelled PDF work must not open the next input or return a native document")
        } catch is CancellationError {}
    }

    @Test
    func originalPublicFunctionSignaturesStillForwardToTheStandardPolicy() async throws {
        let source = try nativePDF()
        let decode: (String, Int) throws -> HanlinPDFOperationRequest = HanlinPDFOperationRequest.decode
        let request = try decode(#"{"operation":"info"}"#, 1)
        let validate: (Int) throws -> Void = request.validate
        try validate(1)
        let service = HanlinApplePDFService()
        let execute: (HanlinPDFOperationRequest, [HanlinAppleResourceInput],
            (@Sendable (HanlinApplePDFProgress) -> Void)?) async throws -> HanlinPDFOperationResult = service.execute
        let result = try await execute(request, [.data(source)], nil)
        #expect(result.inputDocuments.first?.pageCount == 1)
    }

    private func nativePDF() throws -> Data {
        let data = NSMutableData()
        let consumer = try #require(CGDataConsumer(data: data as CFMutableData))
        var box = CGRect(x: 0, y: 0, width: 160, height: 120)
        let context = try #require(CGContext(consumer: consumer, mediaBox: &box, nil))
        context.beginPDFPage(nil)
        context.textPosition = CGPoint(x: 12, y: 80)
        let font = CTFontCreateWithName("Helvetica" as CFString, 12, nil)
        let text = NSAttributedString(string: "ADMISSION PDF", attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): font
        ])
        CTLineDraw(CTLineCreateWithAttributedString(text as CFAttributedString), context)
        context.endPDFPage()
        context.closePDF()
        return data as Data
    }

    private func nativePNG() throws -> Data {
        let context = try #require(CGContext(data: nil, width: 16, height: 12, bitsPerComponent: 8,
            bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(CGColor(red: 0.1, green: 0.4, blue: 0.7, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 16, height: 12))
        let image = try #require(context.makeImage())
        let bytes = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(bytes as CFMutableData, "public.png" as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        #expect(CGImageDestinationFinalize(destination))
        return bytes as Data
    }

    private func artifactData(_ result: HanlinPDFOperationResult) throws -> Data {
        let artifact = try #require(result.artifacts.first)
        return try #require(Data(base64Encoded: artifact.dataBase64))
    }

    private func temporaryDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("hanlin-pdf-admission-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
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
