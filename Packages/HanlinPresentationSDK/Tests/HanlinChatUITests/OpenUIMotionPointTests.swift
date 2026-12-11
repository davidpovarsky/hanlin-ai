#if canImport(SwiftUI) && canImport(UIKit) && canImport(WebKit)
import Foundation
import SwiftUI
import Testing
import UIKit
import WebKit
import HanlinPresentationKit
@testable import HanlinRichUI

/// Actual upstream thumb, public adjustable/custom actions and original
/// MessageOpenUIStateStore. No direct test setter or fabricated AX observer.
/// Physical two-axis drag/snapping, disabled drag and spoken VoiceOver remain
/// separate native evidence. A missing public custom-action handler fails;
/// these tests never fall back to a hidden selector or a direct state write.
@Suite(.serialized)
@MainActor
struct OpenUIMotionPointTests {
    @MainActor private final class Recorder {
        var production: [PresentationAction] = []
    }

    private struct Words {
        let first: String
        let second: String
        let x: String
        let y: String
        let increaseY: String
        let decreaseY: String
        let reset: String
        let nearEnd: String
        let invalid: String
    }

    private struct Fixture {
        let part: MessageRichPart
        let state: MessageOpenUIStateStore
    }

    @Test(arguments: ["en", "he"])
    func originalPointAxesResetBoundsHydrationAndIndependentPair(_ locale: String) async throws {
        #expect(!(try OpenUICatalogs.motion()).componentNames.contains("MotionPoint"))
        #expect(!(try OpenUICatalogs.motionV2()).componentNames.contains("MotionPoint"))
        #expect((try OpenUICatalogs.motionV3()).componentNames.contains("MotionPoint"))
        let words = words(locale), fixture = try makeFixture(locale: locale)
        let recorder = Recorder()
        var saved: [String: PresentationValue] = [:]
        let firstLabel = words.first + ", " + words.x, secondLabel = words.second + ", " + words.x
        let content = block(fixture, recorder: recorder)
            .environment(\.locale, Locale(identifier: locale))
            .environment(\.layoutDirection, locale == "he" ? .rightToLeft : .leftToRight)
        try await withHost(content) { host in
            try await eventually {
                fixture.state.values["$first"] == point(0, 0)
                    && fixture.state.values["$second"] == point(8, -5)
                    && adjustable(in: host.view, label: firstLabel)?.accessibilityValue == valueLabel(0, 0, locale)
                    && adjustable(in: host.view, label: secondLabel)?.accessibilityValue == valueLabel(8, -5, locale)
                    && button(in: host.view, label: words.reset) != nil
            }
            let first = try #require(adjustable(in: host.view, label: firstLabel))
            #expect(!first.accessibilityTraits.contains(.notEnabled))
            #expect(first.accessibilityFrame.width > 0 && first.accessibilityFrame.height > 0)
            let initialX = first.accessibilityFrame.midX, initialY = first.accessibilityFrame.midY
            let up = try customAction(on: first, named: words.increaseY)
            // Both writes occur before a new rendered tree. The actual x and y
            // bindings must merge into the latest pending original pair.
            first.accessibilityIncrement()
            try #require(up())
            try await eventually {
                fixture.state.values["$first"] == point(2, 5)
                    && adjustable(in: host.view, label: firstLabel)?.accessibilityValue == valueLabel(2, 5, locale)
                    && (adjustable(in: host.view, label: firstLabel)?.accessibilityFrame.midY ?? .infinity) < initialY
            }
            let moved = try #require(adjustable(in: host.view, label: firstLabel))
            #expect(locale == "he" ? moved.accessibilityFrame.midX < initialX : moved.accessibilityFrame.midX > initialX)
            #expect(fixture.state.values["$second"] == point(8, -5))
            saved = fixture.state.values

            let second = try #require(adjustable(in: host.view, label: secondLabel))
            let down = try customAction(on: second, named: words.decreaseY)
            try #require(down())
            try await eventually {
                fixture.state.values["$second"] == point(8, -10)
                    && adjustable(in: host.view, label: secondLabel)?.accessibilityValue == valueLabel(8, -10, locale)
            }
            let reset = try #require(button(in: host.view, label: words.reset))
            try #require(reset.accessibilityActivate())
            try await eventually {
                fixture.state.values["$first"] == point(0, 0)
                    && fixture.state.values["$second"] == point(8, -10)
                    && adjustable(in: host.view, label: firstLabel)?.accessibilityValue == valueLabel(0, 0, locale)
                    && adjustable(in: host.view, label: secondLabel)?.accessibilityValue == valueLabel(8, -10, locale)
            }

            let rapid = try #require(adjustable(in: host.view, label: firstLabel))
            let rapidUp = try customAction(on: rapid, named: words.increaseY)
            rapid.accessibilityIncrement()
            try #require(rapidUp())
            rapid.accessibilityIncrement()
            try await eventually {
                fixture.state.values["$first"] == point(4, 5)
                    && adjustable(in: host.view, label: firstLabel)?.accessibilityValue == valueLabel(4, 5, locale)
            }
            let nearEnd = try #require(button(in: host.view, label: words.nearEnd))
            try #require(nearEnd.accessibilityActivate())
            try await eventually {
                fixture.state.values["$first"] == point(9, 19)
                    && adjustable(in: host.view, label: firstLabel)?.accessibilityValue == valueLabel(9, 19, locale)
            }
            let upper = try #require(adjustable(in: host.view, label: firstLabel))
            let upperUp = try customAction(on: upper, named: words.increaseY)
            upper.accessibilityIncrement()
            try #require(upperUp())
            try await eventually {
                fixture.state.values["$first"] == point(10, 20)
                    && adjustable(in: host.view, label: firstLabel)?.accessibilityValue == valueLabel(10, 20, locale)
            }
            let lower = try #require(adjustable(in: host.view, label: firstLabel))
            let lowerDown = try customAction(on: lower, named: words.decreaseY)
            for _ in 0..<12 {
                lower.accessibilityDecrement()
                try #require(lowerDown())
            }
            try await eventually {
                fixture.state.values["$first"] == point(-10, -20)
                    && adjustable(in: host.view, label: firstLabel)?.accessibilityValue == valueLabel(-10, -20, locale)
            }

            let invalid = try #require(button(in: host.view, label: words.invalid))
            try #require(invalid.accessibilityActivate())
            try await eventually {
                fixture.state.values["$first"] == point(11, 0)
                    && adjustable(in: host.view, label: firstLabel) == nil
                    && adjustable(in: host.view, label: secondLabel)?.accessibilityValue == valueLabel(8, -10, locale)
            }
            let resetAfterInvalid = try #require(button(in: host.view, label: words.reset))
            try #require(resetAfterInvalid.accessibilityActivate())
            try await eventually {
                fixture.state.values["$first"] == point(0, 0)
                    && fixture.state.values["$second"] == point(8, -10)
                    && adjustable(in: host.view, label: firstLabel)?.accessibilityValue == valueLabel(0, 0, locale)
            }
            #expect(fixture.state.values["$note"] == .string("keep"))
            #expect(recorder.production.isEmpty)
        }
        #expect(saved["$first"] == point(2, 5))
        #expect(saved["$second"] == point(8, -5))
        let restored = try makeFixture(locale: locale, initial: saved)
        let restoredRecorder = Recorder()
        let restoredContent = block(restored, recorder: restoredRecorder)
            .environment(\.locale, Locale(identifier: locale))
            .environment(\.layoutDirection, locale == "he" ? .rightToLeft : .leftToRight)
        try await withHost(restoredContent) { host in
            try await eventually {
                restored.state.values["$first"] == point(2, 5)
                    && restored.state.values["$second"] == point(8, -5)
                    && adjustable(in: host.view, label: firstLabel)?.accessibilityValue == valueLabel(2, 5, locale)
                    && adjustable(in: host.view, label: secondLabel)?.accessibilityValue == valueLabel(8, -5, locale)
            }
            #expect(restored.state.values["$note"] == .string("keep"))
            #expect(restoredRecorder.production.isEmpty)
        }
    }

