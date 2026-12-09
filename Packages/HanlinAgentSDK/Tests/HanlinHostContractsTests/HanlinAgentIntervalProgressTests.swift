import Foundation
import HanlinHostContracts
import Testing

@Suite struct HanlinAgentIntervalProgressTests {
    @Test(arguments: [false, true])
    func returnedFractionalTicksContinueForward(_ contemporaryStart: Bool) throws {
        let start = Date(timeIntervalSinceReferenceDate: contemporaryStart ? 821_692_800 : 0)
        let interval = 0.7
        let schedule = HanlinAgentSchedule(kind: .interval, startAt: start,
            intervalSeconds: interval, timeZoneIdentifier: "UTC", missedRunPolicy: .catchUp)
        var cursor = start.addingTimeInterval(-1)
        for ordinal in 0...6 {
            let result = try schedule.next(after: cursor)
            let due = try #require(result)
            #expect(due > cursor)
            #expect(due == start.addingTimeInterval(Double(ordinal) * interval))
            // pollSchedules retains the actual due date as its next cursor.
            cursor = due
        }
    }

    @Test func encodedQueueCursorResumesAfterRoundedTick() throws {
        let start = Date(timeIntervalSinceReferenceDate: 0)
        let schedule = HanlinAgentSchedule(kind: .interval, startAt: start,
            intervalSeconds: 0.7, timeZoneIdentifier: "UTC", missedRunPolicy: .catchUp)
        let triggerID = UUID()
        var queue = HanlinAgentTriggerQueue()
        let result = try schedule.next(after: start.addingTimeInterval(1.4))
        let delivered = try #require(result)
        #expect(delivered == start.addingTimeInterval(3 * 0.7))
        queue.scheduleCursors[triggerID] = delivered
        let reopened = try JSONDecoder().decode(HanlinAgentTriggerQueue.self,
            from: JSONEncoder().encode(queue))
        let cursor = try #require(reopened.scheduleCursors[triggerID])
        #expect(cursor == delivered)
        let next = try schedule.next(after: cursor)
        #expect(next == start.addingTimeInterval(2.8))
    }

    @Test func adjacentCursorsKeepTheExclusiveStartAnchoredOccurrence() throws {
        let start = Date(timeIntervalSinceReferenceDate: 0)
        let schedule = HanlinAgentSchedule(kind: .interval, startAt: start,
            intervalSeconds: 0.7, timeZoneIdentifier: "UTC")
        let tick = start.addingTimeInterval(3 * 0.7)
        let before = Date(timeIntervalSinceReferenceDate: tick.timeIntervalSinceReferenceDate.nextDown)
        let after = Date(timeIntervalSinceReferenceDate: tick.timeIntervalSinceReferenceDate.nextUp)
        #expect(try schedule.next(after: before) == tick)
        #expect(try schedule.next(after: tick) == start.addingTimeInterval(2.8))
        #expect(try schedule.next(after: after) == start.addingTimeInterval(2.8))
    }

    @Test func negativeAnchorProgressPreservesTheOriginalGrid() throws {
        let start = Date(timeIntervalSinceReferenceDate: -1)
        let schedule = HanlinAgentSchedule(kind: .interval, startAt: start,
            intervalSeconds: 0.7, timeZoneIdentifier: "UTC")
        let cursor = start.addingTimeInterval(3 * 0.7)
        let result = try schedule.next(after: cursor)
        let next = try #require(result)
        #expect(next > cursor)
        #expect(next == start.addingTimeInterval(2.8))
    }

    @Test func skippedTicksRemainAnchoredToTheOriginalStart() throws {
        let start = Date(timeIntervalSinceReferenceDate: 0.25)
        let schedule = HanlinAgentSchedule(kind: .interval, startAt: start,
            intervalSeconds: 0.7, timeZoneIdentifier: "UTC", missedRunPolicy: .catchUp)
        let cursor = Date(timeIntervalSinceReferenceDate: 2.5)
        let next = try schedule.next(after: cursor)
        #expect(next == start.addingTimeInterval(2.8))
        #expect(next != cursor.addingTimeInterval(0.7))
    }

    @Test func datePrecisionLimitStillRefusesNonadvancingOccurrences() throws {
        let start = Date(timeIntervalSinceReferenceDate: 1)
        let schedule = HanlinAgentSchedule(kind: .interval, startAt: start,
            intervalSeconds: Double.leastNonzeroMagnitude, timeZoneIdentifier: "UTC")
        try schedule.validate()
        #expect(throws: (any Error).self) { try schedule.next(after: start) }
    }

    @Test(arguments: [false, true])
    func hugeOrdinalsMustActuallyAdvance(_ countCannotIncrement: Bool) throws {
        let start = Date(timeIntervalSinceReferenceDate: 0)
        let schedule = HanlinAgentSchedule(kind: .interval, startAt: start,
            intervalSeconds: 1, timeZoneIdentifier: "UTC")
        let ordinal = countCannotIncrement ? 9_007_199_254_740_992.0 : 4_503_599_627_370_496.0
        let cursor = Date(timeIntervalSinceReferenceDate: ordinal)
        try schedule.validate()
        if countCannotIncrement {
            #expect(throws: (any Error).self) { try schedule.next(after: cursor) }
        } else {
            let result = try schedule.next(after: cursor)
            let next = try #require(result)
            #expect(next > cursor)
            #expect(next == Date(timeIntervalSinceReferenceDate: ordinal + 1))
        }
    }

    @Test func overflowingAbsoluteDateIsRejected() throws {
        let start = Date(timeIntervalSinceReferenceDate: Double.greatestFiniteMagnitude)
        let schedule = HanlinAgentSchedule(kind: .interval, startAt: start,
            intervalSeconds: Double.greatestFiniteMagnitude, timeZoneIdentifier: "UTC")
        try schedule.validate()
        #expect(throws: (any Error).self) { try schedule.next(after: start) }
    }
}
