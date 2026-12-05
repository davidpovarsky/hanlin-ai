import Foundation

public enum HanlinMotionOperation: String, Codable, CaseIterable, Sendable {
    case capabilities
    case authorizationStatus = "authorization_status"
    case queryPedometer = "query_pedometer"
    case capture

    var requestKeys: Set<String> {
        switch self {
        case .capabilities, .authorizationStatus: ["operation"]
        case .queryPedometer: ["operation", "startDate", "endDate", "timeoutSeconds"]
        case .capture:
            ["operation", "sensor", "durationSeconds", "intervalSeconds", "maximumSampleCount",
             "includeSamples", "referenceFrame"]
        }
    }
}

public enum HanlinMotionSensor: String, Codable, CaseIterable, Hashable, Sendable {
    case accelerometer, gyroscope, magnetometer, deviceMotion
    case relativeAltitude, absoluteAltitude, pedometer

    var usesMotionManager: Bool {
        switch self {
        case .accelerometer, .gyroscope, .magnetometer, .deviceMotion: true
        case .relativeAltitude, .absoluteAltitude, .pedometer: false
        }
    }
}

public enum HanlinMotionReferenceFrame: String, Codable, CaseIterable, Sendable {
    case xArbitraryZVertical, xArbitraryCorrectedZVertical, xMagneticNorthZVertical, xTrueNorthZVertical
}

public struct HanlinMotionRequest: Codable, Sendable {
    public var operation: HanlinMotionOperation
    public var sensor: HanlinMotionSensor?
    public var durationSeconds: Double?
    public var intervalSeconds: Double?
    public var maximumSampleCount: Int?
    public var includeSamples: Bool?
    public var referenceFrame: HanlinMotionReferenceFrame?
    public var startDate: Date?
    public var endDate: Date?
    public var timeoutSeconds: Double?

    public init(operation: HanlinMotionOperation) { self.operation = operation }

    public static func decode(_ json: String) throws -> Self {
        try decode(json, budget: .standard)
    }

    public static func decode(_ json: String, budget: HanlinAppleMotionInputBudget) throws -> Self {
        try budget.validateWireByteCount(json.utf8.count)
        let data = Data(json.utf8)
        let request = try HanlinAppleWireRequest.decoder().decode(Self.self, from: data)
        try validateObject(data, keys: request.operation.requestKeys)
        try request.validate()
        return request
    }

    public func validate() throws {
        // Swift callers receive the same operation-specific validation as JSON callers.
        try Self.validateObject(JSONEncoder().encode(self), keys: operation.requestKeys)
        switch operation {
        case .capabilities, .authorizationStatus: break
        case .queryPedometer:
            guard let startDate, let endDate,
                  startDate.timeIntervalSince1970.isFinite, endDate.timeIntervalSince1970.isFinite,
                  startDate < endDate, let timeoutSeconds else {
                throw HanlinAppleMotionError.invalidRequest("pedometer_dates_and_timeout_required")
            }
            _ = try Self.nanoseconds(timeoutSeconds)
        case .capture:
            guard let sensor, let durationSeconds, let intervalSeconds else {
                throw HanlinAppleMotionError.invalidRequest("sensor_duration_and_interval_required")
            }
            _ = try Self.nanoseconds(durationSeconds)
            _ = try Self.nanoseconds(intervalSeconds)
            if let maximumSampleCount, maximumSampleCount < 1 || maximumSampleCount > 9_007_199_254_740_991 {
                throw HanlinAppleMotionError.invalidRequest("sample_count_must_be_a_positive_exact_json_integer")
            }
            if referenceFrame != nil && sensor != .deviceMotion {
                throw HanlinAppleMotionError.invalidRequest("reference_frame_requires_device_motion")
            }
        }
    }

    /// These are the representable bounds of Task.sleep(nanoseconds:), not product quotas.
    static func nanoseconds(_ seconds: Double) throws -> UInt64 {
        let value = (seconds * 1_000_000_000).rounded(.up)
        guard seconds.isFinite, seconds > 0, value.isFinite, value >= 1, value < Double(UInt64.max) else {
            throw HanlinAppleMotionError.invalidRequest("duration_must_fit_positive_native_nanoseconds")
        }
        return UInt64(value)
    }

