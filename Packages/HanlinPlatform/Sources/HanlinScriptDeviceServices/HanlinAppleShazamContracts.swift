import Foundation

public enum HanlinShazamCatalogSource: String, Codable, Sendable { case shazam, custom }

public enum HanlinShazamOperation: String, Codable, CaseIterable, Sendable {
    case generateSignature = "generate_signature"
    case signatureInfo = "signature_info"
    case sliceSignature = "slice_signature"
    case catalogInfo = "catalog_info"
    case createCatalog = "create_catalog"
    case matchSignature = "match_signature"
    case matchAudio = "match_audio"

    public var requestKeys: Set<String> {
        let keys: Set<String>
        switch self {
        case .generateSignature: keys = ["audioBase64"]
        case .signatureInfo: keys = ["signatureBase64"]
        case .sliceSignature: keys = ["signatureBase64", "startSeconds", "durationSeconds", "strideSeconds", "maximumSlices"]
        case .catalogInfo: keys = ["catalog", "customCatalogBase64"]
        case .createCatalog: keys = ["references"]
        case .matchSignature: keys = ["signatureBase64", "catalog", "customCatalogBase64", "timeoutSeconds"]
        case .matchAudio: keys = ["audioBase64", "catalog", "customCatalogBase64", "timeoutSeconds"]
        }
        return keys.union(["operation"])
    }
    public var usesAudio: Bool { self == .generateSignature || self == .matchAudio }
    public var matchesAudio: Bool { self == .matchSignature || self == .matchAudio }
}

/// A reference belongs to a caller-supplied custom catalog. Its identity is
/// echoed by ShazamKit; it is never treated as a Shazam or Apple Music ID.
public struct HanlinShazamReference: Codable, Sendable {
    public var identifier: String
    public var signatureBase64: String
    public var title: String?
    public var subtitle: String?
    public var artist: String?
    public init(identifier: String, signatureBase64: String, title: String? = nil,
                subtitle: String? = nil, artist: String? = nil) {
        self.identifier = identifier; self.signatureBase64 = signatureBase64
        self.title = title; self.subtitle = subtitle; self.artist = artist
    }
}

public struct HanlinShazamRequest: Codable, Sendable {
    public var operation: HanlinShazamOperation
    public var audioBase64: String?
    public var signatureBase64: String?
    public var catalog: HanlinShazamCatalogSource?
    public var customCatalogBase64: String?
    public var references: [HanlinShazamReference]?
    public var startSeconds: Double?
    public var durationSeconds: Double?
    public var strideSeconds: Double?
    public var maximumSlices: Int?
    public var timeoutSeconds: Double?
    public init(operation: HanlinShazamOperation) { self.operation = operation }

    public var usesNetwork: Bool { operation.matchesAudio && catalog == .shazam }

    public static func decode(_ json: String, externalAudioProvided: Bool = false) throws -> Self {
        guard let data = json.data(using: .utf8),
              let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let raw = object["operation"] as? String,
              let operation = HanlinShazamOperation(rawValue: raw) else { throw invalid("operation_required") }
        try validateObject(object, keys: operation.requestKeys)
        if let references = object["references"] {
            guard let rows = references as? [[String: Any]] else { throw invalid("invalid_references") }
            for row in rows {
                try validateObject(row, keys: ["identifier", "signatureBase64", "title", "subtitle", "artist"])
            }
        }
        let result = try JSONDecoder().decode(Self.self, from: data)
        try result.validate(externalAudioProvided: externalAudioProvided)
        return result
    }

