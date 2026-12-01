import Foundation
import Testing
import UIKit
import ImageIO
import UniformTypeIdentifiers
import HanlinScriptDeviceServices
@testable import AI_Hanlin

/// These fixtures exercise presentation math and real ImageIO/UIKit decoding.
/// They are not evidence of Vision recognition or ROI behavior on a device.
@MainActor
@Suite("Vision presentation preserves native geometry and source orientation")
struct HanlinVisionPresentationTests {
    private var source: NativeUIImageAnalysis.Source {
        .init(pixelWidth: 200, pixelHeight: 400, originalPixelWidth: 800,
              originalPixelHeight: 400, orientation: 6, wasDownsampled: true)
    }

    @Test func nativeObservationMappingPreservesTopLeftCoordinatesAndRequestedRegion() throws {
        let id = UUID()
        let json = """
        {"operation":"face_landmarks","requestRevision":3,
         "image":{"pixelWidth":200,"pixelHeight":400,"originalPixelWidth":800,
                  "originalPixelHeight":400,"orientation":6,"wasDownsampled":true},
         "observations":[{"id":"\(id.uuidString)","kind":"face","confidence":0.9,
           "bounds":{"x":0.1,"y":0.2,"width":0.3,"height":0.4},
           "points":{"joint":{"x":0.25,"y":0.35,"confidence":0.8}},
           "landmarks":{"leftEye":[{"x":0.2,"y":0.3},{"x":0.3,"y":0.3}]}}],
         "outputImages":[],"warnings":[]}
        """
        let result = try JSONDecoder().decode(HanlinVisionOperationResult.self, from: Data(json.utf8))
        let request = try HanlinVisionOperationRequest.decode(
            #"{"operation":"face_landmarks","region":{"x":0.05,"y":0.1,"width":0.8,"height":0.7}}"#,
            externalImageProvided: true)
        let analysis = try #require(HanlinVisionPresentation.analysis(result: result, request: request))
        #expect(analysis.isValid && analysis.source == source && analysis.sourceFile == nil)
        #expect(analysis.coordinateSpace == .orientedImageTopLeftNormalized)
        #expect(analysis.requestedRegion == .init(x: 0.05, y: 0.1, width: 0.8, height: 0.7))
        let observation = try #require(analysis.observations.first)
        #expect(observation.id == id.uuidString && observation.bounds?.y == 0.2)
        #expect(observation.points["joint"] == .init(x: 0.25, y: 0.35, confidence: 0.8))
        #expect(observation.landmarks["leftEye"] == [.init(x: 0.2, y: 0.3), .init(x: 0.3, y: 0.3)])
    }

    @Test func discoveryDoesNotInventAnImageAndLegacyBlocksStillDecode() throws {
        let result = try JSONDecoder().decode(HanlinVisionOperationResult.self, from:
            Data(#"{"operation":"supported_languages","observations":[],"outputImages":[],"warnings":[]}"#.utf8))
        #expect(HanlinVisionPresentation.analysis(result: result) == nil)
        let legacy = NativeUIBlock(type: .card, title: "Existing", items: [.init(title: "שלום")])
        let decoded = try JSONDecoder().decode(NativeUIBlock.self, from: JSONEncoder().encode(legacy))
        #expect(decoded.imageAnalysis == nil && decoded.items == legacy.items)
        var annotated = legacy
        annotated.imageAnalysis = .init(source: source, operation: "faces", observations: [])
        let roundTrip = try JSONDecoder().decode(NativeUIBlock.self, from: JSONEncoder().encode(annotated))
        #expect(roundTrip.imageAnalysis == annotated.imageAnalysis && roundTrip.items == legacy.items)
        let imageOnly = NativeUIBlock(type: .card, imageAnalysis: annotated.imageAnalysis)
        #expect(imageOnly.hasExpandableContent)
        #expect(!NativeUIBlock(type: .card).hasExpandableContent)
    }

    @Test func fitAndHitTestingUseTheActualLetterboxedImageWithoutMirroringOrROIRescaling() throws {
        let fit = try #require(NativeUIImageGeometry.fit(imageWidth: 400, imageHeight: 200,
            viewportWidth: 300, viewportHeight: 300))
        #expect(fit == .init(x: 0, y: 75, width: 300, height: 150))
        let rect = NativeUIImageGeometry.displayRect(.init(x: 0.1, y: 0.2, width: 0.3, height: 0.4), in: fit)
        #expect(rect == .init(x: 30, y: 105, width: 90, height: 60))
        #expect(NativeUIImageGeometry.normalizedPoint(.init(x: 30, y: 105), in: fit) == .init(x: 0.1, y: 0.2))
        #expect(NativeUIImageGeometry.normalizedPoint(.init(x: 30, y: 50), in: fit) == nil)
        #expect(NativeUIImageGeometry.fit(imageWidth: 0, imageHeight: 1, viewportWidth: 1, viewportHeight: 1) == nil)
        #expect(NativeUIImageGeometry.fit(imageWidth: .infinity, imageHeight: 1, viewportWidth: 1, viewportHeight: 1) == nil)
    }

    @Test func validationRejectsInvalidIdentityAndNonfiniteGeometryButPreservesOutsideCoordinates() {
        var analysis = NativeUIImageAnalysis(source: source, operation: "face_landmarks",
            observations: [.init(id: "real", kind: "face", landmarks: ["edge": [.init(x: -0.02, y: 0.4)]])])
        #expect(analysis.isValid && analysis.observations[0].hasClippedGeometry)
        #expect(analysis.observations[0].landmarks["edge"]?[0].x == -0.02)
        analysis.observations.append(analysis.observations[0])
        #expect(!analysis.isValid)
        analysis.observations.removeLast()
        analysis.observations[0].bounds = .init(x: 0, y: .nan, width: 1, height: 1)
        #expect(!analysis.isValid)
        analysis.observations[0].bounds = nil
        analysis.source.orientation = 9
        #expect(!analysis.isValid)
    }

