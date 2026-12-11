#if canImport(SwiftUI) && canImport(UIKit) && canImport(WebKit)
import Foundation
import SwiftUI
import Testing
import UIKit
import WebKit
import HanlinPresentationKit
@testable import HanlinRichUI

/// Uses the original BouncyTabBar accessibility buttons and selected traits,
/// plus actual shared-state readback. Motion nodes bypass the custom observer.
/// Physical taps, RTL geometry, spoken VoiceOver and Reduce Motion remain
/// separate native UI evidence.
@Suite(.serialized)
@MainActor
struct OpenUIMotionTabsTests {
    @MainActor private final class Recorder {
        var production: [PresentationAction] = []
    }

    private struct Fixture {
        let part: MessageRichPart
        let state: MessageOpenUIStateStore
    }

    @Test(arguments: ["en", "he"])
    func publicNativeTabEditsResetAndRestoreUseTheOriginalOwner(_ locale: String) async throws {
        #expect(!(try OpenUICatalogs.motion()).componentNames.contains("MotionTabs"))
        #expect(!(try OpenUICatalogs.motionV2()).componentNames.contains("MotionTabs"))
        #expect((try OpenUICatalogs.motionV3()).componentNames.contains("MotionTabs"))
        let fixture = try makeFixture(locale: locale)
        let recorder = Recorder()
        let labels = titles(locale)
        var saved: [String: PresentationValue] = [:]
        let content = block(fixture, recorder: recorder)
            .environment(\.locale, Locale(identifier: locale))
            .environment(\.layoutDirection, locale == "he" ? .rightToLeft : .leftToRight)
        try await withHost(content) { host in
            try await eventually {
                fixture.state.values["$section"] == .number(0)
                    && selectedTab(in: host.view, titles: labels, index: 0)
                    && button(in: host.view, label: "Reset") != nil
            }
            // Each original BouncyTabBar button carries its supplied title and
            // selected trait. Activation runs its real Binding setter.
            for label in labels {
                let tab = try #require(button(in: host.view, label: label))
                #expect(!tab.accessibilityTraits.contains(.notEnabled))
                #expect(tab.accessibilityFrame.width > 0 && tab.accessibilityFrame.height > 0)
            }
            let study = try #require(button(in: host.view, label: labels[3]))
            try #require(study.accessibilityActivate())
            try await eventually {
                fixture.state.values["$section"] == .number(3)
                    && selectedTab(in: host.view, titles: labels, index: 3)
            }
            let library = try #require(button(in: host.view, label: labels[0]))
            try #require(library.accessibilityActivate())
            try await eventually {
                fixture.state.values["$section"] == .number(0)
                    && selectedTab(in: host.view, titles: labels, index: 0)
            }
            let savedTab = try #require(button(in: host.view, label: labels[2]))
            try #require(savedTab.accessibilityActivate())
            try await eventually {
                fixture.state.values["$section"] == .number(2)
                    && selectedTab(in: host.view, titles: labels, index: 2)
            }
            saved = fixture.state.values
            let reset = try #require(button(in: host.view, label: "Reset"))
            try #require(reset.accessibilityActivate(), "The original external Reset button must activate.")
            try await eventually {
                fixture.state.values["$section"] == .number(0)
                    && selectedTab(in: host.view, titles: labels, index: 0)
            }
            #expect(recorder.production.isEmpty)
        }
        #expect(saved["$section"] == .number(2))
        let restored = try makeFixture(locale: locale, initial: saved)
        let restoredRecorder = Recorder()
        let restoredContent = block(restored, recorder: restoredRecorder)
            .environment(\.locale, Locale(identifier: locale))
            .environment(\.layoutDirection, locale == "he" ? .rightToLeft : .leftToRight)
        try await withHost(restoredContent) { host in
            try await eventually {
                restored.state.values["$section"] == .number(2)
                    && selectedTab(in: host.view, titles: labels, index: 2)
            }
            #expect(restoredRecorder.production.isEmpty)
        }
    }

    @Test func streamingTabsRetainsDisabledOriginalProjection() async throws {
        let fixture = try makeFixture(locale: "he", complete: false)
        let recorder = Recorder()
        let labels = titles("he")
        let content = block(fixture, recorder: recorder)
            .environment(\.locale, Locale(identifier: "he"))
            .environment(\.layoutDirection, .rightToLeft)
        try await withHost(content) { host in
            try await eventually {
                fixture.state.values["$section"] == .number(0)
                    && selectedTab(in: host.view, titles: labels, index: 0)
                    && labels.allSatisfy {
                        button(in: host.view, label: $0)?.accessibilityTraits.contains(.notEnabled) == true
                    }
            }
            let other = try #require(button(in: host.view, label: labels[2]))
            #expect(other.accessibilityFrame.width > 0 && other.accessibilityFrame.height > 0)
            _ = other.accessibilityActivate()
            try await Task.sleep(for: .milliseconds(100))
            #expect(fixture.state.values["$section"] == .number(0))
            #expect(selectedTab(in: host.view, titles: labels, index: 0))
            #expect(recorder.production.isEmpty)
            // The actual disabled button and selected trait are observed here.
            // Physical taps, layout and spoken VoiceOver still require native UI.
        }
    }

    private func titles(_ locale: String) -> [String] {
        locale == "he" ? ["ספרייה", "חיפוש", "סימניות", "לימוד"] : ["Library", "Search", "Saved", "Study"]
    }

    private func makeFixture(locale: String, initial: [String: PresentationValue] = [:],
                             complete: Bool = true) throws -> Fixture {
        let host = try OpenUICatalogs.host(appID: "openui-motion-tabs-tests",
                                          capabilities: ["original-host-actions"], motionV3: true)
        let identity = PresentationMessageIdentity(appID: host.appID, conversationID: UUID(), messageID: UUID())
        let profile = try ProfileResolver.resolve(host: host, conversationID: identity.conversationID,
            assignment: .init(conversationID: identity.conversationID, profile: host.defaultProfile))
        let state = MessageOpenUIStateStore(snapshot: .init(identity: identity, profile: profile, values: initial))
        let symbols = ["books.vertical", "magnifyingglass", "bookmark", "graduationcap"]
        let items = zip(symbols, titles(locale)).map { ["symbol": $0.0, "title": $0.1] }
        let wireItems = String(decoding: try JSONEncoder().encode(items), as: UTF8.self)
        let source = """
        $section = 0
        tabs = MotionTabs("learningSection",\(wireItems),2,$section)
        readback = MotionNumber($section,"Selected section")
        reset = Button("Reset",@Reset($section))
        root = Stack([tabs,readback,reset])
        """
        let part = MessageRichPart(id: "motion-tabs-part", identity: identity, streamOrder: 0,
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
        let matches = accessibilityObjects(in: view).filter {
            $0.accessibilityLabel == label && $0.accessibilityTraits.contains(.button)
        }
        return matches.count == 1 ? matches[0] : nil
    }

    private func selectedTab(in view: UIView, titles: [String], index: Int) -> Bool {
        titles.indices.allSatisfy { candidate in
            guard let tab = button(in: view, label: titles[candidate]) else { return false }
            return tab.accessibilityTraits.contains(.selected) == (candidate == index)
        }
    }

    private func eventually(_ condition: @MainActor () -> Bool) async throws {
        let clock = ContinuousClock(), deadline = ContinuousClock.now.advanced(by: .seconds(10))
        while !condition(), clock.now < deadline { try await Task.sleep(for: .milliseconds(20)) }
        try #require(condition(), "The original Motion evaluator did not reach the required tab selection.")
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
