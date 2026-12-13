import Foundation
import Testing
@testable import HanlinScriptDeviceServices

@Suite("Calendar automatic reads retain original permissions and request identity")
struct HanlinAppleCalendarReadPolicyTests {
    private let full = HanlinAppleCalendarAuthorization(event: "full", reminder: "full")

    @Test(arguments: [
        "create_calendar", "update_calendar", "delete_calendar", "create_event",
        "update_event", "delete_event", "create_reminder", "update_reminder",
        "delete_reminder", "complete_reminder", "reopen_reminder", "request_access", "refresh"
    ])
    func effectsNeverBecomeAutomaticReads(operation: String) throws {
        var fields: [String: Any] = ["operation": operation]
        if operation.contains("calendar") {
            fields["entity_type"] = "event"
            fields["identifier"] = "calendar-id"
            if operation == "create_calendar" {
                fields["calendar"] = ["title": "Calendar", "source_identifier": "source-id"]
            } else if operation == "update_calendar" {
                fields["calendar"] = ["title": "Updated"]
            }
        } else if operation.contains("event") || operation.contains("reminder") {
            fields["identifier"] = "item-id"
            if operation == "create_event" {
                fields["item"] = ["title": "Event", "start_date": "2026-12-05T09:00:00Z",
                                  "end_date": "2026-12-05T10:00:00Z"]
            } else if operation == "create_reminder" {
                fields["item"] = ["title": "Reminder"]
            } else if operation.hasPrefix("update_") {
                fields["item"] = ["notes": "Update"]
            }
        }
        let json = String(decoding: try JSONSerialization.data(withJSONObject: fields), as: UTF8.self)
        let prepared = try HanlinAppleCalendarReadRequest.decode(json)
        #expect(prepared.eligibility(authorization: full) == .requiresExplicitAction)
        #expect(throws: (any Error).self) { try prepared.requireExistingAuthorization(full) }
    }