    @Test func rectangleTopologyUsesNamedCornersAndDoesNotConnectUnorderedPoints() {
        let points: [String: NativeUIImageAnalysis.Point] = [
            "topLeft": .init(x: 0.1, y: 0.2), "topRight": .init(x: 0.7, y: 0.2),
            "bottomRight": .init(x: 0.7, y: 0.8), "bottomLeft": .init(x: 0.1, y: 0.8)
        ]
        let observation = NativeUIImageAnalysis.Observation(id: "actual", kind: "rectangle", corners: points)
        #expect(observation.cornerPolygon == [points["topLeft"]!, points["topRight"]!, points["bottomRight"]!, points["bottomLeft"]!])
        #expect(NativeUIImageAnalysis.Observation(id: "body", kind: "body", points: points).cornerPolygon == nil)
    }

    @Test func rawThumbnailIgnoresMetadataRotationAndAppliesEveryEffectiveOrientationExactlyOnce() async throws {
        let (url, original) = try orientedTIFF()
        defer { try? FileManager.default.removeItem(at: url) }
        let input = try #require(CGImageSourceCreateWithURL(url as CFURL, nil))
        let metadata = try #require(CGImageSourceCopyPropertiesAtIndex(input, 0, nil) as? [CFString: Any])
        #expect((metadata[kCGImagePropertyOrientation] as? NSNumber)?.intValue == 6)
        let orientations: [UIImage.Orientation] = [.up, .upMirrored, .down, .downMirrored,
            .leftMirrored, .right, .rightMirrored, .left]
        for exif in 1...8 {
            let rotated = (5...8).contains(exif)
            let info = NativeUIImageAnalysis.Source(pixelWidth: rotated ? 2 : 3, pixelHeight: rotated ? 3 : 2,
                originalPixelWidth: 3, originalPixelHeight: 2, orientation: exif, wasDownsampled: false)
            let decoded = try await NativeUIImagePreviewDecoder.read(url, source: info, maximumPixelDimension: 3)
            // If ImageIO rotated from metadata first, these dimensions would swap.
            #expect(decoded.rawPixelWidth == 3 && decoded.rawPixelHeight == 2)
            let image = try decoded.image()
            #expect(image.imageOrientation == orientations[exif - 1])
            let expected = UIImage(cgImage: original, scale: 1, orientation: orientations[exif - 1])
            let size = CGSize(width: CGFloat(info.pixelWidth), height: CGFloat(info.pixelHeight))
            #expect(try renderedRGBA(image, size: size) == renderedRGBA(expected, size: size))
        }
    }

    @Test func thumbnailRejectsDifferentSourceDimensionsAndHonorsCancellation() async throws {
        let (url, _) = try orientedTIFF()
        defer { try? FileManager.default.removeItem(at: url) }
        let wrong = NativeUIImageAnalysis.Source(pixelWidth: 3, pixelHeight: 2,
            originalPixelWidth: 99, originalPixelHeight: 2, orientation: 1, wasDownsampled: false)
        do {
            _ = try await NativeUIImagePreviewDecoder.read(url, source: wrong, maximumPixelDimension: 3)
            Issue.record("A different source image was accepted for native observations")
        } catch NativeUIImagePreviewDecoder.Failure.sourceMismatch { }
        let valid = NativeUIImageAnalysis.Source(pixelWidth: 3, pixelHeight: 2,
            originalPixelWidth: 3, originalPixelHeight: 2, orientation: 1, wasDownsampled: false)
        let task = Task { try await NativeUIImagePreviewDecoder.read(url, source: valid, maximumPixelDimension: 3) }
        task.cancel()
        do { _ = try await task.value; Issue.record("A cancelled thumbnail was returned") }
        catch is CancellationError { }
    }

    private func orientedTIFF() throws -> (URL, CGImage) {
        let bytes = Data([UInt8](arrayLiteral:
            255,0,0,255, 0,255,0,255, 0,0,255,255,
            255,255,0,255, 0,255,255,255, 255,0,255,255))
        let provider = try #require(CGDataProvider(data: bytes as CFData))
        let image = try #require(CGImage(width: 3, height: 2, bitsPerComponent: 8, bitsPerPixel: 32,
            bytesPerRow: 12, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: .init(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: provider,
            decode: nil, shouldInterpolate: false, intent: .defaultIntent))
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".tiff")
        let output = try #require(CGImageDestinationCreateWithURL(url as CFURL, UTType.tiff.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(output, image, [kCGImagePropertyOrientation: 6] as CFDictionary)
        #expect(CGImageDestinationFinalize(output))
        return (url, image)
    }

    private func renderedRGBA(_ image: UIImage, size: CGSize) throws -> Data {
        let format = UIGraphicsImageRendererFormat(); format.scale = 1; format.opaque = true
        let rendered = UIGraphicsImageRenderer(size: size, format: format).image { context in
            context.cgContext.interpolationQuality = .none
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        let cgImage = try #require(rendered.cgImage)
        let width = Int(size.width), height = Int(size.height)
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        try bytes.withUnsafeMutableBytes { storage in
            let context = try #require(CGContext(data: storage.baseAddress, width: width, height: height,
                bitsPerComponent: 8, bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.interpolationQuality = .none
            context.draw(cgImage, in: CGRect(origin: .zero, size: size))
        }
        return Data(bytes)
    }
}
