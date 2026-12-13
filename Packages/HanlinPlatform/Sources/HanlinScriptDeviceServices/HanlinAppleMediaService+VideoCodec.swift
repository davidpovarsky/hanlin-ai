import Foundation
#if canImport(VideoToolbox) && !os(watchOS)
import VideoToolbox
import CoreMedia
import CoreFoundation
#endif

extension HanlinAppleMediaService {
    /// Queries the original VideoToolbox metadata only. It never creates a
    /// VTCompressionSession, encodes/decodes a frame, or opens an input/output.
    @concurrent
    public func executeVideoCodec(_ request: HanlinMediaVideoCodecRequest,
        limits: HanlinMediaVideoCodecLimits = .standard) async throws -> HanlinMediaVideoCodecResult {
        try Task.checkCancellation()
        try request.validate(limits: limits)
        #if canImport(VideoToolbox) && !os(watchOS)
        var projection = HanlinMediaVideoCodecProjection(limits: limits)
        var result = HanlinMediaVideoCodecResult(operation: request.operation, warnings: [])
        switch request.operation {
        case .encoders:
            let options: CFDictionary? = request.includeStandardDefinitionDVEncoders.map {
                [kVTVideoEncoderListOption_IncludeStandardDefinitionDVEncoders as String: $0] as CFDictionary
            }
            var native: CFArray?
            let status = VTCopyVideoEncoderList(options, &native)
            try Self.checkVideoCodecStatus(status, operation: "VTCopyVideoEncoderList")
            try Task.checkCancellation()
            guard let native else { throw HanlinMediaVideoCodecRequest.invalid("native_encoder_list_missing") }
            try projection.validateNativeCount(CFArrayGetCount(native))
            let array = native as NSArray
            let count = array.count
            var values: [HanlinMediaVideoEncoder] = []
            for index in 0..<min(count, request.effectiveMaximumResults(limits: limits)) {
                try Task.checkCancellation()
                guard let row = array[index] as? NSDictionary else {
                    throw HanlinMediaVideoCodecRequest.invalid("invalid_native_encoder_row")
                }
                values.append(try projection.encoder(row))
            }
            result.encoders = values
            result.nativeEncoderCount = count
            result.encodersTruncated = values.count < count
        case .encoderProperties:
            let codec = request.codecType!, width = request.width!, height = request.height!
            let specification: CFDictionary? = request.encoderID.map {
                [kVTVideoEncoderSpecification_EncoderID as String: $0] as CFDictionary
            }
            var encoderID: CFString?
            var native: CFDictionary?
            let status = VTCopySupportedPropertyDictionaryForEncoder(width: width, height: height, codecType: codec,
                encoderSpecification: specification, encoderIDOut: &encoderID, supportedPropertiesOut: &native)
            try Self.checkVideoCodecStatus(status, operation: "VTCopySupportedPropertyDictionaryForEncoder")
            try Task.checkCancellation()
            guard let native else { throw HanlinMediaVideoCodecRequest.invalid("native_property_dictionary_missing") }
            try projection.validateNativeCount(CFDictionaryGetCount(native))
            let dictionary = native as NSDictionary
            let keys = try projection.keys(dictionary).sorted()
            var properties: [HanlinMediaVideoEncoderProperty] = []
            for key in keys.prefix(request.effectiveMaximumResults(limits: limits)) {
                try Task.checkCancellation()
                guard let value = dictionary[key] as? NSDictionary else {
                    throw HanlinMediaVideoCodecRequest.invalid("invalid_native_property_dictionary")
                }
                properties.append(try projection.property(key: key, dictionary: value))
            }
            let selected = try encoderID.map { try projection.string($0 as String) }
            result.encoderProperties = .init(codecType: codec, fourCC: Self.videoCodecFourCC(codec),
                width: width, height: height, requestedEncoderID: request.encoderID,
                selectedEncoderID: selected, nativePropertyCount: keys.count,
                properties: properties, truncated: properties.count < keys.count)
            if let requested = request.encoderID, let selected, requested != selected {
                result.warnings.append("Apple returned an encoder identifier different from the explicitly requested identifier; both native identities are retained.")
            }
        case .hardwareDecode:
            var values: [HanlinMediaVideoHardwareDecode] = []
            for codec in request.codecTypes! {
                try Task.checkCancellation()
                let supported = VTIsHardwareDecodeSupported(codec)
                try Task.checkCancellation()
                values.append(.init(codecType: codec, fourCC: Self.videoCodecFourCC(codec),
                    hardwareDecodeSupported: supported))
            }
            result.hardwareDecode = values
        }
        try Task.checkCancellation()
        let encoded = try HanlinAppleJSONValueTransport.encodedDTOData(result)
        guard encoded.count <= limits.maximumResponseByteCount else {
            throw HanlinMediaVideoCodecRequest.invalid("response_byte_limit_exceeded")
        }
        try Task.checkCancellation()
        return result
        #else
        throw HanlinAppleMediaError.frameworkUnavailable
        #endif
    }

