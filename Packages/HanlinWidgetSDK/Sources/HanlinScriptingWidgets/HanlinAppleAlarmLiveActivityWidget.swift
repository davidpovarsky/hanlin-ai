#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(AlarmKit)
import ActivityKit
import AlarmKit
import AppIntents
import Foundation
import HanlinLocalization
import HanlinScriptDeviceServices
import SwiftUI
import WidgetKit

/// AlarmKit requires a matching ActivityConfiguration for countdown alarms.
/// This lives in the original widget product and consumes its shared metadata.
public struct HanlinAppleAlarmLiveActivityWidget: Widget {
    public init() {}

    public var body: some WidgetConfiguration {
        ActivityConfiguration(for: AlarmAttributes<HanlinAppleAlarmMetadata>.self) { context in
            HanlinAppleAlarmActivityView(attributes: context.attributes, state: context.state)
                .padding()
                .activityBackgroundTint(Color.clear)
                .activitySystemActionForegroundColor(context.attributes.tintColor)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HanlinAppleAlarmActivityTitle(attributes: context.attributes, state: context.state)
                        .font(.headline)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    HanlinAppleAlarmActivityIndicator(mode: context.state.mode, tint: context.attributes.tintColor)
                        .frame(width: 28, height: 28)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HanlinAppleAlarmActivityBody(attributes: context.attributes, state: context.state)
                }
            } compactLeading: {
                HanlinAppleAlarmActivityIndicator(mode: context.state.mode, tint: context.attributes.tintColor)
            } compactTrailing: {
                HanlinAppleAlarmActivityTime(mode: context.state.mode)
                    .font(.caption.monospacedDigit())
                    .frame(maxWidth: 72)
                    .foregroundStyle(context.attributes.tintColor)
            } minimal: {
                HanlinAppleAlarmActivityIndicator(mode: context.state.mode, tint: context.attributes.tintColor)
            }
            .keylineTint(context.attributes.tintColor)
        }
    }
}

/// The same native view can be mounted by a host for preview and accessibility
/// checks. System state comes from AlarmKit; this view starts no timer or task.
public struct HanlinAppleAlarmActivityView: View {
    public let attributes: AlarmAttributes<HanlinAppleAlarmMetadata>
    public let state: AlarmPresentationState

    public init(attributes: AlarmAttributes<HanlinAppleAlarmMetadata>, state: AlarmPresentationState) {
        self.attributes = attributes
        self.state = state
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                HanlinAppleAlarmActivityTitle(attributes: attributes, state: state)
                    .font(.headline)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                HanlinAppleAlarmActivityIndicator(mode: state.mode, tint: attributes.tintColor)
                    .frame(width: 26, height: 26)
                    .accessibilityHidden(true)
            }
            HanlinAppleAlarmActivityBody(attributes: attributes, state: state)
        }
        .tint(attributes.tintColor)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("hanlin-alarm-activity-" + state.alarmID.uuidString)
    }
}

private struct HanlinAppleAlarmActivityTitle: View {
    let attributes: AlarmAttributes<HanlinAppleAlarmMetadata>
    let state: AlarmPresentationState

    private var title: LocalizedStringResource? {
        switch state.mode {
        case .countdown: attributes.presentation.countdown?.title
        case .paused: attributes.presentation.paused?.title
        case .alert: attributes.presentation.alert.title
        @unknown default: nil
        }
    }

    var body: some View {
        if let title {
            Text(title)
        } else if let title = attributes.metadata?.title, !title.isEmpty {
            Text(title)
        } else {
            Text("Alarm", tableName: "AlarmNativeTools", bundle: HanlinLocalization.bundle)
        }
    }
}

private struct HanlinAppleAlarmActivityBody: View {
    let attributes: AlarmAttributes<HanlinAppleAlarmMetadata>
    let state: AlarmPresentationState

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: 14) {
                time
                Spacer(minLength: 8)
                controls
            }
            VStack(alignment: .leading, spacing: 12) {
                time
                controls
            }
        }
    }

    private var time: some View {
        HanlinAppleAlarmActivityTime(mode: state.mode)
            .font(.largeTitle.monospacedDigit())
            .foregroundStyle(attributes.tintColor)
            .accessibilityIdentifier("hanlin-alarm-countdown-" + state.alarmID.uuidString)
    }

    private var controls: some View {
        HanlinAppleAlarmActivityControls(attributes: attributes, state: state)
    }
}

/// Date intervals use the native fire date. Their lower bound cannot exceed the
/// end even when the activity is rendered after a deadline. No local timer owns
/// the alarm's lifecycle, and pausing never invents a new fire date.
enum HanlinAppleAlarmActivityTiming {
    static func countdownInterval(_ countdown: AlarmPresentationState.Mode.Countdown) -> ClosedRange<Date>? {
        guard countdown.startDate.timeIntervalSinceReferenceDate.isFinite,
              countdown.fireDate.timeIntervalSinceReferenceDate.isFinite else { return nil }
        return min(countdown.startDate, countdown.fireDate)...countdown.fireDate
    }

