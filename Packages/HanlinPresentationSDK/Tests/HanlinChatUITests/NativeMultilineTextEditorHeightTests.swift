#if canImport(UIKit)
import SwiftUI
import Testing
import UIKit
@testable import HanlinChatUI

/// The height is kept outside SwiftUI's sight on purpose: publishing it must not
/// cause the update that would hide a lost measurement.
@MainActor
@Suite("Composer height follows its width", .serialized)
struct NativeMultilineTextEditorHeightTests {
    private final class Box { var height: CGFloat = 36 }

    private func withEditor(_ text: String, width: CGFloat,
                            _ body: (UIViewController, Box) async throws -> Void) async throws {
        let box = Box()
        let draft = HanlinComposerDraft(text: text)
        let editor = NativeMultilineTextEditor(
            text: Binding(get: { draft.text }, set: { draft.text = $0 }),
            textHeight: Binding(get: { box.height }, set: { box.height = $0 }),
            minHeight: 36, maxHeight: 400,
            readCurrentTextState: { draft.snapshot })
        let host = UIHostingController(rootView: editor)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: width, height: 200))
        window.rootViewController = host
        window.isHidden = false
        defer {
            window.isHidden = true
            window.rootViewController = nil
        }
        host.view.layoutIfNeeded()
        try await body(host, box)
    }

    private func resize(_ host: UIViewController, to width: CGFloat) {
        host.view.frame.size.width = width
        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()
    }

    private func settle(until done: () -> Bool) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(2))
        while !done(), ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
    }

    @Test("A quotation present at opening is measured even when the first layout changes the width")
    func widthChangeBeforeTheHeightIsPublished() async throws {
        try await withEditor("בראשית א׳:ג׳\n\n> אור", width: 320) { host, box in
            // Same turn: the height still waiting belongs to the old width.
            resize(host, to: 280)
            try await settle { box.height > 60 }
            #expect(box.height > 60, "three lines, not one: \(box.height)")
        }
    }

    @Test("Text that wraps more after a later resize gets a higher box")
    func laterWidthChange() async throws {
        try await withEditor(String(repeating: "מילה ", count: 20), width: 390) { host, box in
            try await settle { box.height > 36 }
            try await Task.sleep(for: .milliseconds(100))
            let wide = box.height
            resize(host, to: 180)
            try await settle { box.height > wide + 10 }
            #expect(box.height > wide + 10, "wide \(wide), narrow \(box.height)")
        }
    }
}
#endif
