import Foundation
#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(AlarmKit)
@preconcurrency import AlarmKit
import ActivityKit
import SwiftUI

/// Shared with the original host Widget Extension's AlarmKit ActivityConfiguration.
/// The native Alarm query does not return metadata; durable history remains the
/// responsibility of the existing host/widget receipt store.
public struct HanlinAppleAlarmMetadata: AlarmMetadata {
    public let title: String
    public let localeIdentifier: String

    public init(title: String, localeIdentifier: String) {
        self.title = title; self.localeIdentifier = localeIdentifier
    }
}

/// The sole native AlarmKit business implementation. Host adapters retain their
/// own caller scope and durable receipts and delegate system operations here.
@MainActor
public final class HanlinAppleAlarmService {
    public static let shared = HanlinAppleAlarmService()
    private static var inFlightIDs: Set<UUID> = []
    private var manager: AlarmManager { AlarmManager.shared }

    public init() {}

    public static var authorizationStatus: String {
        switch AlarmManager.shared.authorizationState {
        case .notDetermined: "notDetermined"
        case .denied: "denied"
        case .authorized: "authorized"
        @unknown default: "unknown"
        }
    }

    public func execute(_ request: HanlinAlarmOperationRequest) async throws -> HanlinAlarmOperationResult {
        try await execute(request, inputBudget: .standard)
    }

    public func execute(_ request: HanlinAlarmOperationRequest,
                        inputBudget: HanlinAppleAlarmInputBudget) async throws -> HanlinAlarmOperationResult {
        try Task.checkCancellation()
        try request.validate(inputBudget: inputBudget)
        if request.operation == .authorizationStatus {
            return .init(operation: request.operation, authorizationStatus: Self.authorizationStatus)
        }
        if request.operation == .requestAuthorization {
            try requireUsageDescription()
            _ = try await manager.requestAuthorization()
            return .init(operation: request.operation, authorizationStatus: Self.authorizationStatus)
        }
        if request.operation == .scheduleAlarm || request.operation == .startTimer {
            try requireUsageDescription()
            if manager.authorizationState == .notDetermined {
                _ = try await manager.requestAuthorization()
            }
        }
        try Task.checkCancellation()
        guard manager.authorizationState == .authorized else { throw HanlinAppleAlarmError.permissionDenied }
        var result = HanlinAlarmOperationResult(operation: request.operation, authorizationStatus: Self.authorizationStatus)
        if request.operation == .list {
            let all = try manager.alarms.map(Self.value).filter { request.state == nil || $0.state == request.state }
                .sorted { $0.id.uuidString < $1.id.uuidString }
            let offset = min(request.offset ?? 0, all.count)
            let count = min(request.limit ?? (all.count - offset), all.count - offset)
            result.alarms = Array(all.dropFirst(offset).prefix(count))
            result.totalCount = all.count; result.truncated = offset + count < all.count
            return result
        }
        guard let id = request.id else { throw HanlinAppleDeviceServiceError.invalidRequest("alarm_id_required") }
        if request.operation == .get {
            guard let alarm = try manager.alarms.first(where: { $0.id == id }) else { throw HanlinAppleAlarmError.notFound(id) }
            result.alarms = [Self.value(alarm)]
            return result
        }
        guard Self.inFlightIDs.insert(id).inserted else { throw HanlinAppleAlarmError.operationInProgress(id) }
        defer { Self.inFlightIDs.remove(id) }
        try Task.checkCancellation()
        if request.operation == .scheduleAlarm || request.operation == .startTimer {
            // Native schedule may replace a same-ID alarm. Never silently overwrite
            // another running operation; replacement is explicit cancel + schedule.
            guard try !manager.alarms.contains(where: { $0.id == id }) else { throw HanlinAppleAlarmError.alreadyExists(id) }
            let configuration = try Self.configuration(request, inputBudget: inputBudget)
            try Task.checkCancellation()
            let alarm = try await manager.schedule(id: id, configuration: configuration)
            result.alarms = [Self.value(alarm)]
        } else {
            guard let alarm = try manager.alarms.first(where: { $0.id == id }) else { throw HanlinAppleAlarmError.notFound(id) }
            try Task.checkCancellation()
            switch request.operation {
            case .pause: try manager.pause(id: id)
            case .resume: try manager.resume(id: id)
            case .stop: try manager.stop(id: id)
            case .cancel: try manager.cancel(id: id)
            case .snooze:
                guard alarm.countdownDuration?.postAlert != nil else { throw HanlinAppleAlarmError.snoozeNotConfigured(id) }
                try manager.countdown(id: id)
            default: throw HanlinAppleDeviceServiceError.invalidRequest("unsupported_alarm_operation")
            }
            // A successful native mutation is never hidden by a later read failure
            // or task cancellation, which could cause an unsafe retry.
            do { result.alarms = try manager.alarms.filter { $0.id == id }.map(Self.value) }
            catch { result.verificationWarning = "The native operation was accepted; current alarm state could not be read back." }
        }
        result.receipt = .init(operationID: "alarms." + request.operation.rawValue,
                               ids: [id.uuidString.lowercased()], meaning: .acceptedBySystem)
        return result
    }

