import Foundation
import HanlinExternalBridge
import SwiftUI

/// Place this view in the host's normal layout above its content, never as an overlay.
/// Its default three-pixel line owns a reserved 44-point settings button row.
/// Hosts whose Settings already exposes Hanlin can select the indicator-only
/// mode, which retains the same live-lease and expiry policy without a button.
public struct HanlinBridgeStatusStrip: View {
    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.displayScale) private var displayScale

    private let snapshot: HanlinBridgeConnectionSnapshot
    private let appearance: HanlinBridgeAppearance
    private let indicatorOnly: Bool
    private let openSettings: @MainActor () -> Void

    public init(
        snapshot: HanlinBridgeConnectionSnapshot,
        appearance: HanlinBridgeAppearance = .init(),
        indicatorOnly: Bool = false,
        openSettings: @escaping @MainActor () -> Void
    ) {
        self.snapshot = snapshot
        self.appearance = appearance
        self.indicatorOnly = indicatorOnly
        self.openSettings = openSettings
    }

    public var body: some View {
        TimelineView(BridgeLeaseSchedule(expiry: snapshot.leaseExpiresAt)) { timeline in
            let presentation = BridgePresentation(snapshot: snapshot, now: max(timeline.date, .now))
            if presentation.showsStrip {
                if indicatorOnly {
                    BridgeActivityLine(
                        appearance: appearance,
                        animates: presentation.animates(reduceMotion: reduceMotion)
                    )
                    .frame(height: 3 / max(displayScale, 1))
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: presentation.status.copy.text(in: locale)))
                    .accessibilityIdentifier("hanlin.bridge.statusStrip")
                } else {
                    settingsButton(presentation)
                }
            }
        }
    }

    private func settingsButton(_ presentation: BridgePresentation) -> some View {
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

struct BridgeActivityLine: View {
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
