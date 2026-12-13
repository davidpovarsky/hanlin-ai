import Foundation

public enum HanlinAppleRoomPlanOperation: String, Codable, CaseIterable, Sendable {
    case capabilities
    case captureRoom = "capture_room"
    public var operationID: String { "roomplan." + rawValue }
    var requestKeys: Set<String> {
        switch self {
        case .capabilities: ["operation"]
        case .captureRoom: ["operation", "isCoachingEnabled", "isModelEnabled", "exportFormats", "usdMode", "timeoutSeconds"]
        }
    }
}

public enum HanlinAppleRoomPlanExportFormat: String, Codable, CaseIterable, Sendable {
    case nativeJSON = "native_json"
    case usdz
    public var fileExtension: String { self == .nativeJSON ? "json" : "usdz" }
    public var contentType: String { self == .nativeJSON ? "application/json" : "model/vnd.usdz+zip" }
}

public enum HanlinAppleRoomPlanUSDMode: String, Codable, CaseIterable, Sendable {
    case mesh, parametric
}

/// Trusted work admission. No request, route or model can decode or grant this policy.
/// Limits apply to transport/projection/export work, never to physical room dimensions.
public struct HanlinAppleRoomPlanBudget: Equatable, Sendable {
    public static let standard = Self()
    public let maximumWireBytes: Int
    public let maximumGeometryElements: Int
    public let maximumPolygonCorners: Int
    public let maximumResponseBytes: Int
    public let maximumOutputBytes: Int
    public let maximumTotalOutputBytes: Int
    public let maximumCaptureSeconds: Double
    public let cleanupTimeoutSeconds: Double

    public init(maximumWireBytes: Int = 1_048_576, maximumGeometryElements: Int = 262_144,
                maximumPolygonCorners: Int = 1_048_576, maximumResponseBytes: Int = 16_777_216,
                maximumOutputBytes: Int = 268_435_456, maximumTotalOutputBytes: Int = 536_870_912,
                maximumCaptureSeconds: Double = 600, cleanupTimeoutSeconds: Double = 5) {
        self.maximumWireBytes = maximumWireBytes; self.maximumGeometryElements = maximumGeometryElements
        self.maximumPolygonCorners = maximumPolygonCorners; self.maximumResponseBytes = maximumResponseBytes
        self.maximumOutputBytes = maximumOutputBytes; self.maximumTotalOutputBytes = maximumTotalOutputBytes
        self.maximumCaptureSeconds = maximumCaptureSeconds; self.cleanupTimeoutSeconds = cleanupTimeoutSeconds
    }

    public func validate() throws {
        guard [maximumWireBytes, maximumGeometryElements, maximumPolygonCorners, maximumResponseBytes,
               maximumOutputBytes, maximumTotalOutputBytes].allSatisfy({ $0 > 0 }),
              maximumCaptureSeconds.isFinite, maximumCaptureSeconds > 0,
              cleanupTimeoutSeconds.isFinite, cleanupTimeoutSeconds > 0,
              maximumCaptureSeconds <= Self.maximumSleepSeconds,
              cleanupTimeoutSeconds <= Self.maximumSleepSeconds else {
            throw HanlinAppleRoomPlanError.invalidRequest("invalid_trusted_budget")
        }
    }

    public func validateWireByteCount(_ count: Int) throws {
        try validate()
        guard count >= 0, count <= maximumWireBytes else {
            throw HanlinAppleRoomPlanError.invalidRequest("request_wire_bytes")
        }
    }

    static var maximumSleepSeconds: Double { Double(UInt64.max / 1_000_000_000) }
    func nanoseconds(_ seconds: Double) -> UInt64 { UInt64(seconds * 1_000_000_000) }

    func admitCounts(_ counts: [Int], maximum: Int) throws {
        var remaining = maximum
        for count in counts {
            guard count >= 0, count <= remaining else {
                throw HanlinAppleRoomPlanError.workLimit("geometry_processing")
            }
            remaining -= count
        }
    }
}

