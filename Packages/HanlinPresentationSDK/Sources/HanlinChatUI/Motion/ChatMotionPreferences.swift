import HanlinLocalization
#if canImport(SwiftUI)
import SwiftUI

private struct HanlinChatMotionPresetOverrideKey: EnvironmentKey {
    static let defaultValue: ChatMotionPreset? = nil
}

private struct ChatMotionKey: EnvironmentKey {
    static let defaultValue = ChatMotionConfiguration.forPreset(.relaxed)
}

public extension EnvironmentValues {
    /// An explicit host selection takes precedence over saved app preferences.
    var hanlinChatMotionPresetOverride: ChatMotionPreset? {
        get { self[HanlinChatMotionPresetOverrideKey.self] }
        set { self[HanlinChatMotionPresetOverrideKey.self] = newValue }
    }

    var chatMotion: ChatMotionConfiguration {
        get { self[ChatMotionKey.self] }
        set { self[ChatMotionKey.self] = newValue }
    }
}

public extension ChatMotionConfiguration {
    private func animation(duration: Double) -> Animation? {
        guard duration > 0 else { return nil }
        switch curve {
        case .easeInOut: return .easeInOut(duration: duration)
        case .easeOut: return .easeOut(duration: duration)
        }
    }
    func disclosureAnimation(expanding: Bool) -> Animation? {
        animation(duration: expanding ? openingDuration : closingDuration)
    }
    var updateAnimation: Animation? { animation(duration: updateDuration) }
    var resultAnimation: Animation? { animation(duration: resultDuration) }
    var resultTransition: AnyTransition {
        isAnimated ? .scale(scale: resultScale).combined(with: .opacity).animation(resultAnimation) : .identity
    }
}

private struct ChatMotionPreferences: ViewModifier {
    let profilePreset: ChatMotionPreset?
    @AppStorage(ChatMotionPreset.storageKey) private var storedID: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.hanlinChatMotionPresetOverride) private var hostPreset

    func body(content: Content) -> some View {
        content
            .environment(\.chatMotion, .forPreset(hostPreset ?? storedID.map(ChatMotionPreset.fromStoredID)
                ?? profilePreset ?? .relaxed, reduceMotion: reduceMotion))
            .onAppear { normalize() }
            .onChange(of: storedID) { _, _ in normalize() }
    }

    private func normalize() {
        guard hostPreset == nil, let storedID else { return }
        let validID = ChatMotionPreset.fromStoredID(storedID).rawValue
        if storedID != validID { self.storedID = validID }
    }
}

private struct HanlinChatMotionOverride: ViewModifier {
    let preset: ChatMotionPreset
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .environment(\.hanlinChatMotionPresetOverride, preset)
            .environment(\.chatMotion, .forPreset(preset, reduceMotion: reduceMotion))
    }
}

public extension View {
    func chatMotionPreferences() -> some View { modifier(ChatMotionPreferences(profilePreset: nil)) }

    /// Selects an original motion preset for this subtree without writing the
    /// host's stored preference. Accessibility Reduce Motion remains authoritative.
    func hanlinChatMotion(_ preset: ChatMotionPreset) -> some View {
        modifier(HanlinChatMotionOverride(preset: preset))
    }
}

// Shared implementation; the profile path does not become an explicit Host override.
extension View {
    func hanlinProfileMotionPreferences(_ preset: ChatMotionPreset?) -> some View {
        modifier(ChatMotionPreferences(profilePreset: preset))
    }
}

/// The sole user-facing control, embedded in the existing General Settings.
public struct ChatMotionPresetPicker: View {
    public init() {}
    @AppStorage(ChatMotionPreset.storageKey) private var storedID: String?

    public var body: some View {
        Picker(selection: Binding(
            get: { storedID.map(ChatMotionPreset.fromStoredID) ?? .relaxed },
            set: { storedID = $0.rawValue }
        )) {
            Text("Smooth and relaxed", bundle: HanlinLocalization.bundle).tag(ChatMotionPreset.relaxed)
            Text("Height reveal", bundle: HanlinLocalization.bundle).tag(ChatMotionPreset.heightReveal)
            Text("Gentle squeeze", bundle: HanlinLocalization.bundle).tag(ChatMotionPreset.gentleSqueeze)
            Text("Quiet fade", bundle: HanlinLocalization.bundle).tag(ChatMotionPreset.quietFade)
            Text("No animations", bundle: HanlinLocalization.bundle).tag(ChatMotionPreset.none)
        } label: {
            Label(hanlin: "Chat animations", systemImage: "sparkles")
        }
        .pickerStyle(.menu)
        .accessibilityIdentifier("hanlin-chat-motion-preset")
        .onAppear {
            if let storedID {
                let normalized = ChatMotionPreset.fromStoredID(storedID).rawValue
                if storedID != normalized { self.storedID = normalized }
            }
        }
    }
}

#endif
