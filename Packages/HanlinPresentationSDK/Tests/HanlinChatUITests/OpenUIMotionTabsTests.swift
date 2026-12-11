#if canImport(SwiftUI) && canImport(UIKit) && canImport(WebKit)
import Foundation
import SwiftUI
import Testing
import UIKit
import WebKit
import HanlinPresentationKit
@testable import HanlinRichUI

/// Uses the original bundled evaluator and public field/action facade, while
/// returning nil from the observer leaves BouncyTabBar as the rendered view.
/// These cases prove the native index binding and disabled projection, not
/// physical taps, selected accessibility traits, RTL or Reduce Motion.
@Suite(.serialized)
@MainActor
struct OpenUIMotionTabsTests {
    private struct Entry {
        let element: OpenUINativeElement
        let actions: OpenUINativeActions
    }

    @MainActor private final class Recorder {
        var native: [String: Entry] = [:]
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
        var saved: [String: PresentationValue] = [:]
        try await withHost(block(fixture, recorder: recorder)) { _ in
            try await eventually {
                entry("MotionTabs", recorder)?.element.isEnabled == true
                    && entry("MotionTabs", recorder)?.element.properties["currentValue"] == .number(0)
                    && entry("MotionNumber", recorder)?.element.properties["value"] == .number(0)
            }
            let tabs = try #require(entry("MotionTabs", recorder))
            #expect(tabs.element.properties["defaultValue"] == .number(2))
            #expect(tabs.element.properties["items"]?.array?.compactMap { $0.object?["title"]?.string } == titles(locale))
            tabs.actions.setValue(.number(3))
            #expect(tabs.actions.value(fallback: .number(0)) == .number(3))
            tabs.actions.setValue(.number(0))
            #expect(tabs.actions.value(fallback: .number(2)) == .number(0))
            tabs.actions.setValue(.number(2))
            try await eventually {
                fixture.state.values["$section"] == .number(2)
                    && entry("MotionTabs", recorder)?.element.properties["currentValue"] == .number(2)
                    && entry("MotionNumber", recorder)?.element.properties["value"] == .number(2)
            }
            saved = fixture.state.values
            let reset = try #require(entry("Button", recorder))
            reset.actions.performAction()
            try await eventually {
                fixture.state.values["$section"] == .number(0)
                    && entry("MotionTabs", recorder)?.element.properties["currentValue"] == .number(0)
                    && entry("MotionNumber", recorder)?.element.properties["value"] == .number(0)
            }
            #expect(recorder.production.isEmpty)
        }
        #expect(saved["$section"] == .number(2))
        let restored = try makeFixture(locale: locale, initial: saved)
        let restoredRecorder = Recorder()
        try await withHost(block(restored, recorder: restoredRecorder)) { _ in
            try await eventually {
                restored.state.values["$section"] == .number(2)
                    && entry("MotionTabs", restoredRecorder)?.element.properties["currentValue"] == .number(2)
                    && entry("MotionNumber", restoredRecorder)?.element.properties["value"] == .number(2)
            }
            #expect(restoredRecorder.production.isEmpty)
        }
    }

    @Test func streamingTabsRetainsDisabledOriginalProjection() async throws {
        let fixture = try makeFixture(locale: "he", complete: false)
        let recorder = Recorder()
        try await withHost(block(fixture, recorder: recorder)) { _ in
            try await eventually {
                entry("MotionTabs", recorder)?.element.isEnabled == false
                    && fixture.state.values["$section"] == .number(0)
                    && entry("MotionTabs", recorder)?.element.properties["currentValue"] == .number(0)
            }
            let tabs = try #require(entry("MotionTabs", recorder))
            #expect(tabs.element.properties["items"]?.array?.compactMap { $0.object?["title"]?.string } == titles("he"))
            #expect(recorder.production.isEmpty)
            // The original Node case separately attempts and rejects a
            // streaming field edit; no synthetic native tap is claimed here.
        }
    }

    private func titles(_ locale: String) -> [String] {
        locale == "he" ? ["ספרייה", "חיפוש", "סימניות", "לימוד"] : ["Library", "Search", "Saved", "Study"]
    }

    private func entry(_ type: String, _ recorder: Recorder) -> Entry? {
        recorder.native.values.first { $0.element.typeName == type }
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
        let observing = OpenUIRendererConfiguration(nativeComponent: { element, actions in
            recorder.native[element.id] = Entry(element: element, actions: actions)
            return nil
        })
        return OpenUIBlock(part: fixture.part, state: fixture.state, configuration: observing) {
            recorder.production.append($0)
            return .null
        }
    }

    private func eventually(_ condition: @MainActor () -> Bool) async throws {
        let clock = ContinuousClock(), deadline = ContinuousClock.now.advanced(by: .seconds(10))
        while !condition(), clock.now < deadline { try await Task.sleep(for: .milliseconds(20)) }
        try #require(condition(), "The original Motion evaluator did not reach the required tab selection.")
    }

    private func withHost<Content: View>(_ content: Content,
        operation: @MainActor (UIHostingController<Content>) async throws -> Void) async throws {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = try #require(scenes.first, "An actual original test-host scene is required.")
        let previous = scene.windows.first { $0.isKeyWindow }
        let window = UIWindow(windowScene: scene), host = UIHostingController(rootView: content)
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.loadViewIfNeeded()
        host.view.layoutIfNeeded()
        defer {
            host.view.endEditing(true)
            window.isHidden = true
            window.rootViewController = nil
            previous?.makeKey()
        }
        try await operation(host)
    }
}
#endif
