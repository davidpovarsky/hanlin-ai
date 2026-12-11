#if canImport(SwiftUI) && canImport(UIKit) && canImport(WebKit)
import Foundation
import SwiftUI
import Testing
import UIKit
import WebKit
import HanlinPresentationKit
@testable import HanlinRichUI

/// Real cards rendered by the pinned original ReorderableHStack, public
/// accessibility actions and MessageOpenUIStateStore. There is no direct test
/// state setter or fabricated control. Missing public action handlers fail.
/// Pointer crossings, membership changes during a drag, clipping, VoiceOver
/// speech and Reduce Motion require separate actual physical observations.
@Suite(.serialized)
@MainActor
struct OpenUIMotionReorderTests {
    @MainActor private final class Recorder {
        var production: [PresentationAction] = []
    }

    private struct Words {
        let first: String
        let second: String
        let position: String
        let earlier: String
        let later: String
        let cards: [String]
        let renamed: [String]
        let reset: String
        let invalid: String
        let rename: String
        let replace: String
        let restoreItems: String
    }

    private struct Fixture {
        let part: MessageRichPart
        let state: MessageOpenUIStateStore
    }

    @Test(arguments: ["en", "he"])
    func originalCardsMoveResetHydrateAndKeepIndependentOrder(_ locale: String) async throws {
        #expect(!(try OpenUICatalogs.motion()).componentNames.contains("MotionReorder"))
        #expect(!(try OpenUICatalogs.motionV2()).componentNames.contains("MotionReorder"))
        #expect((try OpenUICatalogs.motionV3()).componentNames.contains("MotionReorder"))
        let words = words(locale), fixture = try makeFixture(locale: locale)
        let recorder = Recorder()
        var saved: [String: PresentationValue] = [:]
        let firstLabel = words.first + ", " + words.cards[0]
        let secondLabel = words.second + ", " + words.cards[0]
        let content = block(fixture, recorder: recorder)
            .environment(\.locale, Locale(identifier: locale))
            .environment(\.layoutDirection, locale == "he" ? .rightToLeft : .leftToRight)
        try await withHost(content) { host in
            try await eventually {
                fixture.state.values["$first"] == order(["0", "practice", "summary"])
                    && fixture.state.values["$second"] == order(["0", "practice", "summary"])
                    && card(in: host.view, label: firstLabel)?.accessibilityValue == position(1, locale)
                    && card(in: host.view, label: secondLabel)?.accessibilityValue == position(1, locale)
                    && button(in: host.view, label: words.reset) != nil
            }
            let first = try #require(card(in: host.view, label: firstLabel))
            #expect(!first.accessibilityTraits.contains(.notEnabled))
            #expect(first.accessibilityFrame.width > 0 && first.accessibilityFrame.height > 0)
            let practice = try #require(card(in: host.view, label: words.first + ", " + words.cards[1]))
            // The original component's physical LTR layout is explicit, even
            // on the Hebrew host. This does not claim mirrored RTL dragging.
            #expect(first.accessibilityFrame.midX < practice.accessibilityFrame.midX)
            let later = try customAction(on: first, named: words.later)
            // Reuse one genuine action before another rendered tree. Its two
            // edits must read the latest pending original array each time.
            try #require(later())
            try #require(later())
            try await eventually {
                fixture.state.values["$first"] == order(["practice", "summary", "0"])
                    && card(in: host.view, label: firstLabel)?.accessibilityValue == position(3, locale)
            }
            #expect(fixture.state.values["$second"] == order(["0", "practice", "summary"]))

            let second = try #require(card(in: host.view, label: secondLabel))
            try #require(try customAction(on: second, named: words.later)())
            try await eventually {
                fixture.state.values["$second"] == order(["practice", "0", "summary"])
                    && card(in: host.view, label: secondLabel)?.accessibilityValue == position(2, locale)
            }
            saved = fixture.state.values
            let reset = try #require(button(in: host.view, label: words.reset))
            try #require(reset.accessibilityActivate())
            try await eventually {
                fixture.state.values["$first"] == order(["0", "practice", "summary"])
                    && fixture.state.values["$second"] == order(["practice", "0", "summary"])
                    && card(in: host.view, label: firstLabel)?.accessibilityValue == position(1, locale)
                    && card(in: host.view, label: secondLabel)?.accessibilityValue == position(2, locale)
            }

            let atStart = try #require(card(in: host.view, label: firstLabel))
            try #require(try customAction(on: atStart, named: words.earlier)())
            try await Task.sleep(for: .milliseconds(100))
            #expect(fixture.state.values["$first"] == order(["0", "practice", "summary"]))
            let rename = try #require(button(in: host.view, label: words.rename))
            try #require(rename.accessibilityActivate())
            let renamedLabel = words.first + ", " + words.renamed[0]
            try await eventually {
                card(in: host.view, label: renamedLabel)?.accessibilityValue == position(1, locale)
                    && card(in: host.view, label: firstLabel) == nil
            }
            #expect(fixture.state.values["$first"] == order(["0", "practice", "summary"]))
            let renamed = try #require(card(in: host.view, label: renamedLabel))
            try #require(try customAction(on: renamed, named: words.later)())
            try await eventually {
                fixture.state.values["$first"] == order(["practice", "0", "summary"])
                    && card(in: host.view, label: renamedLabel)?.accessibilityValue == position(2, locale)
            }

            let invalid = try #require(button(in: host.view, label: words.invalid))
            try #require(invalid.accessibilityActivate())
            try await eventually {
                fixture.state.values["$first"] == order(["0", "0", "summary"])
                    && card(in: host.view, label: renamedLabel) == nil
            }
            #expect(fixture.state.values["$second"] == order(["practice", "0", "summary"]))
            let currentReset = try #require(button(in: host.view, label: words.reset))
            try #require(currentReset.accessibilityActivate())
            try await eventually {
                fixture.state.values["$first"] == order(["0", "practice", "summary"])
                    && card(in: host.view, label: renamedLabel) != nil
            }
            let replace = try #require(button(in: host.view, label: words.replace))
            try #require(replace.accessibilityActivate())
            try await eventually {
                fixture.state.values["$items"]?.array?.count == 1
                    && card(in: host.view, label: renamedLabel) == nil
            }
            // Removing IDs without supplying a matching complete order is
            // unavailable; the adapter must not silently discard owner entries.
            #expect(fixture.state.values["$first"] == order(["0", "practice", "summary"]))
            let restoreItems = try #require(button(in: host.view, label: words.restoreItems))
            try #require(restoreItems.accessibilityActivate())
            try await eventually {
                card(in: host.view, label: firstLabel)?.accessibilityValue == position(1, locale)
                    && fixture.state.values["$first"] == order(["0", "practice", "summary"])
            }
            #expect(fixture.state.values["$note"] == .string("keep"))
            #expect(recorder.production.isEmpty)
        }

        let restored = try makeFixture(locale: locale, initial: saved)
        let restoredContent = block(restored, recorder: recorder)
            .environment(\.locale, Locale(identifier: locale))
            .environment(\.layoutDirection, locale == "he" ? .rightToLeft : .leftToRight)
        try await withHost(restoredContent) { host in
            try await eventually {
                restored.state.values["$first"] == order(["practice", "summary", "0"])
                    && restored.state.values["$second"] == order(["practice", "0", "summary"])
                    && card(in: host.view, label: firstLabel)?.accessibilityValue == position(3, locale)
                    && card(in: host.view, label: secondLabel)?.accessibilityValue == position(2, locale)
            }
            #expect(restored.state.values["$note"] == .string("keep"))
            #expect(recorder.production.isEmpty)
        }
    }

