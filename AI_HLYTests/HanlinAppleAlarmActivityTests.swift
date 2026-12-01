#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(AlarmKit)
import ActivityKit
import AlarmKit
import AppIntents
import Foundation
import HanlinScriptDeviceServices
import SwiftUI
import Testing
@testable import HanlinScriptingWidgets

/// Pure state/intent admission fixtures; these do not claim delivery of a
/// system alarm, interactive widget execution or simulator visual acceptance.
@Suite("Native AlarmKit activity state and action provenance")
struct HanlinAppleAlarmActivityTests {
    @Test func sharedMetadataAndNativeStateRoundTrip() throws {
        let attributes = AlarmAttributes(
            presentation: AlarmPresentation(alert: .init(title: "Wake up")),
            metadata: HanlinAppleAlarmMetadata(title: "בוקר טוב", localeIdentifier: "he"),
            tintColor: .blue)
        let decoded = try JSONDecoder().decode(AlarmAttributes<HanlinAppleAlarmMetadata>.self,
            from: JSONEncoder().encode(attributes))
        #expect(decoded.metadata == attributes.metadata)
        let state = AlarmPresentationState(alarmID: UUID(), mode: .countdown(.init(
            totalCountdownDuration: 600, previouslyElapsedDuration: 60,
            startDate: Date(timeIntervalSince1970: 1_000), fireDate: Date(timeIntervalSince1970: 1_540))))
        let reopened = try JSONDecoder().decode(AlarmPresentationState.self, from: JSONEncoder().encode(state))
        #expect(reopened == state)
    }

    @Test func resumedCountdownUsesActualDeadlineAndWholeDurationForProgress() {
        let countdown = AlarmPresentationState.Mode.Countdown(totalCountdownDuration: 600,
            previouslyElapsedDuration: 60, startDate: Date(timeIntervalSince1970: 1_000),
            fireDate: Date(timeIntervalSince1970: 1_540))
        let time = HanlinAppleAlarmActivityTiming.countdownInterval(countdown)
        let progress = HanlinAppleAlarmActivityTiming.progressInterval(countdown)
        #expect(time?.lowerBound == countdown.startDate && time?.upperBound == countdown.fireDate)
        #expect(progress?.lowerBound == Date(timeIntervalSince1970: 940))
        #expect(progress?.upperBound == countdown.fireDate)
    }

    @Test func deadlineBeforeStartCannotCreateAReversedRange() {
        let countdown = AlarmPresentationState.Mode.Countdown(totalCountdownDuration: 20,
            previouslyElapsedDuration: 20, startDate: Date(timeIntervalSince1970: 200),
            fireDate: Date(timeIntervalSince1970: 180))
        #expect(HanlinAppleAlarmActivityTiming.countdownInterval(countdown)
            == countdown.fireDate...countdown.fireDate)
        var invalid = countdown
        invalid.fireDate = Date(timeIntervalSinceReferenceDate: .infinity)
        #expect(HanlinAppleAlarmActivityTiming.countdownInterval(invalid) == nil)
        #expect(HanlinAppleAlarmActivityTiming.progressInterval(invalid) == nil)
    }

    @Test func pausedTimeUsesNativeElapsedDurationAndDoesNotGoNegative() {
        let paused = AlarmPresentationState.Mode.Paused(totalCountdownDuration: 600, previouslyElapsedDuration: 123.5)
        #expect(HanlinAppleAlarmActivityTiming.pausedRemaining(paused) == 476.5)
        #expect(HanlinAppleAlarmActivityTiming.pausedRemaining(.init(
            totalCountdownDuration: 10, previouslyElapsedDuration: 11)) == 0)
        #expect(HanlinAppleAlarmActivityTiming.pausedRemaining(.init(
            totalCountdownDuration: .nan, previouslyElapsedDuration: 0)) == nil)
        #expect(HanlinAppleAlarmActivityTiming.pausedRemaining(.init(
            totalCountdownDuration: 10, previouslyElapsedDuration: -1)) == nil)
    }

    @Test func eachControlPreservesTheNativeAlarmIDAndOperation() throws {
        let id = UUID()
        for operation in [HanlinAlarmOperation.pause, .resume, .stop, .snooze] {
            let request = try HanlinAlarmActivityAction.request(operation, alarmID: id.uuidString)
            #expect(request.id == id && request.operation == operation)
            try request.validate()
        }
        for value in ["", "not-an-alarm-id", "0000"] {
            #expect(throws: HanlinAlarmActivityAction.Failure.self) {
                try HanlinAlarmActivityAction.request(.stop, alarmID: value)
            }
        }
    }

    @Test func invalidIntentCannotReachTheNativeService() async {
        let intent = HanlinStopAlarmIntent()
        do {
            _ = try await intent.perform()
            Issue.record("An intent without an actual alarm ID was admitted.")
        } catch HanlinAlarmActivityAction.Failure.invalidID {
            // Rejected by the original control adapter before any native API.
        } catch {
            Issue.record("Unexpected error before ID admission: \(error)")
        }
    }
}
#endif
