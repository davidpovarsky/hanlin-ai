import Foundation
import ImageIO
import UIKit
import UniformTypeIdentifiers

struct NativeUIImagePreviewData: Sendable {
    /// Raw thumbnail pixels encoded with orientation 1. UIKit receives the
    /// effective native-analysis orientation separately, exactly once.
    let rawPNG: Data
    let orientation: Int
    let rawPixelWidth: Int
    let rawPixelHeight: Int

    @MainActor
    func image() throws -> UIImage {
        guard let pixels = UIImage(data: rawPNG)?.cgImage,
              let orientation = NativeUIImagePreviewDecoder.uiOrientation(orientation) else {
            throw NativeUIImagePreviewDecoder.Failure.invalidImage
        }
        return UIImage(cgImage: pixels, scale: 1, orientation: orientation)
    }
}

/// Presentation downsampling over an already authorized file or the historical
/// inline MCP image envelope. It neither grants file access nor invokes Vision.
enum NativeUIImagePreviewDecoder {
    enum Failure: Error, Equatable, Sendable {
        case invalidImage, sourceMismatch, invalidPreviewSize
        case invalidDataURI, inputTooLarge, unsupportedImageType, imageDimensionsExceeded
    }

    // These bounds apply only to the legacy imageURL data-URI display fallback.
    // They do not change native-analysis or explicit embedded-image policy.
    nonisolated private static let inlineByteLimit = 4 * 1_024 * 1_024
    nonisolated private static let inlineHeaderLimit = 256
    nonisolated private static let inlinePixelLimit = 20_000_000
    nonisolated private static let inlineDimensionLimit = 20_000
    nonisolated private static let inlinePreviewDimension = 2_048

