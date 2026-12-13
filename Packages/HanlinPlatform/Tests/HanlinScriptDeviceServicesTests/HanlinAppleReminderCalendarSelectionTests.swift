#if os(iOS)
import EventKit
import Testing
@testable import HanlinScriptDeviceServices

@Suite("Reminder exact calendar selection")
struct HanlinAppleReminderCalendarSelectionTests {
    @Test(arguments: ["missing-list", "", " "])
    func explicitMissingCalendarNeverFallsBack(identifier: String) {
        let store = EKEventStore()
        let existing = EKCalendar(for: .reminder, eventStore: store)
        let defaultList = EKCalendar(for: .reminder, eventStore: store)
        var fallbackCalls = 0
        #expect(throws: (any Error).self) {
            try HanlinAppleCalendarService.resolveReminderCalendar(
                identifier: identifier, existing: existing, lookup: { _ in nil },
                defaultCalendar: { fallbackCalls += 1; return defaultList }
            )
        }
        #expect(fallbackCalls == 0)
    }

    @Test
    func exactSelectionPreservesRequestedNativeCalendarIdentity() throws {
        let store = EKEventStore()
        let requested = EKCalendar(for: .reminder, eventStore: store)
        let existing = EKCalendar(for: .reminder, eventStore: store)
        var lookedUp: [String] = []
        let actual = try HanlinAppleCalendarService.resolveReminderCalendar(
            identifier: "chosen", existing: existing,
            lookup: { lookedUp.append($0); return requested },
            defaultCalendar: { Issue.record("Explicit selection must not use the default list"); return nil }
        )
        #expect(actual === requested)
        #expect(lookedUp == ["chosen"])
    }

    @Test
    func omittedSelectionRetainsExistingListOrUsesDefaultForCreation() throws {
        let store = EKEventStore()
        let existing = EKCalendar(for: .reminder, eventStore: store)
        let defaultList = EKCalendar(for: .reminder, eventStore: store)
        var fallbackCalls = 0
        let retained = try HanlinAppleCalendarService.resolveReminderCalendar(
            identifier: nil, existing: existing,
            lookup: { _ in Issue.record("No explicit list to look up"); return nil },
            defaultCalendar: { fallbackCalls += 1; return defaultList }
        )
        #expect(retained === existing && fallbackCalls == 0)
        let created = try HanlinAppleCalendarService.resolveReminderCalendar(
            identifier: nil, existing: nil, lookup: { _ in nil },
            defaultCalendar: { fallbackCalls += 1; return defaultList }
        )
        #expect(created === defaultList && fallbackCalls == 1)
        #expect(throws: (any Error).self) {
            try HanlinAppleCalendarService.resolveReminderCalendar(
                identifier: nil, existing: nil, lookup: { _ in nil }, defaultCalendar: { nil }
            )
        }
    }
}
#endif
