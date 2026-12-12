#if canImport(SwiftUI) && canImport(UIKit) && canImport(WebKit)
import Foundation
import SwiftUI
import Testing
import UIKit
import WebKit
import HanlinPresentationKit
@testable import HanlinRichUI

/// Uses the original native Study Card button and the original message owner.
/// Consecutive activations deliberately do not yield to a new SwiftUI body.
/// The observer records real shared-state changes; it never writes a test value.
@Suite(.serialized)
@MainActor
struct OpenUIMotionStudyCardTests {
    @MainActor private final class Recorder {
        var production: [PresentationAction] = []
        var flippedChanges: [Bool] = []

        func observe(_ snapshot: MessagePresentationSnapshot) {
            guard let value = snapshot.values["$flipped"]?.bool,
                  flippedChanges.last != value else { return }
            flippedChanges.append(value)
        }
    }

    private struct Words {
        let front: String
        let back: String
        let otherFront: String
        let otherBack: String
        let reset: String
        let reveal: String
    }

    private struct Fixture {
        let part: MessageRichPart
        let state: MessageOpenUIStateStore
    }

    @Test(arguments: ["en", "he"])
    func consecutiveOriginalActivationsReadThePendingBoolean(_ locale: String) async throws {
        let fixture = try makeFixture(locale: locale), recorder = Recorder(), words = words(locale)
        fixture.state.onChange = { recorder.observe($0) }
        defer { fixture.state.onChange = nil }
        try await withHost(content(fixture, recorder: recorder, locale: locale)) { host in
            let root = try #require(host.view.window)
            try await eventually {
                fixture.state.values["$flipped"] == .bool(false)
                    && fixture.state.values["$other"] == .bool(false)
                    && studyButton(in: root, label: words.front)?
                        .accessibilityTraits.contains(.notEnabled) == false
            }

            // The same actual native button receives two activations in this
            // MainActor turn. No await, forced view refresh or fixture writer
            // can substitute a newer rendered Boolean between the calls.
            let first = try #require(studyButton(in: root, label: words.front))
            let doubleStart = recorder.flippedChanges.count
            try #require(first.accessibilityActivate())
            try #require(first.accessibilityActivate())
            try await eventually {
                Array(recorder.flippedChanges.dropFirst(doubleStart)) == [true, false]
                    && fixture.state.values["$flipped"] == .bool(false)
                    && studyButton(in: root, label: words.front) != nil
            }

            let current = try #require(studyButton(in: root, label: words.front))
            let tripleStart = recorder.flippedChanges.count
            try #require(current.accessibilityActivate())
            try #require(current.accessibilityActivate())
            try #require(current.accessibilityActivate())
            try await eventually {
                Array(recorder.flippedChanges.dropFirst(tripleStart)) == [true, false, true]
                    && fixture.state.values["$flipped"] == .bool(true)
                    && studyButton(in: root, label: words.back) != nil
            }
            #expect(fixture.state.values["$other"] == .bool(false))
            #expect(fixture.state.values["$note"] == .string("keep"))
            #expect(recorder.production.isEmpty)
        }
    }

