#if canImport(SwiftUI) && canImport(UIKit) && canImport(WebKit)
import Foundation
import SwiftUI
import Testing
import UIKit
import WebKit
import HanlinPresentationKit
@testable import HanlinRichUI

/// Uses the original OpenUIBlock, real UIWindow, public UIKit scrolling and
/// the original Button actions. No card-state writer or geometry seam is
/// injected. Rendered overlap, touch physics and spoken accessibility still
/// require the separate native/visual acceptance run.
@Suite(.serialized)
@MainActor
struct OpenUIMotionStackingCardsTests {
    @MainActor private final class Recorder {
        var production: [PresentationAction] = []
    }

    private struct Card: Codable {
        let id: String
        let title: String
        let body: String
        var value: PresentationValue {
            .object(["id": .string(id), "title": .string(title), "body": .string(body)])
        }
    }

    private struct Buttons {
        let setCards: String
        let resetCards: String
        let setHeight: String
        let resetHeight: String
    }

    private struct Fixture {
        let part: MessageRichPart
        let state: MessageOpenUIStateStore
        let label: String
        let cards: [Card]
        let updated: [Card]
        let buttons: Buttons
        var cardsValue: PresentationValue { .array(cards.map(\.value)) }
        var updatedValue: PresentationValue { .array(updated.map(\.value)) }
    }

