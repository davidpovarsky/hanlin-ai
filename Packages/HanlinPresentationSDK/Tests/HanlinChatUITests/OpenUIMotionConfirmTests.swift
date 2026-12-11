#if canImport(SwiftUI) && canImport(UIKit) && canImport(WebKit)
import Foundation
import SwiftUI
import Testing
import UIKit
import WebKit
import HanlinPresentationKit
@testable import HanlinRichUI

/// Uses the existing bundled evaluator and public native actions. Returning nil
/// from the observer leaves the original SlideToConfirm as the rendered view.
/// These cases prove action/state integration and disabled native projection;
/// physical drag, duplicate gestures, RTL, VoiceOver and Reduce Motion remain
/// separate native interaction obligations.
@Suite(.serialized)
@MainActor
struct OpenUIMotionConfirmTests {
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

    @Test(arguments: ["Confirm learning", "אישור סיום לימוד"])
    func publicConfirmationAndResetUseTheOriginalStateOwner(_ label: String) async throws {
        let fixture = try makeFixture(label: label)
        let recorder = Recorder()
        try await withHost(block(fixture, recorder: recorder)) { _ in
            try await eventually {
                entry("MotionConfirm", recorder)?.element.isEnabled == true
                    && fixture.state.values["$confirmed"] == .bool(false)
                    && entry("MotionCheck", recorder)?.element.properties["checked"] == .bool(false)
            }
            let confirm = try #require(entry("MotionConfirm", recorder))
            #expect(confirm.element.properties["label"] == .string(label))
            #expect(confirm.element.properties["hasAction"] == .bool(true))
            // This is the same public action facade used by the original
            // SlideToConfirm callback, not a synthetic drag or host effect.
            confirm.actions.performAction()
            try await eventually {
                fixture.state.values["$confirmed"] == .bool(true)
                    && entry("MotionCheck", recorder)?.element.properties["checked"] == .bool(true)
            }
            let reset = try #require(entry("Button", recorder))
            reset.actions.performAction()
            try await eventually {
                fixture.state.values["$confirmed"] == .bool(false)
                    && entry("MotionCheck", recorder)?.element.properties["checked"] == .bool(false)
            }
            let current = try #require(entry("MotionConfirm", recorder))
            current.actions.performAction()
            try await eventually {
                fixture.state.values["$confirmed"] == .bool(true)
                    && entry("MotionCheck", recorder)?.element.properties["checked"] == .bool(true)
            }
            #expect(recorder.production.isEmpty)
        }
    }

    @Test func streamingConfirmationRetainsDisabledOriginalProjection() async throws {
        let fixture = try makeFixture(label: "אישור סיום לימוד", complete: false)
        let recorder = Recorder()
        try await withHost(block(fixture, recorder: recorder)) { _ in
            try await eventually {
                entry("MotionConfirm", recorder)?.element.isEnabled == false
                    && fixture.state.values["$confirmed"] == .bool(false)
            }
            let confirm = try #require(entry("MotionConfirm", recorder))
            #expect(confirm.element.properties["label"] == .string("אישור סיום לימוד"))
            #expect(confirm.element.properties["hasAction"] == .bool(true))
            #expect(recorder.production.isEmpty)
            // Only disabled projection is claimed here. The original Node
            // runtime test separately attempts and rejects the streaming action.
        }
    }

    private func entry(_ type: String, _ recorder: Recorder) -> Entry? {
        recorder.native.values.first { $0.element.typeName == type }
    }

    private func makeFixture(label: String, complete: Bool = true) throws -> Fixture {
        let host = try OpenUICatalogs.host(appID: "openui-motion-confirm-tests",
                                          capabilities: ["original-host-actions"], motionV3: true)
        let identity = PresentationMessageIdentity(appID: host.appID, conversationID: UUID(), messageID: UUID())
        let profile = try ProfileResolver.resolve(host: host, conversationID: identity.conversationID,
            assignment: .init(conversationID: identity.conversationID, profile: host.defaultProfile))
        let state = MessageOpenUIStateStore(snapshot: .init(identity: identity, profile: profile, values: [:]))
        let wireLabel = String(decoding: try JSONEncoder().encode(label), as: UTF8.self)
        let source = """
        $confirmed = false
        confirm = MotionConfirm(\(wireLabel),@Set($confirmed,true))
        readback = MotionCheck($confirmed,"Current confirmation")
        reset = Button("Reset",@Reset($confirmed))
        root = Stack([confirm,readback,reset])
        """
        let part = MessageRichPart(id: "motion-confirm-part", identity: identity, streamOrder: 0,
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
        try #require(condition(), "The original Motion evaluator did not reach the required confirmation state.")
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
