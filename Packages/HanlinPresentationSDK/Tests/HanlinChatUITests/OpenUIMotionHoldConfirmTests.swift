#if canImport(SwiftUI) && canImport(UIKit) && canImport(WebKit)
import Foundation
import SwiftUI
import Testing
import UIKit
import WebKit
import HanlinPresentationKit
@testable import HanlinRichUI

/// Uses HoldToConfirmButton's genuine public accessibility action, which the
/// original component defines as immediate action(), without hold animations.
/// These cases do not simulate a press or prove its duration/cancellation.
/// Real hold completion versus early release, fill drain/timeline pause,
/// disabled gestures, RTL, spoken VoiceOver and Reduce Motion remain pending.
@Suite(.serialized)
@MainActor
struct OpenUIMotionHoldConfirmTests {
    @MainActor private final class Recorder {
        var production: [PresentationAction] = []
        var preview: [PresentationAction] = []
    }

    private struct Fixture {
        let part: MessageRichPart
        let state: MessageOpenUIStateStore
    }

    private func words(_ locale: String) -> (label: String, hint: String) {
        locale == "he"
            ? ("אישור סיום לימוד", "החזיקו לאישור; הפעלה נגישה מאשרת מיד")
            : ("Confirm learning", "Hold to confirm; accessible activation confirms immediately")
    }

