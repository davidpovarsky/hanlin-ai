import Foundation
import SwiftUI
import Testing
@testable import HanlinChatUI
import HanlinPresentationKit
#if canImport(UIKit)
import UIKit
import UniformTypeIdentifiers
#endif

@Suite("Shared original message preview geometry")
struct HanlinMessagePreviewMetricsTests {
    @Test func narrowAndShortHostViewportWinsOverPreferredSize() {
        let value = HanlinMessagePreviewMetrics.fitting(
            preferredWidth: 800, windowWidth: 320, windowHeight: 240)
        #expect(value?.width == 272)
        #expect(value?.height == 160)
    }

    @Test func detachedInvalidOrNonfiniteViewportDoesNotPresent() {
        #expect(HanlinMessagePreviewMetrics.fitting(
            preferredWidth: 400, windowWidth: .nan, windowHeight: 800) == nil)
        #expect(HanlinMessagePreviewMetrics.fitting(
            preferredWidth: 400, windowWidth: 48, windowHeight: 800) == nil)
        #expect(HanlinMessagePreviewMetrics.fitting(
            preferredWidth: 400, windowWidth: 800, windowHeight: 80) == nil)
        #expect(HanlinMessagePreviewMetrics.fitting(
            preferredWidth: .infinity, windowWidth: 1024, windowHeight: 1366)?.width == 480)
    }
}

#if canImport(UIKit)
@MainActor
@Suite("Shared original message action host authority")
struct HanlinMessageActionTests {
    @Test func unavailableHostServicesNeverCreateMenuEntries() {
        let empty = HanlinMessageActions()
        #expect(empty.userMenu.isEmpty)
        #expect(empty.assistantMenu().isEmpty)
        let readOnly = HanlinMessageActions(copy: {}, select: {})
        #expect(readOnly.userMenu.map(\.id) == ["copy", "select"])
        #expect(readOnly.assistantMenu().map(\.id) == ["copy", "select"])
    }

    @Test func menusRetainTheirCreatingHostCallbacks() {
        var firstCalls = 0
        var secondCalls = 0
        let first = HanlinMessageActions(copy: { firstCalls += 1 })
        let second = HanlinMessageActions(copy: { secondCalls += 1 })
        first.userMenu.first?.perform()
        #expect(firstCalls == 1)
        #expect(secondCalls == 0)
        second.assistantMenu().first?.perform()
        #expect(firstCalls == 1)
        #expect(secondCalls == 1)
    }

    @Test func currentHostStateControlsTranslationAndSourceBoundSaving() {
        let actions = HanlinMessageActions(translate: {}, savePersonal: {})
        let unavailable = actions.assistantMenu(state: .init(isTranslating: true, canSavePersonal: false))
        #expect(unavailable.map(\.isEnabled) == [false, false])
        let allDefaultActionsEnabled = actions.assistantMenu().allSatisfy(\.isEnabled)
        #expect(allDefaultActionsEnabled)
        #expect(unavailable.map(\.id) == ["translate", "save-personal"])
    }
}

@Suite("Sent message transition geometry")
struct HanlinSendGeometryTests {
    @Test func sendDurationClampsAndUsesMilliseconds() {
        #expect(HanlinSendGeometry.duration(milliseconds: 100) == 0.25)
        #expect(HanlinSendGeometry.duration(milliseconds: 650) == 0.65)
        #expect(HanlinSendGeometry.duration(milliseconds: 2000) == 2)
        #expect(HanlinSendGeometry.duration(milliseconds: 5000) == 2.5)
        #expect(HanlinSendGeometry.duration(milliseconds: .nan) == HanlinSendGeometry.duration)
    }

    @Test func physicalBubbleContourMatchesThroughoutFlight() {
        let bounds = CGRect(x: 0, y: 0, width: 120, height: 50)
        for rtl in [false, true] {
            let endpoint = HanlinMessageCorners.userMessage(rightToLeft: rtl)
            #expect(endpoint.layoutDirectionBehavior == .fixed)
            #expect(endpoint.bottomLeft == (rtl ? 20 : 5))
            #expect(endpoint.bottomRight == (rtl ? 5 : 20))
            #expect(endpoint.path(in: bounds).contains(CGPoint(x: 2, y: 48)) == !rtl)
            #expect(endpoint.path(in: bounds).contains(CGPoint(x: 118, y: 48)) == rtl)
            for i in 0...100 {
                let p = CGFloat(i) / 100
                let shape = HanlinMessageCorners.userMessage(rightToLeft: rtl, progress: p)
                #expect(shape.layoutDirectionBehavior == .fixed)
                #expect(rtl ? shape.bottomRight <= shape.bottomLeft : shape.bottomLeft <= shape.bottomRight)
                #expect(shape.topLeft == shape.topRight)
            }
        }
    }

