import SwiftUI

/// A presentation of activity in an existing local Hanlin session. Bind
/// `isActive` to the owned run and its cancellation drain, never to model
/// configuration, an open chat, or an external bridge connection.
///
/// Place this view in normal layout above the local session's content. It
/// shares the original bridge line's appearance and reduced-motion behavior,
/// but represents no connection, lease, grant, or additional settings action.
public struct HanlinLocalActivityStrip: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.displayScale) private var displayScale

    private let isActive: Bool
    private let activityLabel: Text
    private let appearance: HanlinBridgeAppearance

    public init(isActive: Bool, activityLabel: Text,
                appearance: HanlinBridgeAppearance = .init()) {
        self.isActive = isActive
        self.activityLabel = activityLabel
        self.appearance = appearance
    }

    public var body: some View {
        if isActive {
            BridgeActivityLine(appearance: appearance, animates: !reduceMotion)
                .frame(height: 3 / max(displayScale, 1))
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(activityLabel)
                .accessibilityIdentifier("hanlin.local.activityStrip")
        }
    }
}
