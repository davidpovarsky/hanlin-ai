import Foundation

/// A validated, immutable copy of an original Calendar request. Eligibility is
/// evaluated against a fresh authorization snapshot; preparing a query never
/// grants access or requests an operating-system prompt.
public struct HanlinAppleCalendarReadRequest: Sendable {
    public enum Eligibility: String, Codable, Sendable {
        case allowed
        case requiresExplicitAction
        case needsExistingAuthorization
    }

    public enum AuthorizationScope: String, Codable, Sendable {
        case none
        case event
        case reminder
        case both
    }

    public let request: HanlinCalendarOperationRequest
    public let authorizationScope: AuthorizationScope

    public init(request: HanlinCalendarOperationRequest) throws {
        try request.validate()
        self.request = request
        if request.operation == .authorizationStatus {
            authorizationScope = .none
        } else {
            switch request.operation.authorizationEntityType ?? request.entityType ?? "both" {
            case "event": authorizationScope = .event
            case "reminder": authorizationScope = .reminder
            default: authorizationScope = .both
            }
        }
    }

    /// Uses the original strict wire decoder, including its unknown-field and
    /// operation-specific validation, before sealing the value passed to execute.
    public static func decode(_ argumentsJSON: String) throws -> Self {
        try .init(request: HanlinCalendarOperationRequest.decode(argumentsJSON))
    }

    public func eligibility(authorization: HanlinAppleCalendarAuthorization) -> Eligibility {
        guard isAutomaticReadOperation else { return .requiresExplicitAction }
        switch authorizationScope {
        case .none: return .allowed
        case .event:
            return authorization.event == "full" ? .allowed : .needsExistingAuthorization
        case .reminder:
            return authorization.reminder == "full" ? .allowed : .needsExistingAuthorization
        case .both:
            return authorization.event == "full" && authorization.reminder == "full"
                ? .allowed : .needsExistingAuthorization
        }
    }

    /// Excludes permission requests, refresh and all mutations explicitly. Adding
    /// an original operation requires deciding its policy in this exhaustive switch.
    private var isAutomaticReadOperation: Bool {
        switch request.operation {
        case .authorizationStatus, .listSources, .getSource, .listCalendars,
             .getCalendar, .defaultCalendar, .listEvents, .getEvent,
             .listReminders, .getReminder, .findByExternalIdentifier:
            return true
        case .requestAccess, .refresh, .createCalendar, .updateCalendar, .deleteCalendar,
             .createEvent, .updateEvent, .deleteEvent, .createReminder,
             .updateReminder, .deleteReminder, .completeReminder, .reopenReminder:
            return false
        }
    }

    /// Called again immediately before original native dispatch. A prior
    /// eligibility result is informational and cannot authorize a later request.
    func requireExistingAuthorization(_ authorization: HanlinAppleCalendarAuthorization) throws {
        switch eligibility(authorization: authorization) {
        case .allowed:
            return
        case .requiresExplicitAction:
            throw HanlinAppleDeviceServiceError.invalidRequest("calendar_automatic_read_requires_explicit_action")
        case .needsExistingAuthorization:
            let missingEvents = authorizationScope == .event ||
                (authorizationScope == .both && authorization.event != "full")
            throw HanlinAppleDeviceServiceError.denied(missingEvents ? .calendar : .reminders)
        }
    }
}