    public func validate(externalAudioProvided: Bool = false) throws {
        let data = try JSONEncoder().encode(self)
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw Self.invalid("object_required") }
        try Self.validateObject(object, keys: operation.requestKeys)
        if operation.usesAudio {
            guard (audioBase64 != nil) != externalAudioProvided else { throw Self.invalid("exactly_one_authorized_audio_source_required") }
            if let audioBase64 { _ = try Self.bytes(audioBase64, name: "audio") }
        } else if externalAudioProvided { throw Self.invalid("audio_not_used_by_operation") }
        if [.signatureInfo, .sliceSignature, .matchSignature].contains(operation) {
            guard let signatureBase64 else { throw Self.invalid("signature_required") }
            _ = try Self.bytes(signatureBase64, name: "signature")
        }
        if operation.matchesAudio || operation == .catalogInfo {
            guard let catalog else { throw Self.invalid("explicit_catalog_required") }
            if catalog == .custom {
                guard let customCatalogBase64 else { throw Self.invalid("custom_catalog_required") }
                _ = try Self.bytes(customCatalogBase64, name: "custom_catalog")
            } else if customCatalogBase64 != nil { throw Self.invalid("custom_catalog_disallowed_for_shazam") }
        }
        if let timeoutSeconds,
           !timeoutSeconds.isFinite || timeoutSeconds <= 0 || timeoutSeconds >= Double(Int64.max) {
            // Require a representable native Int64 seconds component and leave
            // headroom for the clock's current instant. Reject conversion overflow.
            throw Self.invalid("representable_finite_positive_timeout_required")
        }
        if operation == .sliceSignature {
            guard let startSeconds, startSeconds.isFinite, startSeconds >= 0,
                  let durationSeconds, durationSeconds.isFinite, durationSeconds > 0,
                  (startSeconds + durationSeconds).isFinite else { throw Self.invalid("finite_valid_slice_range_required") }
            if let strideSeconds, !strideSeconds.isFinite || strideSeconds <= 0 { throw Self.invalid("finite_positive_stride_required") }
            if let maximumSlices, maximumSlices <= 0 { throw Self.invalid("positive_slice_limit_required") }
        }
        if operation == .createCatalog {
            guard let references, !references.isEmpty else { throw Self.invalid("references_required") }
            var identifiers = Set<String>()
            for reference in references {
                guard !reference.identifier.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                      identifiers.insert(reference.identifier).inserted else { throw Self.invalid("unique_reference_identifiers_required") }
                _ = try Self.bytes(reference.signatureBase64, name: "reference_signature")
            }
        }
    }

    static func bytes(_ value: String, name: String) throws -> Data {
        guard let data = Data(base64Encoded: value), !data.isEmpty else { throw invalid(name + "_requires_nonempty_base64") }
        return data
    }
    static func invalid(_ value: String) -> HanlinAppleDeviceServiceError { .invalidRequest("shazam_" + value) }
    private static func validateObject(_ object: [String: Any], keys: Set<String>) throws {
        guard Set(object.keys).isSubset(of: keys) else { throw invalid("unknown_or_irrelevant_field") }
        guard !object.values.contains(where: { $0 is NSNull }) else { throw invalid("explicit_null_not_supported") }
    }
}

public struct HanlinShazamSignature: Codable, Sendable, Equatable {
    public var dataBase64: String
    /// ShazamKit's signature duration can differ from the original audio duration.
    public var durationSeconds: Double
}

public struct HanlinShazamCatalogInfo: Codable, Sendable, Equatable {
    public var source: HanlinShazamCatalogSource
    public var minimumQueryDurationSeconds: Double
    public var maximumQueryDurationSeconds: Double
}

public struct HanlinShazamMediaItem: Codable, Sendable, Equatable {
    public var customIdentifier: String?
    public var shazamID: String?
    public var appleMusicID: String?
    public var title: String?
    public var subtitle: String?
    public var artist: String?
    public var genres: [String]
    public var isrc: String?
    public var explicitContent: Bool
    public var webURL: String?
    public var appleMusicURL: String?
    public var artworkURL: String?
    public var videoURL: String?
    public var matchOffsetSeconds: Double
    public var predictedCurrentMatchOffsetSeconds: Double
    public var frequencySkew: Float
    public var confidence: Float
}

public struct HanlinShazamMatch: Codable, Sendable {
    public var status: String
    public var queryDurationSeconds: Double
    public var catalog: HanlinShazamCatalogInfo
    public var items: [HanlinShazamMediaItem]
}

public struct HanlinShazamResult: Codable, Sendable {
    public var operation: HanlinShazamOperation
    public var signature: HanlinShazamSignature?
    public var slices: [HanlinShazamSignature] = []
    public var catalogInfo: HanlinShazamCatalogInfo?
    public var customCatalogBase64: String?
    public var match: HanlinShazamMatch?
    public var warnings: [String] = []
    public init(operation: HanlinShazamOperation) { self.operation = operation }
}

public enum HanlinAppleShazamError: Error, LocalizedError, Sendable, Equatable {
    case frameworkUnavailable
    case protectedContent
    case invalidNativeSignature
    case queryDurationOutOfRange(actual: Double, minimum: Double, maximum: Double)
    case timedOut
    public var errorDescription: String? {
        switch self {
        case .frameworkUnavailable: "ShazamKit is unavailable on this platform."
        case .protectedContent: "Protected media cannot be used to generate a signature."
        case .invalidNativeSignature: "ShazamKit returned a signature with an invalid duration or empty data."
        case .queryDurationOutOfRange(let actual, let minimum, let maximum):
            "The signature duration \(actual) is outside the native catalog range \(minimum)...\(maximum). Use signature slicing to choose a supported query."
        case .timedOut: "The caller-selected Shazam match deadline expired. No match result was fabricated."
        }
    }
}
