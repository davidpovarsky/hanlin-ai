import Foundation
import HanlinPlatformContracts
#if canImport(CoreImage) && canImport(ImageIO) && canImport(CoreText) && canImport(Darwin)
import CoreImage
import CoreGraphics
import ImageIO

extension HanlinAppleImageService {
    static func properties(_ source: CGImageSource, index: Int) throws -> [String: Any] {
        guard index >= 0, index < CGImageSourceGetCount(source),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [String: Any] else {
            throw HanlinImageOperationRequest.invalid("frame_index_or_properties_unavailable")
        }
        return properties
    }
    static func imageInfo(_ source: CGImageSource, index: Int, properties: [String: Any]) throws -> HanlinAppleImageInfo {
        guard let type = CGImageSourceGetType(source),
              let width = (properties[kCGImagePropertyPixelWidth as String] as? NSNumber)?.intValue,
              let height = (properties[kCGImagePropertyPixelHeight as String] as? NSNumber)?.intValue,
              width > 0, height > 0 else { throw HanlinImageOperationRequest.invalid("pixel_dimensions_unavailable") }
        let orientation = (properties[kCGImagePropertyOrientation as String] as? NSNumber)?.intValue ?? 1
        guard (1...8).contains(orientation) else { throw HanlinImageOperationRequest.invalid("unsupported_orientation_metadata") }
        return .init(typeIdentifier: type as String, imageCount: CGImageSourceGetCount(source), imageIndex: index,
            pixelWidth: width, pixelHeight: height, orientation: orientation,
            hasAlpha: (properties[kCGImagePropertyHasAlpha as String] as? NSNumber)?.boolValue ?? false,
            properties: try nativeValue(properties))
    }

    /// Preserve native types using the existing shared value contract. Do not
    /// stringify numbers or drop binary MakerNote/ICC metadata into JSON text.
    static func nativeValue(_ value: Any) throws -> HanlinValue {
        if let value = value as? NSNumber {
            if CFGetTypeID(value) == CFBooleanGetTypeID() { return .bool(value.boolValue) }
            let type = String(cString: value.objCType)
            if type == "f" || type == "d" { return try .finiteNumber(value.doubleValue) }
            guard let exact = Int64(value.stringValue) else { throw HanlinImageOperationRequest.invalid("metadata_integer_out_of_range") }
            return .integer(exact)
        }
        if let value = value as? String { return .string(value) }
        if let value = value as? Data { return .data(value) }
        if let value = value as? [String: Any] {
            return try .object(.init(uniqueMembers: value.map { (key: $0.key, value: try nativeValue($0.value)) }))
        }
        if let value = value as? [Any] { return try .array(value.map(nativeValue)) }
        if value is NSNull { return .null }
        throw HanlinImageOperationRequest.invalid("unsupported_native_metadata_value")
    }

    static func outputProperties(_ original: [String: Any], changes: HanlinAppleImageMetadataChanges?,
                                 width: Int, height: Int) -> [String: Any] {
        var properties = changes?.preserveSource == false ? [:] : original
        // The renderer owns pixel geometry and output color encoding. Stale
        // source orientation/profile labels must never rotate or mislabel it.
        properties[kCGImagePropertyOrientation as String] = 1
        properties[kCGImagePropertyPixelWidth as String] = width
        properties[kCGImagePropertyPixelHeight as String] = height
        properties.removeValue(forKey: kCGImagePropertyProfileName as String)
        properties.removeValue(forKey: kCGImagePropertyThumbnailImages as String)
        properties.removeValue(forKey: kCGImagePropertyDepth as String)
        properties.removeValue(forKey: kCGImagePropertyColorModel as String)
        properties.removeValue(forKey: kCGImagePropertyHasAlpha as String)
        var tiff = properties[kCGImagePropertyTIFFDictionary as String] as? [String: Any] ?? [:]
        tiff[kCGImagePropertyTIFFOrientation as String] = 1
        if let value = changes?.imageDescription { tiff[kCGImagePropertyTIFFImageDescription as String] = value }
        if let value = changes?.artist { tiff[kCGImagePropertyTIFFArtist as String] = value }
        if let value = changes?.copyright { tiff[kCGImagePropertyTIFFCopyright as String] = value }
        var exif = properties[kCGImagePropertyExifDictionary as String] as? [String: Any] ?? [:]
        exif[kCGImagePropertyExifPixelXDimension as String] = width
        exif[kCGImagePropertyExifPixelYDimension as String] = height
        if let value = changes?.dateTimeOriginal { exif[kCGImagePropertyExifDateTimeOriginal as String] = value }
        if let value = changes?.userComment { exif[kCGImagePropertyExifUserComment as String] = value }
        if let dpi = changes?.dpi {
            properties[kCGImagePropertyDPIWidth as String] = dpi
            properties[kCGImagePropertyDPIHeight as String] = dpi
            tiff[kCGImagePropertyTIFFXResolution as String] = dpi
            tiff[kCGImagePropertyTIFFYResolution as String] = dpi
            tiff[kCGImagePropertyTIFFResolutionUnit as String] = 2
        }
        properties[kCGImagePropertyTIFFDictionary as String] = tiff
        properties[kCGImagePropertyExifDictionary as String] = exif
        if changes?.removeLocation == true {
            properties.removeValue(forKey: kCGImagePropertyGPSDictionary as String)
            // Location can also occur in IPTC fields; remove the complete
            // native IPTC dictionary only on this explicit privacy request.
            properties.removeValue(forKey: kCGImagePropertyIPTCDictionary as String)
        }
        return properties
    }
}
#endif
