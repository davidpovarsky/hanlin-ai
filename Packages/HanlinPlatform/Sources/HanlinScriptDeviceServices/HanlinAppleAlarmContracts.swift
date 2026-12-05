import Foundation

public enum HanlinAlarmOperation: String, Codable, CaseIterable, Sendable {
    case authorizationStatus = "authorization_status"
    case requestAuthorization = "request_authorization"
    case list, get
    case scheduleAlarm = "schedule_alarm"
    case startTimer = "start_timer"
    case pause, resume, stop, cancel, snooze

    var requestKeys: Set<String> {
        switch self {
        case .authorizationStatus, .requestAuthorization: ["operation"]
        case .list: ["operation", "state", "limit", "offset"]
        case .get, .pause, .resume, .stop, .cancel, .snooze: ["operation", "id"]
        case .scheduleAlarm:
            ["operation", "id", "title", "schedule", "preAlertSeconds", "snoozeSeconds",
             "presentation", "localeIdentifier", "soundName"]
        case .startTimer:
            ["operation", "id", "title", "durationSeconds", "snoozeSeconds",
             "presentation", "localeIdentifier", "soundName"]
        }
    }

    var isMutation: Bool {
        switch self {
        case .scheduleAlarm, .startTimer, .pause, .resume, .stop, .cancel, .snooze: true
        default: false
        }
    }
}

public enum HanlinAppleAlarmWeekday: String, Codable, CaseIterable, Sendable {
    case sunday, monday, tuesday, wednesday, thursday, friday, saturday
}

public enum HanlinAppleAlarmState: String, Codable, CaseIterable, Sendable {
    case scheduled, countdown, paused, alerting, unknown
}

public struct HanlinAppleAlarmSchedule: Codable, Hashable, Sendable {
    public enum Kind: String, Codable, Sendable { case fixed, relative }
    public var kind: Kind
    public var fixedDate: Date?
    public var hour: Int?
    public var minute: Int?
    public var weekdays: [HanlinAppleAlarmWeekday]?

    public init(fixedDate: Date) {
        kind = .fixed; self.fixedDate = fixedDate
    }

    /// Civil time follows the device's time zone. An empty weekday array means
    /// the next occurrence only; a nonempty array repeats weekly.
    public init(hour: Int, minute: Int, weekdays: [HanlinAppleAlarmWeekday] = []) {
        kind = .relative; self.hour = hour; self.minute = minute; self.weekdays = weekdays
    }

    public func validate(now: Date = Date()) throws {
        try validateWeekdayCount()
        switch kind {
        case .fixed:
            guard let fixedDate, fixedDate.timeIntervalSince1970.isFinite, fixedDate > now,
                  hour == nil, minute == nil, weekdays == nil else {
                throw HanlinAppleDeviceServiceError.invalidRequest("future_fixed_alarm_schedule")
            }
        case .relative:
            guard fixedDate == nil, let hour, let minute, (0...23).contains(hour),
                  (0...59).contains(minute), Set(weekdays ?? []).count == (weekdays ?? []).count else {
                throw HanlinAppleDeviceServiceError.invalidRequest("valid_civil_alarm_schedule")
            }
        }
    }

    func validateWeekdayCount() throws {
        guard (weekdays?.count ?? 0) <= HanlinAppleAlarmWeekday.allCases.count else {
            let reason = kind == .fixed ? "future_fixed_alarm_schedule" : "valid_civil_alarm_schedule"
            throw HanlinAppleDeviceServiceError.invalidRequest(reason)
        }
    }
}

public struct HanlinAppleAlarmTint: Codable, Hashable, Sendable {
    public var red: Double
    public var green: Double
    public var blue: Double
    public var opacity: Double

    public init(red: Double, green: Double, blue: Double, opacity: Double = 1) {
        self.red = red; self.green = green; self.blue = blue; self.opacity = opacity
    }

    func validate() throws {
        guard [red, green, blue, opacity].allSatisfy({ $0.isFinite && (0...1).contains($0) }) else {
            throw HanlinAppleDeviceServiceError.invalidRequest("alarm_tint_components_0_to_1")
        }
    }
}