    static func videoCodecFourCC(_ value: UInt32) -> String? {
        let bytes = [UInt8((value >> 24) & 255), UInt8((value >> 16) & 255),
                     UInt8((value >> 8) & 255), UInt8(value & 255)]
        guard bytes.allSatisfy({ (32...126).contains($0) }) else { return nil }
        return String(bytes: bytes, encoding: .ascii)
    }

    #if canImport(VideoToolbox) && !os(watchOS)
    private static func checkVideoCodecStatus(_ status: OSStatus, operation: String) throws {
        guard status == noErr else {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(status),
                userInfo: [NSLocalizedDescriptionKey: operation + " failed with native OSStatus " + String(status) + "."])
        }
    }
    #endif
}

#if canImport(VideoToolbox) && !os(watchOS)
/// Bounded projection of Apple's documented dictionaries, not a CF/JSON parser.
/// Missing values remain missing. Unknown keys are retained by name; unsupported
/// scalar/list values explicitly carry their original CF type identifier.
struct HanlinMediaVideoCodecProjection {
    let limits: HanlinMediaVideoCodecLimits
    private(set) var projectedUTF8Bytes = 0

    mutating func string(_ value: String) throws -> String {
        let count = value.utf8.count
        guard count <= limits.maximumStringUTF8Bytes,
              count <= limits.maximumProjectedUTF8Bytes - projectedUTF8Bytes else {
            throw HanlinMediaVideoCodecRequest.invalid("native_text_projection_limit_exceeded")
        }
        projectedUTF8Bytes += count
        return value
    }

    func validateNativeCount(_ count: Int) throws {
        guard count >= 0, count <= limits.maximumNativeEntries else {
            throw HanlinMediaVideoCodecRequest.invalid("native_entry_limit_exceeded")
        }
    }

    mutating func keys(_ dictionary: NSDictionary) throws -> [String] {
        try validateNativeCount(dictionary.count)
        var keys: [String] = []
        for raw in dictionary.allKeys {
            guard let key = raw as? String else { throw HanlinMediaVideoCodecRequest.invalid("nonstring_native_key") }
            keys.append(try string(key))
        }
        return keys
    }

    mutating func number(_ value: NSNumber) throws -> HanlinMediaVideoNativeNumber {
        .init(numberString: try string(value.stringValue), numberObjCType: try string(String(cString: value.objCType)))
    }

    mutating func scalar(_ value: Any) throws -> HanlinMediaVideoCodecValue {
        let type = CFGetTypeID(value as CFTypeRef)
        if type == CFBooleanGetTypeID(), let value = value as? NSNumber {
            return .init(kind: .boolean, booleanValue: value.boolValue)
        }
        if type == CFNumberGetTypeID(), let value = value as? NSNumber {
            return .init(kind: .number, number: try number(value))
        }
        if type == CFStringGetTypeID(), let value = value as? String {
            return .init(kind: .string, stringValue: try string(value))
        }
        return .init(kind: .unsupported, unsupportedNativeTypeID: try string(String(type)))
    }

    mutating func optionalString(_ dictionary: NSDictionary, _ key: CFString,
        omissions: inout Set<String>) throws -> String? {
        guard let value = dictionary[key as String] else { return nil }
        guard let value = value as? String else { omissions.insert(key as String); return nil }
        return try string(value)
    }

    func optionalBool(_ dictionary: NSDictionary, _ key: CFString,
        omissions: inout Set<String>) -> Bool? {
        guard let raw = dictionary[key as String] else { return nil }
        guard CFGetTypeID(raw as CFTypeRef) == CFBooleanGetTypeID(), let number = raw as? NSNumber else {
            omissions.insert(key as String); return nil
        }
        return number.boolValue
    }

    mutating func optionalNumber(_ dictionary: NSDictionary, _ key: CFString,
        omissions: inout Set<String>) throws -> HanlinMediaVideoNativeNumber? {
        guard let raw = dictionary[key as String] else { return nil }
        guard CFGetTypeID(raw as CFTypeRef) == CFNumberGetTypeID(), let value = raw as? NSNumber else {
            omissions.insert(key as String); return nil
        }
        return try number(value)
    }