    @Test func messageDirectionUsesFirstStrongNotAppLanguage() {
        #expect(HanlinMessageDirection.isRightToLeft("?! 123 שלום hello", fallback: false))
        #expect(!HanlinMessageDirection.isRightToLeft("🙂 hello שלום", fallback: true))
        #expect(HanlinMessageDirection.isRightToLeft("مرحبا", fallback: false))
        #expect(HanlinMessageDirection.isRightToLeft("123🙂", fallback: true))
        #expect(!HanlinMessageDirection.isRightToLeft("123🙂", fallback: false))
    }

    @Test func liquidPinchIsContinuousAndLandsOnExactOriginalContour() {
        let composer = CGRect(x: 20, y: 600, width: 720, height: 66)
        let source = CGRect(x: 570, y: 618, width: 130, height: 28)
        let destination = CGRect(x: 580, y: 120, width: 150, height: 48)
        for rtl in [true,false] {
            var previous = source.midY
            var sawBridge = false
            for i in 0...1000 {
                let p = CGFloat(i)/1000
                let g = HanlinLiquidSendGeometry(source: source, destination: destination,
                    composer: composer, rightToLeft: rtl, progress: p)
                #expect(g.bubble.midY <= previous+0.001)
                #expect(g.bubble.width.isFinite && g.bubble.height.isFinite)
                #expect(g.bubble.height > 0)
                if let bridge = g.bridge {
                    sawBridge = true
                    #expect(p < HanlinLiquidSendGeometry.separation)
                    #expect(bridge.boundingRect.maxY > composer.minY)
                    #expect(bridge.boundingRect.minY < g.bubble.maxY)
                    #expect(g.fillProgress == 0)
                }
                if i == 0 { #expect(g.bubble == source) }
                if i == 1000 {
                    #expect(g.bubble == destination)
                    #expect(g.bridge == nil && g.fillProgress == 1)
                    #expect(g.contour.bottomRight == (rtl ? 5 : 20))
                    #expect(g.contour.bottomLeft == (rtl ? 20 : 5))
                }
                previous = g.bubble.midY
            }
            #expect(sawBridge)
        }
    }

    @Test func liquidSourceTracksActualComposerAfterKeyboardGeometryChanges() {
        let previous = CGRect(x: 40, y: 600, width: 650, height: 60)
        let current = CGRect(x: 40, y: 670, width: 650, height: 60)
        let source = CGRect(x: 480, y: 618, width: 100, height: 24)
        #expect(HanlinLiquidSendGeometry.rebaseSource(source, from: previous, to: current) ==
            CGRect(x: 480, y: 688, width: 100, height: 24))
    }

    @Test func composerAndBudHaveOneExteriorContourBeforeSeparation() {
        let composer = CGRect(x: 20, y: 600, width: 720, height: 66)
        let source = CGRect(x: 570, y: 618, width: 130, height: 28)
        let destination = CGRect(x: 580, y: 120, width: 150, height: 48)
        for rtl in [true, false] {
            for i in 0..<420 {
                let p = CGFloat(i)/1000
                let g = HanlinLiquidSendGeometry(source: source, destination: destination,
                    composer: composer, rightToLeft: rtl, progress: p)
                let outline = g.materialOutline(composer: composer)
                var subpaths = 0
                outline.forEach { element in
                    if case .move = element { subpaths += 1 }
                }
                #expect(subpaths == 1, "one exterior at progress \(p)")
                #expect(outline.contains(CGPoint(x: composer.midX, y: composer.midY)))
                #expect(outline.contains(CGPoint(x: g.bubble.midX, y: g.bubble.midY)))
            }
            let detached = HanlinLiquidSendGeometry(source: source, destination: destination,
                composer: composer, rightToLeft: rtl, progress: 0.6).materialOutline(composer: composer)
            var components = 0
            detached.forEach { if case .move = $0 { components += 1 } }
            #expect(components == 2)
            let finished = HanlinLiquidSendGeometry(source: source, destination: destination,
                composer: composer, rightToLeft: rtl, progress: 1).materialOutline(composer: composer)
            #expect(finished.boundingRect == composer)
        }
    }

