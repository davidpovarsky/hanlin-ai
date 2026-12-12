#if canImport(SwiftUI) && canImport(UIKit) && canImport(WebKit)
import Foundation
import SwiftUI
import Testing
import UIKit
import WebKit
import HanlinPresentationKit
@testable import HanlinRichUI

/// Uses the actual original PullCord accessibility action, Boolean owner and
/// bundled evaluator. No Motion observer, test writer or synthetic gesture is
/// used. Actual partial/threshold pulls, disabled hit testing, spoken VoiceOver,
/// RTL geometry and system Reduce Motion remain physical native obligations.
@Suite(.serialized)
@MainActor
struct OpenUIMotionPullCordTests {
    @MainActor private final class Recorder {
        var production: [PresentationAction] = []
    }

    private struct Words {
        let first: String
        let second: String
        let on: String
        let off: String
        let reset: String
    }

    private struct Fixture {
        let part: MessageRichPart
        let state: MessageOpenUIStateStore
    }

    @Test(arguments: ["en", "he"])
    func originalAccessiblePullCordResetHydrationAndIndependentValues(_ locale: String) async throws {
        #expect(!(try OpenUICatalogs.motion()).componentNames.contains("MotionPullCord"))
        #expect(!(try OpenUICatalogs.motionV2()).componentNames.contains("MotionPullCord"))
        #expect((try OpenUICatalogs.motionV3()).componentNames.contains("MotionPullCord"))
        let words = words(locale), fixture = try makeFixture(locale: locale)
        let recorder = Recorder()
        var saved: [String: PresentationValue] = [:]
        let content = block(fixture, recorder: recorder)
            .environment(\.locale, Locale(identifier: locale))
            .environment(\.layoutDirection, locale == "he" ? .rightToLeft : .leftToRight)
        try await withHost(content) { host in
            try await eventually {
                fixture.state.values["$first"] == .bool(false)
                    && fixture.state.values["$second"] == .bool(false)
                    && button(in: host.view, label: words.first)?.accessibilityValue == words.off
                    && button(in: host.view, label: words.second)?.accessibilityValue == words.off
                    && button(in: host.view, label: words.reset) != nil
            }
            let first = try #require(button(in: host.view, label: words.first))
            #expect(!first.accessibilityTraits.contains(.notEnabled))
            #expect(first.accessibilityFrame.width > 0 && first.accessibilityFrame.height > 0)
            // Original PullCord.accessibilityAction calls its own toggle(),
            // which reaches the same real Binding setter as tap/threshold pull.
            try #require(first.accessibilityActivate(), "The original PullCord action must activate.")
            try await eventually {
                fixture.state.values["$first"] == .bool(true)
                    && button(in: host.view, label: words.first)?.accessibilityValue == words.on
            }
            #expect(fixture.state.values["$second"] == .bool(false))
            #expect(button(in: host.view, label: words.second)?.accessibilityValue == words.off)
            let on = try #require(button(in: host.view, label: words.first))
            try #require(on.accessibilityActivate())
            try await eventually {
                fixture.state.values["$first"] == .bool(false)
                    && button(in: host.view, label: words.first)?.accessibilityValue == words.off
            }
            let off = try #require(button(in: host.view, label: words.first))
            try #require(off.accessibilityActivate())
            try await eventually {
                fixture.state.values["$first"] == .bool(true)
                    && button(in: host.view, label: words.first)?.accessibilityValue == words.on
            }
            saved = fixture.state.values
            let reset = try #require(button(in: host.view, label: words.reset))
            try #require(reset.accessibilityActivate())
            try await eventually {
                fixture.state.values["$first"] == .bool(false)
                    && button(in: host.view, label: words.first)?.accessibilityValue == words.off
            }
            let second = try #require(button(in: host.view, label: words.second))
            try #require(second.accessibilityActivate())
            try await eventually {
                fixture.state.values["$second"] == .bool(true)
                    && button(in: host.view, label: words.second)?.accessibilityValue == words.on
            }
            // Make the reset observable: both real controls must be on,
            // then the original asynchronous Reset must change only first.
            let firstBeforeReset = try #require(button(in: host.view, label: words.first))
            try #require(firstBeforeReset.accessibilityActivate())
            try await eventually {
                fixture.state.values["$first"] == .bool(true)
                    && fixture.state.values["$second"] == .bool(true)
                    && button(in: host.view, label: words.first)?.accessibilityValue == words.on
                    && button(in: host.view, label: words.second)?.accessibilityValue == words.on
            }
            let currentReset = try #require(button(in: host.view, label: words.reset))
            try #require(currentReset.accessibilityActivate())
            try await eventually {
                fixture.state.values["$first"] == .bool(false)
                    && fixture.state.values["$second"] == .bool(true)
                    && button(in: host.view, label: words.first)?.accessibilityValue == words.off
                    && button(in: host.view, label: words.second)?.accessibilityValue == words.on
            }
            #expect(fixture.state.values["$note"] == .string("keep"))
            #expect(recorder.production.isEmpty)
        }
        #expect(saved["$first"] == .bool(true))
        #expect(saved["$second"] == .bool(false))
        let restored = try makeFixture(locale: locale, initial: saved)
        let restoredRecorder = Recorder()
        let restoredContent = block(restored, recorder: restoredRecorder)
            .environment(\.locale, Locale(identifier: locale))
            .environment(\.layoutDirection, locale == "he" ? .rightToLeft : .leftToRight)
        try await withHost(restoredContent) { host in
            try await eventually {
                restored.state.values["$first"] == .bool(true)
                    && restored.state.values["$second"] == .bool(false)
                    && button(in: host.view, label: words.first)?.accessibilityValue == words.on
                    && button(in: host.view, label: words.second)?.accessibilityValue == words.off
            }
            #expect(restored.state.values["$note"] == .string("keep"))
            #expect(restoredRecorder.production.isEmpty)
        }
    }

