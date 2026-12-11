#if canImport(SwiftUI) && canImport(UIKit) && canImport(WebKit)
import Foundation
import SwiftUI
import Testing
import UIKit
import WebKit
import HanlinPresentationKit
@testable import HanlinRichUI

/// Uses the original bundled evaluator and the genuine rendered accessibility
/// action. Motion nodes bypass the optional custom-component observer, so these
/// tests read the public accessibility tree and actual shared message state.
/// Physical partial strokes and their Reset still require recorded native UI
/// interaction; no gesture is fabricated by these hosted tests.
@Suite(.serialized)
@MainActor
struct OpenUIMotionScratchTests {
    @MainActor private final class Recorder {
        var reset: OpenUINativeActions?
        var production: [PresentationAction] = []
    }

    private struct Words {
        let first: String
        let second: String
        let firstAnswer: String
        let secondAnswer: String
        let reset: String
    }

    private struct Fixture {
        let part: MessageRichPart
        let state: MessageOpenUIStateStore
    }

    @Test(arguments: ["en", "he"])
    func localizedAccessibleRevealResetAndIndependentCardsUseOriginalOwner(_ locale: String) async throws {
        #expect(!(try OpenUICatalogs.motion()).componentNames.contains("MotionScratch"))
        #expect(!(try OpenUICatalogs.motionV2()).componentNames.contains("MotionScratch"))
        #expect((try OpenUICatalogs.motionV3()).componentNames.contains("MotionScratch"))
        let words = words(locale), fixture = try makeFixture(locale: locale)
        let recorder = Recorder()
        let content = block(fixture, words: words, recorder: recorder)
            .environment(\.locale, Locale(identifier: locale))
            .environment(\.layoutDirection, locale == "he" ? .rightToLeft : .leftToRight)
        try await withHost(content) { host, _ in
            try await eventually {
                fixture.state.values["$first"] == .bool(false)
                    && fixture.state.values["$second"] == .bool(false)
                    && element(in: host.view, label: words.first) != nil
                    && element(in: host.view, label: words.second) != nil
                    && recorder.reset != nil
            }
            let first = try #require(element(in: host.view, label: words.first))
            let second = try #require(element(in: host.view, label: words.second))
            #expect(first.accessibilityTraits.contains(.button))
            #expect(second.accessibilityTraits.contains(.button))
            #expect(first.accessibilityValue != words.firstAnswer)
            #expect(second.accessibilityValue != words.secondAnswer)
            // This invokes the same real production callback supplied to
            // original ScratchModifier.onReveal, without a replacement writer.
            try #require(first.accessibilityActivate(), "The rendered original reveal action must activate.")
            try await eventually {
                fixture.state.values["$first"] == .bool(true)
                    && element(in: host.view, label: words.first)?.accessibilityValue == words.firstAnswer
            }
            #expect(fixture.state.values["$second"] == .bool(false))
            #expect(fixture.state.values["$note"] == .string("keep"))
            #expect(element(in: host.view, label: words.second)?.accessibilityValue != words.secondAnswer)
            let reset = try #require(recorder.reset)
            reset.performAction()
            try await eventually {
                fixture.state.values["$first"] == .bool(false)
                    && element(in: host.view, label: words.first)?.accessibilityTraits.contains(.button) == true
                    && element(in: host.view, label: words.first)?.accessibilityValue != words.firstAnswer
            }
            let resetFirst = try #require(element(in: host.view, label: words.first))
            try #require(resetFirst.accessibilityActivate())
            try await eventually { fixture.state.values["$first"] == .bool(true) }
            let other = try #require(element(in: host.view, label: words.second))
            try #require(other.accessibilityActivate())
            try await eventually { fixture.state.values["$second"] == .bool(true) }
            reset.performAction()
            try await eventually { fixture.state.values["$first"] == .bool(false) }
            #expect(fixture.state.values["$second"] == .bool(true))
            #expect(fixture.state.values["$note"] == .string("keep"))
            #expect(recorder.production.isEmpty)
        }
    }

