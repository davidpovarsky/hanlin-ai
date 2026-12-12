#if canImport(SwiftUI) && canImport(UIKit) && canImport(WebKit)
import Foundation
import SwiftUI
import Testing
import UIKit
import WebKit
import HanlinPresentationKit
@testable import HanlinRichUI

/// Mounts the original MotionRating and its actual adjustable accessibility
/// element. Edits, Set, Reset and restoration use the original shared state.
/// These assertions do not substitute for spoken VoiceOver or physical taps.
@Suite(.serialized)
@MainActor
struct OpenUIMotionRatingAccessibilityTests {
    @MainActor private final class Recorder {
        var production: [PresentationAction] = []
    }

    private struct Fixture {
        let part: MessageRichPart
        let state: MessageOpenUIStateStore
    }

    @Test(arguments: ["en", "he", "zh-Hans"])
    func localizedRatingRetainsOriginalAdjustmentsBoundsSetResetAndRestore(_ locale: String) async throws {
        let label = expectedLabel(locale)
        let two = try expectedValue(2, maximum: 5, locale: locale)
        let three = try expectedValue(3, maximum: 5, locale: locale)
        let four = try expectedValue(4, maximum: 5, locale: locale)
        let five = try expectedValue(5, maximum: 5, locale: locale)
        let zero = try expectedValue(0, maximum: 5, locale: locale)
        let fixture = try makeFixture()
        let recorder = Recorder()
        var saved: [String: PresentationValue] = [:]
        let content = block(fixture, recorder: recorder)
            .environment(\.locale, Locale(identifier: locale))
            .environment(\.layoutDirection, locale == "he" ? .rightToLeft : .leftToRight)
            .environment(\.accessibilityReduceMotion, locale == "he")
        try await withHost(content) { host in
            try await eventually {
                fixture.state.values["$rating"] == .number(2)
                    && rating(in: host.view, label: label)?.accessibilityValue == two
                    && button(in: host.view, label: "Set four") != nil
                    && button(in: host.view, label: "Reset") != nil
            }
            try requireOneRating(in: host.view, label: label, value: two, enabled: true)
            let initial = try #require(rating(in: host.view, label: label))
            initial.accessibilityIncrement()
            try await eventually {
                fixture.state.values["$rating"] == .number(3)
                    && rating(in: host.view, label: label)?.accessibilityValue == three
            }
            // Two public increments before another rendered observation must
            // still use the original pending-state owner, not a test setter.
            let rapid = try #require(rating(in: host.view, label: label))
            rapid.accessibilityIncrement()
            rapid.accessibilityIncrement()
            try await eventually {
                fixture.state.values["$rating"] == .number(5)
                    && rating(in: host.view, label: label)?.accessibilityValue == five
            }
            try requireOneRating(in: host.view, label: label, value: five, enabled: true)
            let upperBound = try #require(rating(in: host.view, label: label))
            upperBound.accessibilityIncrement()
            try await Task.sleep(for: .milliseconds(100))
            #expect(fixture.state.values["$rating"] == .number(5))
            try requireOneRating(in: host.view, label: label, value: five, enabled: true)

            for value in stride(from: 4, through: 0, by: -1) {
                let expected = try expectedValue(value, maximum: 5, locale: locale)
                let current = try #require(rating(in: host.view, label: label))
                current.accessibilityDecrement()
                try await eventually {
                    fixture.state.values["$rating"] == .number(Double(value))
                        && rating(in: host.view, label: label)?.accessibilityValue == expected
                }
            }
            let lowerBound = try #require(rating(in: host.view, label: label))
            lowerBound.accessibilityDecrement()
            try await Task.sleep(for: .milliseconds(100))
            #expect(fixture.state.values["$rating"] == .number(0))
            try requireOneRating(in: host.view, label: label, value: zero, enabled: true)

            let set = try #require(button(in: host.view, label: "Set four"))
            try #require(set.accessibilityActivate(), "The original Set button must activate.")
            try await eventually {
                fixture.state.values["$rating"] == .number(4)
                    && rating(in: host.view, label: label)?.accessibilityValue == four
            }
            try requireOneRating(in: host.view, label: label, value: four, enabled: true)
            saved = fixture.state.values
            let reset = try #require(button(in: host.view, label: "Reset"))
            try #require(reset.accessibilityActivate(), "The original Reset button must activate.")
            try await eventually {
                fixture.state.values["$rating"] == .number(2)
                    && rating(in: host.view, label: label)?.accessibilityValue == two
            }
            try requireOneRating(in: host.view, label: label, value: two, enabled: true)
            #expect(recorder.production.isEmpty)
        }
        #expect(saved["$rating"] == .number(4))
        let restored = try makeFixture(initial: saved)
        let restoredRecorder = Recorder()
        let restoredContent = block(restored, recorder: restoredRecorder)
            .environment(\.locale, Locale(identifier: locale))
            .environment(\.layoutDirection, locale == "he" ? .rightToLeft : .leftToRight)
            .environment(\.accessibilityReduceMotion, locale == "he")
        try await withHost(restoredContent) { host in
            try await eventually {
                restored.state.values["$rating"] == .number(4)
                    && rating(in: host.view, label: label)?.accessibilityValue == four
            }
            try requireOneRating(in: host.view, label: label, value: four, enabled: true)
            #expect(restoredRecorder.production.isEmpty)
        }
    }

