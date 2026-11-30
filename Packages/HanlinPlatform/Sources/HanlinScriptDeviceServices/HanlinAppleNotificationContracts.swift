import Foundation

/// Stable, untagged wire representation. The original native notification value
/// remains the single input to the existing scheduling implementation.
public struct HanlinAppleNotificationTrigger: Codable, Hashable, Sendable {
    public enum Kind: String, Codable, CaseIterable, Sendable {
        case immediate
        case timeInterval
        case calendar
    }

    public var kind: Kind
    public var seconds: Double?
    public var repeats: Bool
    public var components: [String: Int]?
    public var timeZoneIdentifier: String?

    public init(kind: Kind = .immediate, seconds: Double? = nil, repeats: Bool = false,
                components: [String: Int]? = nil, timeZoneIdentifier: String? = nil) {
        self.kind = kind
        self.seconds = seconds
        self.repeats = repeats
        self.components = components
        self.timeZoneIdentifier = timeZoneIdentifier
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        kind = try values.decode(Kind.self, forKey: .kind)
        seconds = try values.decodeIfPresent(Double.self, forKey: .seconds)
        repeats = try values.decodeIfPresent(Bool.self, forKey: .repeats) ?? false
        components = try values.decodeIfPresent([String: Int].self, forKey: .components)
        timeZoneIdentifier = try values.decodeIfPresent(String.self, forKey: .timeZoneIdentifier)
    }

    public func validate() throws {
        if let zone = timeZoneIdentifier, TimeZone(identifier: zone) == nil {
            throw HanlinAppleDeviceServiceError.invalidRequest("notification_time_zone")
        }
        switch kind {
        case .immediate:
            guard seconds == nil, components == nil, timeZoneIdentifier == nil, !repeats else {
                throw HanlinAppleDeviceServiceError.invalidRequest("immediate_trigger_fields")
            }
        case .timeInterval:
            guard let seconds, seconds.isFinite, seconds > 0,
                  !repeats || seconds >= 60,
                  components == nil, timeZoneIdentifier == nil else {
                // 60 seconds is UNTimeIntervalNotificationTrigger's system minimum
                // for a repeating trigger, not a Hanlin product limit.
                throw HanlinAppleDeviceServiceError.invalidRequest("notification_time_interval")
            }
        case .calendar:
            guard seconds == nil, let components, !components.isEmpty,
                  Set(components.keys).isSubset(of: Self.componentNames) else {
                throw HanlinAppleDeviceServiceError.invalidRequest("notification_calendar_components")
            }
            let ranges: [String: ClosedRange<Int>] = [
                "month": 1...12, "day": 1...31, "hour": 0...23, "minute": 0...59,
                "second": 0...59, "nanosecond": 0...999_999_999, "weekday": 1...7
            ]
            for (key, value) in components {
                if let range = ranges[key], !range.contains(value) {
                    throw HanlinAppleDeviceServiceError.invalidRequest("notification_component_\(key)")
                }
            }
        }
    }

    public static let componentNames: Set<String> = [
        "era", "year", "yearForWeekOfYear", "quarter", "month", "weekOfMonth",
        "weekOfYear", "weekday", "weekdayOrdinal", "day", "hour", "minute", "second", "nanosecond"
    ]

    public var nativeValue: HanlinScriptLocalNotificationTrigger {
        switch kind {
        case .immediate: .immediate
        case .timeInterval: .timeInterval(seconds: seconds ?? 0, repeats: repeats)
        case .calendar:
            .calendar(components: components ?? [:], timeZoneIdentifier: timeZoneIdentifier, repeats: repeats)
        }
    }
}

public struct HanlinAppleNotificationScheduleRequest: Sendable {
    public let notification: HanlinScriptLocalNotification

    public static func decode(_ json: String) throws -> Self {
        let data = Data(json.utf8)
        guard let values = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw HanlinAppleDeviceServiceError.invalidRequest("notification_object")
        }
        let keys: Set<String> = [
            "id", "title", "subtitle", "body", "badge", "silent", "interruptionLevel",
            "threadIdentifier", "userInfo", "trigger"
        ]
        guard Set(values.keys).isSubset(of: keys) else {
            throw HanlinAppleDeviceServiceError.invalidRequest("unknown_notification_field")
        }
        // Optional means absent, not null. In particular a malformed trigger
        // must never silently become an immediate notification.
        guard !values.values.contains(where: { $0 is NSNull }) else {
            throw HanlinAppleDeviceServiceError.invalidRequest("null_notification_field")
        }
        if let rawTrigger = values["trigger"] {
            guard let trigger = rawTrigger as? [String: Any],
                  !trigger.values.contains(where: { $0 is NSNull }),
                  Set(trigger.keys).isSubset(of: ["kind", "seconds", "repeats", "components", "timeZoneIdentifier"]) else {
                throw HanlinAppleDeviceServiceError.invalidRequest("invalid_notification_trigger_object")
            }
        }
        struct Payload: Decodable {
            var id: String
            var title: String
            var subtitle: String?
            var body: String?
            var badge: Int?
            var silent: Bool?
            var interruptionLevel: String?
            var threadIdentifier: String?
            var trigger: HanlinAppleNotificationTrigger?
        }
        let payload = try JSONDecoder().decode(Payload.self, from: data)
        guard !payload.id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !payload.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              payload.badge.map({ $0 >= 0 }) ?? true,
              payload.interruptionLevel.map({ ["passive", "active", "timeSensitive"].contains($0) }) ?? true else {
            throw HanlinAppleDeviceServiceError.invalidRequest("notification_fields")
        }
        let trigger = payload.trigger ?? .init()
        try trigger.validate()
        var userInfo: Data?
        if let object = values["userInfo"] {
            guard let dictionary = object as? [String: Any], JSONSerialization.isValidJSONObject(dictionary) else {
                throw HanlinAppleDeviceServiceError.invalidRequest("notification_user_info")
            }
            userInfo = try JSONSerialization.data(withJSONObject: dictionary, options: [.sortedKeys])
        }
        return Self(notification: .init(
            id: payload.id, title: payload.title, subtitle: payload.subtitle ?? "",
            body: payload.body ?? "", badge: payload.badge, silent: payload.silent ?? false,
            interruptionLevel: payload.interruptionLevel, threadIdentifier: payload.threadIdentifier ?? "",
            userInfoJSON: userInfo, trigger: trigger.nativeValue
        ))
    }
}

public struct HanlinAppleNotificationAuthorization: Codable, Hashable, Sendable {
    public let authorizationStatus: String
    public let alertSetting: String
    public let badgeSetting: String
    public let soundSetting: String
    public let notificationCenterSetting: String
    public let lockScreenSetting: String
    public let timeSensitiveSetting: String
}

public struct HanlinAppleNotificationSnapshot: Codable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let subtitle: String
    public let body: String
    public let badge: Int?
    public let categoryIdentifier: String
    public let threadIdentifier: String
    public let trigger: HanlinAppleNotificationTrigger?
    public let triggerType: String
    public let nextTriggerDate: Date?
    public let deliveredDate: Date?
}
