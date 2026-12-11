#if canImport(SwiftUI) && canImport(UIKit) && canImport(WebKit)
import Foundation
import SwiftUI
import Testing
import UIKit
import WebKit
import HanlinPresentationKit
@testable import HanlinRichUI

/// Activates real image buttons and the original full-size inspector, then
/// changes the actual shared image data through original Set/Reset buttons.
/// Host-provided preview images use the existing public image provider.
/// Looping/threshold drags, preserved scroll position, zoom/pan, RTL, spoken
/// VoiceOver and actual system Reduce Motion still need physical evidence.
@Suite(.serialized)
@MainActor
struct OpenUIMotionLoopGalleryTests {
    @MainActor private final class Recorder {
        var production: [PresentationAction] = []
        var resolved: [String] = []
    }

    private struct Words {
        let cover: String
        let page: String
        let detail: String
        let replace: String
        let reset: String
    }

    private struct Fixture {
        let part: MessageRichPart
        let state: MessageOpenUIStateStore
        let initial: PresentationValue
        let replacement: PresentationValue
    }

    @Test(arguments: ["en", "he"])
    func originalLoadedPhotoInspectionAndSharedDataReset(_ locale: String) async throws {
        #expect(!(try OpenUICatalogs.motion()).componentNames.contains("MotionLoopGallery"))
        #expect(!(try OpenUICatalogs.motionV2()).componentNames.contains("MotionLoopGallery"))
        #expect((try OpenUICatalogs.motionV3()).componentNames.contains("MotionLoopGallery"))
        let words = words(locale), fixture = try makeFixture(locale: locale)
        let recorder = Recorder()
        let content = block(fixture, recorder: recorder)
            .environment(\.locale, Locale(identifier: locale))
            .environment(\.layoutDirection, locale == "he" ? .rightToLeft : .leftToRight)
        try await withHost(content) { host in
            let root = try #require(host.view.window)
            try await eventually {
                fixture.state.values["$photos"] == fixture.initial
                    && centeredPhoto(in: root, id: "cover", label: words.cover) != nil
                    && button(in: root, label: words.replace) != nil
            }
            let photo = try #require(centeredPhoto(in: root, id: "cover", label: words.cover))
            #expect(!photo.accessibilityTraits.contains(.notEnabled))
            try #require(photo.accessibilityActivate(), "The actual loaded image button must open the original inspector.")
            try await eventually {
                closeButton(in: root) != nil && inspectedPhoto(in: root, label: words.cover)
            }
            #expect(fixture.state.values["$photos"] == fixture.initial)
            #expect(fixture.state.values["$note"] == .string("keep"))
            try await closeInspection(in: root)

            // Use the genuine original action, not a fixture state setter.
            let replace = try #require(button(in: root, label: words.replace))
            try #require(replace.accessibilityActivate())
            try await eventually {
                fixture.state.values["$photos"] == fixture.replacement
                    && centeredPhoto(in: root, id: "detail", label: words.detail) != nil
            }
            #expect(centeredPhoto(in: root, id: "cover", label: words.cover) == nil)
            let replacement = try #require(centeredPhoto(in: root, id: "detail", label: words.detail))
            try #require(replacement.accessibilityActivate())
            try await eventually {
                closeButton(in: root) != nil && inspectedPhoto(in: root, label: words.detail)
            }
            try await closeInspection(in: root)

            let reset = try #require(button(in: root, label: words.reset))
            try #require(reset.accessibilityActivate())
            try await eventually {
                fixture.state.values["$photos"] == fixture.initial
                    && centeredPhoto(in: root, id: "cover", label: words.cover) != nil
            }
            #expect(fixture.state.values["$note"] == .string("keep"))
            #expect(recorder.resolved.contains("https://example.invalid/detail.png"))
            #expect(Set(recorder.resolved).isSubset(of: [
                "https://example.invalid/cover.png",
                "https://example.invalid/page.png",
                "https://example.invalid/detail.png",
            ]))
            #expect(recorder.production.isEmpty)
        }
    }

    @Test func streamingLoopGalleryCannotOpenInspectionOrChangeImageData() async throws {
        let words = words("he"), fixture = try makeFixture(locale: "he", complete: false)
        let recorder = Recorder()
        let content = block(fixture, recorder: recorder)
            .environment(\.locale, Locale(identifier: "he"))
            .environment(\.layoutDirection, .rightToLeft)
        try await withHost(content) { host in
            let root = try #require(host.view.window)
            try await eventually {
                fixture.state.values["$photos"] == fixture.initial
                    && centeredPhoto(in: root, id: "cover", label: words.cover)?
                        .accessibilityTraits.contains(.notEnabled) == true
                    && button(in: root, label: words.replace)?
                        .accessibilityTraits.contains(.notEnabled) == true
            }
            let photo = try #require(centeredPhoto(in: root, id: "cover", label: words.cover))
            _ = photo.accessibilityActivate()
            let replace = try #require(button(in: root, label: words.replace))
            _ = replace.accessibilityActivate()
            try await Task.sleep(for: .milliseconds(100))
            #expect(closeButton(in: root) == nil)
            #expect(!inspectedPhoto(in: root, label: words.cover))
            #expect(fixture.state.values["$photos"] == fixture.initial)
            #expect(fixture.state.values["$note"] == .string("keep"))
            #expect(centeredPhoto(in: root, id: "cover", label: words.cover)?
                .accessibilityTraits.contains(.notEnabled) == true)
            #expect(recorder.production.isEmpty)
        }
    }

    private func words(_ locale: String) -> Words {
        locale == "he"
            ? Words(cover: "כריכת הספר", page: "עמוד שני", detail: "פרט מוגדל",
                    replace: "החלפת גלריה", reset: "איפוס גלריה")
            : Words(cover: "Book cover", page: "Second page", detail: "Image detail",
                    replace: "Replace gallery", reset: "Reset gallery")
    }

    private func makeFixture(locale: String, complete: Bool = true) throws -> Fixture {
        let host = try OpenUICatalogs.host(appID: "openui-motion-loop-gallery-tests",
                                          capabilities: ["original-host-actions"], motionV3: true)
        let identity = PresentationMessageIdentity(appID: host.appID, conversationID: UUID(), messageID: UUID())
        let profile = try ProfileResolver.resolve(host: host, conversationID: identity.conversationID,
            assignment: .init(conversationID: identity.conversationID, profile: host.defaultProfile))
        let state = MessageOpenUIStateStore(snapshot: .init(identity: identity, profile: profile, values: [:]))
        let words = words(locale)
        let initial = [
            ["id": "cover", "src": "https://example.invalid/cover.png", "alt": words.cover],
            ["id": "page", "src": "https://example.invalid/page.png", "alt": words.page],
        ]
        let replacement = [
            ["id": "detail", "src": "https://example.invalid/detail.png", "alt": words.detail],
        ]
        func wire(_ value: Any) throws -> String {
            String(decoding: try JSONSerialization.data(withJSONObject: value, options: [.fragmentsAllowed, .sortedKeys]), as: UTF8.self)
        }
        func value(_ photos: [[String: String]]) -> PresentationValue {
            .array(photos.map { .object($0.mapValues { .string($0) }) })
        }
        let program = """
        $photos = \(try wire(initial))
        $note = "keep"
        gallery = MotionLoopGallery($photos,220)
        replace = Button(\(try wire(words.replace)),@Set($photos,\(try wire(replacement))))
        reset = Button(\(try wire(words.reset)),@Reset($photos))
        root = Stack([gallery,replace,reset])
        """
        let part = MessageRichPart(id: "motion-loop-gallery-part", identity: identity, streamOrder: 0,
            catalogVersions: state.profile.catalogs.map(\.reference),
            payload: .openUI(program: program, target: .swiftui), isComplete: complete)
        return Fixture(part: part, state: state, initial: value(initial), replacement: value(replacement))
    }

    private func block(_ fixture: Fixture, recorder: Recorder) -> OpenUIBlock {
        let configuration = OpenUIRendererConfiguration(policy: .localPreview, bundledPreviewImage: { source in
            recorder.resolved.append(source)
            switch source {
            case "https://example.invalid/cover.png": return Image(systemName: "book.closed.fill")
            case "https://example.invalid/page.png": return Image(systemName: "doc.text.fill")
            case "https://example.invalid/detail.png": return Image(systemName: "magnifyingglass")
            default: return nil
            }
        })
        return OpenUIBlock(part: fixture.part, state: fixture.state, configuration: configuration) {
            recorder.production.append($0)
            return .null
        }
    }

    private func identifier(_ object: NSObject) -> String? {
        (object as? any UIAccessibilityIdentification)?.accessibilityIdentifier
    }

    private func centeredPhoto(in view: UIView, id: String, label: String) -> NSObject? {
        guard let window = (view as? UIWindow) ?? view.window else { return nil }
        let screen = window.convert(window.bounds, to: window.screen.coordinateSpace)
        let matches = accessibilityObjects(in: view).filter {
            let frame = $0.accessibilityFrame
            return identifier($0) == "hanlin-depth-photo-" + id
                && $0.accessibilityLabel == label && $0.accessibilityTraits.contains(.button)
                && !frame.isEmpty && frame.intersects(screen)
                && frame.contains(CGPoint(x: screen.midX, y: frame.intersection(screen).midY))
        }
        // The original looping view has three real copies. Activate only its
        // unique center-visible copy, never an offscreen duplicate or a writer.
        return matches.count == 1 ? matches[0] : nil
    }

    private func closeButton(in view: UIView) -> NSObject? {
        let matches = accessibilityObjects(in: view).filter {
            identifier($0) == "openui-native-gallery-preview-close"
                && $0.accessibilityTraits.contains(.button)
        }
        return matches.count == 1 ? matches[0] : nil
    }

    private func inspectedPhoto(in view: UIView, label: String) -> Bool {
        accessibilityObjects(in: view).contains {
            identifier($0) == "openui-native-gallery-preview-image" && $0.accessibilityLabel == label
        }
    }

    private func closeInspection(in view: UIView) async throws {
        let close = try #require(closeButton(in: view))
        try #require(close.accessibilityActivate())
        try await eventually { closeButton(in: view) == nil }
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
        let deadline = ContinuousClock.now.advanced(by: .seconds(10))
        while !condition(), ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(20)) }
        try #require(condition(), "The original Loop Gallery did not expose the required native state.")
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