    @Test(arguments: ["en", "he"])
    func originalSetResetAndSnapshotRestoreKeepTheOtherCardIndependent(_ locale: String) async throws {
        let words = words(locale), recorder = Recorder()
        let fixture = try makeFixture(locale: locale)
        var saved: MessagePresentationSnapshot?
        try await withHost(content(fixture, recorder: recorder, locale: locale)) { host in
            let root = try #require(host.view.window)
            try await eventually {
                fixture.state.values["$flipped"] == .bool(false)
                    && studyButton(in: root, label: words.front) != nil
                    && button(in: root, label: words.reveal) != nil
            }

            let reveal = try #require(button(in: root, label: words.reveal))
            try #require(reveal.accessibilityActivate())
            try await eventually {
                fixture.state.values["$flipped"] == .bool(true)
                    && studyButton(in: root, label: words.back) != nil
            }
            #expect(fixture.state.values["$other"] == .bool(false))
            let reset = try #require(button(in: root, label: words.reset))
            try #require(reset.accessibilityActivate())
            try await eventually {
                fixture.state.values["$flipped"] == .bool(false)
                    && studyButton(in: root, label: words.front) != nil
            }

            // The second real field has its own original reactive target.
            let other = try #require(studyButton(in: root, label: words.otherFront))
            try #require(other.accessibilityActivate())
            try await eventually {
                fixture.state.values["$other"] == .bool(true)
                    && studyButton(in: root, label: words.otherBack) != nil
            }
            #expect(fixture.state.values["$flipped"] == .bool(false))
            let primary = try #require(studyButton(in: root, label: words.front))
            try #require(primary.accessibilityActivate())
            try await eventually {
                fixture.state.values["$flipped"] == .bool(true)
                    && studyButton(in: root, label: words.back) != nil
            }
            saved = fixture.state.snapshot
        }

        // Rehydrate the same original message identity/profile through its
        // existing snapshot initializer, not a replacement field-value owner.
        let savedSnapshot = try #require(saved)
        let restored = try makeFixture(locale: locale, snapshot: savedSnapshot)
        try await withHost(content(restored, recorder: recorder, locale: locale)) { host in
            let root = try #require(host.view.window)
            try await eventually {
                restored.state.values["$flipped"] == .bool(true)
                    && restored.state.values["$other"] == .bool(true)
                    && studyButton(in: root, label: words.back) != nil
                    && studyButton(in: root, label: words.otherBack) != nil
            }
            let reset = try #require(button(in: root, label: words.reset))
            try #require(reset.accessibilityActivate())
            try await eventually {
                restored.state.values["$flipped"] == .bool(false)
                    && studyButton(in: root, label: words.front) != nil
            }
            #expect(restored.state.values["$other"] == .bool(true))
            #expect(restored.state.values["$note"] == .string("keep"))
            #expect(recorder.production.isEmpty)
        }
    }

    @Test(arguments: ["en", "he"])
    func incompleteOriginalCardRejectsActivationAndDoesNotReplayOnCompletion(_ locale: String) async throws {
        let words = words(locale), fixture = try makeFixture(locale: locale, complete: false)
        let recorder = Recorder()
        try await withHost(content(fixture, recorder: recorder, locale: locale)) { host in
            let root = try #require(host.view.window)
            try await eventually {
                fixture.state.values["$flipped"] == .bool(false)
                    && studyButton(in: root, label: words.front)?
                        .accessibilityTraits.contains(.notEnabled) == true
                    && button(in: root, label: words.reveal)?
                        .accessibilityTraits.contains(.notEnabled) == true
            }
            let unavailable = try #require(studyButton(in: root, label: words.front))
            let reveal = try #require(button(in: root, label: words.reveal))
            _ = unavailable.accessibilityActivate()
            _ = unavailable.accessibilityActivate()
            _ = reveal.accessibilityActivate()
            try await Task.sleep(for: .milliseconds(100))
            #expect(fixture.state.values["$flipped"] == .bool(false))
            #expect(studyButton(in: root, label: words.front) != nil)

            host.rootView = content(fixture, recorder: recorder, locale: locale, complete: true)
            host.view.layoutIfNeeded()
            try await eventually {
                studyButton(in: root, label: words.front)?
                    .accessibilityTraits.contains(.notEnabled) == false
                    && button(in: root, label: words.reveal)?
                        .accessibilityTraits.contains(.notEnabled) == false
            }
            #expect(fixture.state.values["$flipped"] == .bool(false))
            let current = try #require(studyButton(in: root, label: words.front))
            try #require(current.accessibilityActivate())
            try await eventually {
                fixture.state.values["$flipped"] == .bool(true)
                    && studyButton(in: root, label: words.back) != nil
            }
            #expect(fixture.state.values["$other"] == .bool(false))
            #expect(fixture.state.values["$note"] == .string("keep"))
            #expect(recorder.production.isEmpty)
        }
    }

    private func words(_ locale: String) -> Words {
        locale == "he"
            ? Words(front: "מהו הערך הראשון?", back: "הערך הראשון הוא אחד.",
                    otherFront: "מהו הערך השני?", otherBack: "הערך השני הוא שניים.",
                    reset: "איפוס הכרטיס הראשון", reveal: "חשיפת התשובה הראשונה")
            : Words(front: "What is the first value?", back: "The first value is one.",
                    otherFront: "What is the second value?", otherBack: "The second value is two.",
                    reset: "Reset first card", reveal: "Reveal first answer")
    }

