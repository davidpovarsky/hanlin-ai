import Foundation

public enum HanlinDataDetectionOperation: String, Codable, CaseIterable, Sendable {
    case capabilities, detect

    public var requestKeys: Set<String> {
        switch self {
        case .capabilities: ["operation"]
        case .detect: ["operation", "text", "types", "rangeUTF16", "offset", "limit", "maximumResultBytes"]
        }
    }
}

/// Exactly the five checking types accepted by Apple's public NSDataDetector.
/// Other NSTextCheckingResult types belong to different Foundation APIs.
public enum HanlinDataDetectionType: String, Codable, CaseIterable, Sendable {
    case date, address, link
    case phoneNumber = "phone_number"
    case transitInformation = "transit_information"
}

public struct HanlinDataDetectionRequest: Codable, Sendable {
    public var operation: HanlinDataDetectionOperation
    public var text: String?
    public var types: [HanlinDataDetectionType]?
    public var rangeUTF16: HanlinNaturalLanguageRange?
    public var offset: Int?
    public var limit: Int?
    public var maximumResultBytes: Int?

    public static let maximumTextUTF16Count = 65_536
    public static let maximumTextUTF8Count = 131_072
    public static let maximumRequestBytes = 524_288
    public static let maximumMatchLimit = 1_000
    public static let maximumOutputBytes = 1_048_576
    public static let minimumOutputBytes = 1_024

    public init(operation: HanlinDataDetectionOperation) { self.operation = operation }

    public var effectiveTypes: [HanlinDataDetectionType] { types ?? HanlinDataDetectionType.allCases }
    public var effectiveOffset: Int { offset ?? 0 }
    public var effectiveLimit: Int { limit ?? 100 }
    public var effectiveMaximumResultBytes: Int { maximumResultBytes ?? 262_144 }

    public static func decode(_ json: String) throws -> Self {
        // Reject wire growth before allocating a Data or a JSON object graph.
        guard json.utf8.count <= maximumRequestBytes else { throw invalid("request_byte_limit") }
        let bytes = Data(json.utf8)
        guard let object = try JSONSerialization.jsonObject(with: bytes) as? [String: Any],
              let raw = object["operation"] as? String,
              let operation = HanlinDataDetectionOperation(rawValue: raw),
              Set(object.keys).isSubset(of: operation.requestKeys),
              !object.values.contains(where: { $0 is NSNull }) else {
            throw invalid("operation_or_fields")
        }
        if let range = object["rangeUTF16"] as? [String: Any] {
            guard Set(range.keys) == ["location", "length"],
                  !range.values.contains(where: { $0 is NSNull }) else {
                throw invalid("range_fields")
            }
        }
        let result = try JSONDecoder().decode(Self.self, from: bytes)
        try result.validate()
        return result
    }

    public func validate() throws {
        switch operation {
        case .capabilities:
            guard text == nil, types == nil, rangeUTF16 == nil, offset == nil,
                  limit == nil, maximumResultBytes == nil else {
                throw Self.invalid("fields_do_not_belong_to_capabilities")
            }
        case .detect:
            guard let text else { throw Self.invalid("text_required") }
            guard text.utf16.count <= Self.maximumTextUTF16Count,
                  text.utf8.count <= Self.maximumTextUTF8Count else { throw Self.invalid("text_size_limit") }
            if let types, types.isEmpty || Set(types).count != types.count {
                throw Self.invalid("empty_or_duplicate_types")
            }
            guard effectiveOffset >= 0, (1...Self.maximumMatchLimit).contains(effectiveLimit),
                  (Self.minimumOutputBytes...Self.maximumOutputBytes).contains(effectiveMaximumResultBytes) else {
                throw Self.invalid("invalid_page_or_output_bound")
            }
            if let rangeUTF16 { _ = try rangeUTF16.range(in: text) }
        }
    }

    static func invalid(_ reason: String) -> HanlinAppleDeviceServiceError {
        .invalidRequest("data_detection:\(reason)")
    }
}

public struct HanlinDataDetectionCapabilities: Codable, Equatable, Sendable {
    public let checkingTypes: [HanlinDataDetectionType]
    public let rangeEncoding: String
    public let maximumTextUTF16Count: Int
    public let maximumTextUTF8Count: Int
    public let maximumRequestBytes: Int
    public let maximumMatchLimit: Int
    public let minimumOutputBytes: Int
    public let maximumOutputBytes: Int
    public let supportsLocaleOverride: Bool
    public let supportsReferenceDateOverride: Bool
    public let opensDetectedValues: Bool
}

public struct HanlinDataDetectionMatch: Codable, Equatable, Sendable {
    public let type: HanlinDataDetectionType
    public let rangeUTF16: HanlinNaturalLanguageRange
    public let text: String
    /// The actual native URL value. No navigation, fetching or rewriting occurs.
    public let url: URL?
    public let date: Date?
    public let timeZoneIdentifier: String?
    /// The native value for a date result, including zero. Absent for other types.
    public let durationSeconds: Double?
    public let phoneNumber: String?
    /// Native NSTextCheckingKey raw values and original string components.
    public let components: [String: String]?
}

public enum HanlinDataDetectionStopReason: String, Codable, Sendable {
    case matchLimit = "match_limit"
    case outputBytes = "output_bytes"
}

public struct HanlinDataDetectionResult: Codable, Sendable {
    public var operation: HanlinDataDetectionOperation
    public var capabilities: HanlinDataDetectionCapabilities?
    public var matches: [HanlinDataDetectionMatch] = []
    public var inputUTF16Length: Int?
    public var searchedRangeUTF16: HanlinNaturalLanguageRange?
    public var checkingTypes: [HanlinDataDetectionType]?
    public var offset: Int?
    public var limit: Int?
    public var maximumResultBytes: Int?
    /// Set only for a detect result. True requires an observed, unreturned match.
    public var hasMore: Bool?
    public var nextOffset: Int?
    public var stopReason: HanlinDataDetectionStopReason?

    public init(operation: HanlinDataDetectionOperation) { self.operation = operation }
}