public struct HanlinAppleRoomPlanRequest: Codable, Equatable, Sendable {
    public let operation: HanlinAppleRoomPlanOperation
    public let isCoachingEnabled: Bool?
    public let isModelEnabled: Bool?
    public let exportFormats: [HanlinAppleRoomPlanExportFormat]?
    public let usdMode: HanlinAppleRoomPlanUSDMode?
    public let timeoutSeconds: Double?

    public init(operation: HanlinAppleRoomPlanOperation, isCoachingEnabled: Bool? = nil,
                isModelEnabled: Bool? = nil, exportFormats: [HanlinAppleRoomPlanExportFormat]? = nil,
                usdMode: HanlinAppleRoomPlanUSDMode? = nil, timeoutSeconds: Double? = nil) {
        self.operation = operation; self.isCoachingEnabled = isCoachingEnabled
        self.isModelEnabled = isModelEnabled; self.exportFormats = exportFormats
        self.usdMode = usdMode; self.timeoutSeconds = timeoutSeconds
    }

    public static func decode(_ json: String, budget: HanlinAppleRoomPlanBudget = .standard) throws -> Self {
        try budget.validateWireByteCount(json.utf8.count)
        let data = Data(json.utf8)
        let object: [String: Any]
        do {
            guard let value = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                throw HanlinAppleRoomPlanError.invalidRequest("object_required")
            }
            object = value
        } catch let error as HanlinAppleRoomPlanError { throw error }
        catch { throw HanlinAppleRoomPlanError.invalidRequest("malformed_json") }
        guard let name = object["operation"] as? String,
              let operation = HanlinAppleRoomPlanOperation(rawValue: name),
              Set(object.keys).isSubset(of: operation.requestKeys),
              !object.values.contains(where: { $0 is NSNull }) else {
            throw HanlinAppleRoomPlanError.invalidRequest("operation_or_fields")
        }
        if let raw = object["exportFormats"] {
            // Two distinct native formats are intrinsic, not a product result quota.
            guard let array = raw as? NSArray, array.count <= HanlinAppleRoomPlanExportFormat.allCases.count else {
                throw HanlinAppleRoomPlanError.invalidRequest("exportFormats")
            }
        }
        let value: Self
        do { value = try JSONDecoder().decode(Self.self, from: data) }
        catch { throw HanlinAppleRoomPlanError.invalidRequest("field_types") }
        try value.validate(budget: budget)
        return value
    }

    public func validate(budget: HanlinAppleRoomPlanBudget = .standard) throws {
        _ = try admittedData(budget: budget)
    }

    public func encodedJSON(budget: HanlinAppleRoomPlanBudget = .standard) throws -> String {
        String(decoding: try admittedData(budget: budget), as: UTF8.self)
    }

    private func admittedData(budget: HanlinAppleRoomPlanBudget) throws -> Data {
        try budget.validate()
        var keys: Set<String> = ["operation"]
        if isCoachingEnabled != nil { keys.insert("isCoachingEnabled") }
        if isModelEnabled != nil { keys.insert("isModelEnabled") }
        if exportFormats != nil { keys.insert("exportFormats") }
        if usdMode != nil { keys.insert("usdMode") }
        if timeoutSeconds != nil { keys.insert("timeoutSeconds") }
        guard keys.isSubset(of: operation.requestKeys) else {
            throw HanlinAppleRoomPlanError.invalidRequest("operation_or_fields")
        }
        let formats = exportFormats ?? []
        guard formats.count <= HanlinAppleRoomPlanExportFormat.allCases.count,
              Set(formats).count == formats.count else {
            throw HanlinAppleRoomPlanError.invalidRequest("exportFormats")
        }
        guard usdMode == nil || formats.contains(.usdz) else {
            throw HanlinAppleRoomPlanError.invalidRequest("usdMode_requires_usdz")
        }
        if let timeoutSeconds {
            guard timeoutSeconds.isFinite, timeoutSeconds > 0,
                  timeoutSeconds <= budget.maximumCaptureSeconds else {
                throw HanlinAppleRoomPlanError.invalidRequest("timeoutSeconds")
            }
        }
        let data = try JSONEncoder().encode(self)
        try budget.validateWireByteCount(data.count)
        return data
    }

    func effectiveTimeout(budget: HanlinAppleRoomPlanBudget) -> Double {
        timeoutSeconds ?? budget.maximumCaptureSeconds
    }

    /// Destinations are original Host-authorized Swift values, never request JSON.
    public func validateOutputURLs(_ urls: [HanlinAppleRoomPlanExportFormat: URL]) throws {
        let formats = exportFormats ?? []
        guard Set(urls.keys) == Set(formats), operation == .captureRoom || urls.isEmpty else {
            throw HanlinAppleRoomPlanError.invalidRequest("exact_output_destinations_required")
        }
        var seen = Set<String>()
        for format in formats {
            guard let url = urls[format], url.isFileURL, !url.hasDirectoryPath,
                  url.pathExtension.lowercased() == format.fileExtension,
                  seen.insert(url.standardizedFileURL.path).inserted else {
                throw HanlinAppleRoomPlanError.invalidRequest("new_output_destination")
            }
        }
    }
}

