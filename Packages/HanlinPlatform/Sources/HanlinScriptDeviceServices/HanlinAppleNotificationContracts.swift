import Foundation

/// Region owned by this app notification; Core Location handles monitoring only
/// after the host receives the user's location authorization.
public struct HanlinAppleNotificationRegion: Codable, Hashable, Sendable {
    public var identifier: String
    public var latitude: Double
    public var longitude: Double
    public var radiusMeters: Double
    public var notifyOnEntry: Bool
    public var notifyOnExit: Bool

    public init(identifier: String, latitude: Double, longitude: Double, radiusMeters: Double,
                notifyOnEntry: Bool = true, notifyOnExit: Bool = false) {
        self.identifier = identifier; self.latitude = latitude; self.longitude = longitude
        self.radiusMeters = radiusMeters; self.notifyOnEntry = notifyOnEntry; self.notifyOnExit = notifyOnExit
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        identifier = try values.decode(String.self, forKey: .identifier)
        latitude = try values.decode(Double.self, forKey: .latitude)
        longitude = try values.decode(Double.self, forKey: .longitude)
        radiusMeters = try values.decode(Double.self, forKey: .radiusMeters)
        notifyOnEntry = try values.decodeIfPresent(Bool.self, forKey: .notifyOnEntry) ?? true
        notifyOnExit = try values.decodeIfPresent(Bool.self, forKey: .notifyOnExit) ?? false
    }

    public func validate() throws {
        try validate(inputBudget: .standard)
    }

    public func validate(inputBudget: HanlinAppleNotificationInputBudget) throws {
        try inputBudget.validateRegion(self)
        guard !identifier.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              latitude.isFinite, (-90...90).contains(latitude),
              longitude.isFinite, (-180...180).contains(longitude),
              radiusMeters.isFinite, radiusMeters > 0, notifyOnEntry || notifyOnExit else {
            throw HanlinAppleDeviceServiceError.invalidRequest("notification_location_region")
        }
    }
}

/// Stable, untagged wire representation. The original native notification value
/// remains the single input to the existing scheduling implementation.
public struct HanlinAppleNotificationTrigger: Codable, Hashable, Sendable {
    public enum Kind: String, Codable, CaseIterable, Sendable {
        case immediate
        case timeInterval
        case calendar
        case location
    }

    public var kind: Kind
    public var seconds: Double?
    public var repeats: Bool
    public var components: [String: Int]?
    public var timeZoneIdentifier: String?
    public var region: HanlinAppleNotificationRegion?

    public init(kind: Kind = .immediate, seconds: Double? = nil, repeats: Bool = false,
                components: [String: Int]? = nil, timeZoneIdentifier: String? = nil,
                region: HanlinAppleNotificationRegion? = nil) {
        self.kind = kind
        self.seconds = seconds
        self.repeats = repeats
        self.components = components
        self.timeZoneIdentifier = timeZoneIdentifier
        self.region = region
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        kind = try values.decode(Kind.self, forKey: .kind)
        seconds = try values.decodeIfPresent(Double.self, forKey: .seconds)
        repeats = try values.decodeIfPresent(Bool.self, forKey: .repeats) ?? false
        components = try values.decodeIfPresent([String: Int].self, forKey: .components)
        timeZoneIdentifier = try values.decodeIfPresent(String.self, forKey: .timeZoneIdentifier)
        region = try values.decodeIfPresent(HanlinAppleNotificationRegion.self, forKey: .region)
    }

    public init(nativeValue: HanlinScriptLocalNotificationTrigger) {
        switch nativeValue {
        case .immediate: self.init()
        case let .timeInterval(seconds, repeats): self.init(kind: .timeInterval, seconds: seconds, repeats: repeats)
        case let .calendar(components, timeZoneIdentifier, repeats):
            self.init(kind: .calendar, repeats: repeats, components: components, timeZoneIdentifier: timeZoneIdentifier)
        case let .location(region, repeats): self.init(kind: .location, repeats: repeats, region: region)
        }
    }

    public func validate() throws {
        try validate(inputBudget: .standard)
    }

    public func validate(inputBudget: HanlinAppleNotificationInputBudget) throws {
        try inputBudget.validateTrigger(self)
        if let zone = timeZoneIdentifier, TimeZone(identifier: zone) == nil {
            throw HanlinAppleDeviceServiceError.invalidRequest("notification_time_zone")
        }
        switch kind {
        case .immediate:
            guard seconds == nil, components == nil, timeZoneIdentifier == nil, region == nil, !repeats else {
                throw HanlinAppleDeviceServiceError.invalidRequest("immediate_trigger_fields")
            }
        case .timeInterval:
            guard let seconds, seconds.isFinite, seconds > 0,
                  !repeats || seconds >= 60,
                  components == nil, timeZoneIdentifier == nil, region == nil else {
                // 60 seconds is UNTimeIntervalNotificationTrigger's system minimum
                // for a repeating trigger, not a Hanlin product limit.
                throw HanlinAppleDeviceServiceError.invalidRequest("notification_time_interval")
            }
        case .calendar:
            guard seconds == nil, region == nil, let components, !components.isEmpty,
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
            // A strict match prevents Foundation from normalizing an impossible
            // date (for example February 30) into a different requested day.
            guard Calendar.current.nextDate(after: Date(), matching: calendarDateComponents(),
                                            matchingPolicy: .strict) != nil else {
                throw HanlinAppleDeviceServiceError.invalidRequest("notification_date_components")
            }
        case .location:
            guard seconds == nil, components == nil, timeZoneIdentifier == nil, let region else {
                throw HanlinAppleDeviceServiceError.invalidRequest("notification_location_trigger_fields")
            }
            try region.validate(inputBudget: inputBudget)
        }
    }

