#if canImport(UIKit)
import Foundation
import SwiftUI
import Testing
import UIKit
import UniformTypeIdentifiers
@testable import HanlinChatUI

@MainActor
@Suite("Original native composer clipboard paste", .serialized)
struct NativeMultilineTextEditorPasteTests {
    @Test("URL text without a file handler replaces the actual selection and updates the shared draft",
          arguments: ["https://example.com/hanlin?q=chat", "file:///tmp/hanlin-paste-reference.txt"])
    func urlTextWithoutFileHandlerUsesNativePaste(_ address: String) async throws {
        let url = try #require(URL(string: address))
        let initial = "שלום 👋 replace סוף"
        let range = (initial as NSString).range(of: "replace")
        let expected = (initial as NSString).replacingCharacters(in: range, with: address)

        try await withNativeEditor(text: initial) { view, draft in
            UIPasteboard.general.items = [[
                UTType.url.identifier: url,
                UTType.utf8PlainText.identifier: address
            ]]
            #expect(UIPasteboard.general.url == url)
            #expect(UIPasteboard.general.hasStrings)
            view.selectedRange = range

            view.paste(nil)

            try await waitUntil { view.text == expected && draft.text == expected }
            #expect(view.text == expected)
            #expect(draft.text == expected)
            #expect(view.selectedRange == NSRange(
                location: range.location + (address as NSString).length, length: 0))
        }
    }

    @Test("Registered URL handlers retain attachment ownership without also inserting text",
          arguments: ["https://example.com/hanlin?q=chat", "file:///tmp/hanlin-paste-reference.txt"])
    func registeredURLHandlerReceivesOriginalURL(_ address: String) async throws {
        let url = try #require(URL(string: address))
        var received: [URL] = []
        try await withNativeEditor(text: "existing draft", onPasteFile: { received.append($0) }) { view, draft in
            UIPasteboard.general.items = [[
                UTType.url.identifier: url,
                UTType.utf8PlainText.identifier: address
            ]]
            view.paste(nil)

            #expect(received == [url])
            #expect(view.text == "existing draft")
            #expect(draft.text == "existing draft")
        }
    }

    @Test("Ordinary multiline Hebrew text keeps the native replacement and draft binding")
    func plainTextStillUsesNativePaste() async throws {
        let pasted = "שלום 👋\nEnglish $5 and $x^2$"
        try await withNativeEditor(text: "old selection") { view, draft in
            UIPasteboard.general.string = pasted
            view.selectedRange = NSRange(location: 0, length: (view.text as NSString).length)

            view.paste(nil)

            try await waitUntil { view.text == pasted && draft.text == pasted }
            #expect(view.text == pasted)
            #expect(draft.text == pasted)
        }
    }

    @Test("Registered image handlers still receive the image once without editing the draft")
    func registeredImageHandlerRemainsAuthoritative() async throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: 3, height: 2), format: format).image { context in
            UIColor.systemBlue.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 3, height: 2))
        }
        var received: [UIImage] = []
        var files: [URL] = []
        try await withNativeEditor(text: "keep image draft",
                                   onPasteImage: { received.append($0) },
                                   onPasteFile: { files.append($0) }) { view, draft in
            UIPasteboard.general.image = image
            #expect(UIPasteboard.general.hasImages)

            view.paste(nil)

            #expect(received.count == 1)
            #expect(received.first?.size == image.size)
            #expect(files.isEmpty)
            #expect(view.text == "keep image draft")
            #expect(draft.text == "keep image draft")
        }
    }

    @Test("Registered binary file handlers still receive the original staged bytes")
    func registeredFileHandlerReceivesStagedData() async throws {
        let data = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 120, height: 80))
            .pdfData { context in
                context.beginPage()
                ("Hanlin paste fixture" as NSString).draw(at: CGPoint(x: 8, y: 8), withAttributes: nil)
            }
        var received: [URL] = []
        defer {
            for url in received { try? FileManager.default.removeItem(at: url) }
        }

        try await withNativeEditor(text: "keep file draft", onPasteFile: { received.append($0) }) { view, draft in
            UIPasteboard.general.items = [[UTType.pdf.identifier: data]]
            #expect(!UIPasteboard.general.hasStrings)
            #expect(UIPasteboard.general.url == nil)

            view.paste(nil)

            try await waitUntil { !received.isEmpty }
            let url = try #require(received.first)
            #expect(received.count == 1)
            #expect(url.pathExtension == "pdf")
            #expect(try Data(contentsOf: url) == data)
            #expect(view.text == "keep file draft")
            #expect(draft.text == "keep file draft")
        }
    }

    @Test("A queued staged paste keeps its original recipient when the same mounted editor changes draft")
    func stagedFileKeepsOriginalRecipientAcrossMountedRebind() async throws {
        let pasteboard = UIPasteboard.general
        let originalItems = pasteboard.items
        defer { pasteboard.items = originalItems }
        let original = PasteRecipient(text: "שלום e\u{301} — original draft")
        let replacement = PasteRecipient(text: "טיוטה חדשה 👋 — replacement draft")
        let originalText = original.draft.text
        let replacementText = replacement.draft.text
        try #require(original.draft.snapshot.ownerID != replacement.draft.snapshot.ownerID)
        defer {
            for url in original.files + replacement.files {
                try? FileManager.default.removeItem(at: url)
            }
        }

        let scene = try #require(UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }.first { $0.activationState == .foregroundActive })
        let previousKeyWindow = scene.windows.first { $0.isKeyWindow }
        let window = UIWindow(windowScene: scene)
        window.frame = scene.coordinateSpace.bounds
        let host = UIHostingController(rootView: ReboundPasteEditor(recipient: original))
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.loadViewIfNeeded()
        host.view.layoutIfNeeded()
        defer {
            host.view.endEditing(true)
            window.isHidden = true
            window.rootViewController = nil
            previousKeyWindow?.makeKey()
        }

        try await waitUntil { original.editor?.window === window }
        let view = try #require(original.editor)
        try #require(nativeEditor(in: host.view) === view)
        try #require(window.isKeyWindow && !window.isHidden && host.view.window === window)
        try #require(scene.activationState == .foregroundActive)
        try #require(view.becomeFirstResponder())
        try #require(view.text.utf8.elementsEqual(originalText.utf8))
        let data = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 120, height: 80))
            .pdfData { context in
                context.beginPage()
                ("Original queued recipient" as NSString).draw(at: CGPoint(x: 8, y: 8), withAttributes: nil)
            }
        pasteboard.items = [[UTType.pdf.identifier: data]]
        try #require(!pasteboard.hasStrings && pasteboard.url == nil && pasteboard.image == nil)
        try #require(pasteboard.data(forPasteboardType: UTType.pdf.identifier) == data)

        // No suspension between the real native paste and the original
        // representable update. Record admission before allowing its queue to run.
        view.paste(nil)
        let wasQueued = original.files.isEmpty && replacement.files.isEmpty
        host.rootView = ReboundPasteEditor(recipient: replacement)
        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()
        let reboundBeforeDelivery = replacement.editor === view
            && nativeEditor(in: host.view) === view
            && view.window === window && host.view.window === window
            && view.text.utf8.elementsEqual(replacementText.utf8)
            && original.files.isEmpty && replacement.files.isEmpty

        // Wait before checking the captured preconditions so even a failed
        // synchronous host update drains the original staged delivery for cleanup.
        try await waitUntil { !original.files.isEmpty || !replacement.files.isEmpty }
        try #require(wasQueued, "The original file path must still deliver through its existing queue")
        try #require(reboundBeforeDelivery,
            "The same real UITextView must bind the replacement draft before queued delivery")
        try #require(original.files.count == 1 && replacement.files.isEmpty)
        let originalURL = try #require(original.files.first)
        #expect(originalURL.pathExtension == "pdf")
        #expect(try Data(contentsOf: originalURL) == data)
        #expect(original.draft.text.utf8.elementsEqual(originalText.utf8))
        #expect(replacement.draft.text.utf8.elementsEqual(replacementText.utf8))

        // Positive control: a new paste from the already rebound native editor
        // belongs to its current recipient, not the retained original closure.
        view.paste(nil)
        try await waitUntil { !replacement.files.isEmpty || original.files.count > 1 }
        try #require(replacement.files.count == 1 && original.files == [originalURL])
        let replacementURL = try #require(replacement.files.first)
        #expect(replacementURL != originalURL)
        #expect(try Data(contentsOf: replacementURL) == data)
        #expect(replacement.editor === view && nativeEditor(in: host.view) === view)
        #expect(view.window === window && window.isKeyWindow && !window.isHidden)
        #expect(original.draft.text.utf8.elementsEqual(originalText.utf8))
        #expect(replacement.draft.text.utf8.elementsEqual(replacementText.utf8))
    }

    @Test("A native selected deletion beginning in a mention removes the full selected text",
          arguments: [false, true])
    func selectedMentionDeletionKeepsTheWholeRequestedRange(_ clearsWholeDraft: Bool) async throws {
        let prefix = "שלום 👋 e\u{301} "
        let selectedTail = "remove 🧭 e\u{301}"
        let suffix = " סוף"
        let initial = clearsWholeDraft
            ? "@מודל " + selectedTail
            : prefix + "@מודל " + selectedTail + suffix
        let expected = clearsWholeDraft ? "" : prefix + suffix
        let expectedCaret = clearsWholeDraft ? 0 : (prefix as NSString).length
        let nativeText = initial as NSString
        let mention = nativeText.range(of: "@מודל")
        let tail = nativeText.range(of: selectedTail)
        try #require(mention.location != NSNotFound && tail.location != NSNotFound)
        let selection = clearsWholeDraft
            ? NSRange(location: 0, length: nativeText.length)
            : NSRange(location: mention.location + 2,
                      length: NSMaxRange(tail) - mention.location - 2)
        try #require(Range(selection, in: initial) != nil)
        try #require(NSMaxRange(selection) > NSMaxRange(mention))

        try await withNativeEditor(text: initial) { view, draft in
            let window = try #require(view.window)
            let hostView = try #require(window.rootViewController?.view)
            try #require(window.windowScene?.activationState == .foregroundActive)
            try #require(window.isKeyWindow && !window.isHidden && hostView.window === window)
            try #require(nativeEditor(in: hostView) === view && view.isFirstResponder)
            try #require(view.delegate is NativeMultilineTextEditor.Coordinator)
            try #require(view.markedTextRange == nil)
            try #require(view.text.utf8.elementsEqual(initial.utf8))
            try #require(draft.text.utf8.elementsEqual(initial.utf8))
            let originalState = draft.snapshot
            view.selectedRange = selection
            try #require(view.selectedRange == selection)

            // Exercise UIKit's actual deletion and the installed original
            // delegate; no direct coordinator callback or replacement helper.
            view.deleteBackward()

            try await waitUntil {
                view.text.utf8.elementsEqual(expected.utf8)
                    && draft.text.utf8.elementsEqual(expected.utf8)
            }
            try #require(view.text.utf8.elementsEqual(expected.utf8))
            try #require(draft.text.utf8.elementsEqual(expected.utf8))
            #expect(view.selectedRange == NSRange(location: expectedCaret, length: 0))
            #expect(draft.snapshot.ownerID == originalState.ownerID)
            #expect(draft.snapshot.revision != originalState.revision)
            #expect(view.window === window && nativeEditor(in: hostView) === view)
            #expect(view.isFirstResponder && window.isKeyWindow && !window.isHidden)

            // A subsequent ordinary edit still uses the same current native
            // field and binding, including after an actual empty-draft result.
            let inserted = (expected as NSString).replacingCharacters(
                in: NSRange(location: expectedCaret, length: 0), with: "!")
            view.insertText("!")
            try await waitUntil {
                view.text.utf8.elementsEqual(inserted.utf8)
                    && draft.text.utf8.elementsEqual(inserted.utf8)
            }
            try #require(view.text.utf8.elementsEqual(inserted.utf8))
            try #require(draft.text.utf8.elementsEqual(inserted.utf8))
            view.deleteBackward()
            try await waitUntil {
                view.text.utf8.elementsEqual(expected.utf8)
                    && draft.text.utf8.elementsEqual(expected.utf8)
            }
            #expect(view.text.utf8.elementsEqual(expected.utf8))
            #expect(draft.text.utf8.elementsEqual(expected.utf8))
            #expect(view.selectedRange == NSRange(location: expectedCaret, length: 0))
            #expect(draft.snapshot.ownerID == originalState.ownerID)
            #expect(view.window === window && nativeEditor(in: hostView) === view && view.isFirstResponder)
        }
    }

    @Test("A single native Backspace retains the original whole-mention deletion")
    func backspaceStillRemovesOnlyTheOriginalMention() async throws {
        let prefix = "שלום 👋 e\u{301} "
        let suffix = " טקסט שמור"
        let initial = prefix + "@מודל" + suffix
        let expected = prefix + suffix
        let mention = (initial as NSString).range(of: "@מודל")
        try #require(mention.location != NSNotFound)

        try await withNativeEditor(text: initial) { view, draft in
            let window = try #require(view.window)
            let hostView = try #require(window.rootViewController?.view)
            try #require(window.windowScene?.activationState == .foregroundActive)
            try #require(window.isKeyWindow && !window.isHidden && hostView.window === window)
            try #require(nativeEditor(in: hostView) === view && view.isFirstResponder)
            try #require(view.delegate is NativeMultilineTextEditor.Coordinator)
            try #require(view.markedTextRange == nil)
            try #require(view.text.utf8.elementsEqual(initial.utf8))
            let owner = draft.snapshot.ownerID
            view.selectedRange = NSRange(location: NSMaxRange(mention), length: 0)
            try #require(view.selectedRange == NSRange(location: NSMaxRange(mention), length: 0))

            view.deleteBackward()

            try await waitUntil {
                view.text.utf8.elementsEqual(expected.utf8)
                    && draft.text.utf8.elementsEqual(expected.utf8)
            }
            #expect(view.text.utf8.elementsEqual(expected.utf8))
            #expect(draft.text.utf8.elementsEqual(expected.utf8))
            #expect(view.selectedRange == NSRange(location: mention.location, length: 0))
            #expect(draft.snapshot.ownerID == owner)
            #expect(view.window === window && nativeEditor(in: hostView) === view && view.isFirstResponder)
        }
    }

    @MainActor
    private final class PasteRecipient {
        let draft: HanlinComposerDraft
        var files: [URL] = []
        weak var editor: MultilineInnerTextView?

        init(text: String) { draft = HanlinComposerDraft(text: text) }
    }

    private struct ReboundPasteEditor: View {
        let recipient: PasteRecipient

        var body: some View {
            let files = Binding(get: { recipient.files }, set: { recipient.files = $0 })
            NativeMultilineTextEditor(
                text: Binding(get: { recipient.draft.text }, set: { recipient.draft.text = $0 }),
                textHeight: .constant(100),
                minHeight: 100, maxHeight: 100,
                onPasteFile: { files.wrappedValue.append($0) },
                onLifecycleEvent: { view, event in
                    switch event {
                    case .attached: recipient.editor = view as? MultilineInnerTextView
                    case .detached:
                        if recipient.editor === view { recipient.editor = nil }
                    case .focusChanged(_): break
                    }
                },
                readCurrentTextState: { recipient.draft.snapshot }
            )
            .frame(width: 320, height: 100)
        }
    }

    private func withNativeEditor(
        text: String,
        onPasteImage: ((UIImage) -> Void)? = nil,
        onPasteFile: ((URL) -> Void)? = nil,
        _ body: @MainActor (MultilineInnerTextView, HanlinComposerDraft) async throws -> Void
    ) async throws {
        let pasteboard = UIPasteboard.general
        let originalItems = pasteboard.items
        defer { pasteboard.items = originalItems }

        // Match the existing app's real focused-editor fixture. A missing native
        // host scene fails setup; it must not be reported as passing UI coverage.
        let scene = try #require(UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }.first)
        let previousKeyWindow = scene.windows.first { $0.isKeyWindow }
        let window = UIWindow(windowScene: scene)
        let draft = HanlinComposerDraft(text: text)
        let editor = NativeMultilineTextEditor(
            text: Binding(get: { draft.text }, set: { draft.text = $0 }),
            textHeight: .constant(100),
            minHeight: 100, maxHeight: 100,
            onPasteImage: onPasteImage, onPasteFile: onPasteFile,
            readCurrentTextState: { draft.snapshot }
        )
        let host = UIHostingController(rootView: editor.frame(width: 320, height: 100))
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.loadViewIfNeeded()
        host.view.layoutIfNeeded()
        defer {
            host.view.endEditing(true)
            window.isHidden = true
            window.rootViewController = nil
            previousKeyWindow?.makeKey()
        }

        try await waitUntil { nativeEditor(in: host.view) != nil }
        let view = try #require(nativeEditor(in: host.view))
        try #require(view.becomeFirstResponder())
        try await body(view, draft)
    }

    private func nativeEditor(in view: UIView) -> MultilineInnerTextView? {
        if let editor = view as? MultilineInnerTextView { return editor }
        for child in view.subviews {
            if let editor = nativeEditor(in: child) { return editor }
        }
        return nil
    }

    private func waitUntil(_ predicate: () -> Bool) async throws {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(2))
        while !predicate(), clock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
    }
}
#endif