    @Test
    func eventAndReminderReadsRequireOnlyTheirOwnExistingFullAccess() throws {
        let events = try HanlinAppleCalendarReadRequest.decode(
            #"{"operation":"list_events","start_date":"2026-12-05","end_date":"2026-12-05"}"#
        )
        let reminders = try HanlinAppleCalendarReadRequest.decode(#"{"operation":"list_reminders"}"#)
        #expect(events.authorizationScope == .event && reminders.authorizationScope == .reminder)
        #expect(events.eligibility(authorization: .init(event: "full", reminder: "denied")) == .allowed)
        #expect(reminders.eligibility(authorization: .init(event: "denied", reminder: "full")) == .allowed)
        #expect(events.eligibility(authorization: .init(event: "write_only", reminder: "full")) == .needsExistingAuthorization)
        #expect(reminders.eligibility(authorization: .init(event: "full", reminder: "write_only")) == .needsExistingAuthorization)
    }

    @Test(arguments: ["not_determined", "restricted", "denied", "write_only", "unknown", "future-status"])
    func statusAndRevocationNeverCauseImplicitAccessRequests(status: String) throws {
        let query = try HanlinAppleCalendarReadRequest.decode(#"{"operation":"get_event","identifier":"event-id"}"#)
        #expect(query.eligibility(authorization: full) == .allowed)
        let revoked = HanlinAppleCalendarAuthorization(event: status, reminder: "full")
        #expect(query.eligibility(authorization: revoked) == .needsExistingAuthorization)
        #expect(throws: (any Error).self) { try query.requireExistingAuthorization(revoked) }
        let statusRead = try HanlinAppleCalendarReadRequest.decode(#"{"operation":"authorization_status"}"#)
        #expect(statusRead.authorizationScope == .none)
        #expect(statusRead.eligibility(authorization: revoked) == .allowed)
    }

    @Test
    func mixedEntityScopeRequiresBothGrantsUnlessExplicitlyNarrowed() throws {
        let both = try HanlinAppleCalendarReadRequest.decode(#"{"operation":"list_sources"}"#)
        let events = try HanlinAppleCalendarReadRequest.decode(#"{"operation":"list_calendars","entity_type":"event"}"#)
        let reminders = try HanlinAppleCalendarReadRequest.decode(#"{"operation":"list_calendars","entity_type":"reminder"}"#)
        #expect(both.authorizationScope == .both)
        #expect(both.eligibility(authorization: full) == .allowed)
        #expect(both.eligibility(authorization: .init(event: "full", reminder: "denied")) == .needsExistingAuthorization)
        #expect(both.eligibility(authorization: .init(event: "denied", reminder: "full")) == .needsExistingAuthorization)
        #expect(events.eligibility(authorization: .init(event: "full", reminder: "denied")) == .allowed)
        #expect(reminders.eligibility(authorization: .init(event: "denied", reminder: "full")) == .allowed)
    }

    @Test
    func preparationSealsTheWholeOriginalValueAgainstArgumentReplacement() throws {
        var original = try HanlinCalendarOperationRequest.decode(
            #"{"operation":"get_event","identifier":"original-id","occurrence_date":"2026-12-05T09:00:00Z"}"#
        )
        let prepared = try HanlinAppleCalendarReadRequest(request: original)
        original.operation = .deleteEvent
        original.identifier = "different-id"
        var copiedRequest = prepared.request
        copiedRequest.operation = .requestAccess
        copiedRequest.entityType = "both"
        #expect(prepared.request.operation == .getEvent)
        #expect(prepared.request.identifier == "original-id")
        #expect(prepared.request.occurrenceDate == "2026-12-05T09:00:00Z")
        #expect(prepared.eligibility(authorization: full) == .allowed)
        #expect(try HanlinAppleCalendarReadRequest(request: original).eligibility(authorization: full) == .requiresExplicitAction)
        #expect(try HanlinAppleCalendarReadRequest(request: copiedRequest).eligibility(authorization: full) == .requiresExplicitAction)
    }

    @Test(arguments: [
        #"{"operation":"list_events"}"#,
        #"{"operation":"get_event","identifier":"id","entity_type":"reminder"}"#,
        #"{"operation":"list_reminders","item":{"title":"hidden mutation"}}"#,
        #"{"operation":"list_reminders","unexpected":true}"#,
        #"{"operation":"list_events","start_date":"invalid","end_date":"2026-12-05"}"#
    ])
    func invalidRequestsCannotAcquirePreparedReadStatus(json: String) {
        #expect(throws: (any Error).self) { try HanlinAppleCalendarReadRequest.decode(json) }
    }
}

#if os(iOS)
@Suite("Original Calendar automatic read dispatch without permission prompts")
struct HanlinAppleCalendarAutomaticReadNativeTests {
    @MainActor @Test
    func freshDeniedGrantIsRecheckedAtNativeExecution() async throws {
        let prepared = try HanlinAppleCalendarReadRequest.decode(
            #"{"operation":"list_events","start_date":"2026-12-05","end_date":"2026-12-05"}"#
        )
        #expect(prepared.eligibility(authorization: .init(event: "full", reminder: "full")) == .allowed)
        let current = HanlinAppleCalendarService.authorizationStatus()
        // This test owns an isolated simulator with no Calendar grant. A reused
        // authorized device does not satisfy the fixture and must not fake PASS.
        try #require(current.event != "full")
        let service = HanlinAppleCalendarService()
        await #expect(throws: (any Error).self) {
            try await service.executeAutomaticRead(prepared)
        }
        #expect(HanlinAppleCalendarService.authorizationStatus() == current)
    }

    @MainActor @Test
    func authorizationObservationUsesOriginalDispatchWithoutPrompt() async throws {
        let current = HanlinAppleCalendarService.authorizationStatus()
        let prepared = try HanlinAppleCalendarReadRequest.decode(#"{"operation":"authorization_status"}"#)
        let result = try await HanlinAppleCalendarService().executeAutomaticRead(prepared)
        #expect(result.operation == .authorizationStatus && !result.committed)
        #expect(HanlinAppleCalendarService.authorizationStatus() == current)
    }

    @MainActor @Test
    func automaticPermissionRequestIsRejectedBeforeOriginalPermissionBranch() async throws {
        let current = HanlinAppleCalendarService.authorizationStatus()
        let prepared = try HanlinAppleCalendarReadRequest.decode(
            #"{"operation":"request_access","entity_type":"event","access":"full"}"#
        )
        await #expect(throws: (any Error).self) {
            try await HanlinAppleCalendarService().executeAutomaticRead(prepared)
        }
        #expect(HanlinAppleCalendarService.authorizationStatus() == current)
    }
}
#endif
