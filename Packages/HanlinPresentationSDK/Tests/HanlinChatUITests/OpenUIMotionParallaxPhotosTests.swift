#if canImport(SwiftUI) && canImport(UIKit) && canImport(WebKit)
import Foundation
import SwiftUI
import Testing
import UIKit
import WebKit
import HanlinPresentationKit
@testable import HanlinRichUI

/// Uses the original OpenUI data owner, native page/photo buttons and inspector.
/// Same-URL metadata hydration must retire old inspection data; unavailable
/// controls must not start an inspection or change the original selection.
/// Scroll/depth pixels, physical gestures and spoken VoiceOver remain pending.
@Suite(.serialized)
@MainActor
struct OpenUIMotionParallaxPhotosTests {
    @MainActor private final class Recorder {
        var production: [PresentationAction] = []
        var resolved: [String] = []
    }

    private struct Words {
        let cover: String
        let page: String
        let updatedCover: String
        let updatedPage: String
        let recaption: String
        let reidentify: String
        let reset: String
    }

    private struct Fixture {
        let part: MessageRichPart
        let state: MessageOpenUIStateStore
        let initial: PresentationValue
        let recaptioned: PresentationValue
        let reidentified: PresentationValue
    }

    @Test(arguments: ["parallax", "layered"], ["en", "he"])
    func originalPhotoAndPageButtonsFollowSameURLSetAndReset(_ style: String, _ locale: String) async throws {
        #expect((try OpenUICatalogs.motionV2()).componentNames.contains("MotionParallaxPhotos"))
        #expect((try OpenUICatalogs.motionV3()).componentNames.contains("MotionParallaxPhotos"))
        let words = words(locale), fixture = try makeFixture(style: style, locale: locale)
        let recorder = Recorder()
        try await withHost(content(fixture, recorder: recorder, locale: locale)) { host in
            let root = try #require(host.view.window)
            try await eventually {
                fixture.state.values["$photos"] == fixture.initial
                    && pageButton(in: root, id: "cover", label: words.cover) != nil
                    && button(in: root, label: words.recaption) != nil
            }
            try await selectPage(in: root, id: "cover", label: words.cover)
            let initialPhoto = try #require(visiblePhoto(in: root, id: "cover", label: words.cover))
            try #require(initialPhoto.accessibilityActivate())
            try await eventually {
                closeButton(in: root) != nil && inspectedPhoto(in: root, label: words.cover)
            }
            try await closeInspection(in: root)

            // These are genuine original Set/Reset actions, not a fixture setter.
            let recaption = try #require(button(in: root, label: words.recaption))
            try #require(recaption.accessibilityActivate())
            try await eventually {
                fixture.state.values["$photos"] == fixture.recaptioned
                    && pageButton(in: root, id: "cover", label: words.updatedCover) != nil
            }
            try await selectPage(in: root, id: "page", label: words.updatedPage)
            let updatedPhoto = try #require(visiblePhoto(in: root, id: "page", label: words.updatedPage))
            try #require(updatedPhoto.accessibilityActivate())
            try await eventually {
                closeButton(in: root) != nil && inspectedPhoto(in: root, label: words.updatedPage)
            }
            #expect(!inspectedPhoto(in: root, label: words.page))
            try await closeInspection(in: root)

            let reidentify = try #require(button(in: root, label: words.reidentify))
            try #require(reidentify.accessibilityActivate())
            try await eventually {
                fixture.state.values["$photos"] == fixture.reidentified
                    && pageButton(in: root, id: "rebound-cover", label: words.updatedCover) != nil
                    && pageButton(in: root, id: "cover", label: words.updatedCover) == nil
            }
            try await selectPage(in: root, id: "rebound-cover", label: words.updatedCover)
            let reboundPhoto = try #require(visiblePhoto(in: root, id: "rebound-cover", label: words.updatedCover))
            try #require(reboundPhoto.accessibilityActivate())
            try await eventually {
                closeButton(in: root) != nil && inspectedPhoto(in: root, label: words.updatedCover)
            }
            try await closeInspection(in: root)

            let reset = try #require(button(in: root, label: words.reset))
            try #require(reset.accessibilityActivate())
            try await eventually {
                fixture.state.values["$photos"] == fixture.initial
                    && pageButton(in: root, id: "cover", label: words.cover) != nil
                    && pageButton(in: root, id: "rebound-cover", label: words.updatedCover) == nil
            }
            try await selectPage(in: root, id: "cover", label: words.cover)
            #expect(fixture.state.values["$note"] == .string("keep"))
            #expect(Set(recorder.resolved).isSubset(of: [
                "https://example.invalid/cover.png", "https://example.invalid/page.png",
            ]))
            #expect(recorder.production.isEmpty)
        }
    }

    @Test(arguments: ["parallax", "layered"])
    func originalMetadataHydrationRetiresOpenInspectorAndDetachedControls(_ style: String) async throws {
        let locale = "he", words = words(locale)
        let fixture = try makeFixture(style: style, locale: locale), recorder = Recorder()
        try await withHost(content(fixture, recorder: recorder, locale: locale)) { host in
            let root = try #require(host.view.window)
            try await eventually { pageButton(in: root, id: "cover", label: words.cover) != nil }
            try await selectPage(in: root, id: "cover", label: words.cover)
            let oldPhoto = try #require(visiblePhoto(in: root, id: "cover", label: words.cover))
            let oldPage = try #require(pageButton(in: root, id: "cover", label: words.cover))
            try #require(oldPhoto.accessibilityActivate())
            try await eventually {
                closeButton(in: root) != nil && inspectedPhoto(in: root, label: words.cover)
            }

            // The existing public message store is the real host hydration seam.
            // Both URLs remain byte-identical; only IDs/captions change.
            fixture.state.merge(["$photos": fixture.reidentified])
            try await eventually {
                fixture.state.values["$photos"] == fixture.reidentified
                    && closeButton(in: root) == nil
                    && !inspectedPhoto(in: root, label: words.cover)
                    && pageButton(in: root, id: "rebound-page", label: words.updatedPage) != nil
                    && pageButton(in: root, id: "cover", label: words.cover) == nil
            }
            try await selectPage(in: root, id: "rebound-page", label: words.updatedPage)
            _ = oldPhoto.accessibilityActivate()
            _ = oldPage.accessibilityActivate()
            try await Task.sleep(for: .milliseconds(100))
            #expect(closeButton(in: root) == nil)
            #expect(pageButton(in: root, id: "rebound-page", label: words.updatedPage)?
                .accessibilityTraits.contains(.selected) == true)
            #expect(fixture.state.values["$photos"] == fixture.reidentified)
            #expect(fixture.state.values["$note"] == .string("keep"))

            let currentPhoto = try #require(visiblePhoto(in: root, id: "rebound-page", label: words.updatedPage))
            try #require(currentPhoto.accessibilityActivate())
            try await eventually {
                closeButton(in: root) != nil && inspectedPhoto(in: root, label: words.updatedPage)
            }
            try await closeInspection(in: root)
            #expect(recorder.production.isEmpty)
        }
    }

    @Test(arguments: ["parallax", "layered"])
    func incompleteOriginalPhotosAndPageControlsRefuseActivationWithoutReplay(_ style: String) async throws {
        let locale = "he", words = words(locale)
        let fixture = try makeFixture(style: style, locale: locale, complete: false), recorder = Recorder()
        try await withHost(content(fixture, recorder: recorder, locale: locale)) { host in
            let root = try #require(host.view.window)
            try await eventually {
                fixture.state.values["$photos"] == fixture.initial
                    && pageButton(in: root, id: "page", label: words.page)?
                        .accessibilityTraits.contains(.notEnabled) == true
                    && (visiblePhoto(in: root, id: "cover", label: words.cover)
                        ?? visiblePhoto(in: root, id: "page", label: words.page))?
                        .accessibilityTraits.contains(.notEnabled) == true
                    && pageButton(in: root, id: "cover", label: words.cover)?
                        .accessibilityTraits.contains(.notEnabled) == true
                    && selectedOriginalPages(in: root, words: words).count == 1
                    && button(in: root, label: words.recaption)?
                        .accessibilityTraits.contains(.notEnabled) == true
            }
            // Keep the original RTL carousel's actual initial position; do not
            // assume that the first source item is the first visible native card.
            let selectedBefore = selectedOriginalPages(in: root, words: words)
            let photo = try #require(visiblePhoto(in: root, id: "cover", label: words.cover)
                ?? visiblePhoto(in: root, id: "page", label: words.page))
            let chooseCover = selectedBefore.first != "cover"
            let page = try #require(pageButton(in: root, id: chooseCover ? "cover" : "page",
                                              label: chooseCover ? words.cover : words.page))
            let recaption = try #require(button(in: root, label: words.recaption))
            _ = photo.accessibilityActivate()
            _ = page.accessibilityActivate()
            _ = recaption.accessibilityActivate()
            try await Task.sleep(for: .milliseconds(100))
            #expect(closeButton(in: root) == nil)
            #expect(selectedOriginalPages(in: root, words: words) == selectedBefore)
            #expect(fixture.state.values["$photos"] == fixture.initial)

            host.rootView = content(fixture, recorder: recorder, locale: locale, complete: true)
            host.view.layoutIfNeeded()
            try await eventually {
                pageButton(in: root, id: "page", label: words.page)?
                    .accessibilityTraits.contains(.notEnabled) == false
                    && button(in: root, label: words.recaption)?
                        .accessibilityTraits.contains(.notEnabled) == false
            }
            #expect(closeButton(in: root) == nil)
            #expect(fixture.state.values["$photos"] == fixture.initial)
            try await selectPage(in: root, id: "page", label: words.page)
            let enabledPhoto = try #require(visiblePhoto(in: root, id: "page", label: words.page))
            try #require(enabledPhoto.accessibilityActivate())
            try await eventually {
                closeButton(in: root) != nil && inspectedPhoto(in: root, label: words.page)
            }
            try await closeInspection(in: root)
            #expect(fixture.state.values["$note"] == .string("keep"))
            #expect(recorder.production.isEmpty)
        }
    }

    private func words(_ locale: String) -> Words {
        locale == "he"
            ? Words(cover: "כריכת הספר", page: "עמוד שני", updatedCover: "כריכה מעודכנת", updatedPage: "עמוד מעודכן",
                    recaption: "עדכון כיתובים", reidentify: "עדכון מזהים", reset: "איפוס תמונות")
            : Words(cover: "Book cover", page: "Second page", updatedCover: "Updated cover", updatedPage: "Updated page",
                    recaption: "Update captions", reidentify: "Update IDs", reset: "Reset photos")
    }

    private func makeFixture(style: String, locale: String, complete: Bool = true) throws -> Fixture {
        let host = try OpenUICatalogs.host(appID: "openui-motion-parallax-photos-tests",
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
        let recaptioned = [
            ["id": "cover", "src": "https://example.invalid/cover.png", "alt": words.updatedCover],
            ["id": "page", "src": "https://example.invalid/page.png", "alt": words.updatedPage],
        ]
        let reidentified = [
            ["id": "rebound-cover", "src": "https://example.invalid/cover.png", "alt": words.updatedCover],
            ["id": "rebound-page", "src": "https://example.invalid/page.png", "alt": words.updatedPage],
        ]
        func wire(_ value: Any) throws -> String {
            String(decoding: try JSONSerialization.data(withJSONObject: value,
                options: [.fragmentsAllowed, .sortedKeys]), as: UTF8.self)
        }
        func value(_ photos: [[String: String]]) -> PresentationValue {
            .array(photos.map { .object($0.mapValues { .string($0) }) })
        }
        let program = """
        $photos = \(try wire(initial))
        $note = "keep"
        gallery = MotionParallaxPhotos($photos,220,\(try wire(style)))
        caption = Button(\(try wire(words.recaption)),@Set($photos,\(try wire(recaptioned))))
        identity = Button(\(try wire(words.reidentify)),@Set($photos,\(try wire(reidentified))))
        reset = Button(\(try wire(words.reset)),@Reset($photos))
        root = Stack([gallery,caption,identity,reset])
        """
        let part = MessageRichPart(id: "motion-parallax-photos-part", identity: identity, streamOrder: 0,
            catalogVersions: state.profile.catalogs.map(\.reference),
            payload: .openUI(program: program, target: .swiftui), isComplete: complete)
        return Fixture(part: part, state: state, initial: value(initial),
                       recaptioned: value(recaptioned), reidentified: value(reidentified))
    }

    private func content(_ fixture: Fixture, recorder: Recorder, locale: String,
                         complete: Bool? = nil) -> AnyView {
        let configuration = OpenUIRendererConfiguration(policy: .localPreview, bundledPreviewImage: { source in
            recorder.resolved.append(source)
            switch source {
            case "https://example.invalid/cover.png": return Image(systemName: "book.closed.fill")
            case "https://example.invalid/page.png": return Image(systemName: "doc.text.fill")
            default: return nil
            }
        })
        let original = fixture.part
        let part = MessageRichPart(id: original.id, identity: original.identity, streamOrder: original.streamOrder,
            catalogVersions: original.catalogVersions, payload: original.payload,
            isComplete: complete ?? original.isComplete)
        return AnyView(OpenUIBlock(part: part, state: fixture.state, configuration: configuration) {
            recorder.production.append($0)
            return .null
        }.environment(\.locale, Locale(identifier: locale))
            .environment(\.layoutDirection, locale == "he" ? .rightToLeft : .leftToRight))
    }

    private func identifier(_ object: NSObject) -> String? {
        (object as? any UIAccessibilityIdentification)?.accessibilityIdentifier
    }

    private func pageButton(in view: UIView, id: String, label: String) -> NSObject? {
        let matches = accessibilityObjects(in: view).filter {
            identifier($0) == "hanlin-depth-select-" + id && $0.accessibilityLabel == label
                && $0.accessibilityTraits.contains(.button)
        }
        return matches.count == 1 ? matches[0] : nil
    }

    private func selectedOriginalPages(in view: UIView, words: Words) -> [String] {
        ["cover", "page"].filter { id in
            pageButton(in: view, id: id, label: id == "cover" ? words.cover : words.page)?
                .accessibilityTraits.contains(.selected) == true
        }
    }

    private func visiblePhoto(in view: UIView, id: String, label: String) -> NSObject? {
        guard let window = (view as? UIWindow) ?? view.window else { return nil }
        let screen = window.convert(window.bounds, to: window.screen.coordinateSpace)
        let matches = accessibilityObjects(in: view).filter {
            let frame = $0.accessibilityFrame
            return identifier($0) == "hanlin-depth-photo-" + id && $0.accessibilityLabel == label
                && $0.accessibilityTraits.contains(.button) && !frame.isEmpty && frame.intersects(screen)
                && frame.contains(CGPoint(x: screen.midX, y: frame.intersection(screen).midY))
        }
        return matches.count == 1 ? matches[0] : nil
    }

    private func selectPage(in view: UIView, id: String, label: String) async throws {
        try await eventually {
            pageButton(in: view, id: id, label: label)?.accessibilityTraits.contains(.notEnabled) == false
        }
        let page = try #require(pageButton(in: view, id: id, label: label))
        try #require(page.accessibilityActivate(), "The original native page button must choose this photo.")
        try await eventually {
            pageButton(in: view, id: id, label: label)?.accessibilityTraits.contains(.selected) == true
                && visiblePhoto(in: view, id: id, label: label)?
                    .accessibilityTraits.contains(.notEnabled) == false
        }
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

    // Same public UIKit accessibility and foreground-host fixture used by the
    // original Motion tests. Missing/ambiguous real controls fail without a writer.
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

    private func button(in view: UIView, label: String) -> NSObject? {
        let matches = accessibilityObjects(in: view).filter {
            $0.accessibilityLabel == label && $0.accessibilityTraits.contains(.button)
        }
        return matches.count == 1 ? matches[0] : nil
    }

    private func eventually(_ condition: @MainActor () -> Bool) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(10))
        while !condition(), ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(20)) }
        try #require(condition(), "The original Parallax Photos did not expose the required native state.")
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