    @concurrent
    static func read(_ url: URL, source: NativeUIImageAnalysis.Source,
                     maximumPixelDimension: Int) async throws -> NativeUIImagePreviewData {
        try Task.checkCancellation()
        guard source.isValid && url.isFileURL else { throw Failure.invalidImage }
        guard maximumPixelDimension > 0 else { throw Failure.invalidPreviewSize }
        guard let input = CGImageSourceCreateWithURL(url as CFURL,
                [kCGImageSourceShouldCache: false] as CFDictionary),
              let metadata = CGImageSourceCopyPropertiesAtIndex(input, 0, nil) as? [CFString: Any],
              let width = (metadata[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue,
              let height = (metadata[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue else {
            throw Failure.invalidImage
        }
        guard width == source.originalPixelWidth && height == source.originalPixelHeight else {
            throw Failure.sourceMismatch
        }
        return try thumbnail(input, orientation: source.orientation,
            maximumPixelDimension: maximumPixelDimension)
    }

    @concurrent
    static func readLegacyDataURI(_ value: String) async throws -> NativeUIImagePreviewData {
        try Task.checkCancellation()
        let encodedLimit = 4 * ((inlineByteLimit + 2) / 3)
        let utf8 = value.utf8
        guard utf8.count <= inlineHeaderLimit + 1 + encodedLimit else { throw Failure.inputTooLarge }
        guard let comma = utf8.prefix(inlineHeaderLimit + 1).firstIndex(of: 44) else {
            throw Failure.invalidDataURI
        }
        let header = String(decoding: utf8[..<comma], as: UTF8.self)
        guard header.hasPrefix("data:image/"), header.hasSuffix(";base64") else {
            throw Failure.invalidDataURI
        }
        let mime = String(header.dropFirst(5).dropLast(7))
        let subtype = mime.dropFirst(6).utf8
        guard !subtype.isEmpty, subtype.allSatisfy({ byte in
            (65...90).contains(byte) || (97...122).contains(byte) || (48...57).contains(byte)
                || byte == 43 || byte == 45 || byte == 46 || byte == 95
        }) else { throw Failure.invalidDataURI }
        let rasterTypes: [UTType] = [.png, .jpeg, .gif, .tiff, .bmp, .heic, .heif, .webP]
        guard let declared = UTType(mimeType: mime), declared.isDeclared,
              rasterTypes.contains(where: { declared.conforms(to: $0) }) else {
            throw Failure.unsupportedImageType
        }
        let payload = utf8[utf8.index(after: comma)...]
        guard payload.count <= encodedLimit else { throw Failure.inputTooLarge }
        // Foundation's default decoding rejects whitespace, URL-safe variants
        // and other non-Base64 bytes. Never normalize or fetch this string as a URL.
        guard !payload.isEmpty,
              let bytes = Data(base64Encoded: String(decoding: payload, as: UTF8.self)) else {
            throw Failure.invalidDataURI
        }
        guard bytes.count <= inlineByteLimit else { throw Failure.inputTooLarge }
        try Task.checkCancellation()
        guard let input = CGImageSourceCreateWithData(bytes as CFData,
                [kCGImageSourceShouldCache: false] as CFDictionary),
              CGImageSourceGetCount(input) > 0,
              let identifier = CGImageSourceGetType(input), let actual = UTType(identifier as String) else {
            throw Failure.invalidImage
        }
        // ImageIO must recognize a compatible raster format, not just a claimed
        // image MIME. SVG, arbitrary UTTypes and mismatched declarations stay inert.
        guard actual.isDeclared, rasterTypes.contains(where: { actual.conforms(to: $0) }),
              actual.conforms(to: declared) else { throw Failure.unsupportedImageType }
        guard let metadata = CGImageSourceCopyPropertiesAtIndex(input, 0, nil) as? [CFString: Any],
              let width = metadata[kCGImagePropertyPixelWidth] as? NSNumber,
              let height = metadata[kCGImagePropertyPixelHeight] as? NSNumber else {
            throw Failure.invalidImage
        }
        let dimensions = [width.doubleValue, height.doubleValue]
        guard dimensions.allSatisfy({ $0.isFinite && $0 > 0 && $0.rounded() == $0 }) else {
            throw Failure.invalidImage
        }
        guard dimensions.allSatisfy({ $0 <= Double(inlineDimensionLimit) }) else {
            throw Failure.imageDimensionsExceeded
        }
        let pixelWidth = width.intValue, pixelHeight = height.intValue
        guard pixelWidth <= inlinePixelLimit / pixelHeight else { throw Failure.imageDimensionsExceeded }
        let orientation: Int
        if let metadataOrientation = metadata[kCGImagePropertyOrientation] {
            guard let number = metadataOrientation as? NSNumber,
                  number.doubleValue.isFinite, number.doubleValue.rounded() == number.doubleValue,
                  (1...8).contains(number.intValue) else { throw Failure.invalidImage }
            orientation = number.intValue
        } else { orientation = 1 }
        try Task.checkCancellation()
        return try thumbnail(input, orientation: orientation, maximumPixelDimension: inlinePreviewDimension)
    }

    nonisolated private static func thumbnail(_ input: CGImageSource, orientation: Int,
        maximumPixelDimension: Int) throws -> NativeUIImagePreviewData {
        // Apple documents that true applies metadata orientation/aspect transforms.
        // False is essential: the effective request orientation can override EXIF.
        // https://developer.apple.com/documentation/imageio/kcgimagesourcecreatethumbnailwithtransform
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: false,
            kCGImageSourceThumbnailMaxPixelSize: maximumPixelDimension,
            kCGImageSourceShouldCacheImmediately: true
        ]
        guard let raw = CGImageSourceCreateThumbnailAtIndex(input, 0, options as CFDictionary) else {
            throw Failure.invalidImage
        }
        try Task.checkCancellation()
        let bytes = NSMutableData()
        guard let output = CGImageDestinationCreateWithData(bytes, UTType.png.identifier as CFString, 1, nil) else {
            throw Failure.invalidImage
        }
        CGImageDestinationAddImage(output, raw, [kCGImagePropertyOrientation: 1] as CFDictionary)
        guard CGImageDestinationFinalize(output) else { throw Failure.invalidImage }
        try Task.checkCancellation()
        return .init(rawPNG: bytes as Data, orientation: orientation,
            rawPixelWidth: raw.width, rawPixelHeight: raw.height)
    }

    @MainActor
    static func uiOrientation(_ exif: Int) -> UIImage.Orientation? {
        switch exif {
        case 1: .up
        case 2: .upMirrored
        case 3: .down
        case 4: .downMirrored
        case 5: .leftMirrored
        case 6: .right
        case 7: .rightMirrored
        case 8: .left
        default: nil
        }
    }
}
