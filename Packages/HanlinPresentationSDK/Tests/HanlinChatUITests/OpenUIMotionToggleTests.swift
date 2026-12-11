#if canImport(SwiftUI) && canImport(UIKit) && canImport(WebKit)
import Foundation
import SwiftUI
import Testing
import UIKit
import WebKit
import HanlinPresentationKit
@testable import HanlinRichUI

/// Uses the real bundled evaluator and public native actions, returning nil
/// from the observer so LiquidToggleStyle remains the rendered implementation.
/// These cases prove native binding and resource admission. A physical tap,
/// RTL geometry, VoiceOver and Reduce Motion still require native UI evidence.
@Suite(.serialized)
@MainActor
struct OpenUIMotionToggleTests {
    private struct Entry {
        let element: OpenUINativeElement
        let actions: OpenUINativeActions
    }

    @MainActor private final class Recorder {
        var native: [String: Entry] = [:]
        var production: [PresentationAction] = []
    }

    private struct Fixture {
        let part: MessageRichPart
        let state: MessageOpenUIStateStore
    }

    @Test func explicitVersionThreeRetainsPublishedProfilesAndNativeOnlyAdmission() throws {
        let v1 = try OpenUICatalogs.motion()
        let v2 = try OpenUICatalogs.motionV2()
        let v3 = try OpenUICatalogs.motionV3()
        #expect(!v1.componentNames.contains("MotionToggle"))
        #expect(!v2.componentNames.contains("MotionToggle"))
        #expect(v3.componentNames.contains("MotionToggle"))
        #expect(v3.renderTargets == [.swiftui])
        #expect(v3.reference == OpenUICatalogs.motionV3ProfileReference)
        let originalHost = try OpenUICatalogs.host(appID: "motion-toggle-original")
        let v1Host = try OpenUICatalogs.host(appID: "motion-toggle-v1", motion: true)
        let v2Host = try OpenUICatalogs.host(appID: "motion-toggle-v2", motionV2: true)
        let v3Host = try OpenUICatalogs.host(appID: "motion-toggle-v3", motionV3: true)
        #expect(originalHost.defaultProfile == PresentationReference("hanlin.standard", version: 1))
        #expect(v1Host.defaultProfile == OpenUICatalogs.motionProfileReference)
        #expect(v2Host.defaultProfile == OpenUICatalogs.motionV2ProfileReference)
        #expect(v3Host.defaultProfile == OpenUICatalogs.motionV3ProfileReference)
    }

    @Test(arguments: ["Show vowels", "הצגת ניקוד"])
    func publicNativeBooleanEditsResetAndRestoreUseTheOriginalOwner(_ label: String) async throws {
        let fixture = try makeFixture(label: label)
        let recorder = Recorder()
        var saved: [String: PresentationValue] = [:]
        try await withHost(block(fixture, recorder: recorder)) { _ in
            try await eventually {
                entry("MotionToggle", recorder)?.element.isEnabled == true
                    && entry("MotionToggle", recorder)?.element.properties["currentValue"] == .bool(false)
            }
            let toggle = try #require(entry("MotionToggle", recorder))
            #expect(toggle.element.properties["label"] == .string(label))
            #expect(toggle.element.properties["defaultValue"] == .bool(true))
            // The public facade writes the original synchronous pending owner.
            // No private state, forged acknowledgement or JavaScript setter is used.
            toggle.actions.setValue(.bool(true))
            #expect(toggle.actions.value(fallback: .bool(false)) == .bool(true))
            toggle.actions.setValue(.bool(false))
            #expect(toggle.actions.value(fallback: .bool(true)) == .bool(false))
            toggle.actions.setValue(.bool(true))
            try await eventually {
                fixture.state.values["$enabled"] == .bool(true)
                    && entry("MotionCheck", recorder)?.element.properties["checked"] == .bool(true)
                    && entry("MotionToggle", recorder)?.element.properties["currentValue"] == .bool(true)
            }
            saved = fixture.state.values
            let reset = try #require(entry("Button", recorder))
            reset.actions.performAction()
            try await eventually {
                fixture.state.values["$enabled"] == .bool(false)
                    && entry("MotionCheck", recorder)?.element.properties["checked"] == .bool(false)
                    && entry("MotionToggle", recorder)?.element.properties["currentValue"] == .bool(false)
            }
            #expect(recorder.production.isEmpty)
        }
        #expect(saved["$enabled"] == .bool(true))
        let restored = try makeFixture(label: label, initial: saved)
        let restoredRecorder = Recorder()
        try await withHost(block(restored, recorder: restoredRecorder)) { _ in
            try await eventually {
                entry("MotionToggle", restoredRecorder)?.element.properties["currentValue"] == .bool(true)
            }
            #expect(restored.state.values["$enabled"] == .bool(true))
            #expect(entry("MotionToggle", restoredRecorder)?.element.properties["label"] == .string(label))
            #expect(restoredRecorder.production.isEmpty)
        }
    }

