import HanlinExternalBridge
import HanlinPlatformContracts
import SwiftUI

/// Custom native navigation roots may not render SwiftUI toolbar items.
public enum HanlinBridgeHostSettingsPlacement: Sendable, Equatable {
    case toolbar
    case topInset
}

public extension View {
    /// Mount at the native window/workspace root, above any chat or Inspector
    /// sheet that an exclusive host handoff may close. The host's locale, theme,
    /// navigation environment and content remain inherited normally.
    func hanlinBridgeHost(
        _ scene: HanlinBridgeHostScene,
        appearance: HanlinBridgeAppearance = .init(),
        settingsPlacement: HanlinBridgeHostSettingsPlacement = .toolbar
    ) -> some View {
        modifier(HanlinBridgeHostChrome(scene: scene, appearance: appearance,
                                       settingsPlacement: settingsPlacement))
    }
}

private struct HanlinBridgeHostChrome: ViewModifier {
    private struct AvailabilityObservation: Hashable {
        let scene: ObjectIdentifier
        let active: Bool
    }
    @Environment(\.scenePhase) private var phase
    @Environment(\.locale) private var locale
    @Environment(\.hanlinHostColors) private var inheritedColors
    @State private var presentsSettings = false
    let scene: HanlinBridgeHostScene
    let appearance: HanlinBridgeAppearance
    let settingsPlacement: HanlinBridgeHostSettingsPlacement

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .top, spacing: 0) {
                VStack(alignment: .trailing, spacing: 0) {
                    if settingsPlacement == .topInset {
                        HanlinBridgeSettingsButton(openSettings: openSettings)
                            .padding(.horizontal)
                            .padding(.vertical, 8)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                    HanlinBridgeStatusStrip(snapshot: scene.snapshot, appearance: appearance,
                                           openSettings: openSettings)
                }
            }
            .toolbar {
                if settingsPlacement == .toolbar {
                    ToolbarItem(placement: .automatic) {
                        HanlinBridgeSettingsButton(openSettings: openSettings)
                    }
                }
            }
            .sheet(isPresented: $presentsSettings) {
                NavigationStack {
                    HanlinBridgeSettingsView(snapshot: scene.snapshot, scope: scene.scope,
                        appearance: appearance, actions: scene.settingsActions)
                        .safeAreaInset(edge: .top, spacing: 0) {
                            if scene.lastCleanupError != nil {
                                notice(.cleanupUnconfirmed)
                            } else if !scene.hasConnectionSetup && !scene.isConfigured {
                                notice(.setupUnavailable)
                            }
                        }
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button { presentsSettings = false } label: {
                                    Text(verbatim: BridgeHostCopy.done.text(in: locale))
                                }
                            }
                        }
                }
                // Also colours the notice and the toolbar, which stand outside the settings view.
                .hanlinHostColors(appearance.inheriting(inheritedColors).colors)
            }
            .task(id: ObjectIdentifier(scene)) { await scene.observe() }
            .task(id: AvailabilityObservation(scene: ObjectIdentifier(scene), active: phase == .active)) {
                // Generic inactive does not prove the scene remains visibly authorized.
                await scene.setAvailability(phase == .active ? .visible : .background)
            }
            .onDisappear { _ = scene.suspend() }
    }

    private func openSettings() { presentsSettings = true }

    private func notice(_ copy: BridgeHostCopy) -> some View {
        Text(verbatim: copy.text(in: locale))
            .font(.callout)
            .hanlinSecondaryForeground()
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
            .accessibilityIdentifier("hanlin.bridge.hostNotice")
    }
}

enum BridgeHostCopy: String, CaseIterable {
    case done, setupUnavailable, cleanupUnconfirmed

    func text(in locale: Locale) -> String {
        let language = locale.language.languageCode?.identifier == "he" ? "he" : "en"
        let bundle = Bundle.module.path(forResource: language, ofType: "lproj")
            .flatMap(Bundle.init(path:)) ?? Bundle.module
        return bundle.localizedString(forKey: rawValue, value: rawValue, table: "BridgeHost")
    }
}