public enum HanlinAppleRoomPlanCameraAuthorization: String, Codable, CaseIterable, Sendable {
    case notDetermined = "not_determined", restricted, denied, authorized, unknown
}

public struct HanlinAppleRoomPlanCapabilities: Codable, Equatable, Sendable {
    public let platformSupported: Bool
    public let hardwareSupported: Bool
    public let cameraAuthorization: HanlinAppleRoomPlanCameraAuthorization
    public let cameraUsageDescriptionPresent: Bool
    public let minimumIOSVersion: String
    public let requiresPhysicalDevice: Bool
    public let requiresCurrentUISession: Bool
    public let requiresExplicitStart: Bool
    public let captureSessionCreated: Bool
    public let exportFormats: [HanlinAppleRoomPlanExportFormat]

    public init(platformSupported: Bool, hardwareSupported: Bool,
                cameraAuthorization: HanlinAppleRoomPlanCameraAuthorization,
                cameraUsageDescriptionPresent: Bool) {
        self.platformSupported = platformSupported; self.hardwareSupported = hardwareSupported
        self.cameraAuthorization = cameraAuthorization
        self.cameraUsageDescriptionPresent = cameraUsageDescriptionPresent
        minimumIOSVersion = "17.0"; requiresPhysicalDevice = true
        requiresCurrentUISession = true; requiresExplicitStart = true
        captureSessionCreated = false; exportFormats = HanlinAppleRoomPlanExportFormat.allCases
    }
}

public enum HanlinAppleRoomPlanConfidence: String, Codable, CaseIterable, Sendable {
    case high, medium, low, unknown
}

public struct HanlinAppleRoomPlanAngle: Codable, Equatable, Sendable {
    public let value: Double
    public let unitSymbol: String
    public init(value: Double, unitSymbol: String) { self.value = value; self.unitSymbol = unitSymbol }
}

public struct HanlinAppleRoomPlanCurve: Codable, Equatable, Sendable {
    public let center: [Double]
    public let radiusMetres: Double
    public let startAngle: HanlinAppleRoomPlanAngle
    public let endAngle: HanlinAppleRoomPlanAngle
    public init(center: [Double], radiusMetres: Double, startAngle: HanlinAppleRoomPlanAngle,
                endAngle: HanlinAppleRoomPlanAngle) {
        self.center = center; self.radiusMetres = radiusMetres
        self.startAngle = startAngle; self.endAngle = endAngle
    }
}