public struct HanlinAppleAlarmPresentationOptions: Codable, Hashable, Sendable {
    public var countdownTitle: String?
    public var pausedTitle: String?
    public var pauseButtonTitle: String?
    public var resumeButtonTitle: String?
    public var snoozeButtonTitle: String?
    public var tint: HanlinAppleAlarmTint?

    public init(countdownTitle: String? = nil, pausedTitle: String? = nil,
                pauseButtonTitle: String? = nil, resumeButtonTitle: String? = nil,
                snoozeButtonTitle: String? = nil, tint: HanlinAppleAlarmTint? = nil) {
        self.countdownTitle = countdownTitle; self.pausedTitle = pausedTitle
        self.pauseButtonTitle = pauseButtonTitle; self.resumeButtonTitle = resumeButtonTitle
        self.snoozeButtonTitle = snoozeButtonTitle; self.tint = tint
    }

    func validate() throws {
        for text in [countdownTitle, pausedTitle, pauseButtonTitle, resumeButtonTitle, snoozeButtonTitle].compactMap({ $0 }) {
            try HanlinAlarmOperationRequest.validateText(text)
        }
        try tint?.validate()
    }
}

public struct HanlinAlarmOperationRequest: Codable, Sendable {
    public var operation: HanlinAlarmOperation
    public var id: UUID?
    public var title: String?
    public var schedule: HanlinAppleAlarmSchedule?
    public var durationSeconds: Double?
    public var preAlertSeconds: Double?
    public var snoozeSeconds: Double?
    public var presentation: HanlinAppleAlarmPresentationOptions?
    public var localeIdentifier: String?
    public var soundName: String?
    public var state: HanlinAppleAlarmState?
    public var limit: Int?
    public var offset: Int?

    public init(operation: HanlinAlarmOperation, id: UUID? = nil, title: String? = nil,
                schedule: HanlinAppleAlarmSchedule? = nil, durationSeconds: Double? = nil,
                preAlertSeconds: Double? = nil, snoozeSeconds: Double? = nil,
                presentation: HanlinAppleAlarmPresentationOptions? = nil,
                localeIdentifier: String? = nil, soundName: String? = nil,
                state: HanlinAppleAlarmState? = nil, limit: Int? = nil, offset: Int? = nil) {
        self.operation = operation; self.id = id; self.title = title; self.schedule = schedule
        self.durationSeconds = durationSeconds; self.preAlertSeconds = preAlertSeconds
        self.snoozeSeconds = snoozeSeconds; self.presentation = presentation
        self.localeIdentifier = localeIdentifier; self.soundName = soundName
        self.state = state; self.limit = limit; self.offset = offset
    }

    public static func decode(_ json: String, now: Date = Date()) throws -> Self {
        try decode(json, now: now, inputBudget: .standard)
    }

    public static func decode(_ json: String, now: Date = Date(),
                              inputBudget: HanlinAppleAlarmInputBudget) throws -> Self {
        try inputBudget.validateWireByteCount(json.utf8.count)
        let data = Data(json.utf8)
        let request = try HanlinAppleWireRequest.decoder().decode(Self.self, from: data)
        try validateJSON(data, keys: request.operation.requestKeys)
        try request.validate(now: now, inputBudget: inputBudget)
        return request
    }

    public func validate(now: Date = Date()) throws {
        try validate(now: now, inputBudget: .standard)
    }

