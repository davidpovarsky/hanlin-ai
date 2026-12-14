#if os(iOS) && canImport(ActivityKit)
import ActivityKit
import Foundation
import HanlinScriptExtensions
import SwiftUI
import WidgetKit

/// The native, data-only renderer for remotely started agent activities.
/// No JavaScript, downloaded layout, file lookup, networking or task runs here.
public struct HanlinAgentLiveActivityWidget: Widget {
    public init() {}

    public var body: some WidgetConfiguration {
        ActivityConfiguration(for: HanlinAgentLiveActivityAttributes.self) { context in
            HanlinAgentActivityView(attributes: context.attributes, state: context.state,
                                    isStale: context.isStale)
                .padding(14)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HanlinAgentActivityIcon(state: context.state, isStale: context.isStale)
                        .font(.title2)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    HanlinAgentActivityCompactValue(state: context.state)
                        .font(.caption.monospacedDigit())
                        .frame(maxWidth: 76)
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(verbatim: context.state.title)
                        .font(.headline)
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 6) {
                        if let subtitle = context.state.subtitle {
                            Text(verbatim: subtitle)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                        }
                        HanlinAgentActivityBody(state: context.state)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } compactLeading: {
                HanlinAgentActivityIcon(state: context.state, isStale: context.isStale)
            } compactTrailing: {
                HanlinAgentActivityCompactValue(state: context.state)
                    .font(.caption2.weight(.semibold).monospacedDigit())
                    .frame(maxWidth: 72)
            } minimal: {
                HanlinAgentActivityIcon(state: context.state, isStale: context.isStale)
            }
        }
    }
}

/// Shared Lock Screen rendering; also mountable by native QA without
/// duplicating the actual view. The system owns the activity lifecycle.
public struct HanlinAgentActivityView: View {
    public let attributes: HanlinAgentLiveActivityAttributes
    public let state: HanlinAgentLiveActivityAttributes.ContentState
    public let isStale: Bool

    public init(attributes: HanlinAgentLiveActivityAttributes,
                state: HanlinAgentLiveActivityAttributes.ContentState, isStale: Bool = false) {
        self.attributes = attributes
        self.state = state
        self.isStale = isStale
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                HanlinAgentActivityIcon(state: state, isStale: isStale)
                    .font(.title3)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: state.title)
                        .font(.headline)
                        .lineLimit(2)
                        .accessibilityIdentifier("hanlin-agent-activity-title")
                    if let subtitle = state.subtitle {
                        Text(verbatim: subtitle)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                }
                Spacer(minLength: 0)
            }
            HanlinAgentActivityBody(state: state)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("hanlin-agent-activity-" + attributes.activityKey)
    }
}

private typealias AgentState = HanlinAgentLiveActivityAttributes.ContentState

private struct HanlinAgentActivityIcon: View {
    let state: AgentState
    let isStale: Bool

    var body: some View {
        Image(systemName: isStale ? "exclamationmark.circle" : (state.symbol ?? .sparkles).rawValue)
            .foregroundStyle(isStale ? Color.secondary : Color.accentColor)
            .accessibilityLabel(Text(verbatim: state.title))
    }
}

private struct HanlinAgentActivityCompactValue: View {
    let state: AgentState

    var body: some View {
        Group {
            switch state.layout {
            case .progress:
                if let fraction = HanlinAgentActivityPresentation.progressFraction(state.progressPermille) {
                    Text(fraction, format: .percent.precision(.fractionLength(0)))
                }
            case .countdown:
                HanlinAgentActivityCountdown(state: state)
            case .metrics:
                if let metric = state.metrics?.first {
                    Text(verbatim: metric.value)
                        .accessibilityLabel(Text(verbatim: metric.label + " " + metric.value))
                }
            case .status:
                Text(verbatim: state.subtitle ?? state.title)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }
}

private struct HanlinAgentActivityCountdown: View {
    let state: AgentState

    var body: some View {
        if let range = HanlinAgentActivityPresentation.countdownInterval(
            endUnixSeconds: state.timerEndsAt, now: Date()) {
            Text(timerInterval: range, countsDown: true)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        } else {
            Image(systemName: "timer")
                .accessibilityLabel(Text(verbatim: state.title))
        }
    }
}

private struct HanlinAgentActivityBody: View {
    let state: AgentState

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            switch state.layout {
            case .progress:
                if let fraction = HanlinAgentActivityPresentation.progressFraction(state.progressPermille) {
                    ProgressView(value: fraction) {
                        Text(fraction, format: .percent.precision(.fractionLength(0)))
                            .font(.headline.monospacedDigit())
                    }
                    .tint(.accentColor)
                }
            case .countdown:
                HanlinAgentActivityCountdown(state: state)
                    .font(.title2.weight(.semibold))
            case .status, .metrics:
                EmptyView()
            }
            if let metrics = state.metrics, !metrics.isEmpty {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: 12) {
                        ForEach(Array(metrics.enumerated()), id: \.offset) { _, metric in
                            HanlinAgentActivityMetric(metric: metric)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(Array(metrics.enumerated()), id: \.offset) { _, metric in
                            HStack {
                                Text(verbatim: metric.label)
                                    .foregroundStyle(.secondary)
                                Spacer(minLength: 8)
                                Text(verbatim: metric.value)
                                    .fontWeight(.semibold)
                                    .monospacedDigit()
                            }
                            .font(.caption)
                            .lineLimit(1)
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
            }
        }
    }
}

private struct HanlinAgentActivityMetric: View {
    let metric: HanlinAgentLiveActivityAttributes.Metric

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: metric.label)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Text(verbatim: metric.value)
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .lineLimit(1)
        }
        .accessibilityElement(children: .combine)
    }
}
#endif