    mutating func encoder(_ dictionary: NSDictionary) throws -> HanlinMediaVideoEncoder {
        let nativeKeys = try keys(dictionary)
        let supported: Set<String> = [kVTVideoEncoderList_CodecType, kVTVideoEncoderList_EncoderID,
            kVTVideoEncoderList_CodecName, kVTVideoEncoderList_EncoderName, kVTVideoEncoderList_DisplayName,
            kVTVideoEncoderList_GPURegistryID, kVTVideoEncoderList_PerformanceRating, kVTVideoEncoderList_QualityRating,
            kVTVideoEncoderList_IsHardwareAccelerated, kVTVideoEncoderList_InstanceLimit,
            kVTVideoEncoderList_SupportsFrameReordering, kVTVideoEncoderList_SupportedSelectionProperties].map { $0 as String }.reduce(into: []) { $0.insert($1) }
        var omissions = Set(nativeKeys).subtracting(supported)
        guard let number = dictionary[kVTVideoEncoderList_CodecType as String] as? NSNumber,
              CFGetTypeID(number) == CFNumberGetTypeID() else {
            throw HanlinMediaVideoCodecRequest.invalid("native_codec_type_missing")
        }
        let exact = number.doubleValue // Every UInt32 is exactly representable here.
        guard exact.isFinite, exact >= 0, exact <= Double(UInt32.max), exact.rounded(.towardZero) == exact,
              let identifier = try optionalString(dictionary, kVTVideoEncoderList_EncoderID, omissions: &omissions),
              !identifier.isEmpty else { throw HanlinMediaVideoCodecRequest.invalid("invalid_native_encoder_identity") }
        let codec = UInt32(exact)
        var result = HanlinMediaVideoEncoder(codecType: codec,
            fourCC: HanlinAppleMediaService.videoCodecFourCC(codec), encoderID: identifier, unprojectedNativeKeys: [])
        result.codecName = try optionalString(dictionary, kVTVideoEncoderList_CodecName, omissions: &omissions)
        result.encoderName = try optionalString(dictionary, kVTVideoEncoderList_EncoderName, omissions: &omissions)
        result.displayName = try optionalString(dictionary, kVTVideoEncoderList_DisplayName, omissions: &omissions)
        result.gpuRegistryID = try optionalNumber(dictionary, kVTVideoEncoderList_GPURegistryID, omissions: &omissions)
        result.performanceRating = try optionalNumber(dictionary, kVTVideoEncoderList_PerformanceRating, omissions: &omissions)
        result.qualityRating = try optionalNumber(dictionary, kVTVideoEncoderList_QualityRating, omissions: &omissions)
        result.hardwareAccelerated = optionalBool(dictionary, kVTVideoEncoderList_IsHardwareAccelerated, omissions: &omissions)
        result.hasInstanceLimit = optionalBool(dictionary, kVTVideoEncoderList_InstanceLimit, omissions: &omissions)
        result.supportsFrameReordering = optionalBool(dictionary, kVTVideoEncoderList_SupportsFrameReordering, omissions: &omissions)
        if let selection = dictionary[kVTVideoEncoderList_SupportedSelectionProperties as String] {
            if let selection = selection as? NSDictionary { result.supportedSelectionPropertyKeys = try keys(selection).sorted() }
            // Values in this selection subset are not a replacement for the
            // explicit size-qualified native property query.
            omissions.insert(kVTVideoEncoderList_SupportedSelectionProperties as String)
        }
        result.unprojectedNativeKeys = omissions.sorted()
        return result
    }

    mutating func property(key: String, dictionary: NSDictionary) throws -> HanlinMediaVideoEncoderProperty {
        let nativeKeys = try keys(dictionary)
        let supported: Set<String> = [kVTPropertyTypeKey, kVTPropertyReadWriteStatusKey,
            kVTPropertyShouldBeSerializedKey, kVTPropertySupportedValueMinimumKey,
            kVTPropertySupportedValueMaximumKey, kVTPropertySupportedValueListKey,
            kVTPropertyDocumentationKey].map { $0 as String }.reduce(into: []) { $0.insert($1) }
        var omissions = Set(nativeKeys).subtracting(supported)
        var value = HanlinMediaVideoEncoderProperty(key: key, unprojectedNativeKeys: [])
        value.nativeType = try optionalString(dictionary, kVTPropertyTypeKey, omissions: &omissions)
        value.readWriteStatus = try optionalString(dictionary, kVTPropertyReadWriteStatusKey, omissions: &omissions)
        value.shouldBeSerialized = optionalBool(dictionary, kVTPropertyShouldBeSerializedKey, omissions: &omissions)
        if let raw = dictionary[kVTPropertySupportedValueMinimumKey as String] { value.minimum = try scalar(raw) }
        if let raw = dictionary[kVTPropertySupportedValueMaximumKey as String] { value.maximum = try scalar(raw) }
        if let raw = dictionary[kVTPropertySupportedValueListKey as String] {
            if let array = raw as? NSArray {
                guard array.count <= limits.maximumPropertyValues else {
                    throw HanlinMediaVideoCodecRequest.invalid("native_property_value_limit_exceeded")
                }
                var values: [HanlinMediaVideoCodecValue] = []
                for element in array { try Task.checkCancellation(); values.append(try scalar(element)) }
                value.supportedValues = values
            } else { omissions.insert(kVTPropertySupportedValueListKey as String) }
        }
        value.documentation = try optionalString(dictionary, kVTPropertyDocumentationKey, omissions: &omissions)
        value.unprojectedNativeKeys = omissions.sorted()
        return value
    }
}
#endif
