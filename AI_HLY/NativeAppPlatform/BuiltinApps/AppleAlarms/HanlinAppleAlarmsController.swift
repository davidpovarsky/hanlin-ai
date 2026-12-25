#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(AlarmKit)
import Foundation
import HanlinLocalization
import Observation
import HanlinScriptDeviceServices

@MainActor @Observable
final class HanlinAppleAlarmsController {
    private(set) var alarms: [HanlinAppleAlarmValue] = []
    private(set) var authorizationStatus = HanlinAppleAlarmService.authorizationStatus
    private(set) var isLoading = false
    private(set) var hasLoaded = false
    private(set) var requestingAuthorization = false
    private(set) var busyIDs: Set<UUID> = []
    private(set) var loadError: String?
    private(set) var actionErrors: [UUID: String] = [:]
    private(set) var notices: [UUID: String] = [:]
    @ObservationIgnored private let service = HanlinAppleAlarmService.shared
    @ObservationIgnored private var latestRead = UUID()
    @ObservationIgnored private var observationID = UUID()

    var isAuthorized: Bool { authorizationStatus == "authorized" }

    func alarm(id: UUID) -> HanlinAppleAlarmValue? { alarms.first { $0.id == id } }

    func refresh() async {
        let token = UUID()
        latestRead = token
        isLoading = true
        defer { if latestRead == token { isLoading = false } }
        do {
            let authorization = try await service.execute(.init(operation: .authorizationStatus))
            guard !Task.isCancelled, latestRead == token else { return }
            authorizationStatus = authorization.authorizationStatus
            guard isAuthorized else {
                alarms = []; hasLoaded = false; loadError = nil
                return
            }
            let result = try await service.execute(.init(operation: .list))
            guard !Task.isCancelled, latestRead == token else { return }
            alarms = result.alarms
            hasLoaded = true
            loadError = nil
        } catch {
            guard !Task.isCancelled, latestRead == token else { return }
            authorizationStatus = HanlinAppleAlarmService.authorizationStatus
            if !isAuthorized { alarms = []; hasLoaded = false }
            loadError = Self.message(for: error)
        }
    }

    /// The view task owns this stream. Every state notification refreshes the
    /// current native query, so a delayed event cannot overwrite a newer read.
    func observe() async {
        let owner = UUID()
        observationID = owner
        await refresh()
        guard !Task.isCancelled, observationID == owner, isAuthorized else { return }
        do {
            for try await _ in service.updates() {
                guard !Task.isCancelled, observationID == owner else { return }
                await refresh()
                if !isAuthorized { return }
            }
        } catch {
            guard !Task.isCancelled, observationID == owner else { return }
            loadError = Self.message(for: error)
        }
    }

    func requestAuthorization() async {
        guard !requestingAuthorization else { return }
        requestingAuthorization = true
        defer { requestingAuthorization = false }
        do {
            let result = try await service.execute(.init(operation: .requestAuthorization))
            authorizationStatus = result.authorizationStatus
            await refresh()
        } catch {
            if !Task.isCancelled { loadError = Self.message(for: error) }
        }
    }

    func perform(_ operation: HanlinAlarmOperation, id: UUID) async {
        guard busyIDs.insert(id).inserted else { return }
        defer { busyIDs.remove(id) }
        actionErrors[id] = nil
        notices[id] = nil
        do {
            let result = try await service.execute(.init(operation: operation, id: id))
            // The service acknowledges the accepted native mutation even if a
            // subsequent read fails. Never turn that receipt into a retry error.
            notices[id] = HanlinAppleAlarmText.string(result.verificationWarning == nil
                ? "The system accepted the update."
                : "The system accepted the update. Refresh to check the current state.")
            await refresh()
        } catch {
            if !Task.isCancelled { actionErrors[id] = Self.message(for: error) }
        }
    }

