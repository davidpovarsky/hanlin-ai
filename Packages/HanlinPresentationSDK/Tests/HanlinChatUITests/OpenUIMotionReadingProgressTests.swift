#if canImport(SwiftUI) && canImport(UIKit) && canImport(WebKit)
import Foundation
import SwiftUI
import Testing
import UIKit
import WebKit
import HanlinPresentationKit
@testable import HanlinRichUI

/// Uses the original OpenUIBlock, real UIWindow and the original reader's
/// public UIKit scroll action. No progress value or state-writer is injected.
/// Physical touch scrolling, rendered progress pixels, large text, spoken
/// VoiceOver and visual RTL/Reduce Motion acceptance remain separate.
@Suite(.serialized)
@MainActor
struct OpenUIMotionReadingProgressTests {
    @MainActor private final class Recorder {
        var production: [PresentationAction] = []
    }

    private struct Fixture {
        let part: MessageRichPart
        let state: MessageOpenUIStateStore
        let label: String
        let paragraphs: [String]
    }

    @Test(arguments: ["en", "he"])
    func originalPublicScrollPreservesLiteralContentAndTheSharedOwner(_ locale: String) async throws {
        let fixture = try makeFixture(locale: locale), recorder = Recorder()
        let content = block(fixture, recorder: recorder)
            .environment(\.locale, Locale(identifier: locale))
            .environment(\.layoutDirection, locale == "he" ? .rightToLeft : .leftToRight)
        try await withHost(content) { host in
            try await eventually {
                fixture.state.values["$note"] == .string("keep")
                    && reader(in: host.view) != nil
                    && accessibilityObjects(in: host.view).contains { $0.accessibilityLabel == fixture.label }
            }
            let original = try #require(reader(in: host.view),
                "Exactly one mounted original reader with its bounded viewport is required.")
            #expect(original.isScrollEnabled)
            #expect(abs(original.bounds.height - 240) < 1)
            let headers = accessibilityObjects(in: host.view).filter { $0.accessibilityLabel == fixture.label }
            #expect(headers.count == 1)
            #expect(headers.first?.accessibilityTraits.contains(.header) == true)
            #expect(accessibilityObjects(in: host.view).contains {
                $0.accessibilityLabel == fixture.paragraphs[0]
            }, "Markdown/HTML-looking input must remain the exact original plain text.")
            let before = fixture.state.values, offset = original.contentOffset.y
            try #require(original.accessibilityScroll(.down),
                "The actual original scroll view must expose its public scroll action.")
            try await eventually { original.contentOffset.y > offset + 1 }
            #expect(reader(in: host.view) === original)
            #expect(original.contentOffset.y <= original.contentSize.height - original.bounds.height
                + original.adjustedContentInset.bottom + 1)
            #expect(fixture.state.values == before)
            #expect(recorder.production.isEmpty)
        }
    }

    @Test func streamingReaderKeepsTextAndRefusesTheOriginalScrollAction() async throws {
        let fixture = try makeFixture(locale: "he", complete: false), recorder = Recorder()
        let content = block(fixture, recorder: recorder)
            .environment(\.locale, Locale(identifier: "he"))
            .environment(\.layoutDirection, .rightToLeft)
        try await withHost(content) { host in
            try await eventually {
                fixture.state.values["$note"] == .string("keep")
                    && reader(in: host.view)?.isScrollEnabled == false
                    && accessibilityObjects(in: host.view).contains { $0.accessibilityLabel == fixture.label }
            }
            let original = try #require(reader(in: host.view))
            let before = fixture.state.values, offset = original.contentOffset
            #expect(!original.accessibilityScroll(.down))
            try await Task.sleep(for: .milliseconds(100))
            #expect(!original.isScrollEnabled)
            #expect(original.contentOffset == offset)
            #expect(fixture.state.values == before)
            #expect(recorder.production.isEmpty)
        }
    }

    private func makeFixture(locale: String, complete: Bool = true) throws -> Fixture {
        let host = try OpenUICatalogs.host(appID: "openui-motion-reading-progress-tests",
                                           capabilities: ["original-host-actions"], motionV3: true)
        let identity = PresentationMessageIdentity(appID: host.appID, conversationID: UUID(), messageID: UUID())
        let profile = try ProfileResolver.resolve(host: host, conversationID: identity.conversationID,
            assignment: .init(conversationID: identity.conversationID, profile: host.defaultProfile))
        let state = MessageOpenUIStateStore(snapshot: .init(identity: identity, profile: profile, values: [:]))
        let label = locale == "he" ? "קטע קריאה" : "Reading excerpt"
        let literal = locale == "he"
            ? "**טקסט מילולי** <a>אינו קישור</a> — קריאה במקור."
            : "**Literal text** <a>is not a link</a> — original reading."
        let paragraph = Array(repeating: literal, count: 8).joined(separator: " ")
        let paragraphs = (1...8).map { "\($0). \(paragraph)" }
        try #require(paragraphs.allSatisfy { $0.utf16.count <= 800 })
        let wireLabel = String(decoding: try JSONEncoder().encode(label), as: UTF8.self)
        let wireParagraphs = String(decoding: try JSONEncoder().encode(paragraphs), as: UTF8.self)
        let source = """
        $note = "keep"
        $paragraphs = \(wireParagraphs)
        reader = MotionReadingProgress(\(wireLabel),$paragraphs,240)
        root = Stack([reader])
        """
        let part = MessageRichPart(id: "motion-reading-progress-part", identity: identity, streamOrder: 0,
            catalogVersions: state.profile.catalogs.map(\.reference),
            payload: .openUI(program: source, target: .swiftui), isComplete: complete)
        return Fixture(part: part, state: state, label: label, paragraphs: paragraphs)
    }

    private func block(_ fixture: Fixture, recorder: Recorder) -> OpenUIBlock {
        OpenUIBlock(part: fixture.part, state: fixture.state, configuration: .bundled) {
            recorder.production.append($0)
            return .null
        }
    }

    private func reader(in view: UIView) -> UIScrollView? {
        var matches: [UIScrollView] = []
        func visit(_ child: UIView) {
            if let scroll = child as? UIScrollView, scroll.window === view.window,
               !scroll.isHidden, scroll.alpha > 0, scroll.bounds.width > 100,
               abs(scroll.bounds.height - 240) < 1,
               scroll.contentSize.height > scroll.bounds.height + 1 {
                matches.append(scroll)
            }
            for descendant in child.subviews { visit(descendant) }
        }
        visit(view)
        return matches.count == 1 ? matches[0] : nil
    }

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


    private func eventually(_ condition: @MainActor () -> Bool) async throws {
        let clock = ContinuousClock(), deadline = ContinuousClock.now.advanced(by: .seconds(10))
        while !condition(), clock.now < deadline { try await Task.sleep(for: .milliseconds(20)) }
        try #require(condition(), "The original Motion reader did not reach the required mounted state.")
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