    @Test func streamingScratchExposesLocalizedDisabledActionWithoutRevealing() async throws {
        let words = words("he"), fixture = try makeFixture(locale: "he", complete: false)
        let recorder = Recorder()
        try await withHost(block(fixture, words: words, recorder: recorder)) { host, _ in
            try await eventually {
                element(in: host.view, label: words.first) != nil
                    && fixture.state.values["$first"] == .bool(false)
            }
            let first = try #require(element(in: host.view, label: words.first))
            #expect(first.accessibilityTraits.contains(.notEnabled))
            #expect(first.accessibilityValue != words.firstAnswer)
            _ = first.accessibilityActivate()
            try await Task.sleep(for: .milliseconds(100))
            #expect(fixture.state.values["$first"] == .bool(false))
            #expect(fixture.state.values["$second"] == .bool(false))
            #expect(first.accessibilityValue != words.firstAnswer)
            #expect(recorder.production.isEmpty)
        }
    }

    private func words(_ locale: String) -> Words {
        locale == "he"
            ? Words(first: "חשיפת התשובה הראשונה", second: "חשיפת התשובה השנייה",
                    firstAnswer: "ארבע", secondAnswer: "שבע", reset: "איפוס התשובה הראשונה")
            : Words(first: "Reveal the first answer", second: "Reveal the second answer",
                    firstAnswer: "Four", secondAnswer: "Seven", reset: "Reset first answer")
    }

    private func makeFixture(locale: String, complete: Bool = true) throws -> Fixture {
        let host = try OpenUICatalogs.host(appID: "openui-motion-scratch-tests",
                                          capabilities: ["original-host-actions"], motionV3: true)
        let identity = PresentationMessageIdentity(appID: host.appID, conversationID: UUID(), messageID: UUID())
        let profile = try ProfileResolver.resolve(host: host, conversationID: identity.conversationID,
            assignment: .init(conversationID: identity.conversationID, profile: host.defaultProfile))
        let state = MessageOpenUIStateStore(snapshot: .init(identity: identity, profile: profile, values: [:]))
        let words = words(locale)
        func wire(_ value: String) throws -> String {
            String(decoding: try JSONEncoder().encode(value), as: UTF8.self)
        }
        let source = """
        $first = false
        $second = false
        $note = "keep"
        one = MotionScratch("first",\(try wire(words.first)),\(try wire(words.firstAnswer)),true,$first)
        two = MotionScratch("second",\(try wire(words.second)),\(try wire(words.secondAnswer)),true,$second)
        reset = Button(\(try wire(words.reset)),@Reset($first))
        root = Stack([one,two,reset])
        """
        let part = MessageRichPart(id: "motion-scratch-part", identity: identity, streamOrder: 0,
            catalogVersions: state.profile.catalogs.map(\.reference),
            payload: .openUI(program: source, target: .swiftui), isComplete: complete)
        return Fixture(part: part, state: state)
    }

    private func block(_ fixture: Fixture, words: Words, recorder: Recorder) -> OpenUIBlock {
        let observing = OpenUIRendererConfiguration(nativeComponent: { element, actions in
            if element.typeName == "Button", element.properties["label"] == .string(words.reset) {
                recorder.reset = actions
            }
            return nil
        })
        return OpenUIBlock(part: fixture.part, state: fixture.state, configuration: observing) {
            recorder.production.append($0)
            return .null
        }
    }

    // The existing app-hosted Thinking control uses these same public UIKit
    // container APIs; there are no private accessibility selectors or test hooks.
    private func element(in view: UIView, label: String) -> NSObject? {
        var visited: Set<ObjectIdentifier> = []
        func find(_ object: NSObject) -> NSObject? {
            guard visited.insert(ObjectIdentifier(object)).inserted else { return nil }
            if let identifier = (object as? any UIAccessibilityIdentification)?.accessibilityIdentifier,
               identifier.hasPrefix("hanlin-motion-scratch-"),
               object.accessibilityLabel == label { return object }
            if let view = object as? UIView {
                for child in view.subviews { if let found = find(child) { return found } }
            }
            for child in (object.accessibilityElements ?? []) + (object.automationElements ?? []) {
                if let child = child as? NSObject, let found = find(child) { return found }
            }
            let count = object.accessibilityElementCount()
            if count != NSNotFound, count > 0 {
                for index in 0..<count {
                    if let child = object.accessibilityElement(at: index) as? NSObject,
                       let found = find(child) { return found }
                }
            }
            return nil
        }
        return find(view)
    }

    private func eventually(_ condition: @MainActor () -> Bool) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(10))
        while !condition(), ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(20)) }
        try #require(condition(), "The original scratch control did not expose the required native state.")
    }

    private func withHost<Content: View>(_ content: Content,
        operation: @MainActor (UIHostingController<Content>, UIWindow) async throws -> Void) async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive })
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
        try await operation(host, window)
    }
}
#endif
