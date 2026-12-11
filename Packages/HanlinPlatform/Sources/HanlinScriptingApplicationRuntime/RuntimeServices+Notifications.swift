import Foundation

public enum HanlinScriptingNotificationAction: String, Sendable {
    case schedule
    case removeAllPendingsOfCurrentScript = "remove_all_pendings_of_current_script"
}

public enum HanlinScriptingNotificationTrigger: Sendable {
    case immediate
    case timeInterval(seconds: Double, repeats: Bool)
    case calendar(components: [String: Int], timeZoneIdentifier: String?, repeats: Bool)
}

public struct HanlinScriptingNotificationRequest: Sendable {
    public let action: HanlinScriptingNotificationAction
    public let title: String?
    public let subtitle: String?
    public let body: String?
    public let badge: Int?
    public let silent: Bool
    public let interruptionLevel: String?
    public let threadIdentifier: String?
    public let userInfoJSON: Data?
    public let trigger: HanlinScriptingNotificationTrigger?

    public init(
        action: HanlinScriptingNotificationAction,
        title: String? = nil,
        subtitle: String? = nil,
        body: String? = nil,
        badge: Int? = nil,
        silent: Bool = false,
        interruptionLevel: String? = nil,
        threadIdentifier: String? = nil,
        userInfoJSON: Data? = nil,
        trigger: HanlinScriptingNotificationTrigger? = nil
    ) {
        self.action = action
        self.title = title
        self.subtitle = subtitle
        self.body = body
        self.badge = badge
        self.silent = silent
        self.interruptionLevel = interruptionLevel
        self.threadIdentifier = threadIdentifier
        self.userInfoJSON = userInfoJSON
        self.trigger = trigger
    }
}

public typealias HanlinScriptingNotificationLoader = @MainActor @Sendable (
    HanlinScriptingNotificationRequest
) async throws -> Bool

public enum HanlinScriptingUnavailableNotificationLoader {
    public static func load(_ request: HanlinScriptingNotificationRequest) async throws -> Bool {
        _ = request
        throw HanlinScriptingNativeError(
            name: "Error",
            code: "notifications_unavailable",
            message: "Notifications are unavailable."
        )
    }
}

enum HanlinScriptingNotificationPayloadDecoder {
    private static let componentNames = Set([
        "era", "year", "yearForWeekOfYear", "quarter", "month", "weekOfMonth",
        "weekOfYear", "weekday", "weekdayOrdinal", "day", "hour", "minute", "second", "nanosecond",
    ])
    private static let interruptionLevels = Set(["active", "passive", "timeSensitive"])

    static func decode(operation: String, json: String) throws -> HanlinScriptingNotificationRequest {
        if operation == "notification.removeAllPendingsOfCurrentScript" {
            return .init(action: .removeAllPendingsOfCurrentScript)
        }
        guard operation == "notification.schedule" else {
            throw invalid("The Notification operation is unavailable.")
        }
        let payload = try HanlinScriptingNativeJSON.decodeObject(json)
        let title = try requiredString(payload["title"], name: "title", maximumBytes: 1_024)
        let subtitle = try optionalString(payload["subtitle"], name: "subtitle", maximumBytes: 2_048)
        let body = try optionalString(payload["body"], name: "body", maximumBytes: 8_192)
        let thread = try optionalString(payload["threadIdentifier"], name: "threadIdentifier", maximumBytes: 512)
        let level = try optionalString(payload["interruptionLevel"], name: "interruptionLevel", maximumBytes: 32)
        if let level, !interruptionLevels.contains(level) {
            throw invalid("The Notification interruptionLevel is invalid.")
        }
        guard payload["silent"] == nil || payload["silent"] is Bool else {
            throw invalid("Notification silent must be a Boolean.")
        }
        let badge: Int? = try payload["badge"].map { value in
            guard !(value is Bool), let number = value as? NSNumber,
                  number.doubleValue.rounded() == number.doubleValue,
                  (0 ... 999_999).contains(number.intValue) else {
                throw invalid("The Notification badge is invalid.")
            }
            return number.intValue
        }
        let userInfoJSON: Data? = try payload["userInfo"].map { value in
            guard JSONSerialization.isValidJSONObject(value) else {
                throw invalid("Notification userInfo must contain JSON values.")
            }
            let data = try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys])
            guard data.count <= 65_536 else { throw invalid("Notification userInfo is too large.") }
            return data
        }
        return .init(
            action: .schedule,
            title: title,
            subtitle: subtitle,
            body: body,
            badge: badge,
            silent: payload["silent"] as? Bool ?? false,
            interruptionLevel: level,
            threadIdentifier: thread,
            userInfoJSON: userInfoJSON,
            trigger: try trigger(payload["trigger"])
        )
    }

    private static func trigger(_ value: Any?) throws -> HanlinScriptingNotificationTrigger {
        guard let value, !(value is NSNull) else { return .immediate }
        guard let object = value as? [String: Any], let type = object["type"] as? String else {
            throw invalid("The Notification trigger is invalid.")
        }
        guard object["repeats"] == nil || object["repeats"] is Bool else {
            throw invalid("Notification trigger repeats must be a Boolean.")
        }
        let repeats = object["repeats"] as? Bool ?? false
        switch type {
        case "timeInterval":
            guard !(object["timeInterval"] is Bool), let number = object["timeInterval"] as? NSNumber,
                  number.doubleValue.isFinite,
                  number.doubleValue >= (repeats ? 60 : 1), number.doubleValue <= 366 * 24 * 60 * 60 else {
                throw invalid("The Notification time interval is invalid.")
            }
            return .timeInterval(seconds: number.doubleValue, repeats: repeats)
        case "calendar":
            guard let raw = object["dateMatching"] as? [String: Any], !raw.isEmpty else {
                throw invalid("A calendar Notification requires date components.")
            }
            var components: [String: Int] = [:]
            for (key, value) in raw where componentNames.contains(key) {
                guard !(value is Bool), let number = value as? NSNumber,
                      number.doubleValue.rounded() == number.doubleValue else {
                    throw invalid("A Notification date component is invalid.")
                }
                components[key] = number.intValue
            }
            guard !components.isEmpty else { throw invalid("A calendar Notification requires date components.") }
            let timeZone = try optionalString(raw["timeZone"], name: "timeZone", maximumBytes: 128)
            return .calendar(components: components, timeZoneIdentifier: timeZone, repeats: repeats)
        default:
            throw invalid("The Notification trigger type is unsupported.")
        }
    }

    private static func requiredString(_ value: Any?, name: String, maximumBytes: Int) throws -> String {
        guard let value = try optionalString(value, name: name, maximumBytes: maximumBytes), !value.isEmpty else {
            throw invalid("Notification \(name) is required.")
        }
        return value
    }

    private static func optionalString(_ value: Any?, name: String, maximumBytes: Int) throws -> String? {
        guard let value, !(value is NSNull) else { return nil }
        guard let string = value as? String, string.utf8.count <= maximumBytes else {
            throw invalid("Notification \(name) is invalid.")
        }
        return string
    }

    private static func invalid(_ message: String) -> HanlinScriptingNativeError {
        .init(name: "TypeError", code: "invalid_notification_request", message: message)
    }
}