    @Test func streamingPointKeepsBothAxesDisabledAndCannotReset() async throws {
        let words = words("he"), firstLabel = words.first + ", " + words.x
        let secondLabel = words.second + ", " + words.x
        let fixture = try makeFixture(locale: "he", initial: [
            "$first": point(4, 10), "$second": point(8, -5), "$note": .string("keep")
        ], complete: false)
        let recorder = Recorder()
        let content = block(fixture, recorder: recorder)
            .environment(\.locale, Locale(identifier: "he"))
            .environment(\.layoutDirection, .rightToLeft)
        try await withHost(content) { host in
            try await eventually {
                adjustable(in: host.view, label: firstLabel)?.accessibilityTraits.contains(.notEnabled) == true
                    && adjustable(in: host.view, label: secondLabel)?.accessibilityTraits.contains(.notEnabled) == true
                    && adjustable(in: host.view, label: firstLabel)?.accessibilityValue == valueLabel(4, 10, "he")
                    && fixture.state.values["$first"] == point(4, 10)
            }
            let first = try #require(adjustable(in: host.view, label: firstLabel))
            let second = try #require(adjustable(in: host.view, label: secondLabel))
            let up = try customAction(on: first, named: words.increaseY)
            first.accessibilityIncrement()
            _ = up()
            second.accessibilityDecrement()
            let reset = try #require(button(in: host.view, label: words.reset))
            #expect(reset.accessibilityTraits.contains(.notEnabled))
            _ = reset.accessibilityActivate()
            try await Task.sleep(for: .milliseconds(100))
            // Incorrectly admitting Reset would change [4,10] to [0,0].
            #expect(fixture.state.values["$first"] == point(4, 10))
            #expect(fixture.state.values["$second"] == point(8, -5))
            #expect(adjustable(in: host.view, label: firstLabel)?.accessibilityValue == valueLabel(4, 10, "he"))
            #expect(adjustable(in: host.view, label: secondLabel)?.accessibilityValue == valueLabel(8, -5, "he"))
            #expect(adjustable(in: host.view, label: firstLabel)?.accessibilityTraits.contains(.notEnabled) == true)
            #expect(fixture.state.values["$note"] == .string("keep"))
            #expect(recorder.production.isEmpty)
        }
    }

