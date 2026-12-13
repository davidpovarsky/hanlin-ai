import Foundation
import HanlinPlatformContracts

public enum HanlinMediaVideoCodecOperation: String, Codable, CaseIterable, Sendable {
    case encoders = "video_encoders"
    case encoderProperties = "video_encoder_properties"
    case hardwareDecode = "video_hardware_decode"

    public var requestKeys: Set<String> {
        switch self {
        case .encoders: ["operation", "includeStandardDefinitionDVEncoders", "maximumResults"]
        case .encoderProperties: ["operation", "codecType", "width", "height", "encoderID", "maximumResults"]
        case .hardwareDecode: ["operation", "codecTypes"]
        }
    }
}

/// Trusted Swift admission and projection policy. It is never decoded from JSON.
/// These ceilings are not claims about native codec/size support. Apple's query
/// can allocate its own metadata before this caller bounds the returned projection.
public struct HanlinMediaVideoCodecLimits: Sendable, Equatable {
    public var maximumRequestByteCount: Int
    public var maximumCodecTypes: Int
    public var maximumResults: Int
    public var maximumNativeEntries: Int
    public var maximumDimension: Int32
    public var maximumPixelCount: Int64
    public var maximumStringUTF8Bytes: Int
    public var maximumProjectedUTF8Bytes: Int
    public var maximumPropertyValues: Int
    public var maximumResponseByteCount: Int

    public static let standard = Self()

    public init(maximumRequestByteCount: Int = 65_536, maximumCodecTypes: Int = 64,
                maximumResults: Int = 512, maximumNativeEntries: Int = 4_096,
                maximumDimension: Int32 = 8_192, maximumPixelCount: Int64 = 33_554_432,
                maximumStringUTF8Bytes: Int = 16_384, maximumProjectedUTF8Bytes: Int = 1_048_576,
                maximumPropertyValues: Int = 1_024, maximumResponseByteCount: Int = 2_097_152) {
        self.maximumRequestByteCount = maximumRequestByteCount
        self.maximumCodecTypes = maximumCodecTypes
        self.maximumResults = maximumResults
        self.maximumNativeEntries = maximumNativeEntries
        self.maximumDimension = maximumDimension
        self.maximumPixelCount = maximumPixelCount
        self.maximumStringUTF8Bytes = maximumStringUTF8Bytes
        self.maximumProjectedUTF8Bytes = maximumProjectedUTF8Bytes
        self.maximumPropertyValues = maximumPropertyValues
        self.maximumResponseByteCount = maximumResponseByteCount
    }

    public func validate() throws {
        guard [maximumRequestByteCount, maximumCodecTypes, maximumResults, maximumNativeEntries,
               maximumStringUTF8Bytes, maximumProjectedUTF8Bytes, maximumPropertyValues,
               maximumResponseByteCount].allSatisfy({ $0 > 0 }),
              maximumDimension > 0, maximumPixelCount > 0,
              maximumResults <= maximumNativeEntries,
              maximumStringUTF8Bytes <= maximumProjectedUTF8Bytes else {
            throw HanlinMediaVideoCodecRequest.invalid("invalid_trusted_limits")
        }
    }

    /// The original Host can call this same public policy before Data allocation.
    public func validateWireByteCount(_ count: Int) throws {
        try validate()
        guard count >= 0, count <= maximumRequestByteCount else {
            throw HanlinMediaVideoCodecRequest.invalid("request_byte_limit_exceeded")
        }
    }
}

public struct HanlinMediaVideoCodecRequest: Codable, Sendable, Equatable {
    public var operation: HanlinMediaVideoCodecOperation
    public var includeStandardDefinitionDVEncoders: Bool?
    public var maximumResults: Int?
    public var codecType: UInt32?
    public var codecTypes: [UInt32]?
    public var width: Int32?
    public var height: Int32?
    public var encoderID: String?

    public init(operation: HanlinMediaVideoCodecOperation) { self.operation = operation }

    public static func decode(_ json: String, limits: HanlinMediaVideoCodecLimits = .standard) throws -> Self {
        try limits.validateWireByteCount(json.utf8.count)
        let data = Data(json.utf8)
        let value = try HanlinJSONValue.decodeCanonicalJSON(data, limits: .unbounded)
        guard case let .object(object) = value,
              case let .string(raw)? = object["operation"],
              let operation = HanlinMediaVideoCodecOperation(rawValue: raw) else {
            throw invalid("operation_required")
        }
        guard Set(object.keys).isSubset(of: operation.requestKeys),
              object.values.allSatisfy({ $0 != .null }) else {
            throw invalid("unknown_null_or_inapplicable_field")
        }
        let result = try HanlinAppleJSONValueTransport.decodedDTOData(Self.self, from: data)
        try result.validate(limits: limits)
        return result
    }

