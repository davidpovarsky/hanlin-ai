#if canImport(SwiftUI) && canImport(UIKit) && canImport(WebKit)
import Foundation
import SwiftUI
import Testing
import UIKit
import WebKit
import HanlinPresentationKit
@testable import HanlinRichUI

/// Mounts the original v1 Motion catalog through the real evaluator and state
/// owner. Public UIKit accessibility observations must join each supplied label
/// and localized completion value on one read-only element. Spoken VoiceOver
/// order and native execution remain separate acceptance requirements.
@Suite(.serialized)
@MainActor
struct OpenUIMotionCheckAccessibilityTests {
    @MainActor private final class Recorder {
        var production: [PresentationAction] = []
    }

    private struct Fixture {
        let part: MessageRichPart
        let state: MessageOpenUIStateStore
    }

    @Test(arguments: ["en", "he"])
    func suppliedCaptionAndCompletionValueFollowOriginalSetResetAndRestore(_ locale: String) async throws {
        let label = locale == "he" ? "פריט \"א\" \\ ברשימה" : "Checklist \"A\" \\ item"
        let otherLabel = locale == "he" ? "פריט נפרד שהושלם" : "Separate completed item"
        let incomplete = locale == "he" ? "לא הושלם" : "Not completed"
        let completed = locale == "he" ? "הושלם" : "Completed"
        let wireLabel = String(decoding: try JSONEncoder().encode(label), as: UTF8.self)
        let wireOtherLabel = String(decoding: try JSONEncoder().encode(otherLabel), as: UTF8.self)
        let source = """
        $completed = false
        current = MotionCheck($completed,\(wireLabel))
        independent = MotionCheck(true,\(wireOtherLabel))
        complete = Button("Complete",@Set($completed,true))
        reset = Button("Reset",@Reset($completed))
        root = Stack([current,independent,complete,reset])
        """
        let fixture = try makeFixture(source: source)
        let recorder = Recorder()
        var saved: [String: PresentationValue] = [:]
        let content = block(fixture, recorder: recorder)
            .environment(\.locale, Locale(identifier: locale))
            .environment(\.layoutDirection, locale == "he" ? .rightToLeft : .leftToRight)
        try await withHost(content) { host in
            try await eventually {
                fixture.state.values["$completed"] == .bool(false)
                    && status(in: host.view, label: label, value: incomplete) != nil
                    && status(in: host.view, label: otherLabel, value: completed) != nil
                    && button(in: host.view, label: "Complete") != nil
                    && button(in: host.view, label: "Reset") != nil
            }
            try requireReadOnlyStatus(in: host.view, label: label, value: incomplete)
            try requireReadOnlyStatus(in: host.view, label: otherLabel, value: completed)
            let complete = try #require(button(in: host.view, label: "Complete"))
            try #require(complete.accessibilityActivate(),
                         "The original Set button must activate through the public API.")
            try await eventually {
                fixture.state.values["$completed"] == .bool(true)
                    && status(in: host.view, label: label, value: completed) != nil
                    && status(in: host.view, label: otherLabel, value: completed) != nil
            }
            try requireReadOnlyStatus(in: host.view, label: label, value: completed)
            saved = fixture.state.values
            let reset = try #require(button(in: host.view, label: "Reset"))
            try #require(reset.accessibilityActivate(),
                         "The original Reset button must activate through the public API.")
            try await eventually {
                fixture.state.values["$completed"] == .bool(false)
                    && status(in: host.view, label: label, value: incomplete) != nil
                    && status(in: host.view, label: otherLabel, value: completed) != nil
            }
            try requireReadOnlyStatus(in: host.view, label: label, value: incomplete)
            try requireReadOnlyStatus(in: host.view, label: otherLabel, value: completed)
            #expect(recorder.production.isEmpty)
        }
        #expect(saved["$completed"] == .bool(true))
        let restored = try makeFixture(source: source, initial: saved)
        let restoredRecorder = Recorder()
        let restoredContent = block(restored, recorder: restoredRecorder)
            .environment(\.locale, Locale(identifier: locale))
            .environment(\.layoutDirection, locale == "he" ? .rightToLeft : .leftToRight)
        try await withHost(restoredContent) { host in
            try await eventually {
                restored.state.values["$completed"] == .bool(true)
                    && status(in: host.view, label: label, value: completed) != nil
                    && status(in: host.view, label: otherLabel, value: completed) != nil
            }
            try requireReadOnlyStatus(in: host.view, label: label, value: completed)
            try requireReadOnlyStatus(in: host.view, label: otherLabel, value: completed)
            #expect(restoredRecorder.production.isEmpty)
        }
    }

    @Test(arguments: ["en", "he"])
    func missingAndEmptyCaptionsUseLocalizedFallbackAndHostKeysStayVerbatim(_ locale: String) async throws {
        let fallback = locale == "he" ? "מצב" : "Status"
        let incomplete = locale == "he" ? "לא הושלם" : "Not completed"
        let completed = locale == "he" ? "הושלם" : "Completed"
        // "Completed" is deliberately also an SDK localization key. A supplied
        // host caption must stay verbatim even in the Hebrew environment.
        let source = """
        missing = MotionCheck(true)
        empty = MotionCheck(false,"")
        literal = MotionCheck(false,"Completed")
        root = Stack([missing,empty,literal])
        """
        let fixture = try makeFixture(source: source)
        let recorder = Recorder()
        let content = block(fixture, recorder: recorder)
            .environment(\.locale, Locale(identifier: locale))
            .environment(\.layoutDirection, locale == "he" ? .rightToLeft : .leftToRight)
        try await withHost(content) { host in
            try await eventually {
                statuses(in: host.view, label: fallback).count == 2
                    && status(in: host.view, label: fallback, value: completed) != nil
                    && status(in: host.view, label: fallback, value: incomplete) != nil
                    && status(in: host.view, label: "Completed", value: incomplete) != nil
            }
            try requireReadOnlyStatus(in: host.view, label: fallback, value: completed, expectedLabelCount: 2)
            try requireReadOnlyStatus(in: host.view, label: fallback, value: incomplete, expectedLabelCount: 2)
            try requireReadOnlyStatus(in: host.view, label: "Completed", value: incomplete)
            #expect(statuses(in: host.view, label: "Completed").count == 1)
            #expect(recorder.production.isEmpty)
        }
    }

    private func makeFixture(source: String, initial: [String: PresentationValue] = [:]) throws -> Fixture {
        let host = try OpenUICatalogs.host(appID: "openui-motion-check-accessibility-tests",
                                          capabilities: ["original-host-actions"], motion: true)
        let identity = PresentationMessageIdentity(appID: host.appID, conversationID: UUID(), messageID: UUID())
        let profile = try ProfileResolver.resolve(host: host, conversationID: identity.conversationID,
            assignment: .init(conversationID: identity.conversationID, profile: host.defaultProfile))
        let state = MessageOpenUIStateStore(snapshot: .init(identity: identity, profile: profile, values: initial))
        let part = MessageRichPart(id: "motion-check-accessibility-part", identity: identity, streamOrder: 0,
            catalogVersions: state.profile.catalogs.map(\.reference),
            payload: .openUI(program: source, target: .swiftui), isComplete: true)
        return Fixture(part: part, state: state)
    }

    private func block(_ fixture: Fixture, recorder: Recorder) -> OpenUIBlock {
        OpenUIBlock(part: fixture.part, state: fixture.state) {
            recorder.production.append($0)
            return .null
        }
    }

    // The same public UIKit container traversal and foreground hosting route
    // used by the original MotionToggle fixture. No private AX selectors,
    // synthetic elements, observer assignment, or fallback state writes.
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

    private func statuses(in view: UIView, label: String) -> [NSObject] {
        accessibilityObjects(in: view).filter {
            $0.isAccessibilityElement && $0.accessibilityLabel == label
        }
    }

    private func status(in view: UIView, label: String, value: String) -> NSObject? {
        let matches = statuses(in: view, label: label).filter { $0.accessibilityValue == value }
        return matches.count == 1 ? matches[0] : nil
    }

    private func requireReadOnlyStatus(in view: UIView, label: String, value: String,
                                       expectedLabelCount: Int = 1) throws {
        let element = try #require(status(in: view, label: label, value: value))
        #expect(statuses(in: view, label: label).count == expectedLabelCount)
        #expect(element.accessibilityLabel == label)
        #expect(element.accessibilityValue == value)
        #expect(!element.accessibilityTraits.contains(.button))
        #expect(!element.accessibilityTraits.contains(.adjustable))
        #expect(element.accessibilityFrame.width > 0 && element.accessibilityFrame.height > 0)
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
        try #require(condition(), "The original MotionCheck label, completion value, or state did not become observable.")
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
