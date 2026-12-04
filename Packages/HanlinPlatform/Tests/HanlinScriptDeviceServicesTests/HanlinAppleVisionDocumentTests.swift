import Foundation
import Testing
@testable import HanlinScriptDeviceServices
#if canImport(Vision) && canImport(CoreText) && canImport(ImageIO) && !os(watchOS)
import Vision
import CoreGraphics
import CoreText
import ImageIO
#endif

@Suite("Native Vision document layout and SDK contracts", .serialized)
struct HanlinAppleVisionDocumentTests {
    @Test(arguments: [
        #"{"operation":"recognize_document"}"#,
        #"{"operation":"recognize_document","imageBase64":"AA==","recognitionLevel":"accurate"}"#,
        #"{"operation":"recognize_document","imageBase64":"AA==","recognitionLanguages":[]}"#,
        #"{"operation":"recognize_document","imageBase64":"AA==","topCandidates":0}"#,
        #"{"operation":"recognize_document","imageBase64":"AA==","topCandidates":null}"#,
        #"{"operation":"recognize_document","imageBase64":"AA==","symbologies":[]}"#,
        #"{"operation":"recognize_document","imageBase64":"AA==","comparisonImageBase64":"AA=="}"#,
        #"{"operation":"recognize_document","imageBase64":"AA==","region":{"x":0.5,"y":0,"width":0.6,"height":1}}"#,
        #"{"operation":"document_capabilities","imageBase64":"AA=="}"#,
        #"{"operation":"document_capabilities","recognitionLanguages":["en-US"]}"#
    ])
    func invalidDocumentOptionsFailBeforeNativeWork(json: String) {
        #expect(throws: (any Error).self) { try HanlinVisionOperationRequest.decode(json) }
    }

