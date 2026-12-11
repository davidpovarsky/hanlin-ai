#if canImport(SwiftUI) && canImport(UIKit) && canImport(WebKit)
import Foundation
import SwiftUI
import Testing
import UIKit
import WebKit
import HanlinPresentationKit
@testable import HanlinRichUI

/// Uses the original Sliders DefaultThumb and its public adjustable actions.
/// The real Binding and MessageOpenUIStateStore own each scalar; there is no
/// direct test writer, fake accessibility object or injected gesture route.
/// Physical vertical drag/snapping, disabled pointer drag, spoken VoiceOver,
/// large fonts and RTL interaction remain separate native visual obligations.
@Suite(.serialized)
@MainActor
struct OpenUIMotionVerticalSliderTests {
    @MainActor private final class Recorder {
        var production: [PresentationAction] = []
    }

    private struct Words {
        let first: String
        let second: String
        let reset: String
        let nearEnd: String
        let invalid: String
    }

    private struct Fixture {
        let part: MessageRichPart
        let state: MessageOpenUIStateStore
    }

    @Test(arguments: ["en", "he"])
    func originalVerticalThumbResetBoundsHydrationAndIndependentScalar(_ locale: String) async throws {
        #expect(!(try OpenUICatalogs.motion()).componentNames.contains("MotionVerticalSlider"))
        #expect(!(try OpenUICatalogs.motionV2()).componentNames.contains("MotionVerticalSlider"))
        #expect((try OpenUICatalogs.motionV3()).componentNames.contains("MotionVerticalSlider"))
        let words = words(locale), fixture = try makeFixture(locale: locale)
        let recorder = Recorder()
        var saved: [String: PresentationValue] = [:]
        let content = block(fixture, recorder: recorder)
            .environment(\.locale, Locale(identifier: locale))
            .environment(\.layoutDirection, locale == "he" ? .rightToLeft : .leftToRight)
        try await withHost(content) { host in
            try await eventually {
                fixture.state.values["$first"] == .number(0)
                    && fixture.state.values["$second"] == .number(-4)
                    && adjustable(in: host.view, label: words.first)?.accessibilityValue == number(0, locale)
                    && adjustable(in: host.view, label: words.second)?.accessibilityValue == number(-4, locale)
                    && button(in: host.view, label: words.reset) != nil
            }
            let first = try #require(adjustable(in: host.view, label: words.first))
            #expect(!first.accessibilityTraits.contains(.notEnabled))
            #expect(first.accessibilityFrame.width > 0 && first.accessibilityFrame.height > 0)
            let initialY = first.accessibilityFrame.midY
            // Stored zero wins over the nonzero default. The public action is
            // attached to the actual styled upstream thumb, not a test facade.
            first.accessibilityIncrement()
            try await eventually {
                fixture.state.values["$first"] == .number(2)
                    && adjustable(in: host.view, label: words.first)?.accessibilityValue == number(2, locale)
                    && (adjustable(in: host.view, label: words.first)?.accessibilityFrame.midY ?? .infinity) < initialY
            }
            #expect(fixture.state.values["$second"] == .number(-4))
            saved = fixture.state.values
            let second = try #require(adjustable(in: host.view, label: words.second))
            second.accessibilityIncrement()
            try await eventually {
                fixture.state.values["$second"] == .number(-2)
                    && adjustable(in: host.view, label: words.second)?.accessibilityValue == number(-2, locale)
            }
            let reset = try #require(button(in: host.view, label: words.reset))
            try #require(reset.accessibilityActivate())
            try await eventually {
                fixture.state.values["$first"] == .number(0)
                    && fixture.state.values["$second"] == .number(-2)
                    && adjustable(in: host.view, label: words.first)?.accessibilityValue == number(0, locale)
                    && adjustable(in: host.view, label: words.second)?.accessibilityValue == number(-2, locale)
            }

            let nearEnd = try #require(button(in: host.view, label: words.nearEnd))
            try #require(nearEnd.accessibilityActivate())
            try await eventually {
                fixture.state.values["$first"] == .number(-8)
                    && adjustable(in: host.view, label: words.first)?.accessibilityValue == number(-8, locale)
            }
            let lowerEnd = try #require(adjustable(in: host.view, label: words.first))
            lowerEnd.accessibilityDecrement()
            lowerEnd.accessibilityDecrement()
            try await eventually {
                fixture.state.values["$first"] == .number(-10)
                    && adjustable(in: host.view, label: words.first)?.accessibilityValue == number(-10, locale)
            }
            let rapid = try #require(adjustable(in: host.view, label: words.first))
            rapid.accessibilityIncrement()
            rapid.accessibilityIncrement()
            rapid.accessibilityIncrement()
            try await eventually {
                fixture.state.values["$first"] == .number(-4)
                    && adjustable(in: host.view, label: words.first)?.accessibilityValue == number(-4, locale)
            }
            let upperEnd = try #require(adjustable(in: host.view, label: words.first))
            for _ in 0..<8 { upperEnd.accessibilityIncrement() }
            try await eventually {
                fixture.state.values["$first"] == .number(10)
                    && adjustable(in: host.view, label: words.first)?.accessibilityValue == number(10, locale)
            }

            // A genuine original Set can supply invalid live data. The native
            // projection must disappear without normalizing that owner's 11.
            let invalid = try #require(button(in: host.view, label: words.invalid))
            try #require(invalid.accessibilityActivate())
            try await eventually {
                fixture.state.values["$first"] == .number(11)
                    && adjustable(in: host.view, label: words.first) == nil
                    && adjustable(in: host.view, label: words.second)?.accessibilityValue == number(-2, locale)
            }
            let resetAfterInvalid = try #require(button(in: host.view, label: words.reset))
            try #require(resetAfterInvalid.accessibilityActivate())
            try await eventually {
                fixture.state.values["$first"] == .number(0)
                    && fixture.state.values["$second"] == .number(-2)
                    && adjustable(in: host.view, label: words.first)?.accessibilityValue == number(0, locale)
                    && adjustable(in: host.view, label: words.second)?.accessibilityValue == number(-2, locale)
            }
            #expect(fixture.state.values["$note"] == .string("keep"))
            #expect(recorder.production.isEmpty)
        }
        #expect(saved["$first"] == .number(2))
        #expect(saved["$second"] == .number(-4))
        let restored = try makeFixture(locale: locale, initial: saved)
        let restoredRecorder = Recorder()
        let restoredContent = block(restored, recorder: restoredRecorder)
            .environment(\.locale, Locale(identifier: locale))
            .environment(\.layoutDirection, locale == "he" ? .rightToLeft : .leftToRight)
        try await withHost(restoredContent) { host in
            try await eventually {
                restored.state.values["$first"] == .number(2)
                    && restored.state.values["$second"] == .number(-4)
                    && adjustable(in: host.view, label: words.first)?.accessibilityValue == number(2, locale)
                    && adjustable(in: host.view, label: words.second)?.accessibilityValue == number(-4, locale)
            }
            #expect(restored.state.values["$note"] == .string("keep"))
            #expect(restoredRecorder.production.isEmpty)
        }
    }