    @Test
    func streamingCardsCannotMoveOrResetTheOriginalArray() async throws {
        let words = words("he")
        let firstValue = order(["practice", "summary", "0"])
        let fixture = try makeFixture(locale: "he", initial: ["$first": firstValue], complete: false)
        let firstLabel = words.first + ", " + words.cards[0]
        let secondLabel = words.second + ", " + words.cards[0]
        let recorder = Recorder()
        let content = block(fixture, recorder: recorder)
            .environment(\.locale, Locale(identifier: "he"))
            .environment(\.layoutDirection, .rightToLeft)
        try await withHost(content) { host in
            try await eventually {
                card(in: host.view, label: firstLabel)?.accessibilityTraits.contains(.notEnabled) == true
                    && card(in: host.view, label: secondLabel)?.accessibilityTraits.contains(.notEnabled) == true
                    && card(in: host.view, label: firstLabel)?.accessibilityValue == position(3, "he")
                    && fixture.state.values["$first"] == firstValue
            }
            let first = try #require(card(in: host.view, label: firstLabel))
            let second = try #require(card(in: host.view, label: secondLabel))
            _ = try customAction(on: first, named: words.earlier)()
            _ = try customAction(on: second, named: words.later)()
            let reset = try #require(button(in: host.view, label: words.reset))
            #expect(reset.accessibilityTraits.contains(.notEnabled))
            _ = reset.accessibilityActivate()
            try await Task.sleep(for: .milliseconds(100))
            #expect(fixture.state.values["$first"] == firstValue)
            #expect(fixture.state.values["$second"] == order(["0", "practice", "summary"]))
            #expect(card(in: host.view, label: firstLabel)?.accessibilityValue == position(3, "he"))
            #expect(card(in: host.view, label: secondLabel)?.accessibilityValue == position(1, "he"))
            #expect(card(in: host.view, label: firstLabel)?.accessibilityTraits.contains(.notEnabled) == true)
            #expect(fixture.state.values["$note"] == .string("keep"))
            #expect(recorder.production.isEmpty)
        }
    }

