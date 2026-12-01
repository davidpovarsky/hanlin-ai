import Foundation
import Testing
@testable import HanlinScriptDeviceServices
#if canImport(Vision)
import Vision
#endif
#if canImport(UIKit)
import UIKit
import CoreImage
#endif

@Suite("Apple Vision contracts and native execution")
struct HanlinAppleVisionTests {
    @Test(arguments: [
        #"{"operation":"recognize_text"}"#,
        #"{"operation":"recognize_text","imageBase64":null}"#,
        #"{"operation":"recognize_text","imageBase64":"AA==","topCandidates":11}"#,
        #"{"operation":"recognize_text","imageBase64":"AA==","recognitionLanguages":[]}"#,
        #"{"operation":"recognize_text","imageBase64":"AA==","usesLanguageCorrection":null}"#,
        #"{"operation":"faces","imageBase64":"AA==","recognitionLanguages":["en-US"]}"#,
        #"{"operation":"faces","imageBase64":"AA==","orientation":9}"#,
        #"{"operation":"faces","imageBase64":"AA==","region":{"x":0.9,"y":0,"width":0.2,"height":1}}"#,
        #"{"operation":"faces","imageBase64":"AA==","region":{"x":0,"y":0,"width":0,"height":1}}"#,
        #"{"operation":"faces","imageBase64":"AA==","region":{"x":0,"y":0,"width":1,"height":1,"origin":"bottom"}}"#,
        #"{"operation":"rectangles","imageBase64":"AA==","minimumAspectRatio":0.9,"maximumAspectRatio":0.5}"#,
        #"{"operation":"rectangles","imageBase64":"AA==","quadratureTolerance":46}"#,
        #"{"operation":"rectangles","imageBase64":"AA==","maximumObservations":-1}"#,
        #"{"operation":"foreground_mask","imageBase64":"AA==","instanceIDs":[0]}"#,
        #"{"operation":"foreground_mask","imageBase64":"AA==","instanceIDs":[1,1]}"#,
        #"{"operation":"compare_images","imageBase64":"AA=="}"#,
        #"{"operation":"supported_languages","imageBase64":"AA=="}"#,
        #"{"operation":"supported_symbologies","revision":0}"#
    ])
    func invalidPayloadsAreRejectedBeforeNativeWork(json: String) {
        #expect(throws: (any Error).self) { try HanlinVisionOperationRequest.decode(json) }
    }

    @Test
    func externalInputsAreExplicitAndLimitsRemainCallerChosen() throws {
        var request = HanlinVisionOperationRequest(operation: .rectangles)
        request.maximumObservations = 0
        request.limit = 1_000_000
        request.maximumImageDimension = 100_000
        try request.validate(externalImageProvided: true)
        request.imageBase64 = "AA=="
        #expect(throws: (any Error).self) { try request.validate(externalImageProvided: true) }
        request.imageBase64 = nil
        request.minimumConfidence = .nan
        #expect(throws: (any Error).self) { try request.validate(externalImageProvided: true) }
        let decoded = try HanlinVisionOperationRequest.decode(
            #"{"operation":"recognize_text","recognitionLanguages":["he-IL","en-US"],"usesLanguageCorrection":false}"#,
            externalImageProvided: true)
        #expect(decoded.usesLanguageCorrection == false)
    }

    @Test
    func schemasUseExactOperationKeysAndSharedResultTypes() throws {
        for operation in HanlinVisionOperation.allCases {
            let descriptor = try #require(HanlinAppleCapabilityCatalog.descriptor(for: "vision." + operation.rawValue))
            let schema = try #require(try JSONSerialization.jsonObject(with: Data(descriptor.requestSchemaJSON.utf8)) as? [String: Any])
            let properties = try #require(schema["properties"] as? [String: Any])
            #expect(Set(properties.keys) == operation.requestKeys)
            let required = try #require(schema["required"] as? [String])
            #expect(required.contains("imageBase64") == operation.requiresImage)
            #expect(descriptor.verification["device"] == "NOT_RUN")
        }
        let declarations = try HanlinAppleCapabilityCatalog.typeScriptDeclarations()
        #expect(declarations.contains("HanlinAppleVisionObservation"))
        #expect(declarations.contains("Record<string, HanlinAppleVisionPoint>"))
    }

