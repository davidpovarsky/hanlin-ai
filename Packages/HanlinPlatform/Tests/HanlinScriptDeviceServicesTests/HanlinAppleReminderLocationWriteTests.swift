#if os(iOS)
import EventKit
import Foundation
import Testing
@testable import HanlinScriptDeviceServices

/// Exercises the real pre-save native field binding and receipt projection.
/// No authorization request or EventKit store fetch/save/removal is performed.
@MainActor
@Suite("Legacy reminder write preserves native location")
struct HanlinAppleReminderLocationWriteTests {
    private func configure(_ request: HanlinCalendarWriteRequest, native: EKReminder) throws {
        try HanlinAppleCalendarService.configureReminderForSave(
            native, title: request.title, notes: request.notes, priority: request.priority ?? 0,
            isCompleted: false, completionDate: nil, dueDateComponentValues: nil,
            timeZoneIdentifier: nil, alarmRelativeOffset: request.reminderOffset,
            alarmAbsoluteDate: request.reminderAbsoluteDate, location: request.location)
    }

    @Test(arguments: ["North Office", "", "רחוב הרצל 10"])
    func explicitLegacyLocationReachesNativeRecordAndReceipt(_ location: String) throws {
        let store = EKEventStore()
        let native = EKReminder(eventStore: store)
        let request = try HanlinCalendarWriteRequest(type: "reminder", title: "Buy supplies",
            location: location, notes: "Original note", priority: 4)
        try configure(request, native: native)
        #expect(native.location == location)
        #expect(native.title == request.title && native.notes == request.notes)
        let result = HanlinAppleCalendarService.legacyReminderWriteResult(request, savedReminder: native)
        #expect(result.type == "reminder" && result.location == native.location)
        #expect(result.identifier == native.calendarItemIdentifier)
        #expect(result.title == request.title && result.notes == request.notes)
        #expect(result.priority == request.priority && result.completed == false)
    }

    @Test func nilLocationPreservesExistingSDKNativeLocationAndAlarm() throws {
        let store = EKEventStore()
        let native = EKReminder(eventStore: store)
        native.title = "Before"
        native.location = "Existing location"
        native.addAlarm(EKAlarm(relativeOffset: -120))
        let identifier = native.calendarItemIdentifier
        try HanlinAppleCalendarService.configureReminderForSave(
            native, title: "Updated title", notes: "Updated note", priority: 2,
            isCompleted: false, completionDate: nil, dueDateComponentValues: nil,
            timeZoneIdentifier: nil, alarmRelativeOffset: nil,
            alarmAbsoluteDate: nil, location: nil)
        #expect(native.location == "Existing location")
        #expect(native.calendarItemIdentifier == identifier)
        #expect(native.title == "Updated title" && native.notes == "Updated note")
        #expect(native.priority == 2)
        #expect(native.alarms?.count == 1 && native.alarms?.first?.relativeOffset == -120)
    }

    @Test func receiptReadsNativeLocationInsteadOfEchoingRequest() throws {
        let store = EKEventStore()
        let native = EKReminder(eventStore: store)
        let request = try HanlinCalendarWriteRequest(
            type: "reminder", title: "Invoice", location: "Requested location", priority: 0)
        try configure(request, native: native)
        native.location = "Native record location"
        let result = HanlinAppleCalendarService.legacyReminderWriteResult(request, savedReminder: native)
        #expect(result.location == "Native record location")
        #expect(result.location != request.location)
        #expect(result.identifier == native.calendarItemIdentifier)
        #expect(result.priority == 0)
    }

    @Test func omittedNativeLocationStaysAbsentInLegacyReceipt() throws {
        let store = EKEventStore()
        let native = EKReminder(eventStore: store)
        let request = try HanlinCalendarWriteRequest(type: "reminder", title: "Invoice")
        try configure(request, native: native)
        let result = HanlinAppleCalendarService.legacyReminderWriteResult(request, savedReminder: native)
        #expect(native.location == nil && result.location == nil)
        #expect(result.priority == nil && result.completed == false)
        #expect(result.identifier == native.calendarItemIdentifier)
    }

    @Test func locationBindingKeepsOriginalNativeDateAndAlarmFields() throws {
        let store = EKEventStore()
        let native = EKReminder(eventStore: store)
        let identifier = native.calendarItemIdentifier
        try HanlinAppleCalendarService.configureReminderForSave(
            native, title: "Appointment", notes: "Keep the note", priority: 5,
            isCompleted: false, completionDate: nil,
            dueDateComponentValues: ["year": 2027, "month": 1, "day": 8, "hour": 9, "minute": 30, "second": 17],
            timeZoneIdentifier: "UTC", alarmRelativeOffset: -900,
            alarmAbsoluteDate: nil, location: "North Office")
        #expect(native.location == "North Office" && native.calendarItemIdentifier == identifier)
        #expect(native.title == "Appointment" && native.notes == "Keep the note" && native.priority == 5)
        #expect(!native.isCompleted && native.completionDate == nil)
        #expect(native.dueDateComponents?.year == 2027 && native.dueDateComponents?.month == 1)
        #expect(native.dueDateComponents?.day == 8 && native.dueDateComponents?.hour == 9)
        #expect(native.dueDateComponents?.minute == 30 && native.dueDateComponents?.second == 17)
        #expect(native.dueDateComponents?.timeZone?.secondsFromGMT() == 0)
        #expect(native.alarms?.count == 1 && native.alarms?.first?.relativeOffset == -900)
    }
}
#endif