    public func validate(now: Date = Date(), inputBudget: HanlinAppleAlarmInputBudget) throws {
        try inputBudget.validateRequestValues(self)
        let data = try JSONEncoder().encode(self)
        try inputBudget.validateWireByteCount(data.count)
        try Self.validateJSON(data, keys: operation.requestKeys)
        if operation.isMutation || operation == .get {
            guard id != nil else { throw HanlinAppleDeviceServiceError.invalidRequest("alarm_id_required") }
        }
        if operation == .scheduleAlarm || operation == .startTimer {
            guard let title else { throw HanlinAppleDeviceServiceError.invalidRequest("alarm_title_required") }
            try Self.validateText(title)
        }
        if operation == .scheduleAlarm {
            guard let schedule else { throw HanlinAppleDeviceServiceError.invalidRequest("alarm_schedule_required") }
            try schedule.validate(now: now)
        }
        if operation == .startTimer && durationSeconds == nil {
            throw HanlinAppleDeviceServiceError.invalidRequest("alarm_duration_required")
        }
        for value in [durationSeconds, preAlertSeconds, snoozeSeconds].compactMap({ $0 }) {
            guard value.isFinite, value > 0 else {
                throw HanlinAppleDeviceServiceError.invalidRequest("positive_finite_alarm_duration")
            }
        }
        if let localeIdentifier { try Self.validateText(localeIdentifier) }
        if let soundName {
            try Self.validateText(soundName)
            guard !soundName.contains("/"), !soundName.contains("\\"), soundName != ".", soundName != ".." else {
                throw HanlinAppleDeviceServiceError.invalidRequest("alarm_sound_is_bundled_filename")
            }
        }
        try presentation?.validate()
        if let limit, limit < 1 { throw HanlinAppleDeviceServiceError.invalidRequest("positive_alarm_limit") }
        if let offset, offset < 0 { throw HanlinAppleDeviceServiceError.invalidRequest("nonnegative_alarm_offset") }
        let hasCountdown = durationSeconds != nil || preAlertSeconds != nil || snoozeSeconds != nil
        if !hasCountdown, let presentation,
           presentation.countdownTitle != nil || presentation.pausedTitle != nil ||
            presentation.pauseButtonTitle != nil || presentation.resumeButtonTitle != nil ||
            presentation.snoozeButtonTitle != nil {
            throw HanlinAppleDeviceServiceError.invalidRequest("alarm_countdown_presentation_requires_duration")
        }
        if snoozeSeconds == nil, presentation?.snoozeButtonTitle != nil {
            throw HanlinAppleDeviceServiceError.invalidRequest("alarm_snooze_button_requires_duration")
        }
    }

    static func validateText(_ text: String) throws {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !text.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains) else {
            throw HanlinAppleDeviceServiceError.invalidRequest("nonempty_alarm_text")
        }
    }

    private static func validateJSON(_ data: Data, keys: Set<String>) throws {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw HanlinAppleDeviceServiceError.invalidRequest("alarm_request_object")
        }
        func object(_ value: Any, allowed: Set<String>) throws -> [String: Any] {
            guard let object = value as? [String: Any], object.count <= allowed.count,
                  Set(object.keys).isSubset(of: allowed),
                  !object.values.contains(where: { $0 is NSNull }) else {
                throw HanlinAppleDeviceServiceError.invalidRequest("unknown_null_or_invalid_alarm_field")
            }
            return object
        }
        let fields = try object(root, allowed: keys)
        if let schedule = fields["schedule"] {
            _ = try object(schedule, allowed: ["kind", "fixedDate", "hour", "minute", "weekdays"])
        }
        if let presentation = fields["presentation"] {
            let options = try object(presentation, allowed: ["countdownTitle", "pausedTitle", "pauseButtonTitle", "resumeButtonTitle", "snoozeButtonTitle", "tint"])
            if let tint = options["tint"] {
                _ = try object(tint, allowed: ["red", "green", "blue", "opacity"])
            }
        }
    }
}

public struct HanlinAppleAlarmValue: Codable, Hashable, Sendable {
    public let id: UUID
    public let state: HanlinAppleAlarmState
    public let schedule: HanlinAppleAlarmSchedule?
    public let preAlertSeconds: Double?
    public let snoozeSeconds: Double?
}

public struct HanlinAlarmOperationResult: Codable, Sendable {
    public let operation: HanlinAlarmOperation
    public let authorizationStatus: String
    public var alarms: [HanlinAppleAlarmValue] = []
    public var totalCount: Int?
    public var truncated: Bool?
    public var receipt: HanlinAppleMutationReceipt?
    public var verificationWarning: String?
}

public enum HanlinAppleAlarmError: Error, Equatable, Sendable {
    case permissionDenied
    case missingUsageDescription
    case alreadyExists(UUID)
    case notFound(UUID)
    case operationInProgress(UUID)
    case snoozeNotConfigured(UUID)
}
