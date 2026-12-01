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

/// Presentation downsampling over a URL already issued by the original file
/// resolver. It neither grants file access nor invokes or duplicates Vision.
enum NativeUIImagePreviewDecoder {
    enum Failure: Error, Equatable, Sendable {
        case invalidImage, sourceMismatch, invalidPreviewSize
    }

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
        return .init(rawPNG: bytes as Data, orientation: source.orientation,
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
