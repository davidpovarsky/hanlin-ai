#if canImport(SwiftUI) && canImport(UIKit) && canImport(WebKit)
import Foundation
import SwiftUI
import Testing
import UIKit
import WebKit
import HanlinPresentationKit
@testable import HanlinRichUI

/// Uses the genuine styled Sliders thumbs and their public adjustable actions.
/// Both actions reach the same original ClosedRange binding and message owner.
/// There is no direct test writer, fake accessibility object or gesture mock.
/// Physical thumb drags/crossing, spoken VoiceOver, large fonts and RTL dragging
/// still require native visual acceptance in addition to these hosted cases.
@Suite(.serialized)
@MainActor
struct OpenUIMotionRangeTests {
    @MainActor private final class Recorder {
        var production: [PresentationAction] = []
    }

    private struct Words {
        let first: String
        let firstLower: String
        let firstUpper: String
        let second: String
        let secondLower: String
        let secondUpper: String
        let reset: String
        let nearEnd: String
        let invalid: String
    }

    private struct Fixture {
        let part: MessageRichPart
        let state: MessageOpenUIStateStore
    }

    @Test(arguments: ["en", "he"])
    func originalThumbActionsCrossingResetHydrationAndIndependentPair(_ locale: String) async throws {
        #expect(!(try OpenUICatalogs.motion()).componentNames.contains("MotionRange"))
        #expect(!(try OpenUICatalogs.motionV2()).componentNames.contains("MotionRange"))
        #expect((try OpenUICatalogs.motionV3()).componentNames.contains("MotionRange"))
        let words = words(locale), fixture = try makeFixture(locale: locale)
        let recorder = Recorder()
        var saved: [String: PresentationValue] = [:]
        let content = block(fixture, recorder: recorder)
            .environment(\.locale, Locale(identifier: locale))
            .environment(\.layoutDirection, locale == "he" ? .rightToLeft : .leftToRight)
        try await withHost(content) { host in
            try await eventually {
                fixture.state.values["$first"] == pair(20, 80)
                    && fixture.state.values["$second"] == pair(10, 90)
                    && adjustable(in: host.view, label: words.firstLower)?.accessibilityValue == number(20, locale)
                    && adjustable(in: host.view, label: words.firstUpper)?.accessibilityValue == number(80, locale)
                    && adjustable(in: host.view, label: words.secondLower)?.accessibilityValue == number(10, locale)
                    && adjustable(in: host.view, label: words.secondUpper)?.accessibilityValue == number(90, locale)
                    && button(in: host.view, label: words.reset) != nil
            }
            let lower = try #require(adjustable(in: host.view, label: words.firstLower))
            let upper = try #require(adjustable(in: host.view, label: words.firstUpper))
            #expect(!lower.accessibilityTraits.contains(.notEnabled))
            #expect(!upper.accessibilityTraits.contains(.notEnabled))
            #expect(lower.accessibilityFrame.width > 0 && lower.accessibilityFrame.height > 0)
            #expect(upper.accessibilityFrame.width > 0 && upper.accessibilityFrame.height > 0)
            if locale == "he" {
                #expect(lower.accessibilityFrame.midX > upper.accessibilityFrame.midX)
            } else {
                #expect(lower.accessibilityFrame.midX < upper.accessibilityFrame.midX)
            }
            // These invoke public native actions on the actual original styled
            // thumbs. They are not calls to a renderer or field-write facade.
            lower.accessibilityIncrement()
            try await eventually {
                fixture.state.values["$first"] == pair(25, 80)
                    && adjustable(in: host.view, label: words.firstLower)?.accessibilityValue == number(25, locale)
            }
            let currentUpper = try #require(adjustable(in: host.view, label: words.firstUpper))
            currentUpper.accessibilityDecrement()
            try await eventually {
                fixture.state.values["$first"] == pair(25, 75)
                    && adjustable(in: host.view, label: words.firstUpper)?.accessibilityValue == number(75, locale)
            }
            #expect(fixture.state.values["$second"] == pair(10, 90))
            saved = fixture.state.values
            let secondLower = try #require(adjustable(in: host.view, label: words.secondLower))
            secondLower.accessibilityIncrement()
            try await eventually {
                fixture.state.values["$second"] == pair(15, 90)
                    && adjustable(in: host.view, label: words.secondLower)?.accessibilityValue == number(15, locale)
            }
            let reset = try #require(button(in: host.view, label: words.reset))
            try #require(reset.accessibilityActivate())
            try await eventually {
                fixture.state.values["$first"] == pair(20, 80)
                    && fixture.state.values["$second"] == pair(15, 90)
                    && adjustable(in: host.view, label: words.firstLower)?.accessibilityValue == number(20, locale)
                    && adjustable(in: host.view, label: words.firstUpper)?.accessibilityValue == number(80, locale)
            }

            let nearEnd = try #require(button(in: host.view, label: words.nearEnd))
            try #require(nearEnd.accessibilityActivate())
            try await eventually {
                fixture.state.values["$first"] == pair(75, 80)
                    && adjustable(in: host.view, label: words.firstLower)?.accessibilityValue == number(75, locale)
            }
            let crossingLower = try #require(adjustable(in: host.view, label: words.firstLower))
            crossingLower.accessibilityIncrement()
            crossingLower.accessibilityIncrement()
            try await eventually {
                fixture.state.values["$first"] == pair(85, 85)
                    && adjustable(in: host.view, label: words.firstLower)?.accessibilityValue == number(85, locale)
                    && adjustable(in: host.view, label: words.firstUpper)?.accessibilityValue == number(85, locale)
            }
            let crossingUpper = try #require(adjustable(in: host.view, label: words.firstUpper))
            crossingUpper.accessibilityDecrement()
            try await eventually {
                fixture.state.values["$first"] == pair(80, 80)
                    && adjustable(in: host.view, label: words.firstLower)?.accessibilityValue == number(80, locale)
                    && adjustable(in: host.view, label: words.firstUpper)?.accessibilityValue == number(80, locale)
            }

            // The admitted original Set may supply malformed live data. Native
            // projection must refuse it without silently changing the owner.
            let invalid = try #require(button(in: host.view, label: words.invalid))
            try #require(invalid.accessibilityActivate())
            try await eventually {
                fixture.state.values["$first"] == pair(80, 20)
                    && adjustable(in: host.view, label: words.firstLower) == nil
                    && adjustable(in: host.view, label: words.firstUpper) == nil
                    && adjustable(in: host.view, label: words.secondLower)?.accessibilityValue == number(15, locale)
            }
            let resetAfterInvalid = try #require(button(in: host.view, label: words.reset))
            try #require(resetAfterInvalid.accessibilityActivate())
            try await eventually {
                fixture.state.values["$first"] == pair(20, 80)
                    && fixture.state.values["$second"] == pair(15, 90)
                    && adjustable(in: host.view, label: words.firstLower)?.accessibilityValue == number(20, locale)
                    && adjustable(in: host.view, label: words.firstUpper)?.accessibilityValue == number(80, locale)
            }
            #expect(fixture.state.values["$note"] == .string("keep"))
            #expect(recorder.production.isEmpty)
        }
        #expect(saved["$first"] == pair(25, 75))
        #expect(saved["$second"] == pair(10, 90))
        let restored = try makeFixture(locale: locale, initial: saved)
        let restoredRecorder = Recorder()
        let restoredContent = block(restored, recorder: restoredRecorder)
            .environment(\.locale, Locale(identifier: locale))
            .environment(\.layoutDirection, locale == "he" ? .rightToLeft : .leftToRight)
        try await withHost(restoredContent) { host in
            try await eventually {
                restored.state.values["$first"] == pair(25, 75)
                    && restored.state.values["$second"] == pair(10, 90)
                    && adjustable(in: host.view, label: words.firstLower)?.accessibilityValue == number(25, locale)
                    && adjustable(in: host.view, label: words.firstUpper)?.accessibilityValue == number(75, locale)
                    && adjustable(in: host.view, label: words.secondLower)?.accessibilityValue == number(10, locale)
                    && adjustable(in: host.view, label: words.secondUpper)?.accessibilityValue == number(90, locale)
            }
            #expect(restored.state.values["$note"] == .string("keep"))
            #expect(restoredRecorder.production.isEmpty)
        }
    }

