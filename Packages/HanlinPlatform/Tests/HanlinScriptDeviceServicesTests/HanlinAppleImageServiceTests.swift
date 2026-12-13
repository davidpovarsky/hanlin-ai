import Foundation
import Testing
import HanlinPlatformContracts
@testable import HanlinScriptDeviceServices
#if canImport(CoreImage) && canImport(ImageIO) && canImport(CoreText) && canImport(Darwin)
import CoreImage
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
#endif

@Suite("Native ImageIO and Core Image operations", .serialized)
struct HanlinAppleImageServiceTests {
    @Test(arguments: [
        #"{"operation":"render"}"#,
        #"{"operation":"metadata","imageBase64":"AA==","orientation":1}"#,
        #"{"operation":"capabilities","edits":[]}"#,
        #"{"operation":"render","imageBase64":"AA==","edits":[{"kind":"crop"}]}"#,
        #"{"operation":"render","imageBase64":"AA==","edits":[{"kind":"resize","width":0,"height":2}]}"#,
        #"{"operation":"render","imageBase64":"AA==","edits":[{"kind":"rotate","degrees":null}]}"#,
        #"{"operation":"render","imageBase64":"AA==","edits":[{"kind":"flip","horizontal":false}]}"#,
        #"{"operation":"render","imageBase64":"AA==","edits":[{"kind":"blur","radius":-1}]}"#,
        #"{"operation":"render","imageBase64":"AA==","edits":[{"kind":"sepia","intensity":2}]}"#,
        #"{"operation":"render","imageBase64":"AA==","edits":[{"kind":"color_controls"}]}"#,
        #"{"operation":"render","imageBase64":"AA==","edits":[{"kind":"perspective","points":[]}]}"#,
        #"{"operation":"render","imageBase64":"AA==","edits":[{"kind":"crop","rect":{"x":0,"y":0,"width":2,"height":1,"extra":1}}]}"#,
        #"{"operation":"render","imageBase64":"AA==","encoding":{"backgroundColor":{"red":0,"green":0,"blue":0,"alpha":0.5}}}"#,
        #"{"operation":"render","imageBase64":"AA==","metadata":{"dpi":0}}"#,
        #"{"operation":"generate_qr","message":"hello","quietZoneModules":3}"#,
        #"{"operation":"generate_qr","message":"hello","moduleScale":0}"#,
        #"{"operation":"generate_qr","message":""}"#
    ])
    func invalidFieldsFailBeforeReadingResources(json: String) {
        #expect(throws: (any Error).self) { try HanlinImageOperationRequest.decode(json) }
    }

    @Test(arguments: HanlinImageOperation.allCases)
    func catalogPreservesClosedRequestsAndOriginalNativeValues(operation: HanlinImageOperation) throws {
        let descriptor = try #require(HanlinAppleCapabilityCatalog.imageDescriptors.first { $0.operationID == "image." + operation.rawValue })
        let request = try #require(JSONSerialization.jsonObject(with: Data(descriptor.requestSchemaJSON.utf8)) as? [String: Any])
        let properties = try #require(request["properties"] as? [String: Any])
        #expect(Set(properties.keys) == operation.requestKeys)
        #expect(request["additionalProperties"] as? Bool == false)
        #expect(descriptor.runtimeAvailability == "unknown")
        #expect(descriptor.verification["device"] == "NOT_RUN")
        #expect(descriptor.exposure["expo"] == "notExposed")
        let response = try #require(JSONSerialization.jsonObject(with: Data(descriptor.responseSchemaJSON.utf8)) as? [String: Any])
        if operation != .capabilities {
            let definitions = try #require(response["$defs"] as? [String: Any])
            #expect(definitions["HanlinValue"] != nil)
            let original: HanlinValue = .object(try .init(uniqueMembers: [
                (key: "exact", value: .integer(9_007_199_254_740_993)),
                (key: "binary", value: .data(Data([0, 255]))),
                (key: "float", value: .number(1.5))
            ]))
            let bytes = try JSONEncoder().encode(original)
            let object = try #require(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
            #expect(object["type"] as? String == "object")
            #expect(object["value"] is [[String: Any]])
            #expect(try JSONDecoder().decode(HanlinValue.self, from: bytes) == original)
        }
    }