public struct HanlinAppleRoomPlanSurface: Codable, Equatable, Sendable {
    public let identifier: String
    public let parentIdentifier: String?
    public let category: String
    public let confidence: HanlinAppleRoomPlanConfidence
    public let dimensionsMetres: [Double]
    public let transformColumns: [[Double]]
    public let story: String
    public let completedEdges: [String]
    public let doorIsOpen: Bool?
    public let curve: HanlinAppleRoomPlanCurve?
    public let polygonCorners: [[Double]]

    public init(identifier: String, parentIdentifier: String?, category: String,
                confidence: HanlinAppleRoomPlanConfidence, dimensionsMetres: [Double],
                transformColumns: [[Double]], story: String, completedEdges: [String],
                doorIsOpen: Bool?, curve: HanlinAppleRoomPlanCurve?, polygonCorners: [[Double]]) {
        self.identifier = identifier; self.parentIdentifier = parentIdentifier; self.category = category
        self.confidence = confidence; self.dimensionsMetres = dimensionsMetres
        self.transformColumns = transformColumns; self.story = story; self.completedEdges = completedEdges
        self.doorIsOpen = doorIsOpen; self.curve = curve; self.polygonCorners = polygonCorners
    }
}

public struct HanlinAppleRoomPlanAttribute: Codable, Equatable, Sendable {
    public let shortIdentifier: String
    public let rawValue: String
    public init(shortIdentifier: String, rawValue: String) {
        self.shortIdentifier = shortIdentifier; self.rawValue = rawValue
    }
}

public struct HanlinAppleRoomPlanObject: Codable, Equatable, Sendable {
    public let identifier: String
    public let parentIdentifier: String?
    public let category: String
    public let confidence: HanlinAppleRoomPlanConfidence
    public let dimensionsMetres: [Double]
    public let transformColumns: [[Double]]
    public let story: String
    public let attributes: [HanlinAppleRoomPlanAttribute]

    public init(identifier: String, parentIdentifier: String?, category: String,
                confidence: HanlinAppleRoomPlanConfidence, dimensionsMetres: [Double],
                transformColumns: [[Double]], story: String, attributes: [HanlinAppleRoomPlanAttribute]) {
        self.identifier = identifier; self.parentIdentifier = parentIdentifier; self.category = category
        self.confidence = confidence; self.dimensionsMetres = dimensionsMetres
        self.transformColumns = transformColumns; self.story = story; self.attributes = attributes
    }
}

public struct HanlinAppleRoomPlanSection: Codable, Equatable, Sendable {
    public let label: String
    public let center: [Double]
    public let story: String
    public init(label: String, center: [Double], story: String) {
        self.label = label; self.center = center; self.story = story
    }
}

public struct HanlinAppleRoomPlanRoom: Codable, Equatable, Sendable {
    public let identifier: String
    public let version: String
    public let story: String
    public let coordinateSpace: String
    public let lengthUnit: String
    public let walls: [HanlinAppleRoomPlanSurface]
    public let doors: [HanlinAppleRoomPlanSurface]
    public let windows: [HanlinAppleRoomPlanSurface]
    public let openings: [HanlinAppleRoomPlanSurface]
    public let floors: [HanlinAppleRoomPlanSurface]
    public let objects: [HanlinAppleRoomPlanObject]
    public let sections: [HanlinAppleRoomPlanSection]

    public init(identifier: String, version: String, story: String, walls: [HanlinAppleRoomPlanSurface],
                doors: [HanlinAppleRoomPlanSurface], windows: [HanlinAppleRoomPlanSurface],
                openings: [HanlinAppleRoomPlanSurface], floors: [HanlinAppleRoomPlanSurface],
                objects: [HanlinAppleRoomPlanObject], sections: [HanlinAppleRoomPlanSection]) {
        self.identifier = identifier; self.version = version; self.story = story
        coordinateSpace = "native_ar_world_column_major"; lengthUnit = "metre"
        self.walls = walls; self.doors = doors; self.windows = windows; self.openings = openings
        self.floors = floors; self.objects = objects; self.sections = sections
    }
}