    @Test func streamingRangeKeepsBothRealThumbsDisabledAndCannotWrite() async throws {
        let words = words("he"), fixture = try makeFixture(locale: "he", complete: false)
        let recorder = Recorder()
        let content = block(fixture, recorder: recorder)
            .environment(\.locale, Locale(identifier: "he"))
            .environment(\.layoutDirection, .rightToLeft)
        try await withHost(content) { host in
            try await eventually {
                adjustable(in: host.view, label: words.firstLower)?.accessibilityTraits.contains(.notEnabled) == true
                    && adjustable(in: host.view, label: words.firstUpper)?.accessibilityTraits.contains(.notEnabled) == true
                    && adjustable(in: host.view, label: words.firstLower)?.accessibilityValue == number(20, "he")
                    && adjustable(in: host.view, label: words.firstUpper)?.accessibilityValue == number(80, "he")
                    && fixture.state.values["$first"] == pair(20, 80)
            }
            let lower = try #require(adjustable(in: host.view, label: words.firstLower))
            let upper = try #require(adjustable(in: host.view, label: words.firstUpper))
            lower.accessibilityIncrement()
            upper.accessibilityDecrement()
            let reset = try #require(button(in: host.view, label: words.reset))
            _ = reset.accessibilityActivate()
            try await Task.sleep(for: .milliseconds(100))
            #expect(fixture.state.values["$first"] == pair(20, 80))
            #expect(fixture.state.values["$second"] == pair(10, 90))
            #expect(adjustable(in: host.view, label: words.firstLower)?.accessibilityValue == number(20, "he"))
            #expect(adjustable(in: host.view, label: words.firstUpper)?.accessibilityValue == number(80, "he"))
            #expect(adjustable(in: host.view, label: words.firstLower)?.accessibilityTraits.contains(.notEnabled) == true)
            #expect(adjustable(in: host.view, label: words.firstUpper)?.accessibilityTraits.contains(.notEnabled) == true)
            #expect(recorder.production.isEmpty)
        }
    }