    #if canImport(CoreImage) && canImport(ImageIO) && canImport(CoreText) && canImport(Darwin)
    @Test
    func capabilitiesMatchTheInstalledImageIOAndCoreImage() async throws {
        let result = try await HanlinAppleImageService().execute(.init(operation: .capabilities))
        let capabilities = try #require(result.capabilities)
        #expect(capabilities.readableTypeIdentifiers == (CGImageSourceCopyTypeIdentifiers() as? [String] ?? []).sorted())
        #expect(capabilities.writableTypeIdentifiers == (CGImageDestinationCopyTypeIdentifiers() as? [String] ?? []).sorted())
        #expect(Set(capabilities.edits) == Set(HanlinImageEditKind.allCases))
        #expect(capabilities.nativeFilters.allSatisfy { CIFilter(name: $0) != nil })
        #expect(result.input == nil && result.output == nil)
    }

    @Test
    func metadataPreservesTheOriginalNativeValueTypes() async throws {
        let image = try Self.fixture(width: 80, height: 40, orientation: 6)
        let result = try await HanlinAppleImageService().execute(.init(operation: .metadata), input: .data(image))
        let info = try #require(result.input)
        #expect(info.pixelWidth == 80 && info.pixelHeight == 40 && info.orientation == 6)
        #expect(info.typeIdentifier == UTType.png.identifier && info.imageCount == 1)
        #expect(result.output == nil)
        let exact: Int64 = 9_007_199_254_740_993
        #expect(try HanlinAppleImageService.nativeValue(NSNumber(value: exact)) == .integer(exact))
        #expect(try HanlinAppleImageService.nativeValue(NSNumber(value: true)) == .bool(true))
        #expect(try HanlinAppleImageService.nativeValue(Data([0, 255, 1])) == .data(Data([0, 255, 1])))
        let recovered = try JSONDecoder().decode(HanlinImageOperationResult.self, from: JSONEncoder().encode(result))
        #expect(recovered.input?.properties == info.properties)
    }

