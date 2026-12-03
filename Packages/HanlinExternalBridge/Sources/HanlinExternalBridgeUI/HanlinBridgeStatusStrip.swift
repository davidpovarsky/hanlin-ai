import Foundation
import HanlinExternalBridge
import SwiftUI

/// Place this view in the host's normal layout above its content, never as an overlay.
/// Its three-pixel visual line owns a reserved 44-point button row while connected.
public struct HanlinBridgeStatusStrip: View {
    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.displayScale) private var displayScale

    private let snapshot: HanlinBridgeConnectionSnapshot
    private let appearance: HanlinBridgeAppearance
    private let openSettings: @MainActor () -> Void

    public init(
        snapshot: HanlinBridgeConnectionSnapshot,
        appearance: HanlinBridgeAppearance = .init(),
        openSettings: @escaping @MainActor () -> Void
    ) {
        self.snapshot = snapshot
        self.appearance = appearance
        self.openSettings = openSettings
    }

    public var body: some View {
        TimelineView(BridgeLeaseSchedule(expiry: snapshot.leaseExpiresAt)) { timeline in
            let presentation = BridgePresentation(snapshot: snapshot, now: max(timeline.date, .now))
            if presentation.showsStrip {
                Button(action: openSettings) {
                    BridgeActivityLine(
                        appearance: appearance,
                        animates: presentation.animates(reduceMotion: reduceMotion)
                    )
                    .frame(height: 3 / max(displayScale, 1))
                    .frame(maxWidth: .infinity)
                    .frame(height: 44, alignment: .top)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: BridgeCopy.settings.text(in: locale)))
                .accessibilityValue(Text(verbatim: presentation.status.copy.text(in: locale)))
                .accessibilityHint(Text(verbatim: BridgeCopy.openSettingsHint.text(in: locale)))
                .accessibilityIdentifier("hanlin.bridge.statusStrip")
            }
        }
    }
}

/// Available even when the active strip is absent. Hosts can put this in a menu or toolbar.
public struct HanlinBridgeSettingsButton: View {
    @Environment(\.locale) private var locale
    private let openSettings: @MainActor () -> Void

    public init(openSettings: @escaping @MainActor () -> Void) {
        self.openSettings = openSettings
    }

    public var body: some View {
        Button(action: openSettings) {
            Label(BridgeCopy.settings.text(in: locale), systemImage: "link")
        }
        .accessibilityIdentifier("hanlin.bridge.settings")
    }
}

/// One immediate render and one expiry render; no perpetual connection polling timer.
struct BridgeLeaseSchedule: TimelineSchedule {
    let expiry: Date?

    func entries(from startDate: Date, mode: TimelineScheduleMode) -> [Date] {
        guard let expiry, expiry > startDate else { return [startDate] }
        return [startDate, expiry]
    }
}

/// The settings list owns interaction. Reserve only the line itself while connected.
struct HanlinBridgeCompactActivity: View {
    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let snapshot: HanlinBridgeConnectionSnapshot
    let appearance: HanlinBridgeAppearance

    var body: some View {
        TimelineView(BridgeLeaseSchedule(expiry: snapshot.leaseExpiresAt)) { timeline in
            let presentation = BridgePresentation(snapshot: snapshot, now: max(timeline.date, .now))
            if presentation.showsStrip {
                BridgeActivityLine(appearance: appearance,
                                   animates: presentation.animates(reduceMotion: reduceMotion))
                    .frame(height: 2)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: BridgeCopy.settings.text(in: locale)))
                    .accessibilityValue(Text(verbatim: presentation.status.copy.text(in: locale)))
                    .accessibilityIdentifier("hanlin.bridge.activity")
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct BridgeActivityLine: View {
    let appearance: HanlinBridgeAppearance
    let animates: Bool

    var body: some View {
        if animates {
            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
                let phase = (sin(timeline.date.timeIntervalSinceReferenceDate * .pi / 1.4) + 1) / 2
                gradient(phase: phase)
            }
        } else {
            gradient(phase: 0.5)
        }
    }

    private func gradient(phase: Double) -> some View {
        Rectangle()
            .fill(LinearGradient(
                colors: [appearance.secondaryTint, appearance.tint, appearance.secondaryTint],
                startPoint: UnitPoint(x: phase - 0.5, y: 0),
                endPoint: UnitPoint(x: phase + 0.5, y: 0)
            ))
            .accessibilityHidden(true)
    }
}
