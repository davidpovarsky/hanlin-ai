import Foundation
import HanlinChatUI
import HanlinPresentationKit
import UIKit
import UniformTypeIdentifiers
import XCTest

/// Supplemental App-hosted checks for the public SDK Copy operation.
/// The original App28 selectors and UI46 journeys remain separate.
/// Only the production SDK writes the pasteboard; this test never installs
/// a payload, uses a named board, activates the App, or changes permissions.
@MainActor
final class HanlinRenderedCopyNativeHostTests: XCTestCase {
    func testRenderedCopyPublishesGeneralClipboardRepresentations() async throws {
        continueAfterFailure = false
        try requireForegroundAppHost(prefix: "RenderedCopy")
        let markdown = """
        Hello **bold** and [Example](https://example.com/).

        שלום 👩🏽‍💻 with `literal<&>`
        """
        let expected = "Hello bold and Example.\n\nשלום 👩🏽‍💻 with literal<&>"
        let identity = PresentationMessageIdentity(appID: "native-clipboard-acceptance",
            conversationID: UUID(), messageID: UUID())
        let payload = await HanlinRenderedMessageClipboard.payload(markdown: markdown,
                                                                   identity: identity)
        let actual = try copyAndReadGeneral(payload, expectedText: expected,
                                           prefix: "RenderedCopy")

        XCTAssertTrue(actual.html.contains("<strong>bold</strong>"))
        XCTAssertTrue(actual.html.contains("<a href=\"https://example.com/\">Example</a>"))
        XCTAssertTrue(actual.html.contains("<code>literal&lt;&amp;&gt;</code>"))
        XCTAssertTrue(actual.html.contains("שלום 👩🏽‍💻"))
        XCTAssertTrue(actual.html.contains("dir=\"auto\""))
        XCTAssertFalse(actual.plainText.contains("**bold**"))
        XCTAssertFalse(actual.plainText.contains("[Example]("))

        let boldRange = try range("bold", in: actual.attributedRTF.string)
        let bold = try XCTUnwrap(actual.attributedRTF.attribute(.font,
            at: boldRange.location, effectiveRange: nil) as? UIFont)
        XCTAssertTrue(bold.fontDescriptor.symbolicTraits.contains(.traitBold))
        let codeRange = try range("literal<&>", in: actual.attributedRTF.string)
        let code = try XCTUnwrap(actual.attributedRTF.attribute(.font,
            at: codeRange.location, effectiveRange: nil) as? UIFont)
        XCTAssertTrue(code.fontDescriptor.symbolicTraits.contains(.traitMonoSpace))
        let linkRange = try range("Example", in: actual.attributedRTF.string)
        let link = try XCTUnwrap(actual.attributedRTF.attribute(.link,
            at: linkRange.location, effectiveRange: nil) as? URL)
        XCTAssertEqual(link.absoluteString, "https://example.com/")
        try requireStableGeneralItem(actual.changeCount)
    }