    private func entry(_ type: String, _ recorder: Recorder) -> Entry? {
        recorder.native.values.first { $0.element.typeName == type }
    }

    private func makeFixture(label: String, initial: [String: PresentationValue] = [:]) throws -> Fixture {
        let host = try OpenUICatalogs.host(appID: "openui-motion-toggle-tests",
                                          capabilities: ["original-host-actions"], motionV3: true)
        let identity = PresentationMessageIdentity(appID: host.appID, conversationID: UUID(), messageID: UUID())
        let profile = try ProfileResolver.resolve(host: host, conversationID: identity.conversationID,
            assignment: .init(conversationID: identity.conversationID, profile: host.defaultProfile))
        let state = MessageOpenUIStateStore(snapshot: .init(identity: identity, profile: profile, values: initial))
        let wireLabel = String(decoding: try JSONEncoder().encode(label), as: UTF8.self)
        let source = """
        $enabled = false
        toggle = MotionToggle("showVowels",\(wireLabel),true,$enabled)
        readback = MotionCheck($enabled,"Current preference")
        reset = Button("Reset",@Reset($enabled))
        root = Stack([toggle,readback,reset])
        """
        let part = MessageRichPart(id: "motion-toggle-part", identity: identity, streamOrder: 0,
            catalogVersions: state.profile.catalogs.map(\.reference),
            payload: .openUI(program: source, target: .swiftui), isComplete: true)
        return Fixture(part: part, state: state)
    }

    private func block(_ fixture: Fixture, recorder: Recorder) -> OpenUIBlock {
        let observing = OpenUIRendererConfiguration(nativeComponent: { element, actions in
            recorder.native[element.id] = Entry(element: element, actions: actions)
            return nil
        })
        return OpenUIBlock(part: fixture.part, state: fixture.state, configuration: observing) {
            recorder.production.append($0)
            return .null
        }
    }

    private func eventually(_ condition: @MainActor () -> Bool) async throws {
        let clock = ContinuousClock(), deadline = ContinuousClock.now.advanced(by: .seconds(10))
        while !condition(), clock.now < deadline { try await Task.sleep(for: .milliseconds(20)) }
        try #require(condition(), "The original Motion evaluator did not reach the required Boolean state.")
    }

    private func withHost<Content: View>(_ content: Content,
        operation: @MainActor (UIHostingController<Content>) async throws -> Void) async throws {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = try #require(scenes.first, "An actual original test-host scene is required.")
        let previous = scene.windows.first { $0.isKeyWindow }
        let window = UIWindow(windowScene: scene), host = UIHostingController(rootView: content)
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.loadViewIfNeeded()
        host.view.layoutIfNeeded()
        defer {
            host.view.endEditing(true)
            window.isHidden = true
            window.rootViewController = nil
            previous?.makeKey()
        }
        try await operation(host)
    }
}
#endif
