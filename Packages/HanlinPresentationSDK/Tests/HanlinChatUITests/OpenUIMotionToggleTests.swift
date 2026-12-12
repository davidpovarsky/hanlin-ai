#if canImport(SwiftUI) && canImport(UIKit) && canImport(WebKit)
import Foundation
import SwiftUI
import Testing
import UIKit
import WebKit
import HanlinPresentationKit
@testable import HanlinRichUI

/// Uses the real bundled evaluator and the original LiquidSwitch accessibility
/// action with actual shared-state readback. No Motion custom observer is used.
/// Physical taps, RTL geometry, spoken VoiceOver and Reduce Motion still require
/// native UI evidence; English and Hebrew state values use independent oracles.
@Suite(.serialized)
@MainActor
struct OpenUIMotionToggleTests {
    @MainActor private final class Recorder {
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
        let locale = label == "הצגת ניקוד" ? "he" : "en"
        let off = locale == "he" ? "כבוי" : "Off"
        let on = locale == "he" ? "מופעל" : "On"
        let fixture = try makeFixture(label: label)
        let recorder = Recorder()
        var saved: [String: PresentationValue] = [:]
        let content = block(fixture, recorder: recorder)
            .environment(\.locale, Locale(identifier: locale))
            .environment(\.layoutDirection, locale == "he" ? .rightToLeft : .leftToRight)
        try await withHost(content) { host in
            try await eventually {
                fixture.state.values["$enabled"] == .bool(false)
                    && toggle(in: host.view, label: label, value: off) != nil
                    && button(in: host.view, label: "Reset") != nil
            }
            let toggleOff = try #require(toggle(in: host.view, label: label, value: off))
            #expect(!toggleOff.accessibilityTraits.contains(.notEnabled))
            #expect(toggleOff.accessibilityFrame.width > 0 && toggleOff.accessibilityFrame.height > 0)
            // Activate the original button through the public accessibility API.
            // The label and localized state must belong to that same element.
            try #require(toggleOff.accessibilityActivate(), "The original LiquidSwitch button must activate.")
            try await eventually {
                fixture.state.values["$enabled"] == .bool(true)
                    && toggle(in: host.view, label: label, value: on) != nil
            }
            let toggleOn = try #require(toggle(in: host.view, label: label, value: on))
            try #require(toggleOn.accessibilityActivate())
            try await eventually {
                fixture.state.values["$enabled"] == .bool(false)
                    && toggle(in: host.view, label: label, value: off) != nil
            }
            let currentOff = try #require(toggle(in: host.view, label: label, value: off))
            try #require(currentOff.accessibilityActivate())
            try await eventually {
                fixture.state.values["$enabled"] == .bool(true)
                    && toggle(in: host.view, label: label, value: on) != nil
            }
            saved = fixture.state.values
            let reset = try #require(button(in: host.view, label: "Reset"))
            try #require(reset.accessibilityActivate(), "The original external Reset button must activate.")
            try await eventually {
                fixture.state.values["$enabled"] == .bool(false)
                    && toggle(in: host.view, label: label, value: off) != nil
            }
            #expect(recorder.production.isEmpty)
        }
        #expect(saved["$enabled"] == .bool(true))
        let restored = try makeFixture(label: label, initial: saved)
        let restoredRecorder = Recorder()
        let restoredContent = block(restored, recorder: restoredRecorder)
            .environment(\.locale, Locale(identifier: locale))
            .environment(\.layoutDirection, locale == "he" ? .rightToLeft : .leftToRight)
        try await withHost(restoredContent) { host in
            try await eventually {
                restored.state.values["$enabled"] == .bool(true)
                    && toggle(in: host.view, label: label, value: on) != nil
            }
            #expect(restoredRecorder.production.isEmpty)
        }
    }