    func testSelectedTextCopyKeepsLiteralRepresentationsAndEmptyCopyDoesNotReplaceThem() throws {
        continueAfterFailure = false
        try requireForegroundAppHost(prefix: "SelectedCopy")
        let selected = "  **literal** <&> שלום 👩🏽‍💻\n[Example](https://example.com/)  "
        let payload = HanlinRenderedMessageClipboard.selection(selected)
        let actual = try copyAndReadGeneral(payload, expectedText: selected,
                                           prefix: "SelectedCopy")

        XCTAssertTrue(actual.html.contains("white-space:pre-wrap"))
        XCTAssertTrue(actual.html.contains("**literal** &lt;&amp;&gt;"))
        XCTAssertTrue(actual.html.contains("[Example](https://example.com/)"))
        XCTAssertFalse(actual.html.contains("<strong>"))
        XCTAssertFalse(actual.html.contains("<a href="))
        let literalRange = try range("literal", in: actual.attributedRTF.string)
        let literalFont = try XCTUnwrap(actual.attributedRTF.attribute(.font,
            at: literalRange.location, effectiveRange: nil) as? UIFont)
        XCTAssertFalse(literalFont.fontDescriptor.symbolicTraits.contains(.traitBold))
        let linkRange = try range("Example", in: actual.attributedRTF.string)
        XCTAssertNil(actual.attributedRTF.attribute(.link,
            at: linkRange.location, effectiveRange: nil))

        // Exercise the public no-op rule against the item actually published
        // above. No test-owned clipboard setter or replacement item is used.
        try requireStableGeneralItem(actual.changeCount)
        let emptyCopyAccepted = HanlinRenderedMessageClipboard.copy(
            HanlinRenderedMessageClipboard.selection(" \n\t"))
        XCTAssertFalse(emptyCopyAccepted)
        try requireStableGeneralItem(actual.changeCount)
        let board = UIPasteboard.general
        XCTAssertEqual(board.numberOfItems, 1)
        XCTAssertEqual(board.data(forPasteboardType: UTType.utf8PlainText.identifier),
                       actual.plainBytes)
        XCTAssertEqual(board.data(forPasteboardType: UTType.html.identifier),
                       actual.htmlBytes)
        XCTAssertEqual(board.data(forPasteboardType: UTType.rtf.identifier),
                       actual.rtfBytes)
        try requireStableGeneralItem(actual.changeCount)
        try attachJSON([
            "emptyCopyReturnedFalse": !emptyCopyAccepted,
            "changeCountBeforeAndAfter": actual.changeCount,
            "sameSingleItemRepresentationsChecked": true,
            "testClipboardSetterCalls": 0
        ], name: "SelectedCopy_EmptyCopyObservation")
    }

    private struct GeneralItem {
        let changeCount: Int
        let plainBytes: Data
        let htmlBytes: Data
        let rtfBytes: Data
        let plainText: String
        let html: String
        let attributedRTF: NSAttributedString
    }

    private struct ObservationFailure: Error {
        let reason: String
    }

    private func require(_ condition: Bool, _ message: String,
                         file: StaticString = #filePath, line: UInt = #line) throws {
        guard condition else {
            XCTFail(message, file: file, line: line)
            throw ObservationFailure(reason: message)
        }
    }

    private func requireForegroundAppHost(prefix: String) throws {
        let application = UIApplication.shared
        let activeScenes = application.connectedScenes.compactMap { $0 as? UIWindowScene }
            .filter { $0.activationState == .foregroundActive }
        let executable = Bundle.main.executableURL?.lastPathComponent ?? ""
        let testHost = ProcessInfo.processInfo.environment["HANLIN_UNIT_TEST_HOST"] ?? ""
        try attachJSON([
            "processID": ProcessInfo.processInfo.processIdentifier,
            "bundleIdentifier": Bundle.main.bundleIdentifier ?? "",
            "bundlePath": Bundle.main.bundleURL.path,
            "executable": executable,
            "applicationState": application.applicationState.rawValue,
            "foregroundWindowSceneCount": activeScenes.count,
            "HANLIN_UNIT_TEST_HOST": testHost,
            "mainThread": Thread.isMainThread,
            "foregroundOrPermissionsChangedByTest": false
        ], name: prefix + "_ActualAppHost")
        try require(Bundle.main.bundleURL.lastPathComponent == "AI_Hanlin.app"
                    && executable == "AI_Hanlin" && testHost == "1",
                    "UNSUPPORTED_CLIPBOARD_OBSERVER: the original AI_Hanlin App test host is required")
        try require(Thread.isMainThread && application.applicationState == .active
                    && !activeScenes.isEmpty,
                    "UNSUPPORTED_CLIPBOARD_OBSERVER: an already-active native App window scene is required")
    }

