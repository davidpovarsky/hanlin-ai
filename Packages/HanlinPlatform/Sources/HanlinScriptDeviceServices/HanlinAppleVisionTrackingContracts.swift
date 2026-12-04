import Foundation

public enum HanlinVisionTrackingOperation: String, Codable, Sendable {
    case trackObject = "track_object"
}

/// Trusted caller policy, never a field in the model-supplied request.
/// These defaults bound this service invocation, not Apple's tracking API.
public struct HanlinAppleVisionTrackingBudget: Sendable {
    public let maximumFrameCount: Int
    public let maximumFrameBytes: Int
    public let maximumTotalFrameBytes: Int
    public let maximumPixelDimension: Int
    public let maximumPixelsPerFrame: Int

    public static let standard = Self()

    public init(maximumFrameCount: Int = 120, maximumFrameBytes: Int = 16 * 1_024 * 1_024,
                maximumTotalFrameBytes: Int = 64 * 1_024 * 1_024,
                maximumPixelDimension: Int = 4_096, maximumPixelsPerFrame: Int = 16_777_216) {
        self.maximumFrameCount = maximumFrameCount
        self.maximumFrameBytes = maximumFrameBytes
        self.maximumTotalFrameBytes = maximumTotalFrameBytes
        self.maximumPixelDimension = maximumPixelDimension
        self.maximumPixelsPerFrame = maximumPixelsPerFrame
    }

    func validate() throws {
        guard maximumFrameCount > 0, maximumFrameBytes > 0, maximumTotalFrameBytes > 0,
              maximumPixelDimension > 0, maximumPixelsPerFrame > 0 else {
            throw HanlinAppleDeviceServiceError.invalidRequest("vision_tracking_invalid_budget")
        }
    }

    /// Shared by the native decoder and the original Host request projection.
    /// Call before allocating Data or parsing a model-supplied JSON string.
    func validateWireByteCount(_ count: Int) throws {
        let maximum = try requestJSONByteLimit()
        guard count >= 0, count <= maximum else {
            throw HanlinAppleDeviceServiceError.invalidRequest("vision_tracking_request_wire_byte_budget")
        }
    }

    /// Bounds normal base64 JSON, including Foundation's optional slash escapes.
    /// Additional whitespace/Unicode escapes must fit the fixed metadata allowance.
    func requestJSONByteLimit() throws -> Int {
        try validate()
        func add(_ lhs: Int, _ rhs: Int) throws -> Int {
            let (value, overflow) = lhs.addingReportingOverflow(rhs)
            guard !overflow else {
                throw HanlinAppleDeviceServiceError.invalidRequest("vision_tracking_invalid_budget")
            }
            return value
        }
        func multiply(_ lhs: Int, _ rhs: Int) throws -> Int {
            let (value, overflow) = lhs.multipliedReportingOverflow(by: rhs)
            guard !overflow else {
                throw HanlinAppleDeviceServiceError.invalidRequest("vision_tracking_invalid_budget")
            }
            return value
        }
        let (allFrames, productOverflow) = maximumFrameBytes.multipliedReportingOverflow(by: maximumFrameCount)
        let totalBytes = productOverflow ? maximumTotalFrameBytes : min(maximumTotalFrameBytes, allFrames)
        // Every admitted frame contains at least one encoded byte.
        let frames = min(maximumFrameCount, totalBytes)
        let aggregateGroups = totalBytes / 3 + (totalBytes % 3 == 0 ? 0 : 1)
        // Separate frames may each require their own padded base64 group.
        let groups = try add(aggregateGroups, frames - 1)
        let escapedBase64 = try multiply(try multiply(groups, 4), 2)
        let metadata = try add(4_096, try multiply(frames, 128))
        return try add(escapedBase64, metadata)
    }

    func admitBytes(_ count: Int, total: inout Int) throws {
        guard count > 0, count <= maximumFrameBytes,
              count <= maximumTotalFrameBytes - total else {
            throw HanlinAppleDeviceServiceError.invalidRequest("vision_tracking_encoded_byte_budget")
        }
        total += count
    }

    func admitDimensions(width: Int, height: Int) throws {
        guard width > 0, height > 0, width <= maximumPixelDimension, height <= maximumPixelDimension,
              width <= maximumPixelsPerFrame / height else {
            throw HanlinAppleDeviceServiceError.invalidRequest("vision_tracking_pixel_budget")
        }
    }
}

public struct HanlinAppleVisionTrackingRequest: Codable, Sendable {
    public var operation: HanlinVisionTrackingOperation
    public var inputsBase64: [String]?
    /// One entry per frame; nil entries use that image's EXIF metadata.
    public var orientations: [Int?]?
    /// First frame's object bounds, normalized in its oriented image, top-left origin.
    public var initialBounds: HanlinAppleVisionRect
    public var revision: Int?
    /// A classification threshold only. Native observations are never discarded.
    public var minimumConfidence: Double?

