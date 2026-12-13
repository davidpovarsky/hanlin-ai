import Foundation
import HanlinHostContracts
import Testing

@Suite struct HanlinAgentScheduleStartBoundaryTests {
    @Test(arguments: [false, true])
    func fractionalStartExcludesPriorMinuteAfterPersistence(_ roundTrip: Bool) throws {
        let minute = Date(timeIntervalSinceReferenceDate: 0)
        var schedule = HanlinAgentSchedule(kind: .calendar, startAt: minute.addingTimeInterval(0.5),
            components: .init(second: 0), timeZoneIdentifier: "UTC", missedRunPolicy: .catchUp)
        if roundTrip {
            schedule = try JSONDecoder().decode(HanlinAgentSchedule.self, from: JSONEncoder().encode(schedule))
        }
        // The host uses this cursor before its first scheduled opportunity.
        let result = try schedule.next(after: schedule.startAt.addingTimeInterval(-1))
        let next = try #require(result)
        #expect(schedule.startAt == minute.addingTimeInterval(0.5))
        #expect(next == minute.addingTimeInterval(60))
        #expect(next >= schedule.startAt)
    }

    @Test func wholeSecondStartRemainsEligible() throws {
        let minute = Date(timeIntervalSinceReferenceDate: 0)
        let schedule = HanlinAgentSchedule(kind: .calendar, startAt: minute,
            components: .init(second: 0), timeZoneIdentifier: "UTC")
        let next = try schedule.next(after: minute.addingTimeInterval(-1))
        #expect(next == minute)
    }

    @Test func cursorAtOrAfterEligibleMatchRemainsExclusive() throws {
        let minute = Date(timeIntervalSinceReferenceDate: 0)
        let schedule = HanlinAgentSchedule(kind: .calendar, startAt: minute.addingTimeInterval(0.5),
            components: .init(second: 0), timeZoneIdentifier: "UTC")
        let atMatch = try schedule.next(after: minute.addingTimeInterval(60))
        let afterMatch = try schedule.next(after: minute.addingTimeInterval(60.25))
        #expect(atMatch == minute.addingTimeInterval(120))
        #expect(afterMatch == minute.addingTimeInterval(120))
    }

    @Test func fractionalStartBeforeReferenceEpochExcludesEarlierMatch() throws {
        let priorMinute = Date(timeIntervalSinceReferenceDate: -60)
        let schedule = HanlinAgentSchedule(kind: .calendar, startAt: priorMinute.addingTimeInterval(0.5),
            components: .init(second: 0), timeZoneIdentifier: "UTC")
        let next = try schedule.next(after: schedule.startAt.addingTimeInterval(-1))
        #expect(next == Date(timeIntervalSinceReferenceDate: 0))
    }

    @Test func fixedCalendarOccurrenceBeforeFractionalStartHasNoNextDate() throws {
        let schedule = HanlinAgentSchedule(kind: .calendar, startAt: Date(timeIntervalSinceReferenceDate: 0.5),
            components: .init(year: 2001, month: 1, day: 1, hour: 0, minute: 0, second: 0),
            timeZoneIdentifier: "UTC")
        let next = try schedule.next(after: schedule.startAt.addingTimeInterval(-1))
        #expect(next == nil)
    }

    @Test func firstWholeSecondAfterFractionalStartIsNotSkipped() throws {
        let schedule = HanlinAgentSchedule(kind: .calendar, startAt: Date(timeIntervalSinceReferenceDate: 0.5),
            components: .init(second: 1), timeZoneIdentifier: "UTC")
        let next = try schedule.next(after: schedule.startAt.addingTimeInterval(-1))
        #expect(next == Date(timeIntervalSinceReferenceDate: 1))
    }

    @Test func fractionalStartPreservesDailyTimeZoneMatching() throws {
        let formatter = ISO8601DateFormatter()
        let firstNoon = try #require(formatter.date(from: "2026-12-08T06:30:00Z"))
        let nextNoon = try #require(formatter.date(from: "2026-12-09T06:30:00Z"))
        let schedule = HanlinAgentSchedule(kind: .calendar, startAt: firstNoon.addingTimeInterval(0.5),
            components: .init(hour: 12, minute: 0, second: 0), timeZoneIdentifier: "Asia/Kolkata")
        let next = try schedule.next(after: schedule.startAt.addingTimeInterval(-1))
        #expect(next == nextNoon)
    }
}