    public func validate(limits: HanlinMediaVideoCodecLimits = .standard) throws {
        try limits.validate()
        if let encoderID {
            guard !encoderID.isEmpty, encoderID.utf8.count <= limits.maximumStringUTF8Bytes else {
                throw Self.invalid("invalid_encoder_identifier")
            }
        }
        if let maximumResults {
            guard maximumResults > 0, maximumResults <= limits.maximumResults else {
                throw Self.invalid("result_count_limit_exceeded")
            }
        }
        if let codecTypes {
            guard !codecTypes.isEmpty, codecTypes.count <= limits.maximumCodecTypes else {
                throw Self.invalid("codec_count_limit_exceeded")
            }
            guard Set(codecTypes).count == codecTypes.count else { throw Self.invalid("duplicate_codec_type") }
        }
        switch operation {
        case .encoders:
            guard codecType == nil, codecTypes == nil, width == nil, height == nil, encoderID == nil else {
                throw Self.invalid("inapplicable_encoder_list_field")
            }
        case .encoderProperties:
            guard codecType != nil, codecTypes == nil, includeStandardDefinitionDVEncoders == nil,
                  let width, let height, width > 0, height > 0,
                  width <= limits.maximumDimension, height <= limits.maximumDimension else {
                throw Self.invalid("explicit_codec_and_bounded_dimensions_required")
            }
            let pixels = Int64(width).multipliedReportingOverflow(by: Int64(height))
            guard !pixels.overflow, pixels.partialValue <= limits.maximumPixelCount else {
                throw Self.invalid("pixel_limit_exceeded")
            }
        case .hardwareDecode:
            guard codecTypes != nil, codecType == nil, width == nil, height == nil, encoderID == nil,
                  includeStandardDefinitionDVEncoders == nil, maximumResults == nil else {
                throw Self.invalid("explicit_codec_types_required")
            }
        }
        // Every variable collection/string is bounded above before serialization.
        let wire = try HanlinAppleJSONValueTransport.encodedDTOData(self)
        try limits.validateWireByteCount(wire.count)
    }

    public func effectiveMaximumResults(limits: HanlinMediaVideoCodecLimits = .standard) -> Int {
        maximumResults ?? min(128, limits.maximumResults)
    }

    static func invalid(_ reason: String) -> HanlinAppleDeviceServiceError {
        HanlinMediaRequest.invalid("video_codec_" + reason)
    }
}

/// Decimal text and the native Objective-C numeric representation retain UInt64
/// values and non-finite native numbers without converting them to JSON doubles.
public struct HanlinMediaVideoNativeNumber: Codable, Sendable, Equatable {
    public var numberString: String
    public var numberObjCType: String
}

/// Only documented scalar property values are projected. A future unsupported
/// CF value has an explicit native type ID, never an invented string/value.
public struct HanlinMediaVideoCodecValue: Codable, Sendable, Equatable {
    public enum Kind: String, Codable, CaseIterable, Sendable { case string, boolean, number, unsupported }
    public var kind: Kind
    public var stringValue: String?
    public var booleanValue: Bool?
    public var number: HanlinMediaVideoNativeNumber?
    public var unsupportedNativeTypeID: String?
}

public struct HanlinMediaVideoEncoder: Codable, Sendable, Equatable {
    public var codecType: UInt32
    public var fourCC: String?
    public var encoderID: String
    public var codecName: String?
    public var encoderName: String?
    public var displayName: String?
    public var gpuRegistryID: HanlinMediaVideoNativeNumber?
    public var performanceRating: HanlinMediaVideoNativeNumber?
    public var qualityRating: HanlinMediaVideoNativeNumber?
    public var hardwareAccelerated: Bool?
    public var hasInstanceLimit: Bool?
    public var supportsFrameReordering: Bool?
    public var supportedSelectionPropertyKeys: [String]?
    public var unprojectedNativeKeys: [String]
}

public struct HanlinMediaVideoEncoderProperty: Codable, Sendable, Equatable {
    public var key: String
    public var nativeType: String?
    public var readWriteStatus: String?
    public var shouldBeSerialized: Bool?
    public var minimum: HanlinMediaVideoCodecValue?
    public var maximum: HanlinMediaVideoCodecValue?
    public var supportedValues: [HanlinMediaVideoCodecValue]?
    public var documentation: String?
    public var unprojectedNativeKeys: [String]
}

public struct HanlinMediaVideoEncoderProperties: Codable, Sendable, Equatable {
    public var codecType: UInt32
    public var fourCC: String?
    public var width: Int32
    public var height: Int32
    public var requestedEncoderID: String?
    public var selectedEncoderID: String?
    public var nativePropertyCount: Int
    public var properties: [HanlinMediaVideoEncoderProperty]
    public var truncated: Bool
}

public struct HanlinMediaVideoHardwareDecode: Codable, Sendable, Equatable {
    public var codecType: UInt32
    public var fourCC: String?
    public var hardwareDecodeSupported: Bool
}

public struct HanlinMediaVideoCodecResult: Codable, Sendable, Equatable {
    public var operation: HanlinMediaVideoCodecOperation
    public var encoders: [HanlinMediaVideoEncoder]?
    public var nativeEncoderCount: Int?
    public var encodersTruncated: Bool?
    public var encoderProperties: HanlinMediaVideoEncoderProperties?
    public var hardwareDecode: [HanlinMediaVideoHardwareDecode]?
    public var warnings: [String]
}
