import Foundation
import Testing
import HanlinPresentationKit
@testable import HanlinChatUI

struct HanlinPresentationProfileStyleTests {
    @Test(arguments: ChatMotionPreset.allCases)
    func exactImplementedProfilePresetIsResolved(_ preset: ChatMotionPreset) {
        let profile = Self.profile(preset.rawValue)
        let result = HanlinPresentationProfileStyleResolution(profile: profile)
        #expect(result.profileReference == profile.reference)
        #expect(result.motionPreset == preset)
        #expect(result.issues.isEmpty)
    }

    @Test(arguments: ["quietFade", "v2.quiet-fade", "unknown"])
    func profileMetadataDoesNotUseSavedPreferenceMigration(_ identifier: String) {
        let result = HanlinPresentationProfileStyleResolution(profile: Self.profile(identifier))
        #expect(result.motionPreset == nil)
        #expect(result.issues == [.unsupportedMotionPreset(identifier)])
    }

    @Test
    func absentProfileAndUnsupportedThemeRemainDistinct() {
        let absent = HanlinPresentationProfileStyleResolution(profile: nil)
        #expect(absent.profileReference == nil && absent.motionPreset == nil && absent.issues.isEmpty)
        let unsupported = HanlinPresentationProfileStyleResolution(
            profile: Self.profile(ChatMotionPreset.none.rawValue, theme: "unregistered-theme"))
        #expect(unsupported.profileReference == PresentationReference("style-fixture"))
        #expect(unsupported.motionPreset == nil)
        #expect(unsupported.issues == [.unsupportedTheme("unregistered-theme")])
    }

    @Test(arguments: ChatMotionPreset.allCases)
    func reducedMotionResolutionSuppressesEveryPreset(_ preset: ChatMotionPreset) {
        let reduced = ChatMotionConfiguration.forPreset(preset, reduceMotion: true)
        #expect(reduced == .forPreset(.none))
        #expect(reduced.showsShimmer == false && reduced.numericCounts == false)
        #expect(reduced.openingDuration == 0 && reduced.updateDuration == 0)
    }

    static func profile(_ motion: String, theme: String = "system") -> PresentationProfile {
        .init(id: "style-fixture", shellID: "hanlin.standard", catalogIDs: [],
              themeID: theme, motionPresetID: motion)
    }
}

#if canImport(UIKit) && canImport(SwiftUI)
import Observation
import SwiftUI
import UIKit

/// These tests mount the actual SDK modifiers and original picker. The probe
/// only reads their resulting environment. No standard defaults are changed.
/// A native foreground test host/window is required; absence is a setup failure.
/// The runner must select standard or reduce-motion and actually configure that
/// OS setting. No accessibility environment value or OS setting is changed here.
/// Supplied-profile markers record fixture input only; actual motion is read from
/// the original SDK. Under Reduce Motion, equal .none outputs cannot establish
/// that the latest profile was consumed; a same-host OS-off transition is separate.
@MainActor
@Suite(.serialized)
struct HanlinPresentationProfileStyleEnvironmentTests {
    @Test
    func firstAppearanceAndOriginalPickerDoNotInventSavedPreference() async throws {
        _ = try requiredSystemScenario(standardOnly: true)
        let domain = isolatedDomain()
        defer { domain.defaults.removePersistentDomain(forName: domain.name) }
        domain.defaults.set("keep", forKey: "unrelated")
        let recorder = Recorder()
        let content = VStack {
            Probe(recorder: recorder)
            ChatMotionPresetPicker()
        }
        .hanlinPresentationProfileStyle(profile(.quietFade))
        .defaultAppStorage(domain.defaults)
        try await withHosted(content) {
            try await requireEventually { recorder.last?.motion == .forPreset(.quietFade) }
            try await Task.sleep(for: .milliseconds(80))
            #expect(domain.defaults.object(forKey: ChatMotionPreset.storageKey) == nil)
            #expect(domain.defaults.string(forKey: "unrelated") == "keep")
        }
    }