    private func customAction(on element: NSObject, named name: String) throws -> @MainActor () -> Bool {
        let matches = (element.accessibilityCustomActions ?? []).filter { $0.name == name }
        let action = try #require(matches.count == 1 ? matches[0] : nil,
            "The real original thumb must expose exactly one localized y action.")
        let handler = try #require(action.actionHandler,
            "The public UIKit custom-action handler is unavailable; retain native failure, with no alternate writer.")
        return { handler(action) }
    }

    private func point(_ x: Double, _ y: Double) -> PresentationValue {
        .array([.number(x), .number(y)])
    }

    private func valueLabel(_ x: Double, _ y: Double, _ locale: String) -> String {
        let words = words(locale)
        return words.x + ": " + x.formatted(.number.locale(Locale(identifier: locale)))
            + ", " + words.y + ": " + y.formatted(.number.locale(Locale(identifier: locale)))
    }

    private func words(_ locale: String) -> Words {
        locale == "he"
            ? Words(first: "מיקום התרשים", second: "מיקום נפרד", x: "אופקי", y: "אנכי",
                    increaseY: "הגדלת הערך האנכי", decreaseY: "הקטנת הערך האנכי",
                    reset: "איפוס המיקום", nearEnd: "מיקום סמוך לגבולות", invalid: "מיקום מחוץ לטווח")
            : Words(first: "Chart position", second: "Separate position", x: "Horizontal", y: "Vertical",
                    increaseY: "Increase vertical value", decreaseY: "Decrease vertical value",
                    reset: "Reset position", nearEnd: "Position near the limits", invalid: "Out-of-range position")
    }

    private func makeFixture(locale: String, initial: [String: PresentationValue] = [:],
                             complete: Bool = true) throws -> Fixture {
        let host = try OpenUICatalogs.host(appID: "openui-motion-point-tests",
                                          capabilities: ["original-host-actions"], motionV3: true)
        let identity = PresentationMessageIdentity(appID: host.appID, conversationID: UUID(), messageID: UUID())
        let profile = try ProfileResolver.resolve(host: host, conversationID: identity.conversationID,
            assignment: .init(conversationID: identity.conversationID, profile: host.defaultProfile))
        let state = MessageOpenUIStateStore(snapshot: .init(identity: identity, profile: profile, values: initial))
        let words = words(locale)
        func wire(_ value: String) throws -> String {
            String(decoding: try JSONEncoder().encode(value), as: UTF8.self)
        }
        func control(_ name: String, _ label: String, _ binding: String) throws -> String {
            let strings = try [name, label, words.x, words.y, words.increaseY, words.decreaseY].map(wire).joined(separator: ",")
            return "MotionPoint(" + strings + ",-10,10,-20,20,[5,5],2,5," + binding + ")"
        }
        let source = """
        $first = [0,0]
        $second = [8,-5]
        $note = "keep"
        one = \(try control("first", words.first, "$first"))
        two = \(try control("second", words.second, "$second"))
        reset = Button(\(try wire(words.reset)),@Reset($first))
        nearEnd = Button(\(try wire(words.nearEnd)),@Set($first,[9,19]))
        invalid = Button(\(try wire(words.invalid)),@Set($first,[11,0]))
        root = Stack([one,two,reset,nearEnd,invalid])
        """
        let part = MessageRichPart(id: "motion-point-part", identity: identity, streamOrder: 0,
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

    private func adjustable(in view: UIView, label: String) -> NSObject? {
        let matches = accessibilityObjects(in: view).filter {
            $0.accessibilityLabel == label && $0.accessibilityTraits.contains(.adjustable)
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
        try #require(condition(), "The original point thumb did not expose the required native state.")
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