    @Test
    func additiveContractsPreserveOldResultsAndGenerateRecursiveTypes() throws {
        let previous = #"{"operation":"recognize_text","text":"original","observations":[],"outputImages":[],"warnings":[]}"#
        let decoded = try JSONDecoder().decode(HanlinVisionOperationResult.self, from: Data(previous.utf8))
        #expect(decoded.text == "original" && decoded.documents == nil)
        for operation in [HanlinVisionOperation.recognizeDocument, .documentCapabilities] {
            let descriptor = try #require(HanlinAppleCapabilityCatalog.descriptor(for: "vision." + operation.rawValue))
            let schema = try #require(try JSONSerialization.jsonObject(with: Data(descriptor.requestSchemaJSON.utf8)) as? [String: Any])
            let properties = try #require(schema["properties"] as? [String: Any])
            #expect(Set(properties.keys) == operation.requestKeys)
            #expect(properties["recognitionLevel"] == nil)
            let required = try #require(schema["required"] as? [String])
            #expect(required.contains("imageBase64") == operation.requiresImage)
            let response = try #require(try JSONSerialization.jsonObject(with: Data(descriptor.responseSchemaJSON.utf8)) as? [String: Any])
            let definitions = try #require(response["$defs"] as? [String: Any])
            #expect(definitions["HanlinAppleVisionDocumentContainer"] != nil)
            #expect(definitions["HanlinAppleVisionDocumentCell"] != nil)
            #expect(!(response["required"] as? [String] ?? []).contains("documents"))
        }
        let declarations = try HanlinAppleCapabilityCatalog.typeScriptDeclarations()
        for name in ["HanlinAppleVisionDocument", "HanlinAppleVisionDocumentContainer",
                     "HanlinAppleVisionDocumentTable", "HanlinAppleVisionDocumentCell",
                     "HanlinAppleVisionDocumentList", "HanlinAppleVisionDocumentRegion"] {
            #expect(declarations.contains("export type " + name + " ="))
        }
        #expect(!declarations.contains(": any"))
        var request = HanlinVisionOperationRequest(operation: .recognizeDocument)
        request.limit = 1_000_000
        try request.validate(externalImageProvided: true)
        request.imageBase64 = "AA=="
        #expect(throws: (any Error).self) { try request.validate(externalImageProvided: true) }
        request.imageBase64 = nil
        #expect(throws: (any Error).self) {
            try request.validate(externalImageProvided: true, externalComparisonProvided: true)
        }
    }

    #if canImport(Vision) && canImport(CoreText) && canImport(ImageIO) && !os(watchOS)
    @Test
    func capabilitiesAreTheInstalledNativeDocumentRequest() async throws {
        let actual = try await HanlinAppleVisionService().execute(.init(operation: .documentCapabilities))
        let native = RecognizeDocumentsRequest(.revision1)
        #expect(actual.requestRevision == 1)
        #expect(actual.supportedLanguages == native.supportedRecognitionLanguages.map(\.maximalIdentifier))
        let symbologies = try #require(actual.supportedSymbologies)
        #expect(Set(symbologies).count == native.supportedBarcodeSymbologies.count)
        #expect(symbologies.contains("qr") == native.supportedBarcodeSymbologies.contains(.qr))
        #expect(actual.image == nil && actual.documents == nil && actual.observations.isEmpty)
    }

    @Test
    func invalidNativeSelectionsCannotFallBackOrReadAnImage() async throws {
        let service = HanlinAppleVisionService()
        for request in [
            #"{"operation":"document_capabilities","revision":2}"#,
            #"{"operation":"recognize_document","imageBase64":"AA==","recognitionLanguages":["xx-ZZ"]}"#,
            #"{"operation":"recognize_document","imageBase64":"AA==","symbologies":["VNBarcodeSymbologyQR"]}"#
        ] {
            do {
                _ = try await service.execute(HanlinVisionOperationRequest.decode(request))
                Issue.record("An unsupported explicit native choice must fail.")
            } catch let error as HanlinAppleDeviceServiceError {
                let message = String(describing: error)
                #expect(message.contains("unsupported_vision_") || message.contains("unsupported_recognition_language"))
                #expect(!message.contains("invalid_or_unsupported_vision_image"))
            }
        }
    }

    @Test
    func cancellationAndInvalidSourcesPublishNoDocument() async throws {
        let service = HanlinAppleVisionService()
        let cancelled = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await service.execute(.init(operation: .recognizeDocument), input: .data(Data([0])))
        }
        do {
            _ = try await cancelled.value
            Issue.record("A pre-cancelled native request must not publish a document.")
        } catch is CancellationError {}
        await #expect(throws: (any Error).self) {
            _ = try await service.execute(.init(operation: .recognizeDocument), input: .data(Data("invalid image".utf8)))
        }
        await #expect(throws: (any Error).self) {
            _ = try await service.execute(.init(operation: .recognizeDocument),
                input: .fileURL(URL(string: "https://example.invalid/document.png")!))
        }
    }

    @Test
    func nativeTableAndReadingOrderSurviveTheTypedSDKRoundTrip() async throws {
        let data = try Self.documentFixture()
        let result = try await HanlinAppleVisionService().execute(Self.documentRequest(), input: .data(data))
        let table = try Self.inventoryTable(result)
        try Self.assertInventory(table)
        let document = try #require(result.documents?.first)
        #expect(document.content.text.text.contains("Inventory Report"))
        #expect(document.content.text.text.contains("Native document analysis."))
        #expect(!document.content.paragraphs.isEmpty)
        #expect(document.content.lists.flatMap(\.items).contains { $0.text.contains("Keep the original image.") })
        #expect(!document.content.text.lines.isEmpty)
        #expect(document.content.text.lines.allSatisfy { !$0.candidates.isEmpty })
        #expect(result.text == result.documents?.map { $0.content.text.text }.joined(separator: "\n"))
        #expect(result.observations.first?.kind == "document")
        #expect(result.totalObservations == result.documents?.count && result.truncated == false)
        #expect(result.image?.pixelWidth == 1280 && result.image?.pixelHeight == 900)
        let roundTrip = try JSONDecoder().decode(HanlinVisionOperationResult.self, from: JSONEncoder().encode(result))
        let recovered = try Self.inventoryTable(roundTrip)
        #expect(try Self.cellTexts(recovered) == Self.cellTexts(table))
        #expect(roundTrip.documents?.first?.id == document.id)
        #expect(roundTrip.documents?.first?.content.lists.first?.items.first?.markerText ==
            document.content.lists.first?.items.first?.markerText)
    }

    @Test
    func dataAndAuthorizedFileRequestsRunIndependentlyAndPreserveSource() async throws {
        let data = try Self.documentFixture()
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
        try data.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        let service = HanlinAppleVisionService()
        let request = Self.documentRequest()
        async let memoryWork = service.execute(request, input: .data(data))
        async let fileWork = service.execute(request, input: .fileURL(url))
        let (memory, file) = try await (memoryWork, fileWork)
        let memoryTable = try Self.inventoryTable(memory), fileTable = try Self.inventoryTable(file)
        try Self.assertInventory(memoryTable)
        try Self.assertInventory(fileTable)
        #expect(try Self.cellTexts(memoryTable) == Self.cellTexts(fileTable))
        #expect(try Data(contentsOf: url) == data)
        #expect(memory.documents?.first?.id != file.documents?.first?.id)
    }

    @Test(arguments: [1, 6])
    func nativeRegionCoordinatesRemainInTheOrientedFullImage(orientation: Int) async throws {
        let data = try Self.documentFixture(orientation: orientation)
        let service = HanlinAppleVisionService()
        var fullRequest = Self.documentRequest()
        fullRequest.orientation = orientation
        let full = try await service.execute(fullRequest, input: .data(data))
        var croppedRequest = fullRequest
        // The complete table is inside this region; the title and list are outside.
        croppedRequest.region = .init(x: 0.02, y: 0.20, width: 0.96, height: 0.60)
        let cropped = try await service.execute(croppedRequest, input: .data(data))
        let originalCell = try Self.cell(Self.inventoryTable(full), row: 1, column: 0)
        let croppedCell = try Self.cell(Self.inventoryTable(cropped), row: 1, column: 0)
        #expect(originalCell.content.text.text.trimmingCharacters(in: .whitespacesAndNewlines) == "Apples")
        #expect(croppedCell.content.text.text.trimmingCharacters(in: .whitespacesAndNewlines) == "Apples")
        let a = originalCell.content.text.region.bounds, b = croppedCell.content.text.region.bounds
        // Retain actual inputs and native projections for the original ROI regression.
        // This diagnostic does not change recognition options, fixtures or assertions.
        let diagnosticEncoder = JSONEncoder()
        diagnosticEncoder.outputFormatting = [.sortedKeys]
        Attachment.record(Array(data), named: "vision-document-orientation-\(orientation).png")
        Attachment.record(String(decoding: try diagnosticEncoder.encode(["full": full, "region": cropped]), as: UTF8.self),
            named: "vision-document-results-orientation-\(orientation).json")
        Attachment.record(String(decoding: try diagnosticEncoder.encode(["full": fullRequest, "region": croppedRequest]), as: UTF8.self),
            named: "vision-document-requests-orientation-\(orientation).json")
        print("HANLIN_DOCUMENT_GEOMETRY orientation=\(orientation) " + String(decoding:
            try diagnosticEncoder.encode(["full": originalCell.content.text.region,
                                          "region": croppedCell.content.text.region]), as: UTF8.self))
        #expect(abs(a.x - b.x) < 0.025 && abs(a.y - b.y) < 0.025)
        #expect(abs(a.width - b.width) < 0.025 && abs(a.height - b.height) < 0.025)
        // Known native fixture location, expressed in the API's top-left coordinates.
        #expect((0.07...0.15).contains(a.x) && (0.43...0.53).contains(a.y))
        #expect(cropped.image?.pixelWidth == 1280 && cropped.image?.pixelHeight == 900)
        #expect(cropped.image?.orientation == orientation)
    }

    @Test
    func callerChosenDownsamplingRetainsNativeDocumentAnalysis() async throws {
        var request = Self.documentRequest()
        request.maximumImageDimension = 1024
        let result = try await HanlinAppleVisionService().execute(request, input: .data(Self.documentFixture()))
        #expect(result.image?.wasDownsampled == true)
        #expect(result.image?.pixelWidth == 1024 && result.image?.pixelHeight == 720)
        #expect(result.image?.originalPixelWidth == 1280 && result.image?.originalPixelHeight == 900)
        try Self.assertInventory(Self.inventoryTable(result))
    }

    private static func documentRequest() -> HanlinVisionOperationRequest {
        var request = HanlinVisionOperationRequest(operation: .recognizeDocument)
        request.recognitionLanguages = ["en-US"]
        request.usesLanguageCorrection = false
        return request
    }

    private static func inventoryTable(_ result: HanlinVisionOperationResult) throws -> HanlinAppleVisionDocumentTable {
        try #require(result.documents?.flatMap { $0.content.tables }.first {
            $0.rows.flatMap { $0 }.contains { $0.content.text.text.contains("Apples") }
        })
    }

    private static func cell(_ table: HanlinAppleVisionDocumentTable, row: Int, column: Int) throws -> HanlinAppleVisionDocumentCell {
        try #require(table.rows.flatMap { $0 }.first {
            ($0.rowStart...$0.rowEnd).contains(row) && ($0.columnStart...$0.columnEnd).contains(column)
        })
    }

    private static func cellTexts(_ table: HanlinAppleVisionDocumentTable) throws -> [[String]] {
        try (0..<3).map { row in
            try (0..<3).map { column in
                try cell(table, row: row, column: column).content.text.text.trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
    }

    private static func assertInventory(_ table: HanlinAppleVisionDocumentTable) throws {
        #expect(table.rowCount == 3 && table.columnCount == 3)
        #expect(try cellTexts(table) == [
            ["Product", "Count", "Color"], ["Apples", "12", "Red"], ["Pears", "7", "Green"]
        ])
        for row in 0..<3 {
            for column in 0..<3 {
                let value = try cell(table, row: row, column: column)
                #expect(value.rowStart == row && value.rowEnd == row)
                #expect(value.columnStart == column && value.columnEnd == column)
                #expect(!value.content.region.points.isEmpty)
                #expect(value.content.region.bounds.width > 0 && value.content.region.bounds.height > 0)
            }
        }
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
}