    private func makeFixture(locale: String, complete: Bool = true,
                             snapshot: MessagePresentationSnapshot? = nil) throws -> Fixture {
        let host = try OpenUICatalogs.host(appID: "openui-motion-study-card-tests",
                                          capabilities: ["original-host-actions"], motionV3: true)
        let identity = snapshot?.identity
            ?? PresentationMessageIdentity(appID: host.appID, conversationID: UUID(), messageID: UUID())
        let profile = try snapshot?.profile ?? ProfileResolver.resolve(host: host,
            conversationID: identity.conversationID,
            assignment: .init(conversationID: identity.conversationID, profile: host.defaultProfile))
        let state = MessageOpenUIStateStore(snapshot: snapshot
            ?? .init(identity: identity, profile: profile, values: [:]))
        let words = words(locale)
        func wire(_ value: String) throws -> String {
            String(decoding: try JSONEncoder().encode(value), as: UTF8.self)
        }
        let program = """
        $flipped = false
        $other = false
        $note = "keep"
        primary = MotionStudyCard("primary",\(try wire(words.front)),\(try wire(words.back)),$flipped)
        secondary = MotionStudyCard("secondary",\(try wire(words.otherFront)),\(try wire(words.otherBack)),$other)
        reveal = Button(\(try wire(words.reveal)),@Set($flipped,true))
        reset = Button(\(try wire(words.reset)),@Reset($flipped))
        root = Stack([primary,secondary,reveal,reset])
        """
        let part = MessageRichPart(id: "motion-study-card-part", identity: identity, streamOrder: 0,
            catalogVersions: state.profile.catalogs.map(\.reference),
            payload: .openUI(program: program, target: .swiftui), isComplete: complete)
        return Fixture(part: part, state: state)
    }

    private func content(_ fixture: Fixture, recorder: Recorder, locale: String,
                         complete: Bool? = nil) -> AnyView {
        let original = fixture.part
        let part = MessageRichPart(id: original.id, identity: original.identity, streamOrder: original.streamOrder,
            catalogVersions: original.catalogVersions, payload: original.payload,
            isComplete: complete ?? original.isComplete)
        return AnyView(OpenUIBlock(part: part, state: fixture.state,
                                   configuration: .init(policy: .localPreview)) {
            recorder.production.append($0)
            return .null
        }.environment(\.locale, Locale(identifier: locale))
            .environment(\.layoutDirection, locale == "he" ? .rightToLeft : .leftToRight))
    }

    private func identifier(_ object: NSObject) -> String? {
        (object as? any UIAccessibilityIdentification)?.accessibilityIdentifier
    }

    private func studyButton(in view: UIView, label: String) -> NSObject? {
        let matches = accessibilityObjects(in: view).filter {
            identifier($0) == "hanlin-study-card" && $0.accessibilityLabel == label
                && $0.accessibilityTraits.contains(.button)
        }
        return matches.count == 1 ? matches[0] : nil
    }

    private func button(in view: UIView, label: String) -> NSObject? {
        let matches = accessibilityObjects(in: view).filter {
            $0.accessibilityLabel == label && $0.accessibilityTraits.contains(.button)
        }
        return matches.count == 1 ? matches[0] : nil
    }

    // The existing original hosted Motion fixture uses these public UIKit
    // container APIs. Missing/ambiguous native controls fail without a setter.
    private func accessibilityObjects(in view: UIView) -> [NSObject] {
        var visited: Set<ObjectIdentifier> = []
        var objects: [NSObject] = []
        func visit(_ object: NSObject) {
            guard visited.insert(ObjectIdentifier(object)).inserted else { return }
            objects.append(object)
            if let view = object as? UIView { for child in view.subviews { visit(child) } }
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
        let deadline = ContinuousClock.now.advanced(by: .seconds(10))
        while !condition(), ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(20)) }
        try #require(condition(), "The original Study Card did not expose the required native state.")
    }

    private func withHost(_ content: AnyView,
        operation: @MainActor (UIHostingController<AnyView>) async throws -> Void) async throws {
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
