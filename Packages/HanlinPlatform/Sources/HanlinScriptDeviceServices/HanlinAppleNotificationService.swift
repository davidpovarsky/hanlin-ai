#if os(iOS)
import Foundation
import CoreLocation
import AVFoundation
import AudioToolbox
import UserNotifications

public actor HanlinAppleNotificationService {
    private let suppliedCenter: UNUserNotificationCenter?

    // Resolve the application-owned singleton only when an operation needs it.
    // Construction and cancelled/invalid requests must not touch native state.
    private var center: UNUserNotificationCenter { suppliedCenter ?? .current() }

    public init(center: UNUserNotificationCenter) { self.suppliedCenter = center }
    public init() { self.suppliedCenter = nil }

    public func requestAuthorization() async throws -> Bool {
        try Task.checkCancellation()
        let granted = try await center.requestAuthorization(options: [.alert, .badge, .sound])
        try Task.checkCancellation()
        return granted
    }

    public func schedule(_ notification: HanlinScriptLocalNotification) async throws {
        try await schedule(notification, inputBudget: .standard)
    }

    public func schedule(_ notification: HanlinScriptLocalNotification,
                         inputBudget: HanlinAppleNotificationInputBudget) async throws {
        try Task.checkCancellation()
        // Build and validate before any system prompt. Direct Swift calls and
        // decoded agent/SDK calls have exactly the same native preconditions.
        let request = try Self.nativeRequest(notification, inputBudget: inputBudget)
        if let category = notification.categoryIdentifier {
            let categories = await center.notificationCategories()
            try Task.checkCancellation()
            guard categories.contains(where: { $0.identifier == category }) else {
                throw HanlinAppleDeviceServiceError.invalidRequest("notification_category_not_registered")
            }
        }
        if case .location = notification.trigger {
            guard CLLocationManager.isMonitoringAvailable(for: CLCircularRegion.self) else {
                throw HanlinAppleDeviceServiceError.unavailable(.location)
            }
            // Reuse the existing authorization service; no new monitoring loop,
            // background tracker or alternate location manager is started.
            let permission = try await HanlinAppleLocationService().requestAccess()
            guard permission.granted else { throw HanlinAppleDeviceServiceError.denied(.location) }
        }
        guard try await requestAuthorization() else {
            throw HanlinAppleDeviceServiceError.denied(.notifications)
        }
        try Task.checkCancellation()
        try await center.add(request)
    }

    /// Pure native request construction, without authorization or submission.
    nonisolated static func nativeRequest(_ notification: HanlinScriptLocalNotification) throws -> UNNotificationRequest {
        try nativeRequest(notification, inputBudget: .standard)
    }

    nonisolated static func nativeRequest(
        _ notification: HanlinScriptLocalNotification, inputBudget: HanlinAppleNotificationInputBudget
    ) throws -> UNNotificationRequest {
        try HanlinAppleNotificationScheduleRequest.validate(notification, inputBudget: inputBudget)
        let content = UNMutableNotificationContent()
        content.title = notification.title
        content.subtitle = notification.subtitle
        content.body = notification.body
        content.badge = notification.badge.map(NSNumber.init(value:))
        content.threadIdentifier = notification.threadIdentifier
        content.categoryIdentifier = notification.categoryIdentifier ?? ""
        if let name = notification.soundName {
            _ = try soundURL(named: name)
            content.sound = UNNotificationSound(named: UNNotificationSoundName(rawValue: name))
        } else {
            content.sound = notification.silent ? nil : .default
        }
        content.interruptionLevel = switch notification.interruptionLevel {
        case "passive": .passive
        case "timeSensitive": .timeSensitive
        default: .active
        }
        if let data = notification.userInfoJSON {
            // Shape was validated above; never discard malformed userInfo.
            guard let object = try HanlinAppleNotificationScheduleRequest.jsonObjectPreservingNotificationStrings(from: data) as? [String: Any] else {
                throw HanlinAppleDeviceServiceError.invalidRequest("notification_user_info")
            }
            content.userInfo = object
        }
        let trigger: UNNotificationTrigger? = switch notification.trigger {
        case .immediate:
            nil
        case let .timeInterval(seconds, repeats):
            UNTimeIntervalNotificationTrigger(timeInterval: seconds, repeats: repeats)
        case let .calendar(_, _, repeats):
            UNCalendarNotificationTrigger(
                dateMatching: HanlinAppleNotificationTrigger(nativeValue: notification.trigger).calendarDateComponents(),
                repeats: repeats
            )
        case let .location(value, repeats):
            Self.locationTrigger(value, repeats: repeats)
        }
        return .init(identifier: notification.id, content: content, trigger: trigger)
    }

    private nonisolated static func locationTrigger(
        _ value: HanlinAppleNotificationRegion, repeats: Bool
    ) -> UNLocationNotificationTrigger {
        let region = CLCircularRegion(center: .init(latitude: value.latitude, longitude: value.longitude),
                                      radius: value.radiusMeters, identifier: value.identifier)
        region.notifyOnEntry = value.notifyOnEntry
        region.notifyOnExit = value.notifyOnExit
        return UNLocationNotificationTrigger(region: region, repeats: repeats)
    }

    /// The sound must really exist in a location UserNotifications can load.
    /// Reading its format does not create an audio engine or activate AVAudioSession.
    nonisolated static func soundURL(
        named name: String, bundle: Bundle = .main, soundsDirectory: URL? = nil
    ) throws -> URL {
        guard !name.contains("/"), !name.contains("\\"), !name.contains("\0"),
              ["aiff", "aif", "wav", "caf"].contains((name as NSString).pathExtension.lowercased()) else {
            throw HanlinAppleDeviceServiceError.invalidRequest("notification_sound_format")
        }
        let library = soundsDirectory ?? FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)
            .first?.appendingPathComponent("Sounds", isDirectory: true)
        let candidates = [
            bundle.url(forResource: name, withExtension: nil),
            library?.appendingPathComponent(name, isDirectory: false)
        ].compactMap { $0 }
        let roots = [bundle.resourceURL, library].compactMap { $0?.resolvingSymlinksInPath().standardizedFileURL.path }
        guard let url = candidates.first(where: { candidate in
            let resolved = candidate.resolvingSymlinksInPath().standardizedFileURL
            return roots.contains(where: { resolved.path.hasPrefix($0 + "/") })
                && (try? resolved.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true
        }) else {
            throw HanlinAppleDeviceServiceError.invalidRequest("notification_sound_not_found")
        }
        let file: AVAudioFile
        do { file = try AVAudioFile(forReading: url) }
        catch { throw HanlinAppleDeviceServiceError.invalidRequest("notification_sound_unreadable") }
        let format = file.fileFormat.streamDescription.pointee.mFormatID
        guard [kAudioFormatLinearPCM, kAudioFormatAppleIMA4, kAudioFormatULaw, kAudioFormatALaw].contains(format),
              file.processingFormat.sampleRate.isFinite, file.processingFormat.sampleRate > 0 else {
            throw HanlinAppleDeviceServiceError.invalidRequest("notification_sound_format")
        }
        let duration = Double(file.length) / file.processingFormat.sampleRate
        guard duration > 0, duration < 30 else {
            throw HanlinAppleDeviceServiceError.invalidRequest("notification_sound_duration")
        }
        return url
    }

    /// Returns only after UserNotifications accepts the schedule. Future delivery
    /// remains subject to system settings, trigger conditions and device state.
    public func scheduleWithReceipt(
        _ notification: HanlinScriptLocalNotification
    ) async throws -> HanlinAppleMutationReceipt {
        try await scheduleWithReceipt(notification, inputBudget: .standard)
    }

    public func scheduleWithReceipt(
        _ notification: HanlinScriptLocalNotification, inputBudget: HanlinAppleNotificationInputBudget
    ) async throws -> HanlinAppleMutationReceipt {
        try await schedule(notification, inputBudget: inputBudget)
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
        } else if let location = request.trigger as? UNLocationNotificationTrigger,
                  let region = location.region as? CLCircularRegion {
            trigger = .init(kind: .location, repeats: location.repeats, region: .init(
                identifier: region.identifier, latitude: region.center.latitude,
                longitude: region.center.longitude, radiusMeters: region.radius,
                notifyOnEntry: region.notifyOnEntry, notifyOnExit: region.notifyOnExit
            ))
            triggerType = "location"
            nextDate = nil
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

}
#endif