    @Test(arguments: ["Show vowels", "הצגת ניקוד"])
    func streamingToggleRetainsDisabledOriginalProjectionAndRejectsActivation(_ label: String) async throws {
        let locale = label == "הצגת ניקוד" ? "he" : "en"
        let off = locale == "he" ? "כבוי" : "Off"
        let fixture = try makeFixture(label: label, complete: false)
        let recorder = Recorder()
        let content = block(fixture, recorder: recorder)
            .environment(\.locale, Locale(identifier: locale))
            .environment(\.layoutDirection, locale == "he" ? .rightToLeft : .leftToRight)
        try await withHost(content) { host in
            try await eventually {
                fixture.state.values["$enabled"] == .bool(false)
                    && toggle(in: host.view, label: label, value: off)?
                        .accessibilityTraits.contains(.notEnabled) == true
            }
            let control = try #require(toggle(in: host.view, label: label, value: off))
            #expect(control.accessibilityFrame.width > 0 && control.accessibilityFrame.height > 0)
            _ = control.accessibilityActivate()
            try await Task.sleep(for: .milliseconds(100))
            #expect(fixture.state.values["$enabled"] == .bool(false))
            #expect(toggle(in: host.view, label: label, value: off)?
                .accessibilityTraits.contains(.notEnabled) == true)
            #expect(recorder.production.isEmpty)
        }
    }

    private func makeFixture(label: String, initial: [String: PresentationValue] = [:],
                             complete: Bool = true) throws -> Fixture {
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
            payload: .openUI(program: source, target: .swiftui), isComplete: complete)
        return Fixture(part: part, state: state)
    }

    private func block(_ fixture: Fixture, recorder: Recorder) -> OpenUIBlock {
        OpenUIBlock(part: fixture.part, state: fixture.state) {
            recorder.production.append($0)
            return .null
        }
    }

    // The original app-hosted Thinking tests use these public UIKit container
    // APIs. A missing or ambiguous real control fails; there is no state-writer
    // fallback, private selector, synthetic element or renderer replacement.
    private func accessibilityObjects(in view: UIView) -> [NSObject] {
        var visited: Set<ObjectIdentifier> = []
        var objects: [NSObject] = []
        func visit(_ object: NSObject) {
            guard visited.insert(ObjectIdentifier(object)).inserted else { return }
            objects.append(object)
            if let view = object as? UIView {
                for child in view.subviews { visit(child) }
            }
            for child in (object.accessibilityElements ?? []) + (object.automationElements ?? []) {
                if let child = child as? NSObject { visit(child) }
            }
            let count = object.accessibilityElementCount()
            if count != NSNotFound, count > 0 {
                for index in 0..<count {
                    if let child = object.accessibilityElement(at: index) as? NSObject { visit(child) }
                }
            }
        }
        visit(view)
        return objects
    }

    private func button(in view: UIView, label: String) -> NSObject? {
        let matches = accessibilityObjects(in: view).filter {
            $0.accessibilityLabel == label && $0.accessibilityTraits.contains(.button)
        }
        return matches.count == 1 ? matches[0] : nil
    }

    private func toggle(in view: UIView, label: String, value: String) -> NSObject? {
        let matches = accessibilityObjects(in: view).filter {
            $0.accessibilityLabel == label && $0.accessibilityTraits.contains(.button)
        }
        // The fixture has one original LiquidSwitch. Its label and localized
        // value must belong to the same unique button. An ambiguous public tree
        // is an unsupported observation, not permission to call a private writer.
        guard matches.count == 1, matches[0].accessibilityValue == value else { return nil }
        return matches[0]
    }

    private func eventually(_ condition: @MainActor () -> Bool) async throws {
        let clock = ContinuousClock(), deadline = ContinuousClock.now.advanced(by: .seconds(10))
        while !condition(), clock.now < deadline { try await Task.sleep(for: .milliseconds(20)) }
        try #require(condition(), "The original Motion evaluator did not reach the required Boolean state.")
    }

    private func withHost<Content: View>(_ content: Content,
        operation: @MainActor (UIHostingController<Content>) async throws -> Void) async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive },
            "An actual foreground original test-host scene is required.")
        let previous = scene.windows.first { $0.isKeyWindow }
        let window = UIWindow(windowScene: scene), host = UIHostingController(rootView: content)
        window.frame = scene.coordinateSpace.bounds
        window.rootViewController = host
        host.loadViewIfNeeded()
        window.makeKeyAndVisible()
        window.layoutIfNeeded()
        host.view.layoutIfNeeded()
        defer {
            window.endEditing(true)
            window.isHidden = true
            window.rootViewController = nil
            previous?.makeKey()
        }
        try #require(window.isKeyWindow && !window.isHidden && host.view.window === window)
        try await operation(host)
    }

}
#endif