public struct HanlinAppleRoomPlanNativeError: Codable, Equatable, Sendable {
    public let domain: String
    public let code: String
    public init(domain: String, code: String) { self.domain = domain; self.code = code }
    public init(_ error: any Error) {
        let native = error as NSError
        domain = native.domain; code = String(native.code)
    }
}

public enum HanlinAppleRoomPlanTermination: String, Codable, CaseIterable, Sendable {
    case completed, cancelled, timedOut = "timed_out", contextInvalidated = "context_invalidated"
    case backgrounded, dismissed, nativeError = "native_error", presentationFailed = "presentation_failed"
}

public enum HanlinAppleRoomPlanExportState: String, Codable, CaseIterable, Sendable {
    case notStarted = "not_started", failed, committed
}

public struct HanlinAppleRoomPlanExportReceipt: Codable, Equatable, Sendable {
    public let format: HanlinAppleRoomPlanExportFormat
    public let state: HanlinAppleRoomPlanExportState
    public let nativeEncodingCompleted: Bool
    public let commitAttempted: Bool
    public let byteCount: String?
    public let sha256: String?
    public let fileURL: String?
    public let error: HanlinAppleRoomPlanNativeError?

    public init(format: HanlinAppleRoomPlanExportFormat, state: HanlinAppleRoomPlanExportState,
                nativeEncodingCompleted: Bool = false, commitAttempted: Bool = false,
                byteCount: String? = nil, sha256: String? = nil, fileURL: String? = nil,
                error: HanlinAppleRoomPlanNativeError? = nil) {
        self.format = format; self.state = state; self.nativeEncodingCompleted = nativeEncodingCompleted
        self.commitAttempted = commitAttempted; self.byteCount = byteCount; self.sha256 = sha256
        self.fileURL = fileURL; self.error = error
    }

    public func redactingLocator() -> Self {
        .init(format: format, state: state, nativeEncodingCompleted: nativeEncodingCompleted,
              commitAttempted: commitAttempted, byteCount: byteCount, sha256: sha256, error: error)
    }
}

public struct HanlinAppleRoomPlanResult: Codable, Equatable, Sendable {
    public let operation: HanlinAppleRoomPlanOperation
    public let termination: HanlinAppleRoomPlanTermination
    public let startedAt: Date
    public let finishedAt: Date
    public let startRequested: Bool
    public let nativeStartObserved: Bool
    public let stopRequested: Bool
    public let nativeEndObserved: Bool
    public let nativeProcessingAccepted: Bool
    public let nativeProcessingCompleted: Bool
    public let cleanupDeadlineExpired: Bool
    public let dismissalCompleted: Bool
    public let cancellationObserved: Bool
    public let room: HanlinAppleRoomPlanRoom?
    public let exports: [HanlinAppleRoomPlanExportReceipt]
    public let nativeError: HanlinAppleRoomPlanNativeError?
    public let contextError: HanlinAppleRoomPlanNativeError?
    public let projectionError: HanlinAppleRoomPlanNativeError?
    public let automaticRetryAllowed: Bool

