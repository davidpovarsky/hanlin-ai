#if os(iOS)
import EventKit
import Foundation
import Testing
@testable import HanlinScriptDeviceServices

/// Native objects only: no permission request, store fetch, save or removal.
@MainActor
@Suite("Original reminder search uses native location")
struct HanlinAppleReminderLocationSearchTests {
    private func reminder(
        in store: EKEventStore, title: String = "Buy supplies",
        notes: String? = nil, location: String? = nil, due: Date? = nil
    ) -> EKReminder {
        let value = EKReminder(eventStore: store)
        value.title = title
        value.notes = notes
        value.location = location
        if let due {
            var components = Calendar.current.dateComponents(
                [.year, .month, .day, .hour, .minute, .second], from: due)
            components.calendar = .current
            components.timeZone = .current
            value.dueDateComponents = components
        }
        return value
    }

    @Test func locationOnlyCriteriaUsesNativeFieldAndOriginalTypedDTO() throws {
        let store = EKEventStore()
        let value = reminder(in: store, notes: "Ordinary note", location: "North Office")
        let calendar = EKCalendar(for: .reminder, eventStore: store)
        calendar.title = "In-memory test list"
        value.calendar = calendar
        value.priority = 5
        let request = try HanlinCalendarSearchRequest(location: "North Office", eventType: "reminder")
        let results: [HanlinSystemEvent] = HanlinAppleCalendarService.reminderSearchResults([value], matching: request)
        let result = try #require(results.first)
        #expect(results.count == 1 && result.type == "reminder")
        #expect(result.title == value.title && result.location == value.location)
        #expect(result.notes == value.notes && result.priority == value.priority)
        #expect(result.completed == value.isCompleted)
        #expect(result.identifier == value.calendarItemIdentifier)
        #expect(result.calendarID == calendar.calendarIdentifier)
        #expect(result.dueDate == value.dueDateComponents?.date)
        #expect(result.startDate == nil && result.endDate == nil && result.occurrenceDate == nil)
    }

    @Test(arguments: ["title", "notes"])
    func titleOrNotesCannotSubstituteForDifferentNativeLocation(_ field: String) throws {
        let store = EKEventStore()
        let value = reminder(in: store,
            title: field == "title" ? "North Office" : "Buy supplies",
            notes: field == "notes" ? "North Office" : nil, location: "South Office")
        let request = try HanlinCalendarSearchRequest(location: "North Office", eventType: "reminder")
        #expect(HanlinAppleCalendarService.reminderSearchResults([value], matching: request).isEmpty)
    }

    @Test func keywordAndLocationRemainIndependentConditions() throws {
        let store = EKEventStore()
        let match = reminder(in: store, title: "Invoice", location: "North Office")
        let wrongKeyword = reminder(in: store, title: "Groceries", location: "North Office")
        let wrongLocation = reminder(in: store, title: "Invoice", location: "South Office")
        let request = try HanlinCalendarSearchRequest(keyword: "invoice", location: "north", eventType: "reminder")
        let results = HanlinAppleCalendarService.reminderSearchResults(
            [wrongKeyword, match, wrongLocation], matching: request)
        #expect(results.count == 1 && results.first?.title == match.title)
        #expect(results.first?.location == match.location)
    }

    @Test(arguments: ["title", "notes"])
    func keywordSearchStillUsesTitleAndNotes(_ field: String) throws {
        let store = EKEventStore()
        let value = reminder(in: store,
            title: field == "title" ? "Invoice" : "Buy supplies",
            notes: field == "notes" ? "Invoice" : nil, location: "South Office")
        let request = try HanlinCalendarSearchRequest(keyword: "invoice", eventType: "reminder")
        #expect(HanlinAppleCalendarService.reminderSearchResults([value], matching: request).count == 1)
    }

    @Test(arguments: [Optional<String>.none, .some(""), .some("   ")])
    func absentOrEmptyLocationQueryPreservesOriginalNormalization(_ location: String?) throws {
        let store = EKEventStore()
        let value = reminder(in: store, title: "Invoice")
        let request = try HanlinCalendarSearchRequest(keyword: "invoice", location: location, eventType: "reminder")
        #expect(request.location == nil)
        let results = HanlinAppleCalendarService.reminderSearchResults([value], matching: request)
        #expect(results.count == 1 && results.first?.location == nil)
        #expect(results.first?.priority == nil)
    }

    @Test(arguments: [Optional<String>.none, .some("")])
    func missingNativeLocationCannotMatchRequestedLocation(_ location: String?) throws {
        let store = EKEventStore()
        let value = reminder(in: store, title: "North Office", notes: "North Office", location: location)
        let request = try HanlinCalendarSearchRequest(location: "North Office", eventType: "reminder")
        #expect(HanlinAppleCalendarService.reminderSearchResults([value], matching: request).isEmpty)
    }

    @Test func nativeLocationKeepsCaseInsensitiveSubstringBehavior() throws {
        let store = EKEventStore()
        let value = reminder(in: store, location: "Tel Aviv - North Office")
        let request = try HanlinCalendarSearchRequest(location: "tel aviv", eventType: "reminder")
        let results = HanlinAppleCalendarService.reminderSearchResults([value], matching: request)
        #expect(results.count == 1 && results.first?.location == value.location)
    }

    @Test func dueDateBoundsStillConstrainLocationResults() throws {
        let store = EKEventStore()
        let day = Calendar.current.startOfDay(for: Date(timeIntervalSince1970: 1_799_424_000))
        let before = reminder(in: store, location: "North Office", due: day.addingTimeInterval(-3_600))
        let inside = reminder(in: store, location: "North Office", due: day.addingTimeInterval(43_200))
        let after = reminder(in: store, location: "North Office", due: day.addingTimeInterval(129_600))
        let undated = reminder(in: store, location: "North Office")
        let request = try HanlinCalendarSearchRequest(
            startDate: day, endDate: day, location: "North Office", eventType: "reminder")
        let results = HanlinAppleCalendarService.reminderSearchResults(
            [before, inside, after, undated], matching: request)
        #expect(results.count == 1)
        #expect(results.first?.dueDate == inside.dueDateComponents?.date)
        #expect(results.first?.location == inside.location)
    }
}
#endif
