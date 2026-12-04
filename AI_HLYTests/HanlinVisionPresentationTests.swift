import Foundation
import Testing
import UIKit
import ImageIO
import UniformTypeIdentifiers
import SwiftUI
import Observation
import MCP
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

    // Keep the new real-window and large-image fixtures sequential without
    // changing the scheduling or bodies of the seven existing Vision methods.
    @MainActor
    @Suite("Historical MCP inline images", .serialized)
    struct LegacyInlineImages {
        @Test func legacyMCPImageRoundTripPreservesEnvelopeAndEXIFOrientation() async throws {
            let originalFixture = HanlinVisionPresentationTests()
            let (url, original) = try originalFixture.orientedTIFF()
            defer { try? FileManager.default.removeItem(at: url) }
            let bytes = try Data(contentsOf: url)
            let block = try inlineMCPBlock(bytes, mime: "image/tiff")
            #expect(block.imageAnalysis == nil && block.embeddedImageBase64 == nil)
            #expect(block.imageURL == "data:image/tiff;base64," + bytes.base64EncodedString())
            let decoded = try await NativeUIImagePreviewDecoder.readLegacyDataURI(try #require(block.imageURL))
            #expect(decoded.rawPixelWidth == 3 && decoded.rawPixelHeight == 2 && decoded.orientation == 6)
            let image = try decoded.image()
            #expect(image.imageOrientation == .right)
            let expected = UIImage(cgImage: original, scale: 1, orientation: .right)
            #expect(try originalFixture.renderedRGBA(image, size: CGSize(width: 2, height: 3))
                == originalFixture.renderedRGBA(expected, size: CGSize(width: 2, height: 3)))
        }

        @Test func legacyInlineEnvelopeRejectsMalformedTypesAndByteOverflow() async throws {
            let png = try inlinePNG(.red)
            let encoded = png.base64EncodedString()
            let malformed = [
                "https://example.invalid/image.png", "file:///image.png",
                "data:image/png," + encoded, "data:image/png;BASE64," + encoded,
                "data:image/png;charset=utf-8;base64," + encoded,
                "data:image/png;base64,\n" + encoded, "data:image/png;base64,%%%", "data:image/png;base64,",
                "data:image/" + String(repeating: "x", count: 256) + ";base64," + encoded
            ]
            for value in malformed { try await requireInlineFailure(value, .invalidDataURI) }
            try await requireInlineFailure("data:image/jpeg;base64," + encoded, .unsupportedImageType)
            try await requireInlineFailure("data:image/x-hanlin-unknown;base64," + encoded, .unsupportedImageType)
            let svg = Data(#"<svg xmlns="http://www.w3.org/2000/svg" width="1" height="1"/>"#.utf8)
            try await requireInlineFailure("data:image/svg+xml;base64," + svg.base64EncodedString(), .unsupportedImageType)
            try await requireInlineFailure("data:image/png;base64," + Data([1, 2, 3]).base64EncodedString(), .invalidImage)

            // A real PNG plus trailing bytes still has genuine ImageIO metadata.
            // 4MiB and 4MiB+1 have the SAME Base64 length, exercising the decoded
            // byte guard independently of the encoded preflight.
            var exact = png
            exact.append(Data(repeating: 0, count: 4 * 1_024 * 1_024 - png.count))
            try requireInlineMetadata(exact, width: 32, height: 24)
            let admitted = try await NativeUIImagePreviewDecoder.readLegacyDataURI(
                "data:image/png;base64," + exact.base64EncodedString())
            #expect(admitted.rawPixelWidth == 32 && admitted.rawPixelHeight == 24)
            var overflow = exact; overflow.append(0)
            #expect(overflow.base64EncodedString().count == exact.base64EncodedString().count)
            try requireInlineMetadata(overflow, width: 32, height: 24)
            try await requireInlineFailure("data:image/png;base64," + overflow.base64EncodedString(), .inputTooLarge)
            try await requireInlineFailure("data:image/png;base64," + String(repeating: "A", count: 5_592_412), .inputTooLarge)
        }

        @Test(.serialized, arguments: InlinePixelBoundary.allCases)
        func legacyInlinePixelBoundsInspectValidImageMetadata(_ boundary: InlinePixelBoundary) async throws {
            let (width, height, admitted) = boundary.dimensions
            let pixels = Data(repeating: 127, count: width * height)
            let provider = try #require(CGDataProvider(data: pixels as CFData))
            let image = try #require(CGImage(width: width, height: height, bitsPerComponent: 8,
                bitsPerPixel: 8, bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(),
                bitmapInfo: [], provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent))
            let bytes = NSMutableData()
            let output = try #require(CGImageDestinationCreateWithData(bytes, UTType.png.identifier as CFString, 1, nil))
            CGImageDestinationAddImage(output, image, nil)
            try #require(CGImageDestinationFinalize(output))
            let data = bytes as Data
            try #require(data.count <= 4 * 1_024 * 1_024, "Pixel-bound fixtures must first satisfy the byte admission")
            try requireInlineMetadata(data, width: width, height: height)
            let uri = "data:image/png;base64," + data.base64EncodedString()
            if admitted {
                let preview = try await NativeUIImagePreviewDecoder.readLegacyDataURI(uri)
                #expect(preview.rawPixelWidth > 0 && preview.rawPixelHeight > 0)
                #expect(max(preview.rawPixelWidth, preview.rawPixelHeight) <= 2_048)
                #expect(preview.orientation == 1)
            } else { try await requireInlineFailure(uri, .imageDimensionsExceeded) }
        }

        @Test func legacyInlineDecoderHonorsOriginalCancellation() async throws {
            let uri = "data:image/png;base64," + (try inlinePNG(.blue)).base64EncodedString()
            let task = Task { try await NativeUIImagePreviewDecoder.readLegacyDataURI(uri) }
            task.cancel()
            do { _ = try await task.value; Issue.record("A cancelled legacy inline preview was returned") }
            catch is CancellationError { }
        }

        @Test(.serialized, arguments: [true, false])
        func nativeMCPImagesPreservePriorityAndCurrentSource(compact: Bool) async throws {
            let redBytes = try inlinePNG(.red), blueBytes = try inlinePNG(.blue)
            let red = try inlineMCPBlock(redBytes, mime: "image/png")
            var blue = try inlineMCPBlock(blueBytes, mime: "image/png")
            blue.id = red.id // A real result may update its payload without changing its occurrence ID.
            let control = InlineControl(block: red, compact: compact)
            try await withInlineHost(control) { host in
                try await host.waitFor(.red)
                let marker = try #require(host.recorder.marker)
                control.block = blue
                try await host.waitFor(.blue)
                #expect(host.recorder.marker === marker)

                var canonical = blue
                canonical.embeddedImageBase64 = redBytes.base64EncodedString()
                canonical.embeddedImageMIMEType = "image/png"
                control.block = canonical
                try await host.waitFor(.red)
                for invalid in ["", "%%%"] {
                    canonical.embeddedImageBase64 = invalid
                    control.block = canonical
                    try await host.waitFor(.white)
                    try await host.requireStable(.white, for: .milliseconds(600))
                }
                control.block = blue
                try await host.waitFor(.blue)

                // An explicitly present invalid analysis remains the original
                // analysis error surface; neither canonical nor historical bytes win.
                canonical.embeddedImageBase64 = redBytes.base64EncodedString()
                canonical.imageAnalysis = .init(source: .init(pixelWidth: 32, pixelHeight: 24,
                    originalPixelWidth: 32, originalPixelHeight: 24, orientation: 9, wasDownsampled: false),
                    operation: "faces", observations: [])
                control.block = canonical
                try await host.waitUntil {
                    host.hasLabel(HanlinVisionImageText.value("visionImage.invalidGeometry"))
                }
                control.block = blue
                try await host.waitFor(.blue)

                host.detach()
                try await host.waitUntil { host.recorder.disappearances == 1 }
                try #require(marker.window == nil)
                control.block = red
                host.attach()
                try await host.waitUntil { host.recorder.appearances == 2 }
                try await host.waitFor(.red)
                try await host.requireStable(.red, for: .milliseconds(250))
                #expect(host.recorder.marker === marker && marker.window === host.window)
                #expect(host.controller.parent === host.container)
            }
        }

        @Test func legacyImageExpansionKeepsCanonicalSourcePriorityAndLazyValidation() throws {
            let bytes = try inlinePNG(.red)
            let block = try inlineMCPBlock(bytes, mime: "image/png")
            try #require(block.allowsExpansion == nil && block.hasExpandableContent)
            try #require(block.items.isEmpty && block.keyValues.isEmpty && block.children.isEmpty
                && block.body == nil && block.file == nil && block.mapPresentation == nil)

            for canonical in ["", "not-base64", bytes.base64EncodedString()] {
                var explicit = block
                explicit.embeddedImageBase64 = canonical
                // Canonical image expansion was not introduced by this legacy fix.
                // Even invalid explicit bytes must not borrow the legacy route.
                #expect(!explicit.hasExpandableContent)
            }
            for address in ["https://example.com/image.png", "data:text/plain;base64,cmVk"] {
                var unrelated = block
                unrelated.imageURL = address
                #expect(!unrelated.hasExpandableContent)
            }
            var malformed = block
            malformed.imageURL = "data:image/png;base64,%"
            // This is a lazy route predicate, not a second envelope/raster decoder.
            #expect(malformed.hasExpandableContent)
            var disabled = block
            disabled.allowsExpansion = false
            #expect(disabled.hasExpandableContent)
            // The real consumer gates for this flag are exercised below.
        }

        @Test(arguments: [false, true])
        func nativeMCPImageExpansionUsesOriginalConsumerAndHonorsDisabledPolicy(modern: Bool) async throws {
            let block = try inlineMCPBlock(inlinePNG(.red), mime: "image/png")
            let title = try #require(block.title)
            try #require(block.allowsExpansion == nil && block.actions.isEmpty && block.url == nil)
            try #require(block.items.isEmpty && block.keyValues.isEmpty && block.children.isEmpty
                && block.body == nil && block.file == nil && block.mapPresentation == nil)
            let control = InlineExpansionControl(block: block, modern: modern)
            try await withInlineExpansionHost(control) { host in
                try await host.waitUntil { host.recorder.marker?.window === host.window }
                let marker = try #require(host.recorder.marker)
                try #require(host.window.bounds.width >= 332 && host.window.bounds.height >= 400)
                try await host.waitUntil {
                    try host.imageMatches(.red, label: title, in: host.controller.view)
                }
                try #require(host.presentation == nil, "The original result must remain compact until its real button is activated")
                try #require(host.buttons(in: host.controller.view).count == 1,
                    "The image-only original consumer must expose its real expansion button by default")

                var disabled = block
                let disabledTitle = "Original MCP image: expansion disabled"
                disabled.title = disabledTitle
                disabled.allowsExpansion = false
                control.block = disabled
                try await host.waitUntil {
                    try host.imageMatches(.red, label: disabledTitle, in: host.controller.view)
                }
                try #require(host.buttons(in: host.controller.view).isEmpty,
                    "The actual current consumer must honor allowsExpansion=false")
                #expect(host.presentation == nil && host.recorder.marker === marker && marker.window === host.window)
                #expect(host.recorder.appearances == 1 && host.recorder.disappearances == 0)

                var allowed = block
                let allowedTitle = "Original MCP image: expansion allowed"
                allowed.title = allowedTitle
                control.block = allowed
                try await host.waitUntil {
                    try host.imageMatches(.red, label: allowedTitle, in: host.controller.view)
                        && host.buttons(in: host.controller.view).count == 1
                }
                let buttons = host.buttons(in: host.controller.view)
                let button = try #require(buttons.first)
                try #require(buttons.count == 1 && !button.accessibilityTraits.contains(.notEnabled))
                let screen = try #require(host.window.windowScene?.screen)
                let buttonRect = host.window.convert(button.accessibilityFrame, from: screen.coordinateSpace)
                try #require([buttonRect.minX, buttonRect.minY, buttonRect.width, buttonRect.height].allSatisfy { $0.isFinite }
                    && buttonRect.width > 0 && buttonRect.height > 0 && host.window.bounds.contains(buttonRect)
                    && host.controller.view.convert(host.controller.view.bounds, to: host.window).contains(buttonRect))
                try #require(button.accessibilityActivate(), "Activate the original consumer button, not an injected expansion callback")
                try await host.waitUntil {
                    guard let presented = host.presentation else { return false }
                    return presented.view.window === host.window && !presented.isBeingPresented
                        && !presented.isBeingDismissed && presented.transitionCoordinator == nil
                }
                let presented = try #require(host.presentation)
                if modern {
                    try await host.waitUntil {
                        host.accessibilityObjects(in: presented.view).contains {
                            ($0 as? any UIAccessibilityIdentification)?.accessibilityIdentifier
                                == "hanlin-native-expanded-result-" + allowed.id
                        }
                    }
                }
                try await host.waitUntil {
                    try host.imageMatches(.red, label: allowedTitle, in: presented.view)
                }
                #expect(presented.presentingViewController != nil && host.controller.parent === host.container)
                withExtendedLifetime(marker) {}
            }
        }

        enum InlinePixelBoundary: CaseIterable {
            case dimensionLimit, dimensionOverflow, areaLimit, areaOverflow
            var dimensions: (Int, Int, Bool) {
                switch self {
                case .dimensionLimit: (20_000, 1, true)
                case .dimensionOverflow: (20_001, 1, false)
                case .areaLimit: (5_000, 4_000, true)
                case .areaOverflow: (5_000, 4_001, false)
                }
            }
        }

        private func inlineMCPBlock(_ bytes: Data, mime: String) throws -> NativeUIBlock {
            let content = MCP.Tool.Content.image(data: bytes.base64EncodedString(), mimeType: mime,
                annotations: nil, _meta: nil)
            let rendered = MCPToolBridge.render(.init(content: [content], isError: false), title: "Original MCP image")
            try #require(rendered.outcome == .succeeded && rendered.uiBlocks.count == 1)
            let original = try #require(rendered.uiBlocks.first)
            let restored = try JSONDecoder().decode(NativeUIBlock.self, from: JSONEncoder().encode(original))
            #expect(restored == original && restored.type == .card)
            #expect(restored.embeddedImageBase64 == nil && restored.imageAnalysis == nil)
            return restored
        }

        private enum InlineColor { case red, blue, white }

        private func inlinePNG(_ color: InlineColor) throws -> Data {
            let format = UIGraphicsImageRendererFormat(); format.scale = 1; format.opaque = true
            format.preferredRange = .standard
            let image = UIGraphicsImageRenderer(size: CGSize(width: 32, height: 24), format: format).image { context in
                switch color {
                case .red: UIColor.red.setFill()
                case .blue: UIColor.blue.setFill()
                case .white: UIColor.white.setFill()
                }
                context.fill(CGRect(x: 0, y: 0, width: 32, height: 24))
            }
            return try #require(image.pngData())
        }

        private func requireInlineFailure(_ uri: String, _ expected: NativeUIImagePreviewDecoder.Failure) async throws {
            do { _ = try await NativeUIImagePreviewDecoder.readLegacyDataURI(uri); Issue.record("Invalid legacy image was accepted") }
            catch let failure as NativeUIImagePreviewDecoder.Failure { #expect(failure == expected) }
        }

        private func requireInlineMetadata(_ bytes: Data, width: Int, height: Int) throws {
            let source = try #require(CGImageSourceCreateWithData(bytes as CFData, nil))
            let metadata = try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
            try #require((metadata[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue == width)
            try #require((metadata[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue == height)
            // A corrupt header alone must not qualify the pixel-bound rejection oracle.
            let proof = try #require(CGImageSourceCreateThumbnailAtIndex(source, 0,
                [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 8] as CFDictionary))
            try #require(proof.width > 0 && proof.height > 0)
        }

        @MainActor @Observable
        fileprivate final class InlineControl {
            var block: NativeUIBlock
            let compact: Bool
            init(block: NativeUIBlock, compact: Bool) { self.block = block; self.compact = compact }
        }

        @MainActor private final class InlineRecorder {
            weak var marker: UIView?
            var appearances = 0
            var disappearances = 0
        }

        private struct InlineFixture: View {
            let control: InlineControl
            let recorder: InlineRecorder
            var body: some View {
                NativeUIEmbeddedImage(block: control.block, presentationMode: control.compact ? .compact : .expanded)
                    .frame(width: 160, height: 120)
                    .background(Color.white)
                    .background(InlineMarker(recorder: recorder))
                    .onAppear { recorder.appearances += 1 }
                    .onDisappear { recorder.disappearances += 1 }
                    .padding(32)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .preferredColorScheme(.light)
                    .environment(\.dynamicTypeSize, .large)
            }
        }

        @MainActor @Observable
        fileprivate final class InlineExpansionControl {
            var block: NativeUIBlock
            let modern: Bool
            init(block: NativeUIBlock, modern: Bool) { self.block = block; self.modern = modern }
        }

        private struct InlineExpansionFixture: View {
            let control: InlineExpansionControl
            let recorder: InlineRecorder
            var body: some View {
                Group {
                    if control.modern {
                        ModernNativeToolResultRenderer(blocks: [control.block], onLaunchRequest: nil)
                    } else {
                        NativeUIToolResultContainer(blocks: [control.block], temporaryRecord: false,
                            containerWidth: 300, onLaunchRequest: nil)
                    }
                }
                .frame(width: 300)
                .background(InlineMarker(recorder: recorder))
                .onAppear { recorder.appearances += 1 }
                .onDisappear { recorder.disappearances += 1 }
                .padding(16)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .preferredColorScheme(.light)
                .environment(\.dynamicTypeSize, .large)
            }
        }

        private struct InlineMarker: UIViewRepresentable {
            let recorder: InlineRecorder
            func makeUIView(context: Context) -> UIView {
                let view = UIView(); view.isUserInteractionEnabled = false
                view.accessibilityElementsHidden = true; recorder.marker = view
                return view
            }
            func updateUIView(_ view: UIView, context: Context) { recorder.marker = view }
        }

        private func withInlineHost(_ control: InlineControl,
            operation: @MainActor (InlineHost<InlineFixture>) async throws -> Void) async throws {
            let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
                .first { $0.activationState == .foregroundActive }, "The original App test host needs a foreground scene")
            let recorder = InlineRecorder()
            let host = InlineHost(rootView: InlineFixture(control: control, recorder: recorder), recorder: recorder, scene: scene)
            defer { host.close() }
            try await operation(host)
        }

        private func withInlineExpansionHost(_ control: InlineExpansionControl,
            operation: @MainActor (InlineHost<InlineExpansionFixture>) async throws -> Void) async throws {
            let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
                .first { $0.activationState == .foregroundActive }, "The original App test host needs a foreground scene")
            let recorder = InlineRecorder()
            let host = InlineHost(rootView: InlineExpansionFixture(control: control, recorder: recorder), recorder: recorder, scene: scene)
            defer { host.close() }
            do {
                try await operation(host)
                try await host.dismissPresentationForCleanup()
            } catch {
                try? await host.dismissPresentationForCleanup()
                throw error
            }
        }

        @MainActor private final class InlineHost<Content: View> {
            let recorder: InlineRecorder
            let window: UIWindow
            let container = UIViewController()
            let controller: UIHostingController<Content>
            let previousKeyWindow: UIWindow?

            init(rootView: Content, recorder: InlineRecorder, scene: UIWindowScene) {
                self.recorder = recorder
                previousKeyWindow = scene.windows.first { $0.isKeyWindow }
                window = UIWindow(windowScene: scene); window.frame = scene.coordinateSpace.bounds
                controller = UIHostingController(rootView: rootView)
                window.backgroundColor = .white; container.view.backgroundColor = .white
                controller.view.backgroundColor = .white
                window.rootViewController = container; window.makeKeyAndVisible(); attach()
            }

            func attach() {
                guard controller.parent == nil else { return }
                container.addChild(controller); controller.beginAppearanceTransition(true, animated: false)
                controller.view.frame = container.view.bounds
                controller.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
                container.view.addSubview(controller.view); controller.didMove(toParent: container)
                controller.endAppearanceTransition(); window.layoutIfNeeded()
            }

            func detach() {
                guard controller.parent === container else { return }
                controller.willMove(toParent: nil); controller.beginAppearanceTransition(false, animated: false)
                controller.view.removeFromSuperview(); controller.removeFromParent(); controller.endAppearanceTransition()
            }

            func close() {
                detach(); window.isHidden = true; window.rootViewController = nil; previousKeyWindow?.makeKey()
            }

            func waitUntil(_ predicate: () throws -> Bool) async throws {
                let deadline = ContinuousClock().now.advanced(by: .seconds(3))
                while try !predicate() {
                    try #require(ContinuousClock().now < deadline, "The required original native state did not occur")
                    try await Task.sleep(for: .milliseconds(12))
                }
            }

            func waitFor(_ color: InlineColor) async throws {
                try await waitUntil { recorder.marker?.window === window }
                try await waitUntil { try sampleMatches(color) }
            }

            func requireStable(_ color: InlineColor, for duration: Duration) async throws {
                let deadline = ContinuousClock().now.advanced(by: duration)
                repeat {
                    try #require(try sampleMatches(color), "A different original image source became visible")
                    try await Task.sleep(for: .milliseconds(12))
                } while ContinuousClock().now < deadline
            }

            func hasLabel(_ label: String) -> Bool {
                var visited = Set<ObjectIdentifier>()
                func contains(_ value: NSObject) -> Bool {
                    guard visited.insert(ObjectIdentifier(value)).inserted else { return false }
                    if value.accessibilityLabel == label { return true }
                    if let view = value as? UIView, view.subviews.contains(where: { contains($0) }) { return true }
                    for item in value.accessibilityElements ?? [] {
                        if let object = item as? NSObject, contains(object) { return true }
                    }
                    return false
                }
                window.layoutIfNeeded(); controller.view.layoutIfNeeded()
                return contains(controller.view)
            }

            var presentation: UIViewController? {
                container.presentedViewController ?? controller.presentedViewController
            }

            func dismissPresentationForCleanup() async throws {
                guard let presented = presentation else { return }
                presented.dismiss(animated: false)
                try await waitUntil { presented.presentingViewController == nil && presentation == nil }
            }

            func accessibilityObjects(in root: UIView) -> [NSObject] {
                var visited = Set<ObjectIdentifier>()
                var result: [NSObject] = []
                func visit(_ object: NSObject) {
                    guard visited.insert(ObjectIdentifier(object)).inserted else { return }
                    result.append(object)
                    if let view = object as? UIView { view.subviews.forEach { visit($0) } }
                    for value in object.accessibilityElements ?? [] {
                        if let child = value as? NSObject { visit(child) }
                    }
                    for value in object.automationElements ?? [] {
                        if let child = value as? NSObject { visit(child) }
                    }
                    let count = object.accessibilityElementCount()
                    if count > 0 && count < 10_000 {
                        for index in 0..<count {
                            if let child = object.accessibilityElement(at: index) as? NSObject { visit(child) }
                        }
                    }
                }
                window.layoutIfNeeded(); root.layoutIfNeeded(); visit(root)
                return result
            }

            func buttons(in root: UIView) -> [NSObject] {
                accessibilityObjects(in: root).filter {
                    $0.isAccessibilityElement && $0.accessibilityTraits.contains(.button)
                }
            }

            func imageMatches(_ color: InlineColor, label: String, in root: UIView) throws -> Bool {
                let screen = try #require(window.windowScene?.screen)
                let candidates = accessibilityObjects(in: root).filter {
                    $0.accessibilityTraits.contains(.image) && $0.accessibilityLabel == label
                        && $0.accessibilityFrame.width >= 96 && $0.accessibilityFrame.height >= 72
                }
                guard candidates.count == 1, let image = candidates.first else { return false }
                let rect = window.convert(image.accessibilityFrame, from: screen.coordinateSpace)
                try #require(root.window === window && [rect.minX, rect.minY, rect.width, rect.height].allSatisfy { $0.isFinite }
                    && rect.width >= 96 && rect.height >= 72 && window.bounds.contains(rect))
                return try sampleMatches(color, in: rect)
            }

            func sampleMatches(_ color: InlineColor) throws -> Bool {
                try #require(!window.isHidden && window.isKeyWindow && window.alpha > 0
                    && window.windowScene?.activationState == .foregroundActive && controller.view.window === window)
                window.layoutIfNeeded(); controller.view.layoutIfNeeded()
                let marker = try #require(recorder.marker)
                let rect = marker.convert(marker.bounds, to: window)
                try #require(marker.window === window && [rect.minX, rect.minY, rect.width, rect.height].allSatisfy { $0.isFinite }
                    && rect.width >= 160 && rect.height >= 120 && window.bounds.contains(rect))
                return try sampleMatches(color, in: rect)
            }

            private func sampleMatches(_ color: InlineColor, in rect: CGRect) throws -> Bool {
                try #require(!window.isHidden && window.isKeyWindow && window.alpha > 0
                    && window.windowScene?.activationState == .foregroundActive && controller.view.window === window)
                window.layoutIfNeeded(); controller.view.layoutIfNeeded()
                let format = UIGraphicsImageRendererFormat(); format.scale = 1
                format.opaque = true; format.preferredRange = .standard
                var complete = false
                let image = UIGraphicsImageRenderer(size: window.bounds.size, format: format).image { _ in
                    complete = window.drawHierarchy(in: CGRect(origin: .zero, size: window.bounds.size), afterScreenUpdates: true)
                }
                try #require(complete && image.scale == 1)
                let bitmap = try #require(image.cgImage)
                let bounds = CGRect(x: 0, y: 0, width: CGFloat(bitmap.width), height: CGFloat(bitmap.height))
                let points = [CGPoint(x: rect.midX, y: rect.midY), CGPoint(x: rect.midX - 24, y: rect.midY),
                    CGPoint(x: rect.midX + 24, y: rect.midY), CGPoint(x: rect.midX, y: rect.midY - 24),
                    CGPoint(x: rect.midX, y: rect.midY + 24)]
                let colorSpace = try #require(CGColorSpace(name: CGColorSpace.sRGB))
                for point in points {
                    let pixelRect = CGRect(x: (point.x - window.bounds.minX).rounded(.down),
                        y: (point.y - window.bounds.minY).rounded(.down), width: 1, height: 1)
                    try #require(bounds.contains(pixelRect))
                    let pixel = try #require(bitmap.cropping(to: pixelRect))
                    try #require(pixel.width == 1 && pixel.height == 1)
                    var rgba = [UInt8](repeating: 0, count: 4)
                    try rgba.withUnsafeMutableBytes { storage in
                        let context = try #require(CGContext(data: storage.baseAddress, width: 1, height: 1,
                            bitsPerComponent: 8, bytesPerRow: 4, space: colorSpace,
                            bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue))
                        context.draw(pixel, in: CGRect(x: 0, y: 0, width: 1, height: 1))
                    }
                    guard rgba[3] > 240 else { return false }
                    let r = Int(rgba[0]), g = Int(rgba[1]), b = Int(rgba[2])
                    switch color {
                    case .red: if !(r > g + 80 && r > b + 80) { return false }
                    case .blue: if !(b > r + 80 && b > g + 80) { return false }
                    case .white: if min(r, min(g, b)) < 240 { return false }
                    }
                }
                return true
            }
        }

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