    @Test func arrivalUsesRealTargetCenterWithoutRelayout() {
        let predicted = CGRect(x: 680, y: 150, width: 70, height: 42)
        let live = CGRect(x: 664, y: 142, width: 70, height: 42)
        #expect(HanlinSendGeometry.arrivalFrame(predicted: predicted, actual: live, progress: 0.5) == predicted)
        #expect(HanlinSendGeometry.arrivalFrame(predicted: predicted, actual: live, progress: 1) == live)
        for i in 0...100 {
            let p = CGFloat(i)/100
            let corrected = HanlinSendGeometry.arrivalFrame(predicted: predicted, actual: live, progress: p)
            #expect(corrected.size == predicted.size)
            #expect(corrected.minX >= live.minX && corrected.minX <= predicted.minX)
        }
    }

    @Test func textLayoutFitsWithoutChangingItsMeasuredLineWidth() {
        let final = CGSize(width: 75, height: 42)
        #expect(HanlinSendGeometry.textScale(destination: final, current: final) == 1)
        #expect(HanlinSendGeometry.textScale(destination: final, current: CGSize(width: 60, height: 42)) == 0.8)
        #expect(HanlinSendGeometry.textScale(destination: final, current: CGSize(width: 75, height: 21)) == 0.5)
        for i in 0...100 {
            let p = CGFloat(i)/100
            let current = CGSize(width: 55+20*p, height: 28+14*p)
            let scale = HanlinSendGeometry.textScale(destination: final, current: current)
            #expect(final.width*scale <= current.width+0.001)
            #expect(final.height*scale <= current.height+0.001)
        }
    }

    @Test func eachCapabilityUsesPrimaryFlightAndExactEndpoint() {
        let primarySource = CGRect(x: 570, y: 618, width: 130, height: 28)
        let primaryDestination = CGRect(x: 580, y: 120, width: 150, height: 48)
        let source = CGRect(x: 590, y: 550, width: 130, height: 44)
        let destination = CGRect(x: 610, y: 81, width: 120, height: 32)
        let composer = CGRect(x: 20, y: 600, width: 720, height: 66)
        for i in 0...1000 {
            let p = CGFloat(i)/1000
            let g = HanlinLiquidSendGeometry(source: primarySource, destination: primaryDestination,
                composer: composer, rightToLeft: true, progress: p)
            let chip = HanlinSendGeometry.companionFrame(from: source, to: destination,
                primarySource: primarySource, primaryDestination: primaryDestination,
                primaryFrame: g.bubble, progress: p)
            #expect(chip.midY < g.bubble.midY)
            #expect(chip.width > 0 && chip.height > 0)
            if i == 0 { #expect(chip == source) }
            if i == 1000 { #expect(chip == destination) }
        }
    }

    @Test func preservesPreviousTailAndReservesReplySpace() {
        let viewport: CGFloat = 640
        let height: CGFloat = 70
        let anchor = HanlinSendGeometry.anchor(viewport: viewport, messageHeight: height)
        #expect(abs(anchor * (viewport - height) - 56) < 0.001)
        #expect(HanlinSendGeometry.anchor(viewport: 300, messageHeight: 400) == 0)
        #expect(HanlinSendGeometry.reserve(viewport: 640, userHeight: 70, replyHeight: 40, composer: 100) == 458)
        #expect(HanlinSendGeometry.reserve(viewport: 640, userHeight: 70, replyHeight: 550, composer: 100) == 100)
    }

    @Test func interpolatesAndClampsAllFourRectCoordinates() {
        let source = CGRect(x: 40, y: 600, width: 240, height: 28)
        let destination = CGRect(x: 180, y: 100, width: 120, height: 48)
        #expect(HanlinSendGeometry.frame(from: source, to: destination, progress: -1) == source)
        #expect(HanlinSendGeometry.frame(from: source, to: destination, progress: 0.5) ==
            CGRect(x: 110, y: 350, width: 180, height: 38))
        #expect(HanlinSendGeometry.frame(from: source, to: destination, progress: 2) == destination)
    }
}
#endif

#if canImport(UIKit)
@MainActor
@Suite("Rendered clipboard and immutable message quote")
struct HanlinQuoteAndClipboardTests {
    private let identity = PresentationMessageIdentity(appID: "test",
        conversationID: UUID(), messageID: UUID())

