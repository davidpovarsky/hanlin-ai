import HanlinExternalBridge
import SwiftUI

/// Custom native navigation roots may not render SwiftUI toolbar items.
public enum HanlinBridgeHostSettingsPlacement: Sendable, Equatable {
    case toolbar
    case topInset
    /// The host embeds HanlinBridgeHostSettingsLink in its settings navigation.
    case settings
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
    @State private var presentsSettings = false
    let scene: HanlinBridgeHostScene
    let appearance: HanlinBridgeAppearance
    let settingsPlacement: HanlinBridgeHostSettingsPlacement

    func body(content: Content) -> some View {
        content
            .environment(\.bridgeSettings, settingsPlacement == .settings
                ? BridgeSettingsContext(scene: scene, appearance: appearance) : nil)
            .safeAreaInset(edge: .top, spacing: 0) {
                VStack(alignment: .trailing, spacing: 0) {
                    if settingsPlacement == .topInset {
                        HanlinBridgeSettingsButton(openSettings: openSettings)
                            .padding(.horizontal)
                            .padding(.vertical, 8)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                    if settingsPlacement == .settings {
                        HanlinBridgeCompactActivity(snapshot: scene.snapshot, appearance: appearance)
                    } else {
                        HanlinBridgeStatusStrip(snapshot: scene.snapshot, appearance: appearance,
                                               openSettings: openSettings)
                    }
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
                    BridgeHostSettings(scene: scene, appearance: appearance)
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button { presentsSettings = false } label: {
                                    Text(verbatim: BridgeHostCopy.done.text(in: locale))
                                }
                            }
                        }
                }
            }
            .task(id: ObjectIdentifier(scene)) { await scene.observe() }
            .task(id: AvailabilityObservation(scene: ObjectIdentifier(scene), active: phase == .active)) {
                // Generic inactive does not prove the scene remains visibly authorized.
                await scene.setAvailability(phase == .active ? .visible : .background)
            }
            .onDisappear { _ = scene.suspend() }
    }

    private func openSettings() { presentsSettings = true }
}

@MainActor
private struct BridgeSettingsContext {
    let scene: HanlinBridgeHostScene
    let appearance: HanlinBridgeAppearance
}

private extension EnvironmentValues {
    @Entry var bridgeSettings: BridgeSettingsContext? = nil
}

/// Uses the receiving window's live scene, including inside a presented settings cover.
public struct HanlinBridgeHostSettingsLink: View {
    @Environment(\.bridgeSettings) private var context
    @Environment(\.locale) private var locale

    public init() {}

    public var body: some View {
        if let context {
            NavigationLink {
                BridgeHostSettings(scene: context.scene, appearance: context.appearance)
                    .id(ObjectIdentifier(context.scene))
            } label: {
                Label(BridgeCopy.settings.text(in: locale), systemImage: "link")
            }
            .accessibilityIdentifier("hanlin.bridge.settings")
        }
    }
}

private struct BridgeHostSettings: View {
    @Environment(\.locale) private var locale
    let scene: HanlinBridgeHostScene
    let appearance: HanlinBridgeAppearance

    var body: some View {
        HanlinBridgeSettingsView(snapshot: scene.snapshot, scope: scene.scope,
                                 appearance: appearance, actions: scene.settingsActions)
            .safeAreaInset(edge: .top, spacing: 0) {
                if scene.lastCleanupError != nil {
                    notice(.cleanupUnconfirmed)
                } else if !scene.hasConnectionSetup && !scene.isConfigured {
                    notice(.setupUnavailable)
                }
            }
    }

    private func notice(_ copy: BridgeHostCopy) -> some View {
        Text(verbatim: copy.text(in: locale))
            .font(.callout)
            .foregroundStyle(.secondary)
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
