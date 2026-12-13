import Foundation
import HanlinExternalBridge
import HanlinPresentationKit
import SwiftUI

/// Place this view in the host's normal layout above its content, never as an overlay.
/// Its three-pixel visual line owns a reserved 44-point button row while connected.
public struct HanlinBridgeStatusStrip: View {
    @Environment(\.locale) private var locale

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
                    HanlinExternalAIActivityGlow(
                        state: presentation.isBusy ? .active : .connected,
                        tint: appearance.tint, secondaryTint: appearance.secondaryTint
                    )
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

/// Window-root chrome derives the state from the original lease and snapshot.
struct HanlinBridgeEdgeActivityOverlay: View {
    let snapshot: HanlinBridgeConnectionSnapshot
    let appearance: HanlinBridgeAppearance

    var body: some View {
        TimelineView(BridgeLeaseSchedule(expiry: snapshot.leaseExpiresAt)) { timeline in
            let presentation = BridgePresentation(snapshot: snapshot, now: max(timeline.date, .now))
            Color.clear
                .hanlinExternalAIActivityGlow(
                    presentation.showsStrip ? (presentation.isBusy ? .active : .connected) : .disconnected,
                    tint: appearance.tint, secondaryTint: appearance.secondaryTint
                )
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