    @Test func quoteOwnsAnExactSnapshotAndCannotCrossConversation() throws {
        let original = "שלום 👩🏽‍💻 עולם"
        let range = (original as NSString).range(of: "👩🏽‍💻")
        let quote = try #require(HanlinMessageQuote(conversationID: identity.conversationID,
            messageID: identity.messageID, text: "👩🏽‍💻", sourceBlockID: "block",
            renderedText: original, range: range))
        #expect(quote.hasExactRenderedRange)
        #expect(HanlinMessageQuote(conversationID: identity.conversationID,
            messageID: identity.messageID, text: "bad", renderedText: original,
            range: NSRange(location: range.location + 1, length: 1)) == nil)
        #expect(try JSONDecoder().decode(HanlinMessageQuote.self,
            from: JSONEncoder().encode(quote)) == quote)
        let draft = HanlinComposerDraft(text: "Explain")
        #expect(draft.attachQuote(quote))
        #expect(!draft.attachQuote(quote))
        let captured = draft.quoteSnapshot
        draft.requestQuoteNavigation(quote)
        #expect(draft.quoteNavigationRequest?.quote == quote)
        draft.clearQuotes()
        #expect(captured == [quote])
        #expect(draft.text == "Explain")
        #expect(HanlinMessageQuote.contextualizedPrompt("Explain", quotes: captured,
            conversationID: UUID()) == "Explain")
        #expect(HanlinMessageQuote.contextualizedPrompt("Explain", quotes: captured,
            conversationID: identity.conversationID).contains("👩🏽‍💻"))
    }

    @Test func renderedCopyKeepsSemanticFormattingButNeverRawPrograms() async {
        let source = """
        # כותרת

        **Bold** and *italic*

        1. First
        2. Second

        | Name | Value |
        | --- | --- |
        | Alpha | 42 |

        ```swift
        let a = 42
        ```

        ```openui-lang renderTarget=swiftui
        root = Secret("not clipboard")
        ```
        """
        let result = await HanlinRenderedMessageClipboard.payload(markdown: source, identity: identity)
        #expect(result.plainText.contains("כותרת"))
        #expect(result.plainText.contains("Bold and italic"))
        #expect(result.plainText.contains("1. First"))
        #expect(result.plainText.contains("let a = 42"))
        #expect(result.html.contains("<h1>"))
        #expect(result.html.contains("<strong>Bold</strong>"))
        #expect(result.html.contains("<em>italic</em>"))
        #expect(result.html.contains("<table"))
        #expect(result.html.contains("<pre><code>"))
        #expect(!result.plainText.contains("**"))
        #expect(!result.plainText.contains("not clipboard"))
        #expect(!result.html.contains("not clipboard"))
    }

    @Test func renderedRichPartsMaintainOrderAndExcludeProgram() async {
        let source = "Before\n\n```openui-lang renderTarget=swiftui\nroot = Secret()\n```\n\nAfter"
        let parts = OpenUIInlineParts.split(source, identity: identity, catalogs: [], isStreaming: false)
        let rich = parts.first { if case .openUI = $0.payload { return true }; return false }
        #expect(rich != nil)
        guard let rich else { return }
        let result = await HanlinRenderedMessageClipboard.payload(parts: parts,
            renderedRichText: [rich.id: "Displayed value: 42"])
        #expect(result.plainText == "Before\n\nDisplayed value: 42\n\nAfter")
        #expect(!result.html.contains("Secret()"))
        let selection = HanlinRenderedMessageClipboard.selection("**literal** <&>")
        #expect(selection.plainText == "**literal** <&>")
        #expect(selection.html.contains("&lt;&amp;&gt;"))
    }

    @Test func nativeRTFMatchesRenderedTextAndRetainsFormatting() async throws {
        let source = """
        # כותרת

        ***Bold italic*** and ~~strike~~.

        1. **First**
        2. Second

        | Name | Value |
        | --- | --- |
        | Alpha | 42 |

        ```swift
        let a = 42
        ```

        עברית 👩🏽‍💻 and [Link](https://example.com/).

        ```openui-lang renderTarget=swiftui
        root = Secret("not clipboard")
        ```
        """
        let result = await HanlinRenderedMessageClipboard.payload(markdown: source, identity: identity)
        let data = try #require(result.rtfData())
        let decoded = try NSAttributedString(data: data,
            options: [.documentType: NSAttributedString.DocumentType.rtf], documentAttributes: nil)
        #expect(decoded.string == result.plainText)
        #expect(!decoded.string.contains("not clipboard"))
        #expect(!decoded.string.contains("***"))
        #expect(result.html.contains("<table"))
        func attributes(_ substring: String) throws -> [NSAttributedString.Key: Any] {
            let range = (decoded.string as NSString).range(of: substring)
            try #require(range.location != NSNotFound)
            return decoded.attributes(at: range.location, effectiveRange: nil)
        }
        let heading = try #require(try attributes("כותרת")[.font] as? UIFont)
        let body = try #require(try attributes("and")[.font] as? UIFont)
        let emphasis = try #require(try attributes("Bold italic")[.font] as? UIFont)
        let code = try #require(try attributes("let a = 42")[.font] as? UIFont)
        #expect(heading.pointSize > body.pointSize)
        #expect(emphasis.fontDescriptor.symbolicTraits.contains(.traitBold))
        #expect(emphasis.fontDescriptor.symbolicTraits.contains(.traitItalic))
        #expect(code.fontDescriptor.symbolicTraits.contains(.traitMonoSpace))
        #expect((try attributes("strike")[.strikethroughStyle] as? NSNumber)?.intValue == 1)
    }

    @Test func nativeRTFSelectionAndRichPartsPreserveExactLiteralText() async throws {
        let text = "  **literal** 👩🏽‍💻 <&>  "
        let selected = HanlinRenderedMessageClipboard.selection(text)
        let selectedRTF = try #require(selected.rtfData())
        let decoded = try NSAttributedString(data: selectedRTF,
            options: [.documentType: NSAttributedString.DocumentType.rtf], documentAttributes: nil)
        #expect(decoded.string == text)
        let tooLarge = HanlinRenderedMessageClipboard.selection(String(repeating: "a",
            count: 256 * 1024 + 1))
        #expect(tooLarge.rtfData() == nil)
        #expect(!tooLarge.html.isEmpty)
        let source = "Before\n\n```openui-lang renderTarget=swiftui\nroot = Secret()\n```\n\nAfter"
        let parts = OpenUIInlineParts.split(source, identity: identity, catalogs: [], isStreaming: false)
        let rich = try #require(parts.first { if case .openUI = $0.payload { return true }; return false })
        let result = await HanlinRenderedMessageClipboard.payload(parts: parts,
            renderedRichText: [rich.id: "Displayed value: 42"])
        let data = try #require(result.rtfData())
        let restored = try NSAttributedString(data: data,
            options: [.documentType: NSAttributedString.DocumentType.rtf], documentAttributes: nil)
        #expect(restored.string == "Before\n\nDisplayed value: 42\n\nAfter")
        #expect(!restored.string.contains("Secret()"))
    }

    @Test func nativePasteboardPublishesOneItemAndFallsBackForLargeText() throws {
        let name = UIPasteboard.Name("hanlin.clipboard.qa." + UUID().uuidString)
        let board = try #require(UIPasteboard(name: name, create: true))
        defer { UIPasteboard.remove(withName: name) }
        let payload = HanlinRenderedMessageClipboard.selection("עברית 👩🏽‍💻")
        #expect(HanlinRenderedMessageClipboard.copy(payload, to: board))
        #expect(board.numberOfItems == 1)
        #expect(board.string == payload.plainText)
        #expect(board.data(forPasteboardType: UTType.rtf.identifier) != nil)
        #expect(board.data(forPasteboardType: UTType.html.identifier) == Data(payload.html.utf8))
        let publishedRTF = try #require(board.data(forPasteboardType: UTType.rtf.identifier))
        let restored = try NSAttributedString(data: publishedRTF,
            options: [.documentType: NSAttributedString.DocumentType.rtf], documentAttributes: nil)
        #expect(restored.string == payload.plainText || restored.string == payload.plainText + "\n")
        let large = HanlinRenderedMessageClipboard.selection(String(repeating: "x", count: 256 * 1024 + 1))
        #expect(HanlinRenderedMessageClipboard.copy(large, to: board))
        #expect(board.string == large.plainText)
        #expect(large.rtfData() == nil)
        #expect(board.data(forPasteboardType: UTType.html.identifier) != nil)
        // Query type metadata, then read only representations supplied by copy.
        // UIKit can coerce HTML when reading all items or requesting absent RTF.
        let publishedTypes = board.types
        #expect(board.numberOfItems == 1)
        #expect(publishedTypes.contains(UTType.utf8PlainText.identifier))
        #expect(publishedTypes.contains(UTType.html.identifier))
        #expect(board.data(forPasteboardType: UTType.utf8PlainText.identifier) == Data(large.plainText.utf8))
        #expect(board.data(forPasteboardType: UTType.html.identifier) == Data(large.html.utf8))
    }

    @Test func quoteOnlyAppearsInAssistantMenu() {
        var count = 0
        let actions = HanlinMessageActions(quote: { count += 1 })
        #expect(actions.userMenu.isEmpty)
        #expect(actions.assistantMenu().map(\.id) == ["quote"])
        actions.assistantMenu().first?.perform()
        #expect(count == 1)
    }
}
#endif