    @Test func streamingVerticalSliderKeepsRealThumbDisabledAndCannotReset() async throws {
        let words = words("he")
        let fixture = try makeFixture(locale: "he", initial: [
            "$first": .number(4), "$second": .number(-4), "$note": .string("keep")
        ], complete: false)
        let recorder = Recorder()
        let content = block(fixture, recorder: recorder)
            .environment(\.locale, Locale(identifier: "he"))
            .environment(\.layoutDirection, .rightToLeft)
        try await withHost(content) { host in
            try await eventually {
                adjustable(in: host.view, label: words.first)?.accessibilityTraits.contains(.notEnabled) == true
                    && adjustable(in: host.view, label: words.second)?.accessibilityTraits.contains(.notEnabled) == true
                    && adjustable(in: host.view, label: words.first)?.accessibilityValue == number(4, "he")
                    && adjustable(in: host.view, label: words.second)?.accessibilityValue == number(-4, "he")
                    && fixture.state.values["$first"] == .number(4)
            }
            let first = try #require(adjustable(in: host.view, label: words.first))
            let second = try #require(adjustable(in: host.view, label: words.second))
            first.accessibilityIncrement()
            second.accessibilityDecrement()
            let reset = try #require(button(in: host.view, label: words.reset))
            #expect(reset.accessibilityTraits.contains(.notEnabled))
            _ = reset.accessibilityActivate()
            try await Task.sleep(for: .milliseconds(100))
            // Reset would write the source initializer 0 if it were admitted.
            #expect(fixture.state.values["$first"] == .number(4))
            #expect(fixture.state.values["$second"] == .number(-4))
            #expect(adjustable(in: host.view, label: words.first)?.accessibilityValue == number(4, "he"))
            #expect(adjustable(in: host.view, label: words.second)?.accessibilityValue == number(-4, "he"))
            #expect(adjustable(in: host.view, label: words.first)?.accessibilityTraits.contains(.notEnabled) == true)
            #expect(adjustable(in: host.view, label: words.second)?.accessibilityTraits.contains(.notEnabled) == true)
            #expect(fixture.state.values["$note"] == .string("keep"))
            #expect(recorder.production.isEmpty)
        }
    }

    private func number(_ value: Double, _ locale: String) -> String {
        value.formatted(.number.locale(Locale(identifier: locale)))
    }

    private func words(_ locale: String) -> Words {
        locale == "he"
            ? Words(first: "עוצמת התצוגה", second: "עוצמה נפרדת", reset: "איפוס העוצמה",
                    nearEnd: "עוצמה סמוך לגבול", invalid: "עוצמה מחוץ לטווח")
            : Words(first: "Display intensity", second: "Separate intensity", reset: "Reset intensity",
                    nearEnd: "Intensity near the limit", invalid: "Out-of-range intensity")
    }

    private func makeFixture(locale: String, initial: [String: PresentationValue] = [:],
                             complete: Bool = true) throws -> Fixture {
        let host = try OpenUICatalogs.host(appID: "openui-motion-vertical-slider-tests",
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
        $first = 0
        $second = -4
        $note = "keep"
        one = MotionVerticalSlider("first",\(try wire(words.first)),-10,10,5,2,$first)
        two = MotionVerticalSlider("second",\(try wire(words.second)),-10,10,5,2,$second)
        reset = Button(\(try wire(words.reset)),@Reset($first))
        nearEnd = Button(\(try wire(words.nearEnd)),@Set($first,-8))
        invalid = Button(\(try wire(words.invalid)),@Set($first,11))
        root = Stack([one,two,reset,nearEnd,invalid])
        """
        let part = MessageRichPart(id: "motion-vertical-slider-part", identity: identity, streamOrder: 0,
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
        try #require(condition(), "The original vertical thumb did not expose the required native state.")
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
