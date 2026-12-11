#if canImport(SwiftUI) && canImport(UIKit) && canImport(WebKit)
import Foundation
import SwiftUI
import Testing
import UIKit
import WebKit
import HanlinPresentationKit
@testable import HanlinRichUI

/// Uses the original SlideToConfirm accessibility action and shared message
/// state. Motion nodes bypass the optional custom-component observer.
/// Physical drags, gesture visuals, RTL, spoken VoiceOver and Reduce Motion
/// remain separate native interaction obligations.
@Suite(.serialized)
@MainActor
struct OpenUIMotionConfirmTests {
    @MainActor private final class Recorder {
        var production: [PresentationAction] = []
    }

    private struct Fixture {
        let part: MessageRichPart
        let state: MessageOpenUIStateStore
    }

    @Test(arguments: ["Confirm learning", "אישור סיום לימוד"])
    func publicConfirmationAndResetUseTheOriginalStateOwner(_ label: String) async throws {
        let locale = label == "אישור סיום לימוד" ? "he" : "en"
        let fixture = try makeFixture(label: label)
        let recorder = Recorder()
        let content = block(fixture, recorder: recorder)
            .environment(\.locale, Locale(identifier: locale))
            .environment(\.layoutDirection, locale == "he" ? .rightToLeft : .leftToRight)
        try await withHost(content) { host in
            try await eventually {
                fixture.state.values["$confirmed"] == .bool(false)
                    && button(in: host.view, label: label) != nil
                    && button(in: host.view, label: "Reset") != nil
            }
            let confirm = try #require(button(in: host.view, label: label))
            #expect(!confirm.accessibilityTraits.contains(.notEnabled))
            #expect(confirm.accessibilityFrame.width > 0 && confirm.accessibilityFrame.height > 0)
            // SlideToConfirm's own public accessibility action calls its
            // original confirm(nil), which invokes the actual adapter callback.
            try #require(confirm.accessibilityActivate(), "The original confirmation action must activate.")
            try await eventually { fixture.state.values["$confirmed"] == .bool(true) }
            let reset = try #require(button(in: host.view, label: "Reset"))
            try #require(reset.accessibilityActivate(), "The original external Reset button must activate.")
            try await eventually { fixture.state.values["$confirmed"] == .bool(false) }
            // Reset changes the shared field. The original component separately
            // resets its own confirmed gesture state after its existing 1.5s.
            // Respect that behavior instead of bypassing it with a direct writer.
            try await Task.sleep(for: .seconds(2))
            let current = try #require(button(in: host.view, label: label))
            try #require(current.accessibilityActivate())
            try await eventually { fixture.state.values["$confirmed"] == .bool(true) }
            #expect(recorder.production.isEmpty)
        }
    }

    @Test func streamingConfirmationRetainsDisabledOriginalProjection() async throws {
        let label = "אישור סיום לימוד"
        let fixture = try makeFixture(label: label, complete: false)
        let recorder = Recorder()
        let content = block(fixture, recorder: recorder)
            .environment(\.locale, Locale(identifier: "he"))
            .environment(\.layoutDirection, .rightToLeft)
        try await withHost(content) { host in
            try await eventually {
                button(in: host.view, label: label)?.accessibilityTraits.contains(.notEnabled) == true
                    && fixture.state.values["$confirmed"] == .bool(false)
            }
            let confirm = try #require(button(in: host.view, label: label))
            #expect(confirm.accessibilityFrame.width > 0 && confirm.accessibilityFrame.height > 0)
            _ = confirm.accessibilityActivate()
            try await Task.sleep(for: .milliseconds(100))
            #expect(fixture.state.values["$confirmed"] == .bool(false))
            #expect(button(in: host.view, label: label)?.accessibilityTraits.contains(.notEnabled) == true)
            #expect(recorder.production.isEmpty)
            // This observes the genuine disabled action and owner. Physical
            // streaming drags and their visual state remain separate evidence.
        }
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

    private func eventually(_ condition: @MainActor () -> Bool) async throws {
        let clock = ContinuousClock(), deadline = ContinuousClock.now.advanced(by: .seconds(10))
        while !condition(), clock.now < deadline { try await Task.sleep(for: .milliseconds(20)) }
        try #require(condition(), "The original Motion evaluator did not reach the required confirmation state.")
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