    @Test
    func actualSavedValueWinsAndRemovingItRevealsProfileWhileMounted() async throws {
        _ = try requiredSystemScenario(standardOnly: true)
        let domain = isolatedDomain()
        defer { domain.defaults.removePersistentDomain(forName: domain.name) }
        domain.defaults.set(ChatMotionPreset.heightReveal.rawValue, forKey: ChatMotionPreset.storageKey)
        let recorder = Recorder()
        let content = Probe(recorder: recorder)
            .hanlinPresentationProfileStyle(profile(.quietFade))
            .defaultAppStorage(domain.defaults)
        try await withHosted(content) {
            try await requireEventually { recorder.last?.motion == .forPreset(.heightReveal) }
            #expect(domain.defaults.string(forKey: ChatMotionPreset.storageKey) == ChatMotionPreset.heightReveal.rawValue)
            domain.defaults.set(ChatMotionPreset.gentleSqueeze.rawValue, forKey: ChatMotionPreset.storageKey)
            try await requireEventually { recorder.last?.motion == .forPreset(.gentleSqueeze) }
            domain.defaults.removeObject(forKey: ChatMotionPreset.storageKey)
            try await requireEventually { recorder.last?.motion == .forPreset(.quietFade) }
            #expect(domain.defaults.object(forKey: ChatMotionPreset.storageKey) == nil)
        }
    }

    @Test
    func savedRelaxedRemainsAnExplicitChoice() async throws {
        _ = try requiredSystemScenario(standardOnly: true)
        let domain = isolatedDomain()
        defer { domain.defaults.removePersistentDomain(forName: domain.name) }
        domain.defaults.set(ChatMotionPreset.relaxed.rawValue, forKey: ChatMotionPreset.storageKey)
        let recorder = Recorder()
        try await withHosted(Probe(recorder: recorder)
            .hanlinPresentationProfileStyle(profile(.none))
            .defaultAppStorage(domain.defaults)) {
            try await requireEventually { recorder.last?.motion == .forPreset(.relaxed) }
            #expect(domain.defaults.string(forKey: ChatMotionPreset.storageKey) == ChatMotionPreset.relaxed.rawValue)
        }
    }

    @Test
    func explicitHostOverrideWinsWithoutRewritingSavedLegacyValue() async throws {
        _ = try requiredSystemScenario(standardOnly: true)
        let domain = isolatedDomain()
        defer { domain.defaults.removePersistentDomain(forName: domain.name) }
        domain.defaults.set("quietFade", forKey: ChatMotionPreset.storageKey)
        let recorder = Recorder()
        try await withHosted(Probe(recorder: recorder)
            .hanlinPresentationProfileStyle(profile(.heightReveal))
            .hanlinChatMotion(.gentleSqueeze)
            .defaultAppStorage(domain.defaults)) {
            try await requireEventually {
                recorder.last?.motion == .forPreset(.gentleSqueeze)
                    && recorder.last?.hostOverride == .gentleSqueeze
            }
            #expect(domain.defaults.string(forKey: ChatMotionPreset.storageKey) == "quietFade")
        }
    }