    public init(initialBounds: HanlinAppleVisionRect, inputsBase64: [String]? = nil) {
        operation = .trackObject
        self.initialBounds = initialBounds
        self.inputsBase64 = inputsBase64
    }

    public static func decode(_ json: String, externalInputCount: Int = 0,
                              budget: HanlinAppleVisionTrackingBudget = .standard) throws -> Self {
        try budget.validateWireByteCount(json.utf8.count)
        let data = Data(json.utf8)
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              Set(object.keys).isSubset(of: ["operation", "inputsBase64", "orientations", "initialBounds",
                                            "revision", "minimumConfidence"]),
              !object.values.contains(where: { $0 is NSNull }),
              let bounds = object["initialBounds"] as? [String: Any],
              Set(bounds.keys) == ["x", "y", "width", "height"] else {
            throw HanlinAppleDeviceServiceError.invalidRequest("vision_tracking_closed_request")
        }
        let request = try JSONDecoder().decode(Self.self, from: data)
        try request.validate(externalInputCount: externalInputCount, budget: budget)
        return request
    }

    public func validate(externalInputCount: Int = 0,
                         budget: HanlinAppleVisionTrackingBudget = .standard) throws {
        try budget.validate()
        try initialBounds.validate()
        guard externalInputCount >= 0, inputsBase64 == nil || externalInputCount == 0 else {
            throw HanlinAppleDeviceServiceError.invalidRequest("vision_tracking_one_input_source")
        }
        let count = inputsBase64?.count ?? externalInputCount
        guard count > 0, count <= budget.maximumFrameCount else {
            throw HanlinAppleDeviceServiceError.invalidRequest("vision_tracking_frame_count")
        }
        if let orientations {
            guard orientations.count == count,
                  orientations.allSatisfy({ $0.map { (1...8).contains($0) } ?? true }) else {
                throw HanlinAppleDeviceServiceError.invalidRequest("vision_tracking_orientations")
            }
        }
        if let revision, revision != 2 {
            throw HanlinAppleDeviceServiceError.invalidRequest("unsupported_vision_tracking_revision")
        }
        if let minimumConfidence, !minimumConfidence.isFinite || !(0...1).contains(minimumConfidence) {
            throw HanlinAppleDeviceServiceError.invalidRequest("vision_tracking_confidence_range")
        }
        var total = 0
        for encoded in inputsBase64 ?? [] {
            try Task.checkCancellation()
            let data = try Self.decodeFrame(encoded, budget: budget)
            try budget.admitBytes(data.count, total: &total)
        }
    }

    /// Foundation validates the complete encoding before any file lease opens.
    /// Decoded frames are released between checks and decoded individually later.
    static func decodeFrame(_ encoded: String, budget: HanlinAppleVisionTrackingBudget) throws -> Data {
        let length = encoded.utf8.count
        guard length > 0, length.isMultiple(of: 4),
              (length / 4) * 3 - 2 <= budget.maximumFrameBytes,
              let data = Data(base64Encoded: encoded), !data.isEmpty,
              data.count <= budget.maximumFrameBytes else {
            throw HanlinAppleDeviceServiceError.invalidRequest("vision_tracking_invalid_or_oversized_base64")
        }
        return data
    }

    func validateResources(_ inputs: [HanlinAppleResourceInput],
                           budget: HanlinAppleVisionTrackingBudget) throws {
        try validate(externalInputCount: inputs.count, budget: budget)
        var knownBytes = 0
        for input in inputs {
            try Task.checkCancellation()
            switch input {
            case .data(let data): try budget.admitBytes(data.count, total: &knownBytes)
            case .fileURL(let url):
                guard url.isFileURL, !url.hasDirectoryPath else {
                    throw HanlinAppleDeviceServiceError.invalidRequest("vision_tracking_requires_authorized_image_file")
                }
            }
        }
    }
}

public enum HanlinAppleVisionTrackingStatus: String, Codable, Sendable {
    case tracked, lost, missing

    static func classify(confidence: Double?, minimumConfidence: Double) -> Self {
        guard let confidence else { return .missing }
        return confidence <= 0 || confidence < minimumConfidence ? .lost : .tracked
    }
}

public struct HanlinAppleVisionTrackingFrame: Codable, Sendable {
    public let index: Int
    public let status: HanlinAppleVisionTrackingStatus
    public let image: HanlinAppleVisionImageInfo
    /// An original native observation, including on a low-confidence/lost frame.
    /// Absent only when Vision itself returns no observation.
    public let observation: HanlinAppleVisionObservation?
}

public struct HanlinAppleVisionTrackingProgress: Sendable {
    public let completedFrames: Int
    public let totalFrames: Int
}

public struct HanlinAppleVisionTrackingResult: Codable, Sendable {
    public let operation: HanlinVisionTrackingOperation
    public let requestRevision: Int
    public let minimumConfidence: Double
    public let totalFrames: Int
    public let completedFrames: Int
    public let frames: [HanlinAppleVisionTrackingFrame]
    public let warnings: [String]
}