    @Test func incompleteRatingKeepsLocalizedValueAndOriginalDisabledBoundary() async throws {
        let fixture = try makeFixture(complete: false)
        let recorder = Recorder()
        let label = expectedLabel("he")
        let value = try expectedValue(2, maximum: 5, locale: "he")
        let content = block(fixture, recorder: recorder)
            .environment(\.locale, Locale(identifier: "he"))
            .environment(\.layoutDirection, .rightToLeft)
            .environment(\.accessibilityReduceMotion, true)
        try await withHost(content) { host in
            try await eventually {
                fixture.state.values["$rating"] == .number(2)
                    && rating(in: host.view, label: label)?.accessibilityValue == value
                    && rating(in: host.view, label: label)?.accessibilityTraits.contains(.notEnabled) == true
            }
            try requireOneRating(in: host.view, label: label, value: value, enabled: false)
            let increment = try #require(rating(in: host.view, label: label))
            increment.accessibilityIncrement()
            try await Task.sleep(for: .milliseconds(100))
            #expect(fixture.state.values["$rating"] == .number(2))
            try requireOneRating(in: host.view, label: label, value: value, enabled: false)
            let decrement = try #require(rating(in: host.view, label: label))
            decrement.accessibilityDecrement()
            try await Task.sleep(for: .milliseconds(100))
            #expect(fixture.state.values["$rating"] == .number(2))
            try requireOneRating(in: host.view, label: label, value: value, enabled: false)
            #expect(recorder.production.isEmpty)
        }
    }

    private func expectedLabel(_ locale: String) -> String {
        switch locale {
        case "he": return "דירוג"
        case "zh-Hans": return "评分"
        default: return "Rating"
        }
    }

    // The expected translations are fixture literals, not production table
    // lookups. Foundation's independent formatter supplies localized numbers.
    private func expectedValue(_ value: Int, maximum: Int, locale: String) throws -> String {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: locale)
        formatter.numberStyle = .decimal
        formatter.maximumFractionDigits = 0
        let current = try #require(formatter.string(from: NSNumber(value: value)))
        let total = try #require(formatter.string(from: NSNumber(value: maximum)))
        switch locale {
        case "he": return "\(current) מתוך \(total)"
        case "zh-Hans": return "满分 \(total) 分，当前 \(current) 分"
        default: return "\(current) of \(total)"
        }
    }

    private func makeFixture(initial: [String: PresentationValue] = [:],
                             complete: Bool = true) throws -> Fixture {
        let host = try OpenUICatalogs.host(appID: "openui-motion-rating-accessibility-tests",
                                          capabilities: ["original-host-actions"], motion: true)
        let identity = PresentationMessageIdentity(appID: host.appID, conversationID: UUID(), messageID: UUID())
        let profile = try ProfileResolver.resolve(host: host, conversationID: identity.conversationID,
            assignment: .init(conversationID: identity.conversationID, profile: host.defaultProfile))
        let state = MessageOpenUIStateStore(snapshot: .init(identity: identity, profile: profile, values: initial))
        let source = """
        $rating = 2
        rating = MotionRating("reviewScore",5,1,$rating)
        set = Button("Set four",@Set($rating,4))
        reset = Button("Reset",@Reset($rating))
        root = Stack([rating,set,reset])
        """
        let part = MessageRichPart(id: "motion-rating-accessibility-part", identity: identity, streamOrder: 0,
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

    // Reuse the original fixtures' public UIKit container traversal and
    // foreground host. No private selector or synthetic AX/state fallback.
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

    private func rating(in view: UIView, label: String) -> NSObject? {
        let matches = accessibilityObjects(in: view).filter {
            $0.isAccessibilityElement && $0.accessibilityLabel == label
                && $0.accessibilityTraits.contains(.adjustable)
        }
        return matches.count == 1 ? matches[0] : nil
    }

    private func requireOneRating(in view: UIView, label: String, value: String, enabled: Bool) throws {
        let element = try #require(rating(in: view, label: label))
        let all = accessibilityObjects(in: view).filter(\.isAccessibilityElement)
        #expect(all.filter { $0.accessibilityLabel == label }.count == 1)
        #expect(all.filter { $0.accessibilityTraits.contains(.adjustable) }.count == 1)
        #expect(element.accessibilityLabel == label)
        #expect(element.accessibilityValue == value)
        #expect(element.accessibilityTraits.contains(.adjustable))
        #expect(element.accessibilityTraits.contains(.notEnabled) == !enabled)
        #expect(!element.accessibilityTraits.contains(.button))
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
        try #require(condition(), "The original rating accessibility value or shared state did not become observable.")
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