    @Test func streamingPullCordRetainsLocalizedDisabledOriginalAction() async throws {
        let words = words("he"), fixture = try makeFixture(locale: "he", complete: false)
        let recorder = Recorder()
        let content = block(fixture, recorder: recorder)
            .environment(\.locale, Locale(identifier: "he"))
            .environment(\.layoutDirection, .rightToLeft)
        try await withHost(content) { host in
            try await eventually {
                button(in: host.view, label: words.first)?.accessibilityTraits.contains(.notEnabled) == true
                    && button(in: host.view, label: words.first)?.accessibilityValue == words.off
                    && fixture.state.values["$first"] == .bool(false)
            }
            let first = try #require(button(in: host.view, label: words.first))
            _ = first.accessibilityActivate()
            try await Task.sleep(for: .milliseconds(100))
            #expect(fixture.state.values["$first"] == .bool(false))
            #expect(fixture.state.values["$second"] == .bool(false))
            #expect(button(in: host.view, label: words.first)?.accessibilityValue == words.off)
            #expect(button(in: host.view, label: words.first)?.accessibilityTraits.contains(.notEnabled) == true)
            #expect(recorder.production.isEmpty)
        }
    }

    private func words(_ locale: String) -> Words {
        locale == "he"
            ? Words(first: "תצוגת לילה", second: "הצגת ניקוד", on: "פעיל", off: "כבוי", reset: "איפוס תצוגת הלילה")
            : Words(first: "Night display", second: "Show vowels", on: "On", off: "Off", reset: "Reset night display")
    }

    private func makeFixture(locale: String, initial: [String: PresentationValue] = [:],
                             complete: Bool = true) throws -> Fixture {
        let host = try OpenUICatalogs.host(appID: "openui-motion-pull-cord-tests",
                                          capabilities: ["original-host-actions"], motionV3: true)
        let identity = PresentationMessageIdentity(appID: host.appID, conversationID: UUID(), messageID: UUID())
        let profile = try ProfileResolver.resolve(host: host, conversationID: identity.conversationID,
            assignment: .init(conversationID: identity.conversationID, profile: host.defaultProfile))
        let state = MessageOpenUIStateStore(snapshot: .init(identity: identity, profile: profile, values: initial))
        let words = words(locale)
        func wire(_ value: String) throws -> String {
            String(decoding: try JSONEncoder().encode(value), as: UTF8.self)
        }
        let source = """
        $first = false
        $second = false
        $note = "keep"
        one = MotionPullCord("first",\(try wire(words.first)),\(try wire(words.on)),\(try wire(words.off)),true,$first)
        two = MotionPullCord("second",\(try wire(words.second)),\(try wire(words.on)),\(try wire(words.off)),true,$second)
        reset = Button(\(try wire(words.reset)),@Reset($first))
        root = Stack([one,two,reset])
        """
        let part = MessageRichPart(id: "motion-pull-cord-part", identity: identity, streamOrder: 0,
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
        // A duplicate label-only caption is also an accessibility stop.
        // Require one actual element for the label before checking its action.
        let matches = accessibilityObjects(in: view).filter {
            $0.isAccessibilityElement && $0.accessibilityLabel == label
        }
        guard matches.count == 1, matches[0].accessibilityTraits.contains(.button) else { return nil }
        return matches[0]
    }

    private func eventually(_ condition: @MainActor () -> Bool) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(10))
        while !condition(), ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(20)) }
        try #require(condition(), "The original PullCord did not expose the required native state.")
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