    @Test
    func profileChangesPreserveMountedStateAndHostAppearance() async throws {
        let scenario = try requiredSystemScenario()
        let domain = isolatedDomain()
        defer { domain.defaults.removePersistentDomain(forName: domain.name) }
        let control = Control(profile: profile(.quietFade))
        let recorder = Recorder()
        let appearance = HanlinChatAppearance(composerAccent: .purple,
            toolAccent: .green, userMessageBackground: .orange)
        let content = ControlledProbe(control: control, recorder: recorder)
            .hanlinChatAppearance(appearance)
            .defaultAppStorage(domain.defaults)
        try await withHosted(content) {
            try await requireEventually {
                recorder.last?.suppliedProfileMotionID == ChatMotionPreset.quietFade.rawValue
                    && recorder.last?.motion == scenario.expectedMotion(for: .quietFade)
            }
            let original = try #require(recorder.last)
            let binding = try #require(recorder.draft)
            binding.wrappedValue = "שלום draft $5"
            try await requireEventually { recorder.last?.draft == "שלום draft $5" }
            control.profile = profile(.heightReveal)
            try await requireEventually {
                recorder.last?.suppliedProfileMotionID == ChatMotionPreset.heightReveal.rawValue
                    && recorder.last?.motion == scenario.expectedMotion(for: .heightReveal)
            }
            #expect(recorder.last?.identity == original.identity)
            #expect(recorder.last?.draft == "שלום draft $5")
            #expect(recorder.last?.composerAccent == .purple)
            #expect(recorder.last?.toolAccent == .green)
            #expect(recorder.last?.userBackground == .orange)
            #expect(recorder.last?.hostOverride == nil)

            // The native Reduce Motion environment is read-only. Preserve its
            // semantic checks through the same public resolver the modifier uses.
            let reduced = ChatMotionConfiguration.forPreset(.heightReveal, reduceMotion: true)
            #expect(reduced == .forPreset(.none))
            #expect(recorder.last?.identity == original.identity)
            #expect(reduced.showsShimmer == false)
            #expect(reduced.numericCounts == false)

            // This changes real profile metadata, never the OS setting. The
            // input marker forces a fresh fixture observation but is not a
            // production acknowledgement that the SDK consumed that profile.
            control.profile = profile(.none)
            try await requireEventually {
                recorder.last?.suppliedProfileMotionID == ChatMotionPreset.none.rawValue
                    && recorder.last?.motion == .forPreset(.none)
            }
            #expect(recorder.last?.identity == original.identity)
            #expect(recorder.last?.draft == "שלום draft $5")
            #expect(recorder.last?.motion.showsShimmer == false)
            #expect(recorder.last?.motion.numericCounts == false)
            #expect(recorder.last?.composerAccent == .purple)
            #expect(recorder.last?.toolAccent == .green)
            #expect(recorder.last?.userBackground == .orange)
            #expect(recorder.last?.hostOverride == nil)

            control.profile = nil
            try await requireEventually {
                recorder.last?.suppliedProfileMotionID == nil
                    && recorder.last?.motion == scenario.expectedMotion(for: .relaxed)
            }
            #expect(recorder.last?.identity == original.identity)
            #expect(recorder.last?.draft == "שלום draft $5")
            #expect(recorder.last?.composerAccent == .purple)
            #expect(recorder.last?.toolAccent == .green)
            #expect(recorder.last?.userBackground == .orange)
            #expect(recorder.last?.hostOverride == nil)
            #expect(domain.defaults.object(forKey: ChatMotionPreset.storageKey) == nil)
            try scenario.requireActualSetting()
        }
    }

    @Test
    func reduceMotionResolutionIsAuthoritativeOverExplicitHostAndSavedChoice() async throws {
        let scenario = try requiredSystemScenario()
        let domain = isolatedDomain()
        defer { domain.defaults.removePersistentDomain(forName: domain.name) }
        domain.defaults.set(ChatMotionPreset.heightReveal.rawValue, forKey: ChatMotionPreset.storageKey)
        let recorder = Recorder()
        try await withHosted(Probe(recorder: recorder)
            .hanlinPresentationProfileStyle(profile(.quietFade))
            .hanlinChatMotion(.gentleSqueeze)
            .defaultAppStorage(domain.defaults)) {
            try await requireEventually {
                recorder.last?.motion == scenario.expectedMotion(for: .gentleSqueeze)
                    && recorder.last?.motion == .forPreset(.gentleSqueeze,
                        reduceMotion: UIAccessibility.isReduceMotionEnabled)
                    && recorder.last?.hostOverride == .gentleSqueeze
            }
            #expect(recorder.last?.hostOverride == .gentleSqueeze)
            let selected = try #require(recorder.last?.hostOverride)
            #expect(ChatMotionConfiguration.forPreset(selected, reduceMotion: true) == .forPreset(.none))
            #expect(recorder.last?.motion.showsShimmer == !scenario.expectsReduceMotion)
            #expect(recorder.last?.motion.numericCounts == !scenario.expectsReduceMotion)
            #expect(domain.defaults.string(forKey: ChatMotionPreset.storageKey) == ChatMotionPreset.heightReveal.rawValue)
            try scenario.requireActualSetting()
        }
    }