    /// Call validate() before converting to the platform trigger.
    func calendarDateComponents() -> DateComponents {
        let values = components ?? [:]
        var result = DateComponents()
        result.timeZone = timeZoneIdentifier.flatMap(TimeZone.init(identifier:))
        result.era = values["era"]; result.year = values["year"]
        result.yearForWeekOfYear = values["yearForWeekOfYear"]; result.quarter = values["quarter"]
        result.month = values["month"]; result.weekOfMonth = values["weekOfMonth"]
        result.weekOfYear = values["weekOfYear"]; result.weekday = values["weekday"]
        result.weekdayOrdinal = values["weekdayOrdinal"]; result.day = values["day"]
        result.hour = values["hour"]; result.minute = values["minute"]
        result.second = values["second"]; result.nanosecond = values["nanosecond"]
        return result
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
        case .location:
            .location(region: region ?? .init(identifier: "", latitude: 0, longitude: 0, radiusMeters: 0), repeats: repeats)
        }
    }
}

public struct HanlinAppleNotificationScheduleRequest: Sendable {
    public let notification: HanlinScriptLocalNotification

    /// Swift and wire consumers enter the same validation path before the service
    /// can request any permission or submit a native notification.
    public init(notification: HanlinScriptLocalNotification) throws {
        try self.init(notification: notification, inputBudget: .standard)
    }

    public init(notification: HanlinScriptLocalNotification,
                inputBudget: HanlinAppleNotificationInputBudget) throws {
        try Self.validate(notification, inputBudget: inputBudget)
        self.notification = notification
    }

    public static func validate(_ notification: HanlinScriptLocalNotification) throws {
        try validate(notification, inputBudget: .standard)
    }

