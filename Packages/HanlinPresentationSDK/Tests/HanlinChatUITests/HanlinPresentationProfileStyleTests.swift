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
/// A native test host/window is required; absence is a setup failure, not a pass.
@MainActor
@Suite(.serialized)
struct HanlinPresentationProfileStyleEnvironmentTests {
    @Test
    func firstAppearanceAndOriginalPickerDoNotInventSavedPreference() async throws {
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
            try await requireEventually { recorder.last?.motion == .forPreset(.quietFade) }
            let original = try #require(recorder.last)
            let binding = try #require(recorder.draft)
            binding.wrappedValue = "שלום draft $5"
            try await requireEventually { recorder.last?.draft == "שלום draft $5" }
            control.profile = profile(.heightReveal)
            try await requireEventually { recorder.last?.motion == .forPreset(.heightReveal) }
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
            control.profile = nil
            try await requireEventually { recorder.last?.motion == .forPreset(.relaxed) }
            #expect(recorder.last?.identity == original.identity)
            #expect(recorder.last?.draft == "שלום draft $5")
            #expect(domain.defaults.object(forKey: ChatMotionPreset.storageKey) == nil)
        }
    }

    @Test
    func reduceMotionResolutionIsAuthoritativeOverExplicitHostAndSavedChoice() async throws {
        let domain = isolatedDomain()
        defer { domain.defaults.removePersistentDomain(forName: domain.name) }
        domain.defaults.set(ChatMotionPreset.heightReveal.rawValue, forKey: ChatMotionPreset.storageKey)
        let recorder = Recorder()
        try await withHosted(Probe(recorder: recorder)
            .hanlinPresentationProfileStyle(profile(.quietFade))
            .hanlinChatMotion(.gentleSqueeze)
            .defaultAppStorage(domain.defaults)) {
            try await requireEventually {
                recorder.last?.motion == .forPreset(.gentleSqueeze,
                    reduceMotion: UIAccessibility.isReduceMotionEnabled)
            }
            #expect(recorder.last?.hostOverride == .gentleSqueeze)
            let selected = try #require(recorder.last?.hostOverride)
            #expect(ChatMotionConfiguration.forPreset(selected, reduceMotion: true) == .forPreset(.none))
            #expect(domain.defaults.string(forKey: ChatMotionPreset.storageKey) == ChatMotionPreset.heightReveal.rawValue)
        }
    }

    @Test
    func siblingEmbedsKeepIndependentDefaultsProfilesAndAppearance() async throws {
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

    private func profile(_ preset: ChatMotionPreset) -> PresentationProfile {
        HanlinPresentationProfileStyleTests.profile(preset.rawValue)
    }

    private func isolatedDomain() -> (name: String, defaults: UserDefaults) {
        let name = "HanlinPresentationProfileStyleTests." + UUID().uuidString
        return (name, UserDefaults(suiteName: name)!)
    }

    private func requireEventually(_ condition: @MainActor () -> Bool) async throws {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(3))
        while !condition(), clock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        try #require(condition(), "The actual mounted SDK environment did not reach its expected state")
    }

    private func withHosted<Content: View>(_ content: Content,
        operation: @MainActor () async throws -> Void) async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first,
            "An actual native test host scene is required")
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
            Probe(recorder: recorder)
                .hanlinPresentationProfileStyle(control.profile)
        }
    }

    @MainActor
    private final class Recorder {
        struct Sample {
            let motion: ChatMotionConfiguration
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
            recorder.last = .init(motion: motion, hostOverride: hostOverride,
                composerAccent: appearance.composerAccent, toolAccent: appearance.toolAccent,
                userBackground: appearance.userMessageBackground, identity: identity, draft: draft)
            recorder.draft = $draft
        }
    }
}
#endif