    private func pair(_ lower: Double, _ upper: Double) -> PresentationValue {
        .array([.number(lower), .number(upper)])
    }

    private func number(_ value: Double, _ locale: String) -> String {
        value.formatted(.number.locale(Locale(identifier: locale)))
    }

    private func words(_ locale: String) -> Words {
        locale == "he"
            ? Words(first: "טווח מחירים", firstLower: "מחיר מזערי", firstUpper: "מחיר מרבי",
                    second: "טווח גילאים", secondLower: "גיל מזערי", secondUpper: "גיל מרבי",
                    reset: "איפוס המחירים", nearEnd: "מחירים סמוך לגבול", invalid: "טווח מחירים שגוי")
            : Words(first: "Price range", firstLower: "Minimum price", firstUpper: "Maximum price",
                    second: "Age range", secondLower: "Minimum age", secondUpper: "Maximum age",
                    reset: "Reset prices", nearEnd: "Prices near the limit", invalid: "Invalid price range")
    }

    private func makeFixture(locale: String, initial: [String: PresentationValue] = [:],
                             complete: Bool = true) throws -> Fixture {
        let host = try OpenUICatalogs.host(appID: "openui-motion-range-tests",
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
        $first = [20,80]
        $second = [10,90]
        $note = "keep"
        one = MotionRange("first",\(try wire(words.first)),\(try wire(words.firstLower)),\(try wire(words.firstUpper)),0,100,[0,100],5,$first)
        two = MotionRange("second",\(try wire(words.second)),\(try wire(words.secondLower)),\(try wire(words.secondUpper)),0,100,[0,100],5,$second)
        reset = Button(\(try wire(words.reset)),@Reset($first))
        nearEnd = Button(\(try wire(words.nearEnd)),@Set($first,[75,80]))
        invalid = Button(\(try wire(words.invalid)),@Set($first,[80,20]))
        root = Stack([one,two,reset,nearEnd,invalid])
        """
        let part = MessageRichPart(id: "motion-range-part", identity: identity, streamOrder: 0,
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
        try #require(condition(), "The original range thumbs did not expose the required native state.")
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