    @Test(arguments: ["en", "he"])
    func publicImmediateConfirmationAndResetUseTheOriginalOwner(_ locale: String) async throws {
        let w = words(locale), fixture = try makeFixture(locale: locale)
        let recorder = Recorder()
        let content = block(fixture, recorder: recorder)
            .environment(\.locale, Locale(identifier: locale))
            .environment(\.layoutDirection, locale == "he" ? .rightToLeft : .leftToRight)
        try await withHost(content) { host in
            try await eventually {
                fixture.state.values["$confirmed"] == .bool(false)
                    && button(in: host.view, label: w.label) != nil
                    && button(in: host.view, label: "Reset") != nil
            }
            let control = try #require(button(in: host.view, label: w.label))
            #expect(control.accessibilityHint == w.hint)
            #expect(!control.accessibilityTraits.contains(.notEnabled))
            #expect(control.accessibilityFrame.width > 0 && control.accessibilityFrame.height > 0)
            try #require(control.accessibilityActivate(),
                "The original immediate accessible action must be exposed.")
            try await eventually { fixture.state.values["$confirmed"] == .bool(true) }
            let reset = try #require(button(in: host.view, label: "Reset"))
            try #require(reset.accessibilityActivate())
            try await eventually { fixture.state.values["$confirmed"] == .bool(false) }
            // The original AX action bypasses the temporary hold checkmark and
            // therefore has no gesture-reset cooldown to wait out here.
            let again = try #require(button(in: host.view, label: w.label))
            try #require(again.accessibilityActivate())
            try await eventually { fixture.state.values["$confirmed"] == .bool(true) }
            #expect(fixture.state.values["$note"] == .string("keep"))
            #expect(recorder.production.isEmpty && recorder.preview.isEmpty)
        }
    }

    @Test func publicImmediateActionDispatchesOneEditedPreviewSnapshotPerActivation() async throws {
        let w = words("en"), fixture = try makeFixture(locale: "en", previewAction: true)
        let recorder = Recorder()
        let content = block(fixture, recorder: recorder, previewAction: true)
        try await withHost(content) { host in
            try await eventually {
                fixture.state.values["$note"] == .string("keep")
                    && button(in: host.view, label: w.label) != nil
                    && button(in: host.view, label: "Edit note") != nil
            }
            let edit = try #require(button(in: host.view, label: "Edit note"))
            try #require(edit.accessibilityActivate())
            try await eventually { fixture.state.values["$note"] == .string("edited") }
            let control = try #require(button(in: host.view, label: w.label))
            try #require(control.accessibilityActivate())
            try await eventually { recorder.preview.count == 1 }
            try await Task.sleep(for: .milliseconds(200))
            #expect(recorder.preview.count == 1)
            let first = try #require(recorder.preview.first?.parameters["event"]?.object)
            #expect(first["type"] == .string("continue_conversation"))
            #expect(first["formState"]?.object?["$note"] == .string("edited"))
            #expect(recorder.production.isEmpty)
            let again = try #require(button(in: host.view, label: w.label))
            try #require(again.accessibilityActivate())
            try await eventually { recorder.preview.count == 2 }
            #expect(recorder.preview.last?.parameters["event"]?.object?["formState"]?.object?["$note"] == .string("edited"))
            #expect(recorder.production.isEmpty)
        }
    }

    @Test func streamingHoldRetainsDisabledOriginalProjectionAndRejectsActivation() async throws {
        let w = words("he"), fixture = try makeFixture(locale: "he", complete: false)
        let recorder = Recorder()
        let content = block(fixture, recorder: recorder)
            .environment(\.locale, Locale(identifier: "he"))
            .environment(\.layoutDirection, .rightToLeft)
        try await withHost(content) { host in
            try await eventually {
                fixture.state.values["$confirmed"] == .bool(false)
                    && button(in: host.view, label: w.label)?.accessibilityTraits.contains(.notEnabled) == true
            }
            let control = try #require(button(in: host.view, label: w.label))
            #expect(control.accessibilityHint == w.hint)
            #expect(control.accessibilityFrame.width > 0 && control.accessibilityFrame.height > 0)
            _ = control.accessibilityActivate()
            try await Task.sleep(for: .milliseconds(100))
            #expect(fixture.state.values["$confirmed"] == .bool(false))
            #expect(fixture.state.values["$note"] == .string("keep"))
            #expect(button(in: host.view, label: w.label)?.accessibilityTraits.contains(.notEnabled) == true)
            #expect(recorder.production.isEmpty && recorder.preview.isEmpty)
        }
    }

    private func makeFixture(locale: String, complete: Bool = true, previewAction: Bool = false) throws -> Fixture {
        let host = try OpenUICatalogs.host(appID: "openui-motion-hold-confirm-tests",
                                          capabilities: ["original-host-actions"], motionV3: true)
        let identity = PresentationMessageIdentity(appID: host.appID, conversationID: UUID(), messageID: UUID())
        let profile = try ProfileResolver.resolve(host: host, conversationID: identity.conversationID,
            assignment: .init(conversationID: identity.conversationID, profile: host.defaultProfile))
        let state = MessageOpenUIStateStore(snapshot: .init(identity: identity, profile: profile, values: [:]))
        let w = words(locale)
        let wireLabel = String(decoding: try JSONEncoder().encode(w.label), as: UTF8.self)
        let wireHint = String(decoding: try JSONEncoder().encode(w.hint), as: UTF8.self)
        let action = previewAction ? "@ToAssistant(\"Confirm note\")" : "@Set($confirmed,true)"
        let source = """
        $confirmed = false
        $note = "keep"
        hold = MotionHoldConfirm(\(wireLabel),\(wireHint),\(action))
        readback = MotionCheck($confirmed,"Current confirmation")
        reset = Button("Reset",@Reset($confirmed))
        edit = Button("Edit note",@Set($note,"edited"))
        root = Stack([hold,readback,reset,edit])
        """
        let part = MessageRichPart(id: "motion-hold-confirm-part", identity: identity, streamOrder: 0,
            catalogVersions: state.profile.catalogs.map(\.reference),
            payload: .openUI(program: source, target: .swiftui), isComplete: complete)
        return Fixture(part: part, state: state)
    }

    private func block(_ fixture: Fixture, recorder: Recorder, previewAction: Bool = false) -> OpenUIBlock {
        let configuration: OpenUIRendererConfiguration
        if previewAction {
            configuration = .init(policy: .localPreview,
                onPreviewAction: { action in recorder.preview.append(action) })
        } else {
            configuration = .bundled
        }
        return OpenUIBlock(part: fixture.part, state: fixture.state, configuration: configuration) {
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

    private func eventually(_ condition: @MainActor () -> Bool) async throws {
        let clock = ContinuousClock(), deadline = ContinuousClock.now.advanced(by: .seconds(10))
        while !condition(), clock.now < deadline { try await Task.sleep(for: .milliseconds(20)) }
        try #require(condition(), "The original Motion evaluator did not reach the required confirmation state.")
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
