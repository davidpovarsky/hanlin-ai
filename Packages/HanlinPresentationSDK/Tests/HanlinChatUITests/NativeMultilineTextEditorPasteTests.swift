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

    private func withNativeEditor(
        text: String,
        onPasteImage: ((UIImage) -> Void)? = nil,
        onPasteFile: ((URL) -> Void)? = nil,
        _ body: (MultilineInnerTextView, HanlinComposerDraft) async throws -> Void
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