    private func customAction(on element: NSObject, named name: String) throws -> @MainActor () -> Bool {
        let matches = (element.accessibilityCustomActions ?? []).filter { $0.name == name }
        let action = try #require(matches.count == 1 ? matches[0] : nil,
            "The genuine original card must expose exactly one localized move action.")
        let handler = try #require(action.actionHandler,
            "The public UIKit custom-action handler is unavailable; retain native failure without another writer.")
        return { handler(action) }
    }

    private func order(_ values: [String]) -> PresentationValue { .array(values.map { .string($0) }) }

    private func position(_ index: Int, _ locale: String) -> String {
        words(locale).position + " " + index.formatted(.number.locale(Locale(identifier: locale)))
            + " / " + 3.formatted(.number.locale(Locale(identifier: locale)))
    }

    private func words(_ locale: String) -> Words {
        locale == "he"
            ? Words(first: "סדר הלימוד", second: "סדר נפרד", position: "מיקום",
                    earlier: "הזזה מוקדם יותר", later: "הזזה מאוחר יותר", cards: ["פתיחה", "תרגול", "סיכום"],
                    renamed: ["פתיחה חדשה", "תרגול חדש", "סיכום חדש"], reset: "איפוס הסדר",
                    invalid: "סדר לא תקין", rename: "שינוי תוויות", replace: "החלפת הכרטיסים", restoreItems: "שחזור הכרטיסים")
            : Words(first: "Study order", second: "Separate order", position: "Position",
                    earlier: "Move earlier", later: "Move later", cards: ["Introduction", "Practice", "Summary"],
                    renamed: ["New introduction", "New practice", "New summary"], reset: "Reset order",
                    invalid: "Invalid order", rename: "Rename cards", replace: "Replace cards", restoreItems: "Restore cards")
    }

    private func makeFixture(locale: String, initial: [String: PresentationValue] = [:],
                             complete: Bool = true) throws -> Fixture {
        let host = try OpenUICatalogs.host(appID: "openui-motion-reorder-tests",
                                          capabilities: ["original-host-actions"], motionV3: true)
        let identity = PresentationMessageIdentity(appID: host.appID, conversationID: UUID(), messageID: UUID())
        let profile = try ProfileResolver.resolve(host: host, conversationID: identity.conversationID,
            assignment: .init(conversationID: identity.conversationID, profile: host.defaultProfile))
        let state = MessageOpenUIStateStore(snapshot: .init(identity: identity, profile: profile, values: initial))
        let words = words(locale)
        func wire<T: Encodable>(_ value: T) throws -> String {
            String(decoding: try JSONEncoder().encode(value), as: UTF8.self)
        }
        let keys = ["0", "practice", "summary"]
        let items = zip(keys, words.cards).map { ["id": $0, "label": $1] }
        let renamed = zip(keys, words.renamed).map { ["id": $0, "label": $1] }
        func control(_ name: String, _ label: String, _ items: String, _ binding: String) throws -> String {
            let strings = try [name, label, words.position, words.earlier, words.later].map(wire).joined(separator: ",")
            return "MotionReorder(" + strings + "," + items + ",[\"summary\",\"practice\",\"0\"]," + binding + ")"
        }
        let source = """
        $first = ["0","practice","summary"]
        $second = ["0","practice","summary"]
        $items = \(try wire(items))
        $note = "keep"
        one = \(try control("first", words.first, "$items", "$first"))
        two = \(try control("second", words.second, try wire(items), "$second"))
        reset = Button(\(try wire(words.reset)),@Reset($first))
        invalid = Button(\(try wire(words.invalid)),@Set($first,["0","0","summary"]))
        rename = Button(\(try wire(words.rename)),@Set($items,\(try wire(renamed))))
        replace = Button(\(try wire(words.replace)),@Set($items,\(try wire([items[0]]))))
        restore = Button(\(try wire(words.restoreItems)),@Reset($items))
        root = Stack([one,two,reset,invalid,rename,replace,restore])
        """
        let part = MessageRichPart(id: "motion-reorder-part", identity: identity, streamOrder: 0,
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

    // Same public UIKit container traversal as the existing original hosted
    // Motion/Thinking cases. Missing or ambiguous real controls fail honestly.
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

    private func card(in view: UIView, label: String) -> NSObject? {
        let matches = accessibilityObjects(in: view).filter {
            $0.accessibilityLabel == label && ($0.accessibilityCustomActions?.count ?? 0) >= 2
        }
        return matches.count == 1 ? matches[0] : nil
    }

    private func button(in view: UIView, label: String) -> NSObject? {
        let matches = accessibilityObjects(in: view).filter {
            $0.accessibilityLabel == label && $0.accessibilityTraits.contains(.button)
        }
        return matches.count == 1 ? matches[0] : nil
    }

    private func eventually(_ condition: @MainActor () -> Bool) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(10))
        while !condition(), ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(20)) }
        try #require(condition(), "The original reorder cards did not expose the required native state.")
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
