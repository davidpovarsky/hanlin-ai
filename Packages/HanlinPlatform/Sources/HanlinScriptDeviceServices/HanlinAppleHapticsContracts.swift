import Foundation

/// A trusted, Swift-only input policy. Callers may tighten these finite limits,
/// but serialized requests cannot change them or grant presentation authority.
public struct HanlinAppleHapticsBudget: Sendable, Equatable {
    public static let standard = Self()
    public let maximumRequestBytes: Int
    public let maximumEvents: Int
    public let maximumTimelineSeconds: Double
    public let maximumTimeoutSeconds: Double

    public init(maximumRequestBytes: Int = 65_536, maximumEvents: Int = 128,
                maximumTimelineSeconds: Double = 10, maximumTimeoutSeconds: Double = 30) {
        self.maximumRequestBytes = maximumRequestBytes
        self.maximumEvents = maximumEvents
        self.maximumTimelineSeconds = maximumTimelineSeconds
        self.maximumTimeoutSeconds = maximumTimeoutSeconds
    }

    public func validate() throws {
        guard (1...65_536).contains(maximumRequestBytes), (1...128).contains(maximumEvents),
              maximumTimelineSeconds.isFinite, maximumTimelineSeconds > 0, maximumTimelineSeconds <= 10,
              maximumTimeoutSeconds.isFinite, maximumTimeoutSeconds > 0, maximumTimeoutSeconds <= 30 else {
            throw HanlinAppleHapticsError.invalidRequest("trusted_budget")
        }
    }

    public func validateWireByteCount(_ count: Int) throws {
        try validate()
        guard count >= 0, count <= maximumRequestBytes else {
            throw HanlinAppleHapticsError.invalidRequest("request_byte_limit")
        }
    }
}

public enum HanlinAppleHapticEventType: String, Codable, CaseIterable, Sendable {
    case transient = "haptic_transient"
    case continuous = "haptic_continuous"
}

/// Haptic events only. Audio resources, file paths, loops, parameter curves and
/// indefinite continuous events are not part of this bounded feedback API.
public struct HanlinAppleHapticEvent: Codable, Hashable, Sendable {
    public let type: HanlinAppleHapticEventType
    public let relativeTimeSeconds: Double
    public let durationSeconds: Double?
    public let intensity: Float
    public let sharpness: Float

    public init(type: HanlinAppleHapticEventType, relativeTimeSeconds: Double = 0,
                durationSeconds: Double? = nil, intensity: Float, sharpness: Float) {
        self.type = type
        self.relativeTimeSeconds = relativeTimeSeconds
        self.durationSeconds = durationSeconds
        self.intensity = intensity
        self.sharpness = sharpness
    }

    public func validate(budget: HanlinAppleHapticsBudget = .standard) throws {
        try budget.validate()
        guard relativeTimeSeconds.isFinite, relativeTimeSeconds >= 0,
              intensity.isFinite, (0...1).contains(intensity),
              sharpness.isFinite, (0...1).contains(sharpness) else {
            throw HanlinAppleHapticsError.invalidRequest("event_time_or_parameters")
        }
        switch type {
        case .transient:
            guard durationSeconds == nil else {
                throw HanlinAppleHapticsError.invalidRequest("transient_duration")
            }
        case .continuous:
            guard let durationSeconds, durationSeconds.isFinite, durationSeconds > 0 else {
                throw HanlinAppleHapticsError.invalidRequest("continuous_duration")
            }
        }
        let end = relativeTimeSeconds + (durationSeconds ?? 0)
        guard end.isFinite, end <= budget.maximumTimelineSeconds else {
            throw HanlinAppleHapticsError.invalidRequest("timeline_limit")
        }
    }

    public init(from decoder: any Decoder) throws {
        let fields = try decoder.container(keyedBy: HapticsKey.self)
        try fields.rejectUnknown(["type", "relativeTimeSeconds", "durationSeconds", "intensity", "sharpness"])
        type = try fields.decode(HanlinAppleHapticEventType.self, forKey: .init("type"))
        relativeTimeSeconds = fields.contains(.init("relativeTimeSeconds"))
            ? try fields.decode(Double.self, forKey: .init("relativeTimeSeconds")) : 0
        durationSeconds = fields.contains(.init("durationSeconds"))
            ? try fields.decode(Double.self, forKey: .init("durationSeconds")) : nil
        intensity = try fields.decode(Float.self, forKey: .init("intensity"))
        sharpness = try fields.decode(Float.self, forKey: .init("sharpness"))
        try validate()
    }
}

public struct HanlinAppleHapticPatternRequest: Codable, Hashable, Sendable {
    public let events: [HanlinAppleHapticEvent]
    public let timeoutSeconds: Double

    public init(events: [HanlinAppleHapticEvent], timeoutSeconds: Double = 15) {
        self.events = events
        self.timeoutSeconds = timeoutSeconds
    }

    public func validate(budget: HanlinAppleHapticsBudget = .standard) throws {
        try budget.validate()
        guard !events.isEmpty, events.count <= budget.maximumEvents else {
            throw HanlinAppleHapticsError.invalidRequest("event_count")
        }
        guard timeoutSeconds.isFinite, timeoutSeconds > 0,
              timeoutSeconds <= budget.maximumTimeoutSeconds else {
            throw HanlinAppleHapticsError.invalidRequest("timeout_seconds")
        }
        for event in events { try event.validate(budget: budget) }
    }

    public static func decode(_ json: String, budget: HanlinAppleHapticsBudget = .standard) throws -> Self {
        try budget.validateWireByteCount(json.utf8.count)
        let result = try JSONDecoder().decode(Self.self, from: Data(json.utf8))
        try result.validate(budget: budget)
        return result
    }