    private static func validateObject(_ data: Data, keys: Set<String>) throws {
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              Set(object.keys).isSubset(of: keys), !object.values.contains(where: { $0 is NSNull }) else {
            throw HanlinAppleMotionError.invalidRequest("unknown_or_null_operation_parameter")
        }
    }
}

public enum HanlinMotionAuthorization: String, Codable, Sendable {
    case notDetermined, restricted, denied, authorized, unknown
    /// CMMotionManager has no public authorizationStatus API. A different service's status is not a proxy.
    case notExposedByNativeAPI
    case unsupportedByPlatform
}

public struct HanlinMotionSensorAvailability: Codable, Sendable {
    public let sensor: HanlinMotionSensor
    public let availability: String
    public let authorization: HanlinMotionAuthorization
}

public struct HanlinMotionPedometerCapabilities: Codable, Sendable {
    public let stepCounting: Bool
    public let distance: Bool
    public let floorCounting: Bool
    public let pace: Bool
    public let cadence: Bool
    public let eventTracking: Bool
}

public struct HanlinMotionCapabilities: Codable, Sendable {
    public let observedAt: Date
    public let platform: String
    public let frameworkPresent: Bool
    public let usageDescriptionPresent: Bool
    public let sensors: [HanlinMotionSensorAvailability]
    public let attitudeReferenceFrames: [HanlinMotionReferenceFrame]
    public let pedometer: HanlinMotionPedometerCapabilities?

    public func availability(for sensor: HanlinMotionSensor) -> HanlinMotionSensorAvailability? {
        sensors.first { $0.sensor == sensor }
    }
}

public struct HanlinMotionVector3: Codable, Sendable, Equatable {
    public let x: Double
    public let y: Double
    public let z: Double
}

public struct HanlinMotionQuaternion: Codable, Sendable, Equatable {
    public let x: Double
    public let y: Double
    public let z: Double
    public let w: Double
}

public struct HanlinMotionAttitude: Codable, Sendable, Equatable {
    public let rollRadians: Double
    public let pitchRadians: Double
    public let yawRadians: Double
    public let quaternion: HanlinMotionQuaternion
    /// Native m11,m12,m13,m21,m22,m23,m31,m32,m33, in row-major order.
    public let rotationMatrix: [Double]
    public let referenceFrame: HanlinMotionReferenceFrame
}

public struct HanlinMotionDeviceValue: Codable, Sendable, Equatable {
    public let attitude: HanlinMotionAttitude
    public let rotationRateRadiansPerSecond: HanlinMotionVector3
    public let gravityG: HanlinMotionVector3
    public let userAccelerationG: HanlinMotionVector3
    public let magneticFieldMicroteslas: HanlinMotionVector3
    public let magneticFieldCalibrationAccuracy: Int
    /// Native negative sentinels are retained; they do not represent a valid heading/accuracy.
    public let headingDegrees: Double
    public let headingAccuracyDegrees: Double
    public let sensorLocation: String
}

public struct HanlinMotionAltitudeValue: Codable, Sendable, Equatable {
    public let relativeAltitudeMeters: Double?
    public let pressureKilopascals: Double?
    public let absoluteAltitudeMeters: Double?
    public let accuracyMeters: Double?
    public let precisionMeters: Double?
}

public struct HanlinMotionPedometerValue: Codable, Sendable, Equatable {
    public let startDate: Date
    public let endDate: Date
    /// Numeric native instants retain subsecond precision even when a host uses ISO8601 second-resolution date encoding.
    public let startTimestampSecondsSince1970: Double
    public let endTimestampSecondsSince1970: Double
    /// Native integer counts use decimal strings to avoid JavaScript precision loss.
    public let numberOfSteps: String
    public let distanceMeters: Double?
    public let floorsAscended: String?
    public let floorsDescended: String?
    public let currentPaceSecondsPerMeter: Double?
    public let currentCadenceStepsPerSecond: Double?
    public let averageActivePaceSecondsPerMeter: Double?
}