    static func message(for error: Error) -> String {
        guard let alarmError = error as? HanlinAppleAlarmError else { return error.localizedDescription }
        switch alarmError {
        case .permissionDenied: return HanlinAppleAlarmText.naming("Allow alarms for %@ in Settings to control this alarm.")
        case .notFound: return HanlinAppleAlarmText.string("This alarm is no longer available.")
        case .operationInProgress: return HanlinAppleAlarmText.string("This alarm is already being updated. Try again.")
        case .snoozeNotConfigured: return HanlinAppleAlarmText.string("Snooze is not configured for this alarm.")
        default: return error.localizedDescription
        }
    }
}

enum HanlinAppleAlarmDisplay {
    static func state(_ value: HanlinAppleAlarmState) -> String {
        let key: String
        switch value {
        case .scheduled: key = "Scheduled"
        case .countdown: key = "Counting down"
        case .paused: key = "Paused"
        case .alerting: key = "Ringing"
        case .unknown: key = "Status unavailable"
        }
        return HanlinAppleAlarmText.string(key)
    }

    static func actions(for alarm: HanlinAppleAlarmValue) -> [HanlinAlarmOperation] {
        switch alarm.state {
        case .countdown: [.pause, .stop, .cancel]
        case .paused: [.resume, .stop, .cancel]
        case .alerting: alarm.snoozeSeconds == nil ? [.stop, .cancel] : [.snooze, .stop, .cancel]
        case .scheduled, .unknown: [.cancel]
        }
    }

    static func action(_ operation: HanlinAlarmOperation) -> (title: String, symbol: String) {
        let values: (String, String)
        switch operation {
        case .pause: values = ("Pause", "pause")
        case .resume: values = ("Resume", "play")
        case .stop: values = ("Stop", "stop")
        case .snooze: values = ("Snooze", "zzz")
        case .cancel: values = ("Delete alarm", "trash")
        default: values = ("Update", "arrow.clockwise")
        }
        return (HanlinAppleAlarmText.string(values.0), values.1)
    }

    static func duration(_ seconds: TimeInterval) -> String {
        guard seconds.isFinite, seconds >= 0 else { return HanlinAppleAlarmText.string("Unavailable") }
        return Duration.seconds(seconds).formatted(.time(pattern: .hourMinuteSecond))
    }

    /// Civil clock values are formatted on a fixed UTC date to preserve an
    /// exact hour/minute even on a daylight-saving transition day.
    static func civilTime(hour: Int, minute: Int, locale: Locale) -> String {
        guard (0...23).contains(hour), (0...59).contains(minute) else {
            return HanlinAppleAlarmText.string("Unavailable")
        }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        guard let date = calendar.date(from: .init(year: 2001, month: 1, day: 1, hour: hour, minute: minute)) else {
            return HanlinAppleAlarmText.string("Unavailable")
        }
        let format = DateFormatter()
        format.locale = locale; format.timeZone = .gmt; format.calendar = calendar
        format.dateStyle = .none; format.timeStyle = .short
        return format.string(from: date)
    }

    static func weekdays(_ values: [HanlinAppleAlarmWeekday], locale: Locale) -> String {
        guard !values.isEmpty else { return HanlinAppleAlarmText.string("Next occurrence only") }
        let order: [HanlinAppleAlarmWeekday] = [.sunday, .monday, .tuesday, .wednesday, .thursday, .friday, .saturday]
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        let first = calendar.firstWeekday - 1
        let sorted = values.sorted { lhs, rhs in
            ((order.firstIndex(of: lhs) ?? 0) - first + 7) % 7
                < ((order.firstIndex(of: rhs) ?? 0) - first + 7) % 7
        }
        let names = sorted.compactMap { day in
            order.firstIndex(of: day).map { calendar.weekdaySymbols[$0] }
        }
        let formatter = ListFormatter()
        formatter.locale = locale
        return formatter.string(from: names) ?? names.joined(separator: ", ")
    }
}
#endif