    static func progressInterval(_ countdown: AlarmPresentationState.Mode.Countdown) -> ClosedRange<Date>? {
        guard countdown.fireDate.timeIntervalSinceReferenceDate.isFinite,
              countdown.totalCountdownDuration.isFinite, countdown.totalCountdownDuration > 0 else { return nil }
        let beginning = countdown.fireDate.addingTimeInterval(-countdown.totalCountdownDuration)
        guard beginning.timeIntervalSinceReferenceDate.isFinite else { return nil }
        return beginning...countdown.fireDate
    }

    static func pausedRemaining(_ paused: AlarmPresentationState.Mode.Paused) -> TimeInterval? {
        guard paused.totalCountdownDuration.isFinite, paused.previouslyElapsedDuration.isFinite,
              paused.totalCountdownDuration >= 0, paused.previouslyElapsedDuration >= 0 else { return nil }
        return max(0, paused.totalCountdownDuration - paused.previouslyElapsedDuration)
    }
}

private struct HanlinAppleAlarmActivityTime: View {
    let mode: AlarmPresentationState.Mode

    var body: some View {
        Group {
            switch mode {
            case .countdown(let countdown):
                if let range = HanlinAppleAlarmActivityTiming.countdownInterval(countdown) {
                    Text(timerInterval: range, countsDown: true)
                }
            case .paused(let paused):
                if let seconds = HanlinAppleAlarmActivityTiming.pausedRemaining(paused) {
                    let pattern: Duration.TimeFormatStyle.Pattern = seconds >= 3_600 ? .hourMinuteSecond : .minuteSecond
                    Text(Duration.seconds(seconds), format: .time(pattern: pattern))
                }
            case .alert:
                Text("Alarm", tableName: "AlarmNativeTools", bundle: HanlinLocalization.bundle)
            @unknown default:
                Text("Alarm", tableName: "AlarmNativeTools", bundle: HanlinLocalization.bundle)
            }
        }
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }
}

private struct HanlinAppleAlarmActivityIndicator: View {
    let mode: AlarmPresentationState.Mode
    let tint: Color

    var body: some View {
        Group {
            switch mode {
            case .countdown(let countdown):
                if let range = HanlinAppleAlarmActivityTiming.progressInterval(countdown) {
                    ProgressView(timerInterval: range, countsDown: true) {
                        EmptyView()
                    } currentValueLabel: {
                        Image(systemName: "timer")
                    }
                } else {
                    Image(systemName: "timer")
                }
            case .paused(let paused):
                if let remaining = HanlinAppleAlarmActivityTiming.pausedRemaining(paused),
                   paused.totalCountdownDuration > 0 {
                    ProgressView(value: remaining, total: paused.totalCountdownDuration) {
                        EmptyView()
                    } currentValueLabel: {
                        Image(systemName: "pause.fill")
                    }
                } else {
                    Image(systemName: "pause.fill")
                }
            case .alert:
                Image(systemName: "alarm.waves.left.and.right.fill")
            @unknown default:
                Image(systemName: "alarm")
            }
        }
        .progressViewStyle(.circular)
        .tint(tint)
        .foregroundStyle(tint)
    }
}

private struct HanlinAppleAlarmActivityControls: View {
    let attributes: AlarmAttributes<HanlinAppleAlarmMetadata>
    let state: AlarmPresentationState

    private var stopTitle: String {
        String(localized: "Stop", table: "AlarmNativeTools", bundle: HanlinLocalization.bundle,
            locale: Locale(identifier: attributes.metadata?.localeIdentifier ?? Locale.current.identifier))
    }

    var body: some View {
        HStack(spacing: 8) {
            switch state.mode {
            case .countdown:
                if let button = attributes.presentation.countdown?.pauseButton {
                    Button(intent: HanlinPauseAlarmIntent(alarmID: state.alarmID)) {
                        Label(button.text, systemImage: button.systemImageName)
                            .foregroundStyle(button.textColor)
                    }
                    .accessibilityIdentifier("hanlin-alarm-pause-" + state.alarmID.uuidString)
                }
            case .paused:
                if let button = attributes.presentation.paused?.resumeButton {
                    Button(intent: HanlinResumeAlarmIntent(alarmID: state.alarmID)) {
                        Label(button.text, systemImage: button.systemImageName)
                            .foregroundStyle(button.textColor)
                    }
                    .accessibilityIdentifier("hanlin-alarm-resume-" + state.alarmID.uuidString)
                }
            case .alert:
                if attributes.presentation.alert.secondaryButtonBehavior == .countdown,
                   let button = attributes.presentation.alert.secondaryButton {
                    Button(intent: HanlinSnoozeAlarmIntent(alarmID: state.alarmID)) {
                        Label(button.text, systemImage: button.systemImageName)
                            .foregroundStyle(button.textColor)
                    }
                    .accessibilityIdentifier("hanlin-alarm-snooze-" + state.alarmID.uuidString)
                }
            @unknown default:
                EmptyView()
            }
            // stopButton is deprecated and unused in the installed iOS SDK.
            // The native widget control invokes the actual service operation.
            Button(intent: HanlinStopAlarmIntent(alarmID: state.alarmID)) {
                Label(stopTitle, systemImage: "stop.fill")
            }
            .accessibilityIdentifier("hanlin-alarm-stop-" + state.alarmID.uuidString)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.regular)
        .tint(attributes.tintColor)
        .lineLimit(1)
    }
}
#endif