    public init(termination: HanlinAppleRoomPlanTermination, startedAt: Date, finishedAt: Date,
                startRequested: Bool = false, nativeStartObserved: Bool = false, stopRequested: Bool = false,
                nativeEndObserved: Bool = false, nativeProcessingAccepted: Bool = false,
                nativeProcessingCompleted: Bool = false, cleanupDeadlineExpired: Bool = false,
                dismissalCompleted: Bool = false, cancellationObserved: Bool = false,
                room: HanlinAppleRoomPlanRoom? = nil, exports: [HanlinAppleRoomPlanExportReceipt] = [],
                nativeError: HanlinAppleRoomPlanNativeError? = nil, contextError: HanlinAppleRoomPlanNativeError? = nil,
                projectionError: HanlinAppleRoomPlanNativeError? = nil) {
        operation = .captureRoom; self.termination = termination
        self.startedAt = startedAt; self.finishedAt = finishedAt; self.startRequested = startRequested
        self.nativeStartObserved = nativeStartObserved; self.stopRequested = stopRequested
        self.nativeEndObserved = nativeEndObserved; self.nativeProcessingAccepted = nativeProcessingAccepted
        self.nativeProcessingCompleted = nativeProcessingCompleted; self.cleanupDeadlineExpired = cleanupDeadlineExpired
        self.dismissalCompleted = dismissalCompleted; self.cancellationObserved = cancellationObserved
        self.room = room; self.exports = exports; self.nativeError = nativeError; self.contextError = contextError
        self.projectionError = projectionError
        automaticRetryAllowed = false
    }

    public func redactingForContextFailure(_ error: HanlinAppleRoomPlanNativeError) -> Self {
        replacing(room: nil, exports: exports.map { $0.redactingLocator() }, contextError: error)
    }

    func replacing(room: HanlinAppleRoomPlanRoom?, exports: [HanlinAppleRoomPlanExportReceipt],
                   contextError: HanlinAppleRoomPlanNativeError? = nil, cancellationObserved: Bool? = nil,
                   projectionError: HanlinAppleRoomPlanNativeError? = nil, finishedAt: Date? = nil) -> Self {
        .init(termination: termination, startedAt: startedAt, finishedAt: finishedAt ?? self.finishedAt,
              startRequested: startRequested, nativeStartObserved: nativeStartObserved, stopRequested: stopRequested,
              nativeEndObserved: nativeEndObserved, nativeProcessingAccepted: nativeProcessingAccepted,
              nativeProcessingCompleted: nativeProcessingCompleted, cleanupDeadlineExpired: cleanupDeadlineExpired,
              dismissalCompleted: dismissalCompleted, cancellationObserved: cancellationObserved ?? self.cancellationObserved,
              room: room, exports: exports, nativeError: nativeError, contextError: contextError ?? self.contextError,
              projectionError: projectionError ?? self.projectionError)
    }
}

public enum HanlinAppleRoomPlanProgressPhase: String, Codable, CaseIterable, Sendable {
    case waitingForStart = "waiting_for_start", capturing, stopping, processing, exporting, finished
}

public struct HanlinAppleRoomPlanProgress: Codable, Equatable, Sendable {
    public let phase: HanlinAppleRoomPlanProgressPhase
    public let observedAt: Date
    public let format: HanlinAppleRoomPlanExportFormat?
    public init(phase: HanlinAppleRoomPlanProgressPhase, observedAt: Date = Date(),
                format: HanlinAppleRoomPlanExportFormat? = nil) {
        self.phase = phase; self.observedAt = observedAt; self.format = format
    }
}

public enum HanlinAppleRoomPlanError: Error, LocalizedError, Equatable, Sendable {
    case invalidRequest(String), unsupported, unavailable(String), workLimit(String)
    public var errorDescription: String? {
        switch self {
        case .invalidRequest(let field): "Invalid RoomPlan request: " + field
        case .unsupported: "Native RoomPlan capture is unavailable on this host."
        case .unavailable(let reason): "RoomPlan is unavailable: " + reason
        case .workLimit(let reason): "The trusted RoomPlan work budget was exceeded: " + reason
        }
    }
}

/// Used by the actual native lifetime. Late callbacks annotate observations, never replace its first cause.
struct HanlinAppleRoomPlanTerminationState: Equatable, Sendable {
    private(set) var first: HanlinAppleRoomPlanTermination?
    private(set) var cancellationObserved = false
    mutating func finish(_ cause: HanlinAppleRoomPlanTermination) {
        if cause == .cancelled { cancellationObserved = true }
        if first == nil { first = cause }
    }
}