    /// Native state snapshots, including changes made while the process was not
    /// running. This is an observation stream, not a lossless receipt history.
    public func updates() -> AsyncThrowingStream<[HanlinAppleAlarmValue], Error> {
        AsyncThrowingStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let task = Task { @MainActor in
                do {
                    try Task.checkCancellation()
                    guard self.manager.authorizationState == .authorized else { throw HanlinAppleAlarmError.permissionDenied }
                    for await values in self.manager.alarmUpdates {
                        try Task.checkCancellation()
                        continuation.yield(values.map(Self.value))
                    }
                    continuation.finish()
                } catch { continuation.finish(throwing: error) }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private func requireUsageDescription() throws {
        guard let text = Bundle.main.object(forInfoDictionaryKey: "NSAlarmKitUsageDescription") as? String,
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw HanlinAppleAlarmError.missingUsageDescription
        }
    }

    static func nativeSchedule(_ value: HanlinAppleAlarmSchedule) -> Alarm.Schedule {
        switch value.kind {
        case .fixed: return .fixed(value.fixedDate!)
        case .relative:
            let days = (value.weekdays ?? []).map { day -> Locale.Weekday in
                switch day {
                case .sunday: .sunday
                case .monday: .monday
                case .tuesday: .tuesday
                case .wednesday: .wednesday
                case .thursday: .thursday
                case .friday: .friday
                case .saturday: .saturday
                }
            }
            return .relative(.init(time: .init(hour: value.hour!, minute: value.minute!),
                                   repeats: days.isEmpty ? .never : .weekly(days)))
        }
    }

    static func scheduleValue(_ value: Alarm.Schedule) -> HanlinAppleAlarmSchedule? {
        switch value {
        case .fixed(let date): return .init(fixedDate: date)
        case .relative(let relative):
            let weekdays: [HanlinAppleAlarmWeekday]
            switch relative.repeats {
            case .never: weekdays = []
            case .weekly(let days):
                weekdays = days.compactMap { day in
                    switch day {
                    case .sunday: .sunday
                    case .monday: .monday
                    case .tuesday: .tuesday
                    case .wednesday: .wednesday
                    case .thursday: .thursday
                    case .friday: .friday
                    case .saturday: .saturday
                    @unknown default: nil
                    }
                }
                guard weekdays.count == days.count else { return nil }
            @unknown default: return nil
            }
            return .init(hour: relative.time.hour, minute: relative.time.minute, weekdays: weekdays)
        @unknown default: return nil
        }
    }

    static func value(_ alarm: Alarm) -> HanlinAppleAlarmValue {
        let state: HanlinAppleAlarmState
        switch alarm.state {
        case .scheduled: state = .scheduled
        case .countdown: state = .countdown
        case .paused: state = .paused
        case .alerting: state = .alerting
        @unknown default: state = .unknown
        }
        return .init(id: alarm.id, state: state, schedule: alarm.schedule.flatMap(scheduleValue),
                     preAlertSeconds: alarm.countdownDuration?.preAlert,
                     snoozeSeconds: alarm.countdownDuration?.postAlert)
    }

    static func configuration(_ request: HanlinAlarmOperationRequest) throws -> AlarmManager.AlarmConfiguration<HanlinAppleAlarmMetadata> {
        try configuration(request, inputBudget: .standard)
    }

    static func configuration(_ request: HanlinAlarmOperationRequest,
                              inputBudget: HanlinAppleAlarmInputBudget) throws -> AlarmManager.AlarmConfiguration<HanlinAppleAlarmMetadata> {
        try request.validate(inputBudget: inputBudget)
        guard let title = request.title else { throw HanlinAppleDeviceServiceError.invalidRequest("alarm_title_required") }
        let locale = request.localeIdentifier ?? Locale.current.identifier
        let hebrew = Locale(identifier: locale).language.languageCode?.identifier == "he"
        let options = request.presentation ?? .init()
        let hasCountdown = request.durationSeconds != nil || request.preAlertSeconds != nil || request.snoozeSeconds != nil
        let snooze: AlarmButton? = request.snoozeSeconds.map { _ in
            .init(text: LocalizedStringResource(stringLiteral: options.snoozeButtonTitle ?? (hebrew ? "נודניק" : "Snooze")),
                  textColor: .white, systemImageName: "zzz")
        }
        let alert = AlarmPresentation.Alert(title: LocalizedStringResource(stringLiteral: title),
                                            secondaryButton: snooze,
                                            secondaryButtonBehavior: snooze == nil ? nil : .countdown)
        let countdown: AlarmPresentation.Countdown? = hasCountdown ? .init(
            title: LocalizedStringResource(stringLiteral: options.countdownTitle ?? title),
            pauseButton: .init(text: LocalizedStringResource(stringLiteral: options.pauseButtonTitle ?? (hebrew ? "השהיה" : "Pause")),
                               textColor: .white, systemImageName: "pause.fill")) : nil
        let paused: AlarmPresentation.Paused? = hasCountdown ? .init(
            title: LocalizedStringResource(stringLiteral: options.pausedTitle ?? (hebrew ? "מושהה" : "Paused")),
            resumeButton: .init(text: LocalizedStringResource(stringLiteral: options.resumeButtonTitle ?? (hebrew ? "המשך" : "Resume")),
                                textColor: .white, systemImageName: "play.fill")) : nil
        let tint = options.tint.map { Color(.sRGB, red: $0.red, green: $0.green, blue: $0.blue, opacity: $0.opacity) } ?? .accentColor
        let attributes = AlarmAttributes(
            presentation: AlarmPresentation(alert: alert, countdown: countdown, paused: paused),
            metadata: HanlinAppleAlarmMetadata(title: title, localeIdentifier: locale), tintColor: tint)
        let duration: Alarm.CountdownDuration? = hasCountdown ? .init(
            preAlert: request.durationSeconds ?? request.preAlertSeconds, postAlert: request.snoozeSeconds) : nil
        return .init(countdownDuration: duration, schedule: request.schedule.map(nativeSchedule),
                     attributes: attributes, appEntityIdentifier: nil,
                     sound: request.soundName.map { .named($0) } ?? .default)
    }
}
#endif