    private func copyAndReadGeneral(_ payload: HanlinRenderedClipboardPayload,
                                    expectedText: String, prefix: String) throws -> GeneralItem {
        // Recheck after the asynchronous original Markdown export as well.
        try requireForegroundAppHost(prefix: prefix + "_BeforeCopy")
        let board = UIPasteboard.general
        let before = board.changeCount
        try require(HanlinRenderedMessageClipboard.copy(payload),
                    "The public SDK Copy rejected the nonempty fixture")
        let published = board.changeCount
        let required = [UTType.utf8PlainText.identifier, UTType.html.identifier, UTType.rtf.identifier]
        let publishedTypes = board.types
        try attachJSON([
            "copyEntry": "HanlinRenderedMessageClipboard.copy(_:)",
            "pasteboard": "UIPasteboard.general",
            "writerAndReaderPID": ProcessInfo.processInfo.processIdentifier,
            "changeCountBeforeCopy": before,
            "changeCountAfterCopy": published,
            "numberOfItems": board.numberOfItems,
            "advertisedTypesBeforeDataReads": publishedTypes,
            "requiredStoredTypes": required,
            "testClipboardSetterCalls": 0,
            "namedPasteboardUsed": false,
            "privateFormatterCalledByTest": false
        ], name: prefix + "_ActualGeneralItemMetadata")
        try require(published > before, "The SDK Copy did not publish a fresh general-pasteboard item")
        try require(board.numberOfItems == 1 && Set(required).isSubset(of: Set(publishedTypes)),
                    "The actual SDK item must advertise UTF-8, HTML and RTF before any format read")
        try requireStableGeneralItem(published)

        // Read only formats already advertised by the actual single item.
        // Reading all items or asking for absent RTF can make UIKit coerce HTML.
        let plainBytes = try XCTUnwrap(board.data(forPasteboardType: UTType.utf8PlainText.identifier))
        let htmlBytes = try XCTUnwrap(board.data(forPasteboardType: UTType.html.identifier))
        let rtfBytes = try XCTUnwrap(board.data(forPasteboardType: UTType.rtf.identifier))
        try requireStableGeneralItem(published)
        attach(plainBytes, type: UTType.utf8PlainText.identifier, name: prefix + "_ActualUTF8")
        attach(htmlBytes, type: UTType.html.identifier, name: prefix + "_ActualHTML")
        attach(rtfBytes, type: UTType.rtf.identifier, name: prefix + "_ActualRTF")

        let plainText = try XCTUnwrap(String(data: plainBytes, encoding: .utf8))
        let html = try XCTUnwrap(String(data: htmlBytes, encoding: .utf8))
        XCTAssertEqual(plainBytes, Data(expectedText.utf8))
        XCTAssertEqual(plainText, expectedText)
        let decoded = try NSAttributedString(data: rtfBytes, options: [
            .documentType: NSAttributedString.DocumentType.rtf
        ], documentAttributes: nil)
        // Preserve the existing native pasteboard test's sole importer
        // allowance: one final RTF paragraph newline, never arbitrary trimming.
        XCTAssertTrue(decoded.string == expectedText || decoded.string == expectedText + "\n",
                      "Actual RTF changed the rendered text or selected whitespace")
        try attachJSON([
            "expectedText": expectedText,
            "actualUTF8": plainText,
            "actualDecodedRTF": decoded.string,
            "RTFHasOnlyOptionalTerminalParagraphNewline": decoded.string == expectedText + "\n",
            "actualRTFBytes": rtfBytes.count,
            "actualHTMLBytes": htmlBytes.count,
            "actualUTF8Bytes": plainBytes.count,
            "changeCountAfterRead": board.changeCount
        ], name: prefix + "_ActualDecodedRepresentations")
        try requireStableGeneralItem(published)
        return GeneralItem(changeCount: published, plainBytes: plainBytes,
            htmlBytes: htmlBytes, rtfBytes: rtfBytes, plainText: plainText,
            html: html, attributedRTF: decoded)
    }

    private func requireStableGeneralItem(_ changeCount: Int) throws {
        try require(UIApplication.shared.applicationState == .active,
                    "UNSUPPORTED_CLIPBOARD_OBSERVER: the App left the foreground")
        try require(UIPasteboard.general.changeCount == changeCount,
                    "The general pasteboard changed during native observation")
    }

    private func range(_ value: String, in string: String) throws -> NSRange {
        let result = (string as NSString).range(of: value)
        try require(result.location != NSNotFound, "Missing expected rendered substring: " + value)
        return result
    }

    private func attach(_ data: Data, type: String, name: String) {
        let attachment = XCTAttachment(data: data, uniformTypeIdentifier: type)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func attachJSON(_ value: [String: Any], name: String) throws {
        attach(try JSONSerialization.data(withJSONObject: value, options: [.prettyPrinted, .sortedKeys]),
               type: UTType.json.identifier, name: name)
    }
}