    /// The passive operation accepts an empty object only, with the same pre-Data
    /// UTF-8 admission. It never accepts an event or a serialized authority.
    public static func validateCapabilitiesJSON(_ json: String,
                                                budget: HanlinAppleHapticsBudget = .standard) throws {
        try budget.validateWireByteCount(json.utf8.count)
        _ = try JSONDecoder().decode(HapticsEmptyRequest.self, from: Data(json.utf8))
    }

    public init(from decoder: any Decoder) throws {
        let fields = try decoder.container(keyedBy: HapticsKey.self)
        try fields.rejectUnknown(["events", "timeoutSeconds"])
        events = try fields.decode([HanlinAppleHapticEvent].self, forKey: .init("events"))
        timeoutSeconds = fields.contains(.init("timeoutSeconds"))
            ? try fields.decode(Double.self, forKey: .init("timeoutSeconds")) : 15
        try validate()
    }
}

private struct HapticsEmptyRequest: Decodable {
    init(from decoder: any Decoder) throws {
        let fields = try decoder.container(keyedBy: HapticsKey.self)
        try fields.rejectUnknown([])
    }
}

private struct HapticsKey: CodingKey {
    let stringValue: String
    var intValue: Int? { nil }
    init(_ value: String) { stringValue = value }
    init?(stringValue: String) { self.stringValue = stringValue }
    init?(intValue: Int) { return nil }
}

private extension KeyedDecodingContainer where Key == HapticsKey {
    func rejectUnknown(_ allowed: Set<String>) throws {
        guard Set(allKeys.map(\.stringValue)).isSubset(of: allowed) else {
            throw HanlinAppleHapticsError.invalidRequest("unknown_fields")
        }
    }
}

/// A value copy of an actual error; native objects do not cross actor boundaries.
public struct HanlinAppleHapticsFailure: Codable, Hashable, Sendable {
    public let domain: String
    public let code: Int
    public let message: String

    init(_ error: any Error) {
        let native = error as NSError
        domain = native.domain
        code = native.code
        message = native.localizedDescription
    }
}

public struct HanlinAppleHapticParameterRange: Codable, Hashable, Sendable {
    public let minimum: Float
    public let maximum: Float
    public let defaultValue: Float
}

public struct HanlinAppleHapticParameterCapability: Codable, Hashable, Sendable {
    public let eventType: HanlinAppleHapticEventType
    public let parameter: String
    public let range: HanlinAppleHapticParameterRange?
    public let error: HanlinAppleHapticsFailure?
}

public struct HanlinAppleHapticsCapabilities: Codable, Hashable, Sendable {
    public let observedAt: Date
    public let supportsHaptics: Bool
    /// The native hardware fact is retained; this service never plays audio.
    public let supportsAudio: Bool
    public let parameters: [HanlinAppleHapticParameterCapability]
}

public enum HanlinAppleHapticsOutcome: String, Codable, CaseIterable, Sendable {
    case completed, cancelled, failed, interrupted
    case timedOut = "timed_out"
    case engineReset = "engine_reset"
    case contextInvalidated = "context_invalidated"
}

public enum HanlinAppleHapticsSubmission: String, Codable, CaseIterable, Sendable {
    case notSubmitted = "not_submitted"
    /// A native start was attempted; a thrown error does not prove no effect.
    case attempted
    /// The native player accepted start, not proof of perceptible feedback.
    case accepted
}

public enum HanlinAppleHapticsEngineStopOutcome: String, Codable, Sendable {
    case notRequired = "not_required"
    case completed, failed
}

public struct HanlinAppleHapticsPlayResult: Codable, Hashable, Sendable {
    public let outcome: HanlinAppleHapticsOutcome
    public let submission: HanlinAppleHapticsSubmission
    public let nativeCompletionReceived: Bool
    public let eventCount: Int
    public let durationSeconds: Double
    public let acceptedAt: Date?
    public let finishedAt: Date
    /// Exact raw native stopped reason, including future values; absent otherwise.
    public let stoppedReasonRawValue: Int?
    public let error: HanlinAppleHapticsFailure?
    /// A late host-lifetime failure never overwrites the original native error.
    public let contextError: HanlinAppleHapticsFailure?
    public let playerCancellationError: HanlinAppleHapticsFailure?
    public let engineStopOutcome: HanlinAppleHapticsEngineStopOutcome
    public let engineStopError: HanlinAppleHapticsFailure?
    public let automaticRetryAllowed: Bool

    init(outcome: HanlinAppleHapticsOutcome, submission: HanlinAppleHapticsSubmission,
         nativeCompletionReceived: Bool, eventCount: Int, durationSeconds: Double,
         acceptedAt: Date?, finishedAt: Date, stoppedReasonRawValue: Int?,
         error: HanlinAppleHapticsFailure?, contextError: HanlinAppleHapticsFailure?,
         playerCancellationError: HanlinAppleHapticsFailure?,
         engineStopOutcome: HanlinAppleHapticsEngineStopOutcome, engineStopError: HanlinAppleHapticsFailure?) {
        self.outcome = outcome
        self.submission = submission
        self.nativeCompletionReceived = nativeCompletionReceived
        self.eventCount = eventCount
        self.durationSeconds = durationSeconds
        self.acceptedAt = acceptedAt
        self.finishedAt = finishedAt
        self.stoppedReasonRawValue = stoppedReasonRawValue
        self.error = error
        self.contextError = contextError
        self.playerCancellationError = playerCancellationError
        self.engineStopOutcome = engineStopOutcome
        self.engineStopError = engineStopError
        automaticRetryAllowed = false
    }
}

public enum HanlinAppleHapticsError: Error, Equatable, Sendable {
    case invalidRequest(String)
    case unsupportedByPlatform
    case unsupportedByHardware
    case foregroundRequired
}