    @Test
    func siblingEmbedsKeepIndependentDefaultsProfilesAndAppearance() async throws {
        _ = try requiredSystemScenario(standardOnly: true)
        let first = isolatedDomain(), second = isolatedDomain()
        defer {
            first.defaults.removePersistentDomain(forName: first.name)
            second.defaults.removePersistentDomain(forName: second.name)
        }
        first.defaults.set(ChatMotionPreset.none.rawValue, forKey: ChatMotionPreset.storageKey)
        let firstRecorder = Recorder(), secondRecorder = Recorder()
        let content = HStack {
            Probe(recorder: firstRecorder)
                .hanlinPresentationProfileStyle(profile(.quietFade))
                .hanlinChatAppearance(.init(composerAccent: .red))
                .defaultAppStorage(first.defaults)
            Probe(recorder: secondRecorder)
                .hanlinPresentationProfileStyle(profile(.heightReveal))
                .hanlinChatAppearance(.init(composerAccent: .blue))
                .defaultAppStorage(second.defaults)
        }
        try await withHosted(content) {
            try await requireEventually {
                firstRecorder.last?.motion == .forPreset(.none)
                    && secondRecorder.last?.motion == .forPreset(.heightReveal)
            }
            #expect(firstRecorder.last?.composerAccent == .red)
            #expect(secondRecorder.last?.composerAccent == .blue)
            first.defaults.removeObject(forKey: ChatMotionPreset.storageKey)
            try await requireEventually { firstRecorder.last?.motion == .forPreset(.quietFade) }
            #expect(secondRecorder.last?.motion == .forPreset(.heightReveal))
            #expect(second.defaults.object(forKey: ChatMotionPreset.storageKey) == nil)
        }
    }

    @Test(arguments: ["quietFade", "corrupt-saved-value"])
    func oldNoArgumentAPIKeepsExistingSavedMigration(_ saved: String) async throws {
        _ = try requiredSystemScenario(standardOnly: true)
        let domain = isolatedDomain()
        defer { domain.defaults.removePersistentDomain(forName: domain.name) }
        domain.defaults.set(saved, forKey: ChatMotionPreset.storageKey)
        let expected = ChatMotionPreset.fromStoredID(saved)
        let recorder = Recorder()
        try await withHosted(Probe(recorder: recorder)
            .chatMotionPreferences()
            .defaultAppStorage(domain.defaults)) {
            try await requireEventually {
                recorder.last?.motion == .forPreset(expected)
                    && domain.defaults.string(forKey: ChatMotionPreset.storageKey) == expected.rawValue
            }
        }
    }

    @Test
    func oldNoArgumentAPIAndUnsupportedProfileLeaveAbsentStorageAbsent() async throws {
        _ = try requiredSystemScenario(standardOnly: true)
        let first = isolatedDomain(), second = isolatedDomain()
        defer {
            first.defaults.removePersistentDomain(forName: first.name)
            second.defaults.removePersistentDomain(forName: second.name)
        }
        let firstRecorder = Recorder(), secondRecorder = Recorder()
        let unsupported = HanlinPresentationProfileStyleTests.profile("v9.unknown")
        try await withHosted(HStack {
            Probe(recorder: firstRecorder).chatMotionPreferences().defaultAppStorage(first.defaults)
            Probe(recorder: secondRecorder)
                .hanlinPresentationProfileStyle(unsupported).defaultAppStorage(second.defaults)
        }) {
            try await requireEventually {
                firstRecorder.last?.motion == .forPreset(.relaxed)
                    && secondRecorder.last?.motion == .forPreset(.relaxed)
            }
            #expect(first.defaults.object(forKey: ChatMotionPreset.storageKey) == nil)
            #expect(second.defaults.object(forKey: ChatMotionPreset.storageKey) == nil)
        }
    }

    private enum SystemScenario: String {
        case standard
        case reduceMotion = "reduce-motion"

        var expectsReduceMotion: Bool { self == .reduceMotion }

        func expectedMotion(for preset: ChatMotionPreset) -> ChatMotionConfiguration {
            .forPreset(expectsReduceMotion ? .none : preset)
        }