    @Test
    func cropAndQuarterTurnUseTheOrientedTopLeftPixelCoordinates() async throws {
        var crop = HanlinAppleImageEdit(kind: .crop)
        crop.rect = .init(x: 0, y: 0, width: 40, height: 40)
        var rotate = HanlinAppleImageEdit(kind: .rotate); rotate.degrees = 90
        let cropped = try await Self.render(edits: [crop, rotate])
        #expect(cropped.pixelWidth == 40 && cropped.pixelHeight == 40)
        let pixel = try Self.pixel(cropped, x: 20, y: 20)
        let original = try Self.fixtureArtifact()
        let inputPixel = try Self.pixel(original, x: 20, y: 20)
        #expect(pixel[0] > 245 && pixel[1] < 10 && pixel[2] < 10 && pixel[3] == 255,
                "Native crop/rotation sRGB pixel: \(pixel); original encoded fixture: \(inputPixel)")
        let rotated = try await Self.render(edits: [rotate])
        #expect(rotated.pixelWidth == 40 && rotated.pixelHeight == 80)
    }

    @Test
    func nativeRenderPreservesSourceColorsWithoutEdits() async throws {
        let original = try Self.fixtureArtifact()
        let rendered = try await Self.render(edits: [])
        for x in [20, 60] {
            let input = try Self.pixel(original, x: x, y: 20)
            let output = try Self.pixel(rendered, x: x, y: 20)
            #expect(zip(input, output).allSatisfy { abs(Int($0.0) - Int($0.1)) <= 1 },
                    "Original sRGB pixel: \(input); native render: \(output)")
        }
    }

    @Test(arguments: [HanlinImageResizeMode.fit, .fill, .stretch])
    func resizeUsesTheRequestedFitFillOrStretch(mode: HanlinImageResizeMode) async throws {
        var edit = HanlinAppleImageEdit(kind: .resize)
        edit.width = 30; edit.height = 30; edit.resizeMode = mode
        let artifact = try await Self.render(edits: [edit])
        #expect(artifact.pixelWidth == 30 && artifact.pixelHeight == (mode == .fit ? 15 : 30))
    }

    @Test
    func orientationIsAppliedToPixelsAndResetInOutputMetadata() async throws {
        let bytes = try Self.fixture(width: 80, height: 40, orientation: 6)
        let result = try await HanlinAppleImageService().execute(.init(operation: .render), input: .data(bytes))
        #expect(result.output?.pixelWidth == 40 && result.output?.pixelHeight == 80)
        #expect(result.input?.orientation == 6 && result.outputMetadata?.orientation == 1)
        #expect(result.outputMetadata?.pixelWidth == 40 && result.outputMetadata?.pixelHeight == 80)
    }

    @Test
    func multiframeSelectionIsExplicitAndReturnsTheSelectedNativePixels() async throws {
        let bytes = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(bytes, UTType.gif.identifier as CFString, 2, nil))
        for blue in [false, true] {
            let source = try #require(CGImageSourceCreateWithData(Self.fixture(solidBlue: blue) as CFData, nil))
            let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
            CGImageDestinationAddImage(destination, image, nil)
        }
        #expect(CGImageDestinationFinalize(destination))
        let service = HanlinAppleImageService(), input = HanlinAppleResourceInput.data(bytes as Data)
        let metadata = try await service.execute(.init(operation: .metadata), input: input)
        #expect(metadata.input?.imageCount == 2)
        await #expect(throws: (any Error).self) { _ = try await service.execute(.init(operation: .render), input: input) }
        var request = HanlinImageOperationRequest(operation: .render); request.imageIndex = 1
        let selected = try await service.execute(request, input: input)
        let blue = try Self.pixel(try #require(selected.output), x: 20, y: 20)
        #expect(blue[2] > 245 && blue[0] < 10)
        #expect(selected.input?.imageIndex == 1 && selected.outputMetadata?.imageCount == 1)
        request.imageIndex = 2
        await #expect(throws: (any Error).self) { _ = try await service.execute(request, input: input) }
    }

    @Test
    func flipFiltersPerspectiveAndDrawingAreNativePixelOperations() async throws {
        var flip = HanlinAppleImageEdit(kind: .flip); flip.horizontal = true
        let flipped = try await Self.render(edits: [flip])
        let blue = try Self.pixel(flipped, x: 20, y: 20)
        #expect(blue[2] > 245 && blue[0] < 10)
        var rectangle = HanlinAppleImageEdit(kind: .drawRectangle)
        rectangle.rect = .init(x: 10, y: 10, width: 20, height: 20); rectangle.fill = true
        rectangle.color = .init(red: 0, green: 1, blue: 0)
        var line = HanlinAppleImageEdit(kind: .drawLine)
        line.points = [.init(x: 0, y: 0), .init(x: 79, y: 39)]; line.lineWidth = 2
        let drawn = try await Self.render(edits: [line, rectangle])
        let green = try Self.pixel(drawn, x: 20, y: 20)
        #expect(green[1] > 245 && green[0] < 10 && green[2] < 10)
        var perspective = HanlinAppleImageEdit(kind: .perspective)
        perspective.points = [.init(x: 0, y: 0), .init(x: 80, y: 0), .init(x: 80, y: 40), .init(x: 0, y: 40)]
        var blur = HanlinAppleImageEdit(kind: .blur); blur.radius = 2
        var sepia = HanlinAppleImageEdit(kind: .sepia); sepia.intensity = 0.5
        var controls = HanlinAppleImageEdit(kind: .colorControls); controls.saturation = 0
        let filtered = try await Self.render(edits: [perspective, blur, sepia, controls])
        #expect(filtered.pixelWidth == 80 && filtered.pixelHeight == 40)
        let gray = try Self.pixel(filtered, x: 20, y: 20)
        #expect(abs(Int(gray[0]) - Int(gray[1])) < 3 && abs(Int(gray[1]) - Int(gray[2])) < 3)
    }

    @Test(arguments: [false, true])
    func authorizedOverlayCompositesWithoutReadingAnotherResource(fileBacked: Bool) async throws {
        var edit = HanlinAppleImageEdit(kind: .composite)
        edit.rect = .init(x: 0, y: 0, width: 80, height: 40)
        edit.overlayInputIndex = 0; edit.opacity = 0.5
        var request = HanlinImageOperationRequest(operation: .render); request.edits = [edit]
        let overlay = try Self.fixture(solidBlue: true)
        let overlayURL = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
        if fileBacked { try overlay.write(to: overlayURL) }
        defer { if fileBacked { try? FileManager.default.removeItem(at: overlayURL) } }
        let result = try await HanlinAppleImageService().execute(request, input: .data(Self.fixture()),
            overlayInputs: [fileBacked ? .fileURL(overlayURL) : .data(overlay)])
        let pixel = try Self.pixel(try #require(result.output), x: 20, y: 20)
        #expect(pixel[0] > 80 && pixel[2] > 80 && pixel[1] < 10 && pixel[3] == 255,
                "Native half-opacity composite sRGB pixel: \(pixel)")
        #expect(throws: (any Error).self) { try request.validate(externalImageProvided: true, externalOverlayCount: 0) }
        #expect(throws: (any Error).self) { try request.validate(externalImageProvided: true, externalOverlayCount: 2) }
    }

    @Test(arguments: [HanlinImageEditKind.drawRectangle, .text])
    func drawingAndTextUseExplicitSRGBComponents(kind: HanlinImageEditKind) async throws {
        var edit = HanlinAppleImageEdit(kind: kind)
        edit.rect = .init(x: 0, y: 0, width: 80, height: 40)
        edit.color = .init(red: 1, green: 0, blue: 0)
        if kind == .text { edit.text = "A"; edit.fontSize = 24 }
        else { edit.fill = true }
        var request = HanlinImageOperationRequest(operation: .render); request.edits = [edit]
        let result = try await HanlinAppleImageService().execute(request, input: .data(Self.fixture(solidBlue: true)))
        let pixels = try Self.pixels(try #require(result.output))
        #expect(stride(from: 0, to: pixels.count, by: 4).contains {
            pixels[$0] > 245 && pixels[$0 + 1] < 10 && pixels[$0 + 2] < 10 && pixels[$0 + 3] == 255
        })
    }

    @Test
    func nativeTextUsesAnAvailableFontAndRejectsClippedText() async throws {
        var text = HanlinAppleImageEdit(kind: .text)
        text.rect = .init(x: 0, y: 0, width: 80, height: 40); text.text = "A"; text.fontSize = 24
        let artifact = try await Self.render(edits: [text])
        #expect(artifact.pixelWidth == 80 && artifact.pixelHeight == 40)
        let bytes = try Self.pixels(artifact)
        #expect(stride(from: 0, to: bytes.count, by: 4).contains { bytes[$0] < 20 && bytes[$0 + 1] < 20 && bytes[$0 + 2] < 20 && bytes[$0 + 3] > 240 })
        text.rect = .init(x: 0, y: 0, width: 1, height: 1)
        await #expect(throws: (any Error).self) { _ = try await Self.render(edits: [text]) }
        text.rect = .init(x: 0, y: 0, width: 80, height: 40); text.fontName = "HanlinNonexistentFont"
        await #expect(throws: (any Error).self) { _ = try await Self.render(edits: [text]) }
    }

    @Test(arguments: ["Hanlin native image 123", "שלום Hanlin"])
    func qrHasIntegerScalingQuietZoneAndDecodesWithOriginalVision(message: String) async throws {
        var request = HanlinImageOperationRequest(operation: .generateQR)
        request.message = message; request.moduleScale = 8; request.quietZoneModules = 4
        let result = try await HanlinAppleImageService().execute(request)
        let output = try #require(result.output)
        #expect(output.pixelWidth == output.pixelHeight && output.pixelWidth.isMultiple(of: 8))
        #expect(try Self.pixel(output, x: 1, y: 1) == [255, 255, 255, 255])
        var vision = HanlinVisionOperationRequest(operation: .barcodes)
        vision.imageBase64 = output.dataBase64
        let recognized = try await HanlinAppleVisionService().execute(vision)
        #expect(recognized.observations.contains { $0.text == request.message })
    }

    @Test
    func encodingAndMetadataReportActualOutputWithoutChangingTheSource() async throws {
        let original = try Self.fixture()
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let source = folder.appendingPathComponent("original.png"), target = folder.appendingPathComponent("converted.jpg")
        try original.write(to: source)
        var request = HanlinImageOperationRequest(operation: .render)
        request.encoding = .init(typeIdentifier: UTType.jpeg.identifier)
        request.encoding?.compressionQuality = 0.8
        request.encoding?.backgroundColor = .init(red: 1, green: 1, blue: 1)
        request.metadata = .init(); request.metadata?.artist = "Hanlin fixture"; request.metadata?.dpi = 144
        let result = try await HanlinAppleImageService().execute(request, input: .fileURL(source), outputURL: target)
        let output = try #require(result.output)
        #expect(output.typeIdentifier == UTType.jpeg.identifier && output.mimeType == "image/jpeg")
        #expect(output.fileURL == target.absoluteString && output.dataBase64 == nil)
        #expect(output.byteCount == (try Data(contentsOf: target)).count)
        #expect(try Data(contentsOf: source) == original)
        let info = try #require(result.outputMetadata)
        if case .object(let properties) = info.properties {
            if case .object(let tiff)? = properties[kCGImagePropertyTIFFDictionary as String] {
                #expect(tiff[kCGImagePropertyTIFFArtist as String] == .string("Hanlin fixture"))
            } else { Issue.record("ImageIO must return the saved TIFF metadata") }
        } else { Issue.record("ImageIO properties must remain the original HanlinValue object") }
        await #expect(throws: (any Error).self) {
            _ = try await HanlinAppleImageService().execute(request, input: .fileURL(source), outputURL: target)
        }
        #expect(try Data(contentsOf: source) == original)
    }

    @Test
    func invalidSourcesBudgetAndCancellationPublishNoArtifact() async throws {
        let service = HanlinAppleImageService()
        var request = HanlinImageOperationRequest(operation: .render); request.maximumPixelCount = 100
        await #expect(throws: (any Error).self) { _ = try await service.execute(request, input: .data(Self.fixture())) }
        request.maximumPixelCount = nil
        await #expect(throws: (any Error).self) { _ = try await service.execute(request, input: .data(Data([0, 1, 2]))) }
        await #expect(throws: (any Error).self) {
            _ = try await service.execute(request, input: .fileURL(URL(string: "https://example.invalid/image.png")!))
        }
        var crop = HanlinAppleImageEdit(kind: .crop); crop.rect = .init(x: 79, y: 0, width: 3, height: 2)
        await #expect(throws: (any Error).self) { _ = try await Self.render(edits: [crop]) }
        let work = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await service.execute(.init(operation: .render), input: .data(Self.fixture()))
        }
        do { _ = try await work.value; Issue.record("A cancelled call must not return an artifact") }
        catch is CancellationError {}
    }

    private static func render(edits: [HanlinAppleImageEdit]) async throws -> HanlinAppleImageArtifact {
        var request = HanlinImageOperationRequest(operation: .render); request.edits = edits
        let result = try await HanlinAppleImageService().execute(request, input: .data(fixture()))
        return try #require(result.output)
    }

    private static func fixtureArtifact() throws -> HanlinAppleImageArtifact {
        let data = try fixture()
        return .init(typeIdentifier: UTType.png.identifier, pixelWidth: 80, pixelHeight: 40,
                     byteCount: data.count, dataBase64: data.base64EncodedString())
    }

    private static func fixture(width: Int = 80, height: Int = 40, orientation: Int = 1, solidBlue: Bool = false) throws -> Data {
        let context = try #require(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
            bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 1, alpha: 1)); context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        if !solidBlue {
            context.setFillColor(CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1))
            context.fill(CGRect(x: 0, y: 0, width: width / 2, height: height))
        }
        let image = try #require(context.makeImage()), bytes = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(bytes, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, [kCGImagePropertyOrientation: orientation] as CFDictionary)
        #expect(CGImageDestinationFinalize(destination))
        return bytes as Data
    }

    private static func pixels(_ output: HanlinAppleImageArtifact) throws -> [UInt8] {
        let encoded = try #require(output.dataBase64), data = try #require(Data(base64Encoded: encoded))
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        var result = [UInt8](repeating: 0, count: image.width * image.height * 4)
        try result.withUnsafeMutableBytes { buffer in
            let context = try #require(CGContext(data: buffer.baseAddress, width: image.width, height: image.height,
                bitsPerComponent: 8, bytesPerRow: image.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue))
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        }
        return result
    }

    private static func pixel(_ output: HanlinAppleImageArtifact, x: Int, y: Int) throws -> [UInt8] {
        let data = try pixels(output), offset = (y * output.pixelWidth + x) * 4
        return Array(data[offset..<offset + 4])
    }
    #endif
}
