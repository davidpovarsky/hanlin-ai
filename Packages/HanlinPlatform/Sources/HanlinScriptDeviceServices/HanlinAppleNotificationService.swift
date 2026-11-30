#if os(iOS)
import Foundation
import UserNotifications

public actor HanlinAppleNotificationService {
    private let center: UNUserNotificationCenter

    public init(center: UNUserNotificationCenter = .current()) { self.center = center }

    public func requestAuthorization() async throws -> Bool {
        try await center.requestAuthorization(options: [.alert, .badge, .sound])
    }

    public func schedule(_ notification: HanlinScriptLocalNotification) async throws {
        try Task.checkCancellation()
        guard !notification.id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !notification.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              notification.badge.map({ $0 >= 0 }) ?? true,
              notification.interruptionLevel.map({ ["passive", "active", "timeSensitive"].contains($0) }) ?? true else {
            throw HanlinAppleDeviceServiceError.invalidRequest("notification")
        }
        if case let .timeInterval(seconds, repeats) = notification.trigger {
            try HanlinAppleNotificationTrigger(kind: .timeInterval, seconds: seconds, repeats: repeats).validate()
        }
        guard try await requestAuthorization() else {
            throw HanlinAppleDeviceServiceError.denied(.notifications)
        }
        try Task.checkCancellation()
        let content = UNMutableNotificationContent()
        content.title = notification.title
        content.subtitle = notification.subtitle
        content.body = notification.body
        content.badge = notification.badge.map(NSNumber.init(value:))
        content.threadIdentifier = notification.threadIdentifier
        content.sound = notification.silent ? nil : .default
        content.interruptionLevel = switch notification.interruptionLevel {
        case "passive": .passive
        case "timeSensitive": .timeSensitive
        default: .active
        }
        if let data = notification.userInfoJSON,
           let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] {
            content.userInfo = object
        }
        let trigger: UNNotificationTrigger? = switch notification.trigger {
        case .immediate:
            nil
        case let .timeInterval(seconds, repeats):
            UNTimeIntervalNotificationTrigger(timeInterval: seconds, repeats: repeats)
        case let .calendar(values, timeZoneIdentifier, repeats):
            UNCalendarNotificationTrigger(
                dateMatching: try Self.dateComponents(values, timeZoneIdentifier: timeZoneIdentifier),
                repeats: repeats
            )
        }
        try await center.add(.init(identifier: notification.id, content: content, trigger: trigger))
    }


    /// Returns only after UserNotifications accepts the schedule. Future delivery
    /// remains subject to system settings, trigger conditions and device state.
    public func scheduleWithReceipt(
        _ notification: HanlinScriptLocalNotification
    ) async throws -> HanlinAppleMutationReceipt {
        try await schedule(notification)
        return .init(operationID: "notifications.schedule",
                     ids: [notification.id], meaning: .acceptedBySystem)
    }

    /// UserNotifications does not provide a completion callback for removal.
    /// Call pending() afterwards if the caller needs an observed reconciliation.
    public func removePendingWithReceipt(ids: [String]) throws -> HanlinAppleMutationReceipt {
        try Task.checkCancellation()
        try Self.validateIdentifiers(ids)
        remove(ids: ids)
        return .init(operationID: "notifications.remove_pending", ids: ids, meaning: .requested)
    }

    /// This acknowledges submission, not a verified Notification Center state.
    public func removeDeliveredWithReceipt(ids: [String]) throws -> HanlinAppleMutationReceipt {
        try Task.checkCancellation()
        try Self.validateIdentifiers(ids)
        removeDelivered(ids: ids)
        return .init(operationID: "notifications.remove_delivered", ids: ids, meaning: .requested)
    }

    private nonisolated static func validateIdentifiers(_ ids: [String]) throws {
        guard ids.allSatisfy({ !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else {
            throw HanlinAppleDeviceServiceError.invalidRequest("notification_identifiers")
        }
    }

    public func remove(ids: [String]) { center.removePendingNotificationRequests(withIdentifiers: ids) }

    public func removePending(identifierPrefix: String) async {
        let requests = await center.pendingNotificationRequests()
        center.removePendingNotificationRequests(
            withIdentifiers: requests.lazy.map(\.identifier).filter { $0.hasPrefix(identifierPrefix) }
        )
    }


    /// A read-only observation; discovery never requests notification permission.
    public func authorizationStatus() async -> HanlinAppleNotificationAuthorization {
        let settings = await center.notificationSettings()
        let status: String
        switch settings.authorizationStatus {
        case .notDetermined: status = "notDetermined"
        case .denied: status = "denied"
        case .authorized: status = "authorized"
        case .provisional: status = "provisional"
        case .ephemeral: status = "ephemeral"
        @unknown default: status = "unknown"
        }
        return .init(
            authorizationStatus: status,
            alertSetting: Self.setting(settings.alertSetting),
            badgeSetting: Self.setting(settings.badgeSetting),
            soundSetting: Self.setting(settings.soundSetting),
            notificationCenterSetting: Self.setting(settings.notificationCenterSetting),
            lockScreenSetting: Self.setting(settings.lockScreenSetting),
            timeSensitiveSetting: Self.setting(settings.timeSensitiveSetting)
        )
    }

    public func pending() async -> [HanlinAppleNotificationSnapshot] {
        let requests = await center.pendingNotificationRequests()
        return requests.map { Self.snapshot($0) }.sorted { $0.id < $1.id }
    }

    public func delivered() async -> [HanlinAppleNotificationSnapshot] {
        let notifications = await center.deliveredNotifications()
        return notifications.map { Self.snapshot($0.request, deliveredDate: $0.date) }
            .sorted { ($0.deliveredDate ?? .distantPast) > ($1.deliveredDate ?? .distantPast) }
    }

    public func removeDelivered(ids: [String]) {
        center.removeDeliveredNotifications(withIdentifiers: ids)
    }

    private nonisolated static func setting(_ value: UNNotificationSetting) -> String {
        switch value {
        case .notSupported: "notSupported"
        case .disabled: "disabled"
        case .enabled: "enabled"
        @unknown default: "unknown"
        }
    }

    private nonisolated static func snapshot(
        _ request: UNNotificationRequest, deliveredDate: Date? = nil
    ) -> HanlinAppleNotificationSnapshot {
        let trigger: HanlinAppleNotificationTrigger?
        let triggerType: String
        let nextDate: Date?
        if let interval = request.trigger as? UNTimeIntervalNotificationTrigger {
            trigger = .init(kind: .timeInterval, seconds: interval.timeInterval, repeats: interval.repeats)
            triggerType = "timeInterval"
            nextDate = interval.nextTriggerDate()
        } else if let calendar = request.trigger as? UNCalendarNotificationTrigger {
            let components = calendar.dateComponents
            let values: [String: Int?] = [
                "era": components.era, "year": components.year,
                "yearForWeekOfYear": components.yearForWeekOfYear, "quarter": components.quarter,
                "month": components.month, "weekOfMonth": components.weekOfMonth,
                "weekOfYear": components.weekOfYear, "weekday": components.weekday,
                "weekdayOrdinal": components.weekdayOrdinal, "day": components.day,
                "hour": components.hour, "minute": components.minute, "second": components.second,
                "nanosecond": components.nanosecond
            ]
            trigger = .init(kind: .calendar, repeats: calendar.repeats,
                            components: values.compactMapValues { $0 },
                            timeZoneIdentifier: components.timeZone?.identifier)
            triggerType = "calendar"
            nextDate = calendar.nextTriggerDate()
        } else if request.trigger == nil {
            trigger = .init()
            triggerType = "immediate"
            nextDate = nil
        } else {
            // Other native producers may use location/push triggers. Preserve that
            // distinction rather than misreporting them as an immediate schedule.
            trigger = nil
            triggerType = request.trigger is UNLocationNotificationTrigger ? "location" : "other"
            nextDate = nil
        }
        return .init(
            id: request.identifier, title: request.content.title,
            subtitle: request.content.subtitle, body: request.content.body,
            badge: request.content.badge?.intValue,
            categoryIdentifier: request.content.categoryIdentifier,
            threadIdentifier: request.content.threadIdentifier,
            trigger: trigger, triggerType: triggerType,
            nextTriggerDate: nextDate, deliveredDate: deliveredDate
        )
    }

    private static func dateComponents(
        _ values: [String: Int],
        timeZoneIdentifier: String?
    ) throws -> DateComponents {
        var components = DateComponents()
        if let timeZoneIdentifier {
            guard let timeZone = TimeZone(identifier: timeZoneIdentifier) else {
                throw HanlinAppleDeviceServiceError.invalidRequest("notification_time_zone")
            }
            components.timeZone = timeZone
        }
        components.era = values["era"]
        components.year = values["year"]
        components.yearForWeekOfYear = values["yearForWeekOfYear"]
        components.quarter = values["quarter"]
        components.month = values["month"]
        components.weekOfMonth = values["weekOfMonth"]
        components.weekOfYear = values["weekOfYear"]
        components.weekday = values["weekday"]
        components.weekdayOrdinal = values["weekdayOrdinal"]
        components.day = values["day"]
        components.hour = values["hour"]
        components.minute = values["minute"]
        components.second = values["second"]
        components.nanosecond = values["nanosecond"]
        guard Calendar.current.nextDate(
            after: Date(), matching: components, matchingPolicy: .nextTime
        ) != nil else {
            throw HanlinAppleDeviceServiceError.invalidRequest("notification_date_components")
        }
        return components
    }
}
#endif