    #if canImport(Vision)
    @Test
    func languageAliasesAndGeometryPreserveNativeMeaning() throws {
        #expect(try HanlinAppleVisionService.resolveLanguages(["he-IL", "he", "en-US"],
            supported: ["en-US", "he-IL"]) == ["he-IL", "en-US"])
        #expect(throws: (any Error).self) {
            try HanlinAppleVisionService.resolveLanguages(["xx-ZZ"], supported: ["en-US", "he-IL"])
        }
        let value = HanlinAppleVisionService.rect(CGRect(x: 0.1, y: 0.2, width: 0.3, height: 0.4))
        #expect(abs(value.y - 0.4) < 0.000001)
        #expect(value.x == 0.1)
        let point = HanlinAppleVisionService.point(CGPoint(x: 0.25, y: 0.75))
        #expect(point.x == 0.25 && point.y == 0.25)
    }

    @Test
    func nativeDiscoveryMatchesInstalledVision() async throws {
        let service = HanlinAppleVisionService()
        let languages = try await service.execute(.init(operation: .supportedLanguages))
        let nativeText = VNRecognizeTextRequest()
        nativeText.recognitionLevel = .accurate
        #expect(languages.supportedLanguages == (try nativeText.supportedRecognitionLanguages()))
        let codes = try await service.execute(.init(operation: .supportedSymbologies))
        #expect(codes.supportedSymbologies == (try VNDetectBarcodesRequest().supportedSymbologies().map(\.rawValue)))
        #expect(codes.supportedSymbologies?.contains(VNBarcodeSymbology.qr.rawValue) == true)
    }

    @Test
    func cancelledAndInvalidImagesDoNotPublishAnalysis() async throws {
        let service = HanlinAppleVisionService()
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await service.execute(.init(operation: .recognizeText), input: .data(Data([0])))
        }
        do {
            _ = try await task.value
            Issue.record("Cancelled Vision request must not analyze or publish")
        } catch is CancellationError {}
        do {
            _ = try await service.execute(.init(operation: .recognizeText), input: .data(Data("not an image".utf8)))
            Issue.record("Malformed images must be rejected")
        } catch is HanlinAppleDeviceServiceError {}
        do {
            _ = try await service.execute(.init(operation: .faces), input: .fileURL(URL(string: "https://example.invalid/image.png")!))
            Issue.record("The native file input must never fetch a network URL")
        } catch is HanlinAppleDeviceServiceError {}
    }
    #endif

    #if canImport(UIKit) && canImport(Vision)
    @Test @MainActor
    func realOCRAndQRCodeRunConcurrently() async throws {
        let textImage = try Self.textFixture()
        let qr = try Self.qrFixture()
        var textRequest = HanlinVisionOperationRequest(operation: .recognizeText)
        textRequest.recognitionLanguages = ["en-US"]
        textRequest.usesLanguageCorrection = false
        var barcodeRequest = HanlinVisionOperationRequest(operation: .barcodes)
        barcodeRequest.symbologies = [VNBarcodeSymbology.qr.rawValue]
        let service = HanlinAppleVisionService()
        async let textWork = service.execute(textRequest, input: .data(textImage))
        async let barcodeWork = service.execute(barcodeRequest, input: .data(qr))
        let (text, codes) = try await (textWork, barcodeWork)
        #expect(text.text?.contains("HANLIN 12345") == true)
        #expect(text.observations.contains { ($0.textCandidates?.first?.confidence ?? 0) > 0.5 })
        #expect(text.image?.pixelWidth == 1000)
        #expect(text.image?.pixelHeight == 220)
        if codes.observations.isEmpty { await HanlinAppleNativeDiagnostics.barcodes(data: qr) }
        #expect(codes.observations.contains { $0.text == "hanlin-native-vision-fixture-20261201" })
        #expect(codes.observations.allSatisfy { $0.symbology == VNBarcodeSymbology.qr.rawValue })
        let effectiveRevision = try #require(codes.requestRevision)
        #expect(VNDetectBarcodesRequest.supportedRevisions.contains(effectiveRevision))
        if effectiveRevision != VNDetectBarcodesRequest().revision {
            #expect(codes.warnings.contains { $0.contains("Native barcode revision fallback:") })
        }
        for observation in text.observations {
            let bounds = try #require(observation.bounds)
            #expect(bounds.width > 0 && bounds.height > 0)
            #expect(bounds.x >= 0 && bounds.y >= 0)
        }
    }


    @Test @MainActor
    func pinnedBarcodeRevisionsRetainNativeResultsAndNeverFallBack() async throws {
        let data = try Self.qrFixture()
        let service = HanlinAppleVisionService()
        for revision in VNDetectBarcodesRequest.supportedRevisions {
            var request = HanlinVisionOperationRequest(operation: .barcodes)
            request.revision = revision
            request.symbologies = [VNBarcodeSymbology.qr.rawValue]
            let native = VNDetectBarcodesRequest()
            native.revision = revision
            native.symbologies = [.qr]
            #if targetEnvironment(simulator)
            for (stage, devices) in try native.supportedComputeStageDevices {
                if let cpu = devices.first(where: { if case .cpu = $0 { return true }; return false }) {
                    native.setComputeDevice(cpu, for: stage)
                }
            }
            #endif
            try VNImageRequestHandler(data: data, orientation: .up, options: [:]).perform([native])
            let nativeObservations = try #require(native.results)
            let actual = try await service.execute(request, input: .data(data))
            #expect(actual.requestRevision == revision)
            #expect(actual.observations.compactMap(\.text) == nativeObservations.compactMap(\.payloadStringValue))
            #expect(!actual.warnings.contains { $0.contains("barcode revision fallback:") })
            // These installed native revisions decode the fixture in the real
            // iOS27 probe. Keep a real payload assertion in addition to parity.
            if revision == 1 || revision == 2 {
                #expect(actual.observations.contains { $0.text == "hanlin-native-vision-fixture-20261201" })
            }
        }
    }

    @Test @MainActor
    func barcodeRetryDoesNotWidenExplicitSymbologies() async throws {
        let data = try Self.qrFixture()
        var request = HanlinVisionOperationRequest(operation: .barcodes)
        request.symbologies = [VNBarcodeSymbology.ean13.rawValue]
        let result = try await HanlinAppleVisionService().execute(request, input: .data(data))
        #expect(result.observations.isEmpty)
        #expect(result.requestRevision == VNDetectBarcodesRequest().revision)
    }

    @Test @MainActor
    func authorizedFileAndDataUseSameNativeBarcodePipeline() async throws {
        let data = try Self.qrFixture()
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathExtension("png")
        try data.write(to: url, options: .atomic)
        defer { try? FileManager.default.removeItem(at: url) }
        let service = HanlinAppleVisionService()
        let fromData = try await service.execute(.init(operation: .barcodes), input: .data(data))
        let fromFile = try await service.execute(.init(operation: .barcodes), input: .fileURL(url))
        #expect(!fromData.observations.isEmpty)
        #expect(fromData.observations.compactMap(\.text) == fromFile.observations.compactMap(\.text))
        #expect(fromData.image == fromFile.image)
    }

    @MainActor
    private static func textFixture() throws -> Data {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1; format.opaque = true
        let image = UIGraphicsImageRenderer(size: CGSize(width: 1000, height: 220), format: format).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 1000, height: 220))
            ("HANLIN 12345" as NSString).draw(at: CGPoint(x: 60, y: 65), withAttributes: [
                .font: UIFont.systemFont(ofSize: 96, weight: .bold), .foregroundColor: UIColor.black
            ])
        }
        return try #require(image.pngData())
    }

    @MainActor
    private static func qrFixture() throws -> Data {
        let filter = try #require(CIFilter(name: "CIQRCodeGenerator"))
        filter.setValue(Data("hanlin-native-vision-fixture-20261201".utf8), forKey: "inputMessage")
        filter.setValue("M", forKey: "inputCorrectionLevel")
        let qr = try #require(filter.outputImage).transformed(by: CGAffineTransform(scaleX: 10, y: 10))
        let canvas = qr.extent.insetBy(dx: -40, dy: -40)
        let background = CIImage(color: CIColor.white).cropped(to: canvas)
        let output = qr.composited(over: background)
        let image = try #require(CIContext().createCGImage(output, from: canvas))
        return try #require(UIImage(cgImage: image).pngData())
    }
    #endif
}