public struct HanlinMotionSample: Codable, Sendable, Equatable {
    public let sensor: HanlinMotionSensor
    /// Wall-clock receipt time. It is separate from Apple's sensor measurement time.
    public let observedAt: Date
    /// Apple's CMLogItem.timestamp, unchanged. Pedometer uses its native date interval instead.
    public let timestampSecondsSinceBoot: Double?
    public var accelerationG: HanlinMotionVector3?
    public var rotationRateRadiansPerSecond: HanlinMotionVector3?
    public var magneticFieldMicroteslas: HanlinMotionVector3?
    public var deviceMotion: HanlinMotionDeviceValue?
    public var altitude: HanlinMotionAltitudeValue?
    public var pedometer: HanlinMotionPedometerValue?

    var measurementTime: Double? { timestampSecondsSinceBoot ?? pedometer?.endTimestampSecondsSince1970 }
}

public struct HanlinMotionNativeFailure: Codable, Sendable, Equatable {
    public let domain: String
    public let code: Int
    public let description: String

    init(_ error: any Error) {
        let native = error as NSError
        domain = native.domain; code = native.code; description = native.localizedDescription
    }
}

public struct HanlinMotionCaptureStatistics: Codable, Sendable {
    public let sensor: HanlinMotionSensor
    public let startedAt: Date
    public var endedAt: Date
    public let requestedDurationSeconds: Double
    public let requestedIntervalSeconds: Double
    public var elapsedSeconds: Double
    public let cadenceControl: String
    public var configuredNativeIntervalAtStartSeconds: Double?
    public var configuredNativeIntervalAtEndSeconds: Double?
    public var observedSampleCount: Int = 0
    public var samplesIncluded: Bool
    public var firstMeasurementTime: Double?
    public var lastMeasurementTime: Double?
    public var minimumObservedIntervalSeconds: Double?
    public var maximumObservedIntervalSeconds: Double?
    public var meanObservedIntervalSeconds: Double?
    /// Nil for CMMotionManager pull delivery: Apple does not expose a missed-event count.
    public var replacedCallbackSampleCount: Int?
    public var stopReason: String
    public var nativeStopRequested: Bool = false
}

public struct HanlinMotionResult: Codable, Sendable {
    public let operation: HanlinMotionOperation
    public var completionStatus: String = "completed"
    public var capabilities: HanlinMotionCapabilities?
    public var pedometer: HanlinMotionPedometerValue?
    public var capture: HanlinMotionCaptureStatistics?
    public var samples: [HanlinMotionSample] = []
    public var latestSample: HanlinMotionSample?
    public var failure: HanlinMotionNativeFailure?
}

public struct HanlinMotionProgress: Codable, Sendable {
    public let stage: String
    public let observedSampleCount: Int
    public let elapsedSeconds: Double
    public let requestedDurationSeconds: Double
    public let latestSample: HanlinMotionSample?
}

public enum HanlinAppleMotionError: Error, Sendable, Equatable, LocalizedError {
    case invalidRequest(String)
    case unsupportedByPlatform
    case sensorUnavailable(HanlinMotionSensor)
    case missingUsageDescription
    case requiresForeground
    case permissionDenied(HanlinMotionAuthorization)
    case referenceFrameUnavailable(HanlinMotionReferenceFrame)
    case conflictingReferenceFrame(active: HanlinMotionReferenceFrame, requested: HanlinMotionReferenceFrame)
    case nativeFailure(HanlinMotionNativeFailure)
    case timedOut

    public var errorDescription: String? {
        switch self {
        case .invalidRequest(let reason): "motion_" + reason
        case .unsupportedByPlatform: "These device motion APIs are not supported on this platform."
        case .sensorUnavailable(let sensor): "The native \(sensor.rawValue) sensor is unavailable."
        case .missingUsageDescription: "The host must supply a nonempty NSMotionUsageDescription before motion data access."
        case .requiresForeground: "Motion capture and a first-use motion permission prompt require the host application in the foreground."
        case .permissionDenied(let state): "Motion authorization is \(state.rawValue)."
        case .referenceFrameUnavailable(let frame): "The native attitude reference frame \(frame.rawValue) is unavailable."
        case .conflictingReferenceFrame(let active, let requested):
            "The shared native device-motion channel is using \(active.rawValue); it cannot simultaneously use \(requested.rawValue)."
        case .nativeFailure(let failure): "\(failure.domain) (\(failure.code)): \(failure.description)"
        case .timedOut:
            "The pedometer query exceeded the caller's timeout. Apple's history-query API has no cancellation handle; any late callback is ignored."
        }
    }
}