    @Test(arguments: ["en", "he"])
    func originalPublicScrollPreservesLiteralCardsAndExactIDs(_ locale: String) async throws {
        let fixture = try makeFixture(locale: locale), recorder = Recorder()
        let content = block(fixture, recorder: recorder)
            .environment(\.locale, Locale(identifier: locale))
            .environment(\.layoutDirection, locale == "he" ? .rightToLeft : .leftToRight)
        try await withHost(content) { host in
            try await eventually {
                fixture.state.values["$cards"] == fixture.cardsValue
                    && deck(in: host.view, height: 240) != nil
                    && text(in: host.view, label: fixture.cards[0].title) != nil
            }
            let original = try #require(deck(in: host.view, height: 240))
            #expect(original.isScrollEnabled)
            let heading = try #require(text(in: host.view, label: fixture.label))
            #expect(heading.accessibilityTraits.contains(.header))
            #expect(text(in: host.view, label: fixture.cards[0].body) != nil,
                "Markdown/HTML-looking data remains literal native Text.")
            #expect(Data(fixture.cards[0].id.utf8) != Data(fixture.cards[1].id.utf8))
            let before = fixture.state.values, offset = original.contentOffset.y
            try #require(original.accessibilityScroll(.down))
            try await eventually { original.contentOffset.y > offset + 1 }
            #expect(deck(in: host.view, height: 240) === original)
            #expect(text(in: host.view, label: fixture.cards[1].title) != nil,
                "The distinct decomposed ID must retain its own native card.")
            #expect(original.contentOffset.y <= original.contentSize.height - original.bounds.height
                + original.adjustedContentInset.bottom + 1)
            #expect(fixture.state.values == before)
            #expect(recorder.production.isEmpty)
        }
    }

    @Test(arguments: ["en", "he"])
    func originalButtonsUpdateAndResetTheMountedDeck(_ locale: String) async throws {
        let fixture = try makeFixture(locale: locale), recorder = Recorder()
        let content = block(fixture, recorder: recorder)
            .environment(\.locale, Locale(identifier: locale))
            .environment(\.layoutDirection, locale == "he" ? .rightToLeft : .leftToRight)
        try await withHost(content) { host in
            try await eventually {
                fixture.state.values["$cards"] == fixture.cardsValue
                    && deck(in: host.view, height: 240) != nil
                    && button(in: host.view, label: fixture.buttons.setCards) != nil
            }
            let original = try #require(deck(in: host.view, height: 240))
            let contentHeight = original.contentSize.height
            try activate(fixture.buttons.setCards, in: host.view)
            try await eventually {
                fixture.state.values["$cards"] == fixture.updatedValue
                    && text(in: host.view, label: fixture.updated[0].title) != nil
                    && text(in: host.view, label: fixture.updated[0].body) != nil
                    && abs(original.contentSize.height - contentHeight) > 1
            }
            #expect(deck(in: host.view, height: 240) === original)
            #expect(text(in: host.view, label: fixture.cards[2].title) == nil)
            try activate(fixture.buttons.setHeight, in: host.view)
            try await eventually {
                fixture.state.values["$height"] == .number(320.5)
                    && deck(in: host.view, height: 320.5) === original
            }
            try activate(fixture.buttons.resetCards, in: host.view)
            try await eventually {
                fixture.state.values["$cards"] == fixture.cardsValue
                    && text(in: host.view, label: fixture.cards[0].title) != nil
                    && text(in: host.view, label: fixture.updated[0].title) == nil
            }
            try activate(fixture.buttons.resetHeight, in: host.view)
            try await eventually {
                fixture.state.values["$height"] == .number(240)
                    && deck(in: host.view, height: 240) === original
                    && abs(original.contentSize.height - contentHeight) < 1
            }
            #expect(fixture.state.values["$note"] == .string("keep"))
            #expect(recorder.production.isEmpty)
        }
    }

    @Test func largeTextRemainsScrollableAfterNativeContentUpdates() async throws {
        let fixture = try makeFixture(locale: "en", tall: true), recorder = Recorder()
        let content = block(fixture, recorder: recorder)
            .environment(\.dynamicTypeSize, .accessibility5)
        try await withHost(content) { host in
            try await eventually {
                fixture.state.values["$cards"] == fixture.cardsValue
                    && deck(in: host.view, height: 240) != nil
                    && text(in: host.view, label: fixture.cards[0].title) != nil
            }
            let original = try #require(deck(in: host.view, height: 240))
            let before = try titleFrame(fixture.cards[0].title, in: host.view)
            let tallHeight = original.contentSize.height, offset = original.contentOffset.y
            try #require(original.accessibilityScroll(.down))
            try await eventually { original.contentOffset.y > offset + 1 }
            let moved = try titleFrame(fixture.cards[0].title, in: host.view)
            #expect(moved.minY < before.minY - 1,
                "An oversized card must scroll normally rather than pin unreadable lower text.")
            #expect(text(in: host.view, label: fixture.cards[0].body) != nil)
            try activate(fixture.buttons.setCards, in: host.view)
            try await eventually {
                fixture.state.values["$cards"] == fixture.updatedValue
                    && original.contentSize.height < tallHeight
                    && text(in: host.view, label: fixture.updated[0].title) != nil
            }
            #expect(deck(in: host.view, height: 240) === original)
            try activate(fixture.buttons.resetCards, in: host.view)
            try await eventually {
                fixture.state.values["$cards"] == fixture.cardsValue
                    && abs(original.contentSize.height - tallHeight) < 1
                    && text(in: host.view, label: fixture.cards[0].body) != nil
            }
            #expect(fixture.state.values["$note"] == .string("keep"))
            #expect(recorder.production.isEmpty)
            // This checks actual content geometry and the oversized fallback.
            // Short-card pin/scale pixels and spoken overlap are not inferred.
        }
    }

    @Test func streamingCardsKeepTextAndRefuseNativeScrollAndButtonChanges() async throws {
        let fixture = try makeFixture(locale: "he", complete: false), recorder = Recorder()
        let content = block(fixture, recorder: recorder)
            .environment(\.locale, Locale(identifier: "he"))
            .environment(\.layoutDirection, .rightToLeft)
        try await withHost(content) { host in
            try await eventually {
                fixture.state.values["$cards"] == fixture.cardsValue
                    && deck(in: host.view, height: 240)?.isScrollEnabled == false
                    && button(in: host.view, label: fixture.buttons.setCards)?.accessibilityTraits.contains(.notEnabled) == true
            }
            let original = try #require(deck(in: host.view, height: 240))
            let before = fixture.state.values, offset = original.contentOffset
            #expect(!original.accessibilityScroll(.down))
            let change = try #require(button(in: host.view, label: fixture.buttons.setCards))
            _ = change.accessibilityActivate()
            try await Task.sleep(for: .milliseconds(100))
            #expect(!original.isScrollEnabled)
            #expect(original.contentOffset == offset)
            #expect(fixture.state.values == before)
            #expect(text(in: host.view, label: fixture.cards[0].body) != nil)
            #expect(recorder.production.isEmpty)
        }
    }

    private func makeFixture(locale: String, complete: Bool = true, tall: Bool = false) throws -> Fixture {
        let host = try OpenUICatalogs.host(appID: "openui-motion-stacking-cards-tests",
                                           capabilities: ["original-host-actions"], motionV3: true)
        let identity = PresentationMessageIdentity(appID: host.appID, conversationID: UUID(), messageID: UUID())
        let profile = try ProfileResolver.resolve(host: host, conversationID: identity.conversationID,
            assignment: .init(conversationID: identity.conversationID, profile: host.defaultProfile))
        let state = MessageOpenUIStateStore(snapshot: .init(identity: identity, profile: profile, values: [:]))
        let he = locale == "he", label = he ? "כרטיסי מקורות" : "Source cards"
        let literal = he ? "**טקסט מילולי** <a>אינו קישור</a>." : "**Literal text** <a>is not a link</a>."
        let longBody = Array(repeating: literal, count: 20).joined(separator: " ")
        try #require(longBody.utf16.count <= 1000)
        let cards = [
            Card(id: "\u{00E9}", title: he ? "מקור ראשון" : "First source",
                 body: tall ? longBody : literal),
            Card(id: "e\u{0301}", title: he ? "מקור שני" : "Second source",
                 body: he ? "תוכן שני לקריאה." : "Second body to read."),
            Card(id: "third", title: he ? "מקור שלישי" : "Third source",
                 body: he ? "תוכן שלישי לקריאה." : "Third body to read."),
            Card(id: "fourth", title: he ? "מקור רביעי" : "Fourth source",
                 body: he ? "תוכן רביעי לקריאה." : "Fourth body to read."),
        ]
        let updated = tall ? [
            Card(id: "e\u{0301}", title: "A", body: "1"),
            Card(id: "\u{00E9}", title: "B", body: "2"),
            Card(id: "new-card", title: "C", body: "3"),
        ] : [
            Card(id: "e\u{0301}", title: he ? "מקור מעודכן" : "Updated source", body: longBody),
            cards[0],
            Card(id: "new-card", title: he ? "מקור חדש" : "New source",
                 body: he ? "תוכן חדש." : "New body."),
        ]
        let buttons = Buttons(setCards: he ? "עדכון כרטיסים" : "Set cards",
            resetCards: he ? "איפוס כרטיסים" : "Reset cards",
            setHeight: he ? "עדכון גובה" : "Set viewport",
            resetHeight: he ? "איפוס גובה" : "Reset viewport")
        func wire<T: Encodable>(_ value: T) throws -> String {
            String(decoding: try JSONEncoder().encode(value), as: UTF8.self)
        }
        let source = """
        $note = "keep"
        $cards = \(try wire(cards))
        $height = 240
        deck = MotionStackingCards(\(try wire(label)),$cards,$height)
        change = Button(\(try wire(buttons.setCards)),@Set($cards,\(try wire(updated))))
        reset = Button(\(try wire(buttons.resetCards)),@Reset($cards))
        changeHeight = Button(\(try wire(buttons.setHeight)),@Set($height,320.5))
        resetHeight = Button(\(try wire(buttons.resetHeight)),@Reset($height))
        root = Stack([deck,change,reset,changeHeight,resetHeight])
        """
        let part = MessageRichPart(id: "motion-stacking-cards-part", identity: identity, streamOrder: 0,
            catalogVersions: state.profile.catalogs.map(\.reference),
            payload: .openUI(program: source, target: .swiftui), isComplete: complete)
        return Fixture(part: part, state: state, label: label, cards: cards, updated: updated, buttons: buttons)
    }

    private func block(_ fixture: Fixture, recorder: Recorder) -> OpenUIBlock {
        OpenUIBlock(part: fixture.part, state: fixture.state, configuration: .bundled) {
            recorder.production.append($0)
            return .null
        }
    }

    private func deck(in view: UIView, height: CGFloat) -> UIScrollView? {
        var matches: [UIScrollView] = []
        func visit(_ child: UIView) {
            if let scroll = child as? UIScrollView, scroll.window === view.window,
               !scroll.isHidden, scroll.alpha > 0, scroll.bounds.width > 100,
               abs(scroll.bounds.height - height) < 1,
               scroll.contentSize.height > scroll.bounds.height + 1 {
                matches.append(scroll)
            }
            for descendant in child.subviews { visit(descendant) }
        }
        visit(view)
        return matches.count == 1 ? matches[0] : nil
    }

    private func text(in view: UIView, label: String) -> NSObject? {
        let matches = accessibilityObjects(in: view).filter {
            $0.accessibilityLabel == label && !$0.accessibilityTraits.contains(.button)
        }
        return matches.count == 1 ? matches[0] : nil
    }

    private func button(in view: UIView, label: String) -> NSObject? {
        let matches = accessibilityObjects(in: view).filter {
            $0.accessibilityLabel == label && $0.accessibilityTraits.contains(.button)
        }
        return matches.count == 1 ? matches[0] : nil
    }

    private func activate(_ label: String, in view: UIView) throws {
        let control = try #require(button(in: view, label: label))
        try #require(!control.accessibilityTraits.contains(.notEnabled))
        try #require(control.accessibilityActivate(), "An actual original Button must handle the action.")
    }

    private func titleFrame(_ label: String, in view: UIView) throws -> CGRect {
        let object = try #require(text(in: view, label: label))
        let frame = object.accessibilityFrame
        try #require(frame.width > 0 && frame.height > 0 && frame.minY.isFinite)
        return frame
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
        try #require(condition(), "The original Motion deck did not reach the required mounted state.")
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