        @MainActor func requireActualSetting() throws {
            let actual = UIAccessibility.isReduceMotionEnabled
            try #require(actual == expectsReduceMotion,
                "Runner scenario \(rawValue) requires actual Reduce Motion \(expectsReduceMotion); observed \(actual)")
        }
    }

    private func requiredSystemScenario(standardOnly: Bool = false) throws -> SystemScenario {
        let name = try #require(ProcessInfo.processInfo.environment["HANLIN_PROFILE_STYLE_SYSTEM_SCENARIO"],
            "The native runner must explicitly select and configure standard or reduce-motion")
        let scenario = try #require(SystemScenario(rawValue: name),
            "Supported profile-style scenarios: standard, reduce-motion")
        if standardOnly {
            try #require(scenario == .standard,
                "This unrelated native test is selected only in the standard Reduce-Motion-off lane")
        }
        try scenario.requireActualSetting()
        return scenario
    }

    private func profile(_ preset: ChatMotionPreset) -> PresentationProfile {
        HanlinPresentationProfileStyleTests.profile(preset.rawValue)
    }

    private func isolatedDomain() -> (name: String, defaults: UserDefaults) {
        let name = "HanlinPresentationProfileStyleTests." + UUID().uuidString
        return (name, UserDefaults(suiteName: name)!)
    }

    private func requireEventually(_ condition: @MainActor () -> Bool) async throws {
        let scenario = try requiredSystemScenario()
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(3))
        while !condition(), clock.now < deadline {
            try scenario.requireActualSetting()
            try await Task.sleep(for: .milliseconds(20))
        }
        try scenario.requireActualSetting()
        try #require(condition(), "The actual mounted SDK environment did not reach its expected state")
    }

    private func withHosted<Content: View>(_ content: Content,
        operation: @MainActor () async throws -> Void) async throws {
        let scenario = try requiredSystemScenario()
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive },
            "An actual foreground native test host scene is required")
        let previousKeyWindow = scene.windows.first { $0.isKeyWindow }
        let window = UIWindow(windowScene: scene)
        let host = UIHostingController(rootView: content)
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.loadViewIfNeeded()
        host.view.layoutIfNeeded()
        defer {
            host.view.endEditing(true)
            window.isHidden = true
            window.rootViewController = nil
            previousKeyWindow?.makeKey()
        }
        try await operation()
        try scenario.requireActualSetting()
    }

    @MainActor @Observable
    fileprivate final class Control {
        var profile: PresentationProfile?
        init(profile: PresentationProfile?) { self.profile = profile }
    }

    private struct ControlledProbe: View {
        let control: Control
        let recorder: Recorder
        var body: some View {
            Probe(recorder: recorder, suppliedProfileMotionID: control.profile?.motionPresetID)
                .hanlinPresentationProfileStyle(control.profile)
        }
    }

    @MainActor
    private final class Recorder {
        struct Sample {
            let motion: ChatMotionConfiguration
            // Fixture input only; it is not an SDK consumption acknowledgement.
            let suppliedProfileMotionID: String?
            let hostOverride: ChatMotionPreset?
            let composerAccent: Color?
            let toolAccent: Color?
            let userBackground: Color?
            let identity: UUID
            let draft: String
        }
        var last: Sample?
        var draft: Binding<String>?
    }

    private struct Probe: View {
        let recorder: Recorder
        let suppliedProfileMotionID: String?

        init(recorder: Recorder, suppliedProfileMotionID: String? = nil) {
            self.recorder = recorder
            self.suppliedProfileMotionID = suppliedProfileMotionID
        }

        @Environment(\.chatMotion) private var motion
        @Environment(\.hanlinChatMotionPresetOverride) private var hostOverride
        @Environment(\.hanlinChatAppearance) private var appearance
        @State private var identity = UUID()
        @State private var draft = "original draft"

        var body: some View {
            // Recorder is deliberately not observable view state.
            let _ = record()
            return Text(draft).hidden()
        }

        private func record() {
            recorder.last = .init(motion: motion, suppliedProfileMotionID: suppliedProfileMotionID,
                hostOverride: hostOverride,
                composerAccent: appearance.composerAccent, toolAccent: appearance.toolAccent,
                userBackground: appearance.userMessageBackground, identity: identity, draft: draft)
            recorder.draft = $draft
        }
    }
}
#endif