    public static func validate(_ notification: HanlinScriptLocalNotification,
                                inputBudget: HanlinAppleNotificationInputBudget) throws {
        try inputBudget.validateNotification(notification)
        guard !notification.id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !notification.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              notification.badge.map({ $0 >= 0 }) ?? true,
              notification.interruptionLevel.map({ ["passive", "active", "timeSensitive"].contains($0) }) ?? true else {
            throw HanlinAppleDeviceServiceError.invalidRequest("notification_fields")
        }
        if let category = notification.categoryIdentifier,
           category.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            throw HanlinAppleDeviceServiceError.invalidRequest("notification_category_identifier")
        }
        if let sound = notification.soundName {
            guard !notification.silent, !sound.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  sound != ".", sound != "..", !sound.contains("/"), !sound.contains("\\"),
                  !sound.contains("\0") else {
                throw HanlinAppleDeviceServiceError.invalidRequest("notification_sound_name")
            }
        }
        try HanlinAppleNotificationTrigger(nativeValue: notification.trigger).validate(inputBudget: inputBudget)
        if let data = notification.userInfoJSON {
            guard let value = try? JSONSerialization.jsonObject(with: data),
                  value is [String: Any] else {
                throw HanlinAppleDeviceServiceError.invalidRequest("notification_user_info")
            }
        }
    }

    public static func decode(_ json: String) throws -> Self {
        try decode(json, inputBudget: .standard)
    }

    public static func decode(_ json: String,
                              inputBudget: HanlinAppleNotificationInputBudget) throws -> Self {
        try inputBudget.validateWireByteCount(json.utf8.count)
        let data = Data(json.utf8)
        guard let values = try Self.jsonObjectPreservingNotificationStrings(from: data) as? [String: Any] else {
            throw HanlinAppleDeviceServiceError.invalidRequest("notification_object")
        }
        let keys: Set<String> = [
            "id", "title", "subtitle", "body", "badge", "silent", "interruptionLevel",
            "threadIdentifier", "userInfo", "trigger", "categoryIdentifier", "soundName"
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
                  Set(trigger.keys).isSubset(of: ["kind", "seconds", "repeats", "components", "timeZoneIdentifier", "region"]) else {
                throw HanlinAppleDeviceServiceError.invalidRequest("invalid_notification_trigger_object")
            }
            if let rawRegion = trigger["region"] {
                guard let region = rawRegion as? [String: Any],
                      Set(region.keys).isSubset(of: ["identifier", "latitude", "longitude", "radiusMeters", "notifyOnEntry", "notifyOnExit"]),
                      !region.values.contains(where: { $0 is NSNull }) else {
                    throw HanlinAppleDeviceServiceError.invalidRequest("notification_location_region_fields")
                }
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
            var categoryIdentifier: String?
            var soundName: String?
            var trigger: HanlinAppleNotificationTrigger?
        }
        let payload = try JSONDecoder().decode(Payload.self, from: data)
        let trigger = payload.trigger ?? .init()
        try trigger.validate(inputBudget: inputBudget)
        var userInfo: Data?
        if let object = values["userInfo"] {
            guard let dictionary = object as? [String: Any], JSONSerialization.isValidJSONObject(dictionary) else {
                throw HanlinAppleDeviceServiceError.invalidRequest("notification_user_info")
            }
            userInfo = try JSONSerialization.data(withJSONObject: dictionary, options: [.sortedKeys])
        }
        return try Self(notification: .init(
            id: payload.id, title: payload.title, subtitle: payload.subtitle ?? "",
            body: payload.body ?? "", badge: payload.badge, silent: payload.silent ?? false,
            interruptionLevel: payload.interruptionLevel, threadIdentifier: payload.threadIdentifier ?? "",
            userInfoJSON: userInfo, trigger: trigger.nativeValue,
            categoryIdentifier: payload.categoryIdentifier, soundName: payload.soundName
        ), inputBudget: inputBudget)
    }

    /// Retains Foundation's number, Boolean, null and container semantics while
    /// keeping a leading U+FEFF inside a JSON string as notification user data.
    /// Both the wire request and native userInfo projection use this boundary.
    static func jsonObjectPreservingNotificationStrings(from data: Data) throws -> Any {
        let layout = notificationJSONCodeUnitLayout(data)
        let bytes = Array(data)
        var prefix = [UInt8](repeating: 0, count: layout.width)
        prefix[layout.asciiIndex] = 0x61
        var protected = Data()
        protected.reserveCapacity(data.count)
        var insideString = false
        var escaped = false
        var index = 0
        while index < bytes.count {
            let end = min(index + layout.width, bytes.count)
            let unit = bytes[index..<end]
            protected.append(contentsOf: unit)
            let ascii: UInt8? = unit.count == layout.width && unit.enumerated().allSatisfy {
                $0.offset == layout.asciiIndex || $0.element == 0
            } ? unit[unit.startIndex + layout.asciiIndex] : nil
            if insideString {
                if escaped {
                    escaped = false
                } else if ascii == 0x5C {
                    escaped = true
                } else if ascii == 0x22 {
                    insideString = false
                }
            } else if ascii == 0x22 {
                insideString = true
                // Add one real ASCII character inside the string, in the
                // original encoding. Document bytes and escapes stay intact.
                protected.append(contentsOf: prefix)
            }
            index = end
        }

        // Foundation still decides JSON validity. No document BOM, malformed
        // encoding, escape, number or surrounding byte is removed or repaired.
        let decoded = try JSONSerialization.jsonObject(with: protected)
        func restoreString(_ value: String) throws -> String {
            guard value.utf8.first == 0x61 else {
                throw DecodingError.dataCorrupted(.init(codingPath: [],
                    debugDescription: "Missing protected notification JSON string prefix"))
            }
            // Remove one byte, not a Character: a combining mark can join the
            // prefix's grapheme, and the original scalars must remain intact.
            return String(decoding: value.utf8.dropFirst(), as: UTF8.self)
        }
        func restore(_ value: Any) throws -> Any {
            if let text = value as? String { return try restoreString(text) }
            if let object = value as? [String: Any] {
                var result: [String: Any] = [:]
                result.reserveCapacity(object.count)
                for (key, child) in object {
                    result[try restoreString(key)] = try restore(child)
                }
                return result
            }
            if let array = value as? [Any] { return try array.map(restore) }
            // Keep the original NSNumber/CFBoolean and NSNull instances;
            // userInfo is not narrowed to the tagged HanlinJSONValue codec.
            return value
        }
        return try restore(decoded)
    }

    /// JSONSerialization accepts UTF-8 and either byte order of UTF-16/UTF-32,
    /// with or without a document BOM. Detect only the ASCII code-unit layout;
    /// Foundation retains the original document/encoding validation policy.
    private static func notificationJSONCodeUnitLayout(_ data: Data) -> (width: Int, asciiIndex: Int) {
        let first = Array(data.prefix(4))
        if first.starts(with: [0xEF, 0xBB, 0xBF]) { return (1, 0) }
        if first == [0x00, 0x00, 0xFE, 0xFF] { return (4, 3) }
        if first == [0xFF, 0xFE, 0x00, 0x00] { return (4, 0) }
        if first.starts(with: [0xFE, 0xFF]) { return (2, 1) }
        if first.starts(with: [0xFF, 0xFE]) { return (2, 0) }
        if first.count == 4 {
            switch (first[0], first[1], first[2], first[3]) {
            case (0, 0, 0, _): return (4, 3)
            case (_, 0, 0, 0): return (4, 0)
            case (0, _, 0, _): return (2, 1)
            case (_, 0, _, 0): return (2, 0)
            default: break
            }
        } else if first.count >= 2 {
            if first[0] == 0 { return (2, 1) }
            if first[1] == 0 { return (2, 0) }
        }
        return (1, 0)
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
