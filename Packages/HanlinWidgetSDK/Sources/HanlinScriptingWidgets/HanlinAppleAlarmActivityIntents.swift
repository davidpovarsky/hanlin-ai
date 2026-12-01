#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(AlarmKit)
import AlarmKit
import AppIntents
import Foundation
import HanlinLocalization
import HanlinScriptDeviceServices

/// Widget controls use AlarmKit's actual ID and the same native service as tools,
/// scripts and App Intents. LiveActivityIntent runs in the owning app process.
enum HanlinAlarmActivityAction {
    static func request(_ operation: HanlinAlarmOperation, alarmID: String) throws -> HanlinAlarmOperationRequest {
        guard let id = UUID(uuidString: alarmID) else { throw Failure.invalidID }
        return .init(operation: operation, id: id)
    }

    @MainActor
    static func perform(_ operation: HanlinAlarmOperation, alarmID: String) async throws {
        let request = try request(operation, alarmID: alarmID)
        do { _ = try await HanlinAppleAlarmService.shared.execute(request) }
        catch let error as HanlinAppleAlarmError {
            switch error {
            case .permissionDenied: throw Failure.permission
            case .notFound: throw Failure.notFound
            case .operationInProgress: throw Failure.busy
            case .snoozeNotConfigured: throw Failure.noSnooze
            default: throw error
            }
        }
    }

    enum Failure: LocalizedError {
        case invalidID, permission, notFound, busy, noSnooze
        var errorDescription: String? {
            let key: String.LocalizationValue
            switch self {
            case .invalidID: key = "This alarm could not be identified."
            case .permission: key = "Allow alarms for Hanlin in Settings to control this alarm."
            case .notFound: key = "This alarm is no longer available."
            case .busy: key = "This alarm is already being updated. Try again."
            case .noSnooze: key = "Snooze is not configured for this alarm."
            }
            return String(localized: key, table: "AlarmNativeTools", bundle: HanlinLocalization.bundle)
        }
    }
}

public struct HanlinPauseAlarmIntent: LiveActivityIntent {
    public static let title = LocalizedStringResource("Pause alarm countdown", table: "HanlinAppIntents")
    public static let isDiscoverable = false
    @Parameter(title: LocalizedStringResource("Alarm ID", table: "HanlinAppIntents"))
    public var alarmID: String
    public init() { alarmID = "" }
    public init(alarmID: UUID) { self.alarmID = alarmID.uuidString }
    public func perform() async throws -> some IntentResult {
        try await HanlinAlarmActivityAction.perform(.pause, alarmID: alarmID)
        return .result()
    }
}

public struct HanlinResumeAlarmIntent: LiveActivityIntent {
    public static let title = LocalizedStringResource("Resume alarm countdown", table: "HanlinAppIntents")
    public static let isDiscoverable = false
    @Parameter(title: LocalizedStringResource("Alarm ID", table: "HanlinAppIntents"))
    public var alarmID: String
    public init() { alarmID = "" }
    public init(alarmID: UUID) { self.alarmID = alarmID.uuidString }
    public func perform() async throws -> some IntentResult {
        try await HanlinAlarmActivityAction.perform(.resume, alarmID: alarmID)
        return .result()
    }
}

public struct HanlinStopAlarmIntent: LiveActivityIntent {
    public static let title = LocalizedStringResource("Stop alarm", table: "HanlinAppIntents")
    public static let isDiscoverable = false
    @Parameter(title: LocalizedStringResource("Alarm ID", table: "HanlinAppIntents"))
    public var alarmID: String
    public init() { alarmID = "" }
    public init(alarmID: UUID) { self.alarmID = alarmID.uuidString }
    public func perform() async throws -> some IntentResult {
        try await HanlinAlarmActivityAction.perform(.stop, alarmID: alarmID)
        return .result()
    }
}

public struct HanlinSnoozeAlarmIntent: LiveActivityIntent {
    public static let title = LocalizedStringResource("Snooze alarm", table: "HanlinAppIntents")
    public static let isDiscoverable = false
    @Parameter(title: LocalizedStringResource("Alarm ID", table: "HanlinAppIntents"))
    public var alarmID: String
    public init() { alarmID = "" }
    public init(alarmID: UUID) { self.alarmID = alarmID.uuidString }
    public func perform() async throws -> some IntentResult {
        try await HanlinAlarmActivityAction.perform(.snooze, alarmID: alarmID)
        return .result()
    }
}
#endif
