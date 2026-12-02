import Foundation
import Testing
import HanlinPresentationKit
@testable import HanlinChatUI

#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import UIKit
import Observation
import SwiftStreamingMarkdown

@MainActor
@Suite(.serialized)
struct HanlinHostTypographyConsumptionTests {
    @Test func uiKitResolvesRegisteredFamilyAndScalesAnUnscaledFontOnce() throws {
        let local = try localFont(size: 21)
        let token = HostTypographyToken(.body, installedFont: .init(postScriptName: local.fontName, basePointSize: 21))
        let surface = HanlinHostSurface(.init(title: "Local", typography: .init(body: token)))
        let largeTraits = UITraitCollection(preferredContentSizeCategory: .large)
        let accessibleTraits = UITraitCollection(preferredContentSizeCategory: .accessibilityExtraExtraExtraLarge)
        let large = try #require(surface.uiFont(for: .body, compatibleWith: largeTraits))
        let accessible = try #require(surface.uiFont(for: .body, dynamicTypeSize: .accessibility5))
        let expected = UIFontMetrics(forTextStyle: .body).scaledFont(for: local, compatibleWith: accessibleTraits)
        #expect(large.familyName == local.familyName && accessible.familyName == local.familyName)
        #expect(abs(large.pointSize - 21) < 0.01)
        #expect(abs(accessible.pointSize - expected.pointSize) < 0.01)
        #expect(accessible.pointSize > large.pointSize)
        #expect(surface.uiFont(for: .body, dynamicTypeSize: .accessibility5) == accessible)
        #expect(HostTypographyRole.allCases.allSatisfy { HanlinHostSurface.original.uiFont(for: $0) == nil })
    }

    @Test func missingLocalFaceUsesSemanticSystemDesignAndCurrentCategory() throws {
        let surface = HanlinHostSurface(.init(title: "Fallback", typography: .init(code:
            .init(.callout, design: .monospaced, weight: .bold,
                  installedFont: .init(postScriptName: "HanlinMissingFace987654321", basePointSize: 19)))))
        let small = try #require(surface.uiFont(for: .code, dynamicTypeSize: .large))
        let large = try #require(surface.uiFont(for: .code, dynamicTypeSize: .accessibility5))
        #expect(!surface.usesInstalledFont(for: .code))
        // UIKit's semantic SF Mono descriptor does not report traitMonoSpace
        // on iOS 27. Verify actual glyph advances, including accessibility size.
        for font in [small, large] {
            let narrow = ("iiii" as NSString).size(withAttributes: [.font: font]).width
            let wide = ("WWWW" as NSString).size(withAttributes: [.font: font]).width
            let digits = ("0123" as NSString).size(withAttributes: [.font: font]).width
            #expect(narrow > 0 && abs(narrow - wide) < 0.01 && abs(digits - wide) < 0.01)
        }
        #expect(small.fontDescriptor.symbolicTraits.contains(.traitBold))
        #expect(large.pointSize > small.pointSize)
        #expect(small.pointSize == UIFont.preferredFont(forTextStyle: .callout,
            compatibleWith: UITraitCollection(preferredContentSizeCategory: .large)).pointSize)
    }

    @Test func originalMarkdownConsumesRolesAndRestoresItsExactDefaults() async throws {
        let control = Control()
        let record = MarkdownRecord()
        let descriptor = try allRoles()
        try await withHosted(MarkdownFixture(control: control, record: record)) { host in
            try await eventually { record.config != nil }
            let original = try #require(record.config)
            #expect(original.paragraphStyle.textFonts.normal == HanlinTypography.uiFont(.body))
            #expect(original.headingStyle.h1Font.normal == HanlinTypography.uiFont(.title1))
            #expect(original.headingStyle.h6Font.normal == HanlinTypography.uiFont(.subheadline))
            #expect(original.citationConfig.font == HanlinTypography.uiFont(.caption1))
            #expect(original.inlineStyle == MarkdownRenderConfig.default.inlineStyle)
            #expect(original.tableStyle == MarkdownRenderConfig.default.tableStyle)

            control.surface = descriptor
            try await eventually { record.config?.paragraphStyle.textFonts.normal.familyName != original.paragraphStyle.textFonts.normal.familyName }
            let configured = try #require(record.config)
            let surface = HanlinHostSurface(descriptor)
            let body = try #require(surface.uiFont(for: .body, dynamicTypeSize: .large))
            #expect(configured.paragraphStyle.textFonts.normal == body)
            #expect(configured.orderedListStyle.textFonts.normal == body)
            #expect(configured.blockQuoteStyle.textFonts.normal == body)
            #expect(configured.tableStyle.textFonts.normal == body && configured.inlineStyle.linkTextFont == body)
            let headings = [configured.headingStyle.h1Font, configured.headingStyle.h2Font,
                configured.headingStyle.h3Font, configured.headingStyle.h4Font,
                configured.headingStyle.h5Font, configured.headingStyle.h6Font]
            #expect(headings.allSatisfy { $0.normal == surface.uiFont(for: .headline, dynamicTypeSize: .large) })
            #expect(configured.citationConfig.font == surface.uiFont(for: .source, dynamicTypeSize: .large))
            #expect(configured.codeBlockConfig.codeTextFonts.normal == surface.uiFont(for: .code, dynamicTypeSize: .large))
            #expect(configured.inlineStyle.codeTextFont == surface.uiFont(for: .code, dynamicTypeSize: .large))
            #expect(configured.codeBlockConfig.chromeTextFonts.normal == surface.uiFont(for: .metadata, dynamicTypeSize: .large))
            #expect(configured.inlineStyle.linkUnderlineStyle == original.inlineStyle.linkUnderlineStyle)
            #expect(configured.inlineStyle.codeBackgroundColor == original.inlineStyle.codeBackgroundColor)
            #expect(configured.tableStyle.borderColor == original.tableStyle.borderColor)
            #expect(configured.imageConfig == original.imageConfig && configured.textSelectionConfig == original.textSelectionConfig)

            control.dynamicType = .accessibility5
            control.direction = .rightToLeft
            control.scheme = .dark
            try await eventually {
                record.config?.paragraphStyle.textFonts.normal == surface.uiFont(for: .body, dynamicTypeSize: .accessibility5)
                    && record.config?.citationConfig.iconOnTrailingEdge == true
            }
            #expect(record.config?.paragraphStyle.textFonts.normal.pointSize ?? 0 > body.pointSize)
            host.view.layoutIfNeeded()
            control.surface = nil
            control.dynamicType = .large
            control.direction = .leftToRight
            control.scheme = .light
            try await eventually { record.config == original }
            control.surface = .init(title: "Title only")
            try await eventually { record.seenTitle == "Title only" }
            #expect(record.config == original)
            control.surface = .init(schemaVersion: 999, title: "Unsupported", typography: descriptor.typography)
            try await eventually { record.seenTitle == nil }
            #expect(record.config == original)
        }
    }

    @Test func existingMarkdownConfigurationHookStillControlsFinalRendererLayout() async throws {
        let control = Control(surface: try allRoles())
        let record = MarkdownRecord()
        control.useFinalOverride = true
        try await withHosted(MarkdownFixture(control: control, record: record).fixedSize()) { host in
            try await eventually { record.config != nil && record.renderedCount > 0 }
            let initial = host.sizeThatFits(in: CGSize(width: 800, height: 1_000))
            // A final hook override changes the real Markdown renderer's height,
            // after it receives the host's body font. No alternate renderer runs.
            control.overrideSize = 72
            try await eventually { host.sizeThatFits(in: CGSize(width: 800, height: 1_000)).height > initial.height + 10 }
            #expect(record.config?.paragraphStyle.textFonts.normal == HanlinHostSurface(control.surface).uiFont(for: .body, dynamicTypeSize: .large))
        }
    }

    @Test func nativeComposerChangesFontInPlaceRetainingDraftSelectionAndFocus() async throws {
        let first = try allRoles()
        let control = Control(surface: first)
        let record = EditorRecord()
        try await withHosted(EditorFixture(control: control, record: record)) { _ in
            try await eventually { record.editor != nil }
            let editor = try #require(record.editor)
            let draft = control.draft
            let originalSelection = NSRange(location: 3, length: 4)
            #expect(editor.becomeFirstResponder())
            editor.selectedRange = originalSelection
            let expected = HanlinHostSurface(first).uiFont(for: .composer, dynamicTypeSize: .large)
            #expect(editor.font == expected)
            control.dynamicType = .accessibility3
            try await eventually { editor.font == HanlinHostSurface(first).uiFont(for: .composer, dynamicTypeSize: .accessibility3) }
            #expect(record.editor === editor && editor.isFirstResponder)
            #expect(editor.selectedRange == originalSelection)
            #expect((editor.text ?? "").utf8.elementsEqual(draft.utf8) && control.draft.utf8.elementsEqual(draft.utf8))

            editor.setMarkedText("測試", selectedRange: NSRange(location: 2, length: 0))
            try #require(editor.markedTextRange != nil)
            let composingFont = editor.font
            control.surface = .init(title: "Changed", typography: .init(composer: .init(.title2, design: .serif)))
            try await eventually { record.title == "Changed" }
            #expect(editor.font == composingFont && editor.markedTextRange != nil)
            editor.unmarkText()
            editor.delegate?.textViewDidChange?(editor)
            try await eventually { editor.font == HanlinHostSurface(control.surface).uiFont(for: .composer, dynamicTypeSize: .accessibility3) }
            #expect(record.editor === editor && editor.isFirstResponder)

            // Cancel an IME composition back to the exact original bytes. The
            // actual UITextInput end path must apply the pending font without
            // relying on a changed Binding, forced redraw or simulated delegate.
            let beforeCancellation = control.draft
            let writesBeforeCancellation = control.draftWrites
            let cancellationSelection = NSRange(location: 1, length: 0)
            editor.selectedRange = cancellationSelection
            editor.setMarkedText("試", selectedRange: NSRange(location: 1, length: 0))
            try #require(editor.markedTextRange != nil)
            let beforeCancellationFont = editor.font
            control.surface = .init(title: "Cancel", typography: .init(composer: .init(.footnote, design: .rounded, weight: .medium)))
            try await eventually { record.title == "Cancel" }
            #expect(editor.font == beforeCancellationFont && editor.markedTextRange != nil)
            editor.setMarkedText("", selectedRange: NSRange(location: 0, length: 0))
            editor.unmarkText()
            try #require(editor.markedTextRange == nil)
            #expect(editor.font == HanlinHostSurface(control.surface).uiFont(for: .composer, dynamicTypeSize: .accessibility3))
            #expect(control.draftWrites == writesBeforeCancellation)
            #expect(control.draft.utf8.elementsEqual(beforeCancellation.utf8))
            #expect((editor.text ?? "").utf8.elementsEqual(beforeCancellation.utf8))
            #expect(editor.selectedRange == cancellationSelection && record.editor === editor && editor.isFirstResponder)

            let committedDraft = control.draft
            let committedSelection = editor.selectedRange
            control.surface = nil
            try await eventually { editor.font == HanlinTypography.uiFont(.body) }
            #expect(record.editor === editor && editor.isFirstResponder)
            #expect(editor.selectedRange == committedSelection)
            #expect((editor.text ?? "").utf8.elementsEqual(committedDraft.utf8))
        }
    }

    @Test func nativeSearchUsesBodyFontWithoutReplacingSearchTextOrView() async throws {
        let control = Control(surface: try allRoles())
        let record = SearchRecord()
        try await withHosted(SearchFixture(control: control, record: record)) { host in
            try await eventually { find(UISearchTextField.self, in: host.view) != nil }
            let search = try #require(find(UISearchTextField.self, in: host.view))
            #expect(search.font == HanlinHostSurface(control.surface).uiFont(for: .body, dynamicTypeSize: .large))
            let text = try #require(search.text)
            control.dynamicType = .accessibility2
            try await eventually { search.font == HanlinHostSurface(control.surface).uiFont(for: .body, dynamicTypeSize: .accessibility2) }
            #expect(search === find(UISearchTextField.self, in: host.view) && search.text == text)
            #expect(search.becomeFirstResponder())

            func select(_ range: NSRange) throws {
                let start = try #require(search.position(from: search.beginningOfDocument, offset: range.location))
                let end = try #require(search.position(from: start, offset: range.length))
                search.selectedTextRange = try #require(search.textRange(from: start, to: end))
            }
            func selection() throws -> NSRange {
                let range = try #require(search.selectedTextRange)
                return NSRange(location: search.offset(from: search.beginningOfDocument, to: range.start),
                    length: search.offset(from: range.start, to: range.end))
            }

            // Commit the same selected characters: no Binding mutation can
            // provide a later updateUIView that conceals a deferred-font bug.
            let writes = control.draftWrites
            let originalRange = NSRange(location: 1, length: 1)
            try select(originalRange)
            search.setMarkedText((text as NSString).substring(with: originalRange),
                selectedRange: NSRange(location: 1, length: 0))
            try #require(search.markedTextRange != nil)
            let originalFont = search.font
            let changedHost = HostSurfaceDescriptor(title: "Changed search host",
                typography: .init(body: .init(.title2, design: .serif, weight: .medium)))
            control.surface = changedHost
            try await eventually { record.surface == changedHost }
            #expect(search.font == originalFont && search.markedTextRange != nil)
            let beforeCompletion = try selection()
            search.unmarkText()
            #expect(search.markedTextRange == nil)
            #expect(search.font == HanlinHostSurface(changedHost).uiFont(for: .body, dynamicTypeSize: .accessibility2))
            let afterCompletion = try selection()
            #expect(afterCompletion == beforeCompletion)
            #expect(control.draftWrites == writes)
            #expect((search.text ?? "").utf8.elementsEqual(text.utf8) && control.draft.utf8.elementsEqual(text.utf8))
            #expect(search === find(UISearchTextField.self, in: host.view) && search.isFirstResponder)

            // Cancel a marked replacement that retained the original characters.
            // Restoring that original marked text cannot legitimately change the
            // Binding. Native callbacks stay attached; no delegate simulation,
            // root-view replacement or forced layout follows composition end.
            let originalCharacters = (text as NSString).substring(with: originalRange)
            try select(originalRange)
            search.setMarkedText(originalCharacters, selectedRange: NSRange(location: 1, length: 0))
            try #require(search.markedTextRange != nil)
            let cancellationSelection = try selection()
            let changedFont = search.font
            control.surface = nil
            try await eventually { record.surface == nil }
            #expect(search.font == changedFont && search.markedTextRange != nil)
            search.setMarkedText(originalCharacters, selectedRange: NSRange(location: 1, length: 0))
            search.unmarkText()
            #expect(search.markedTextRange == nil)
            #expect(search.font == HanlinTypography.uiFont(.body))
            let afterCancellation = try selection()
            #expect(afterCancellation == cancellationSelection)
            #expect(control.draftWrites == writes)
            #expect((search.text ?? "").utf8.elementsEqual(text.utf8) && control.draft.utf8.elementsEqual(text.utf8))
            #expect(search === find(UISearchTextField.self, in: host.view) && search.isFirstResponder)
        }
    }

    @Test func canonicalComposerSlotUsesComposerRoleAndHonorsExplicitAppearance() async throws {
        let control = Control(surface: try allRoles())
        let body = FontRecord(), composer = FontRecord()
        try await withHosted(SlotFixture(control: control, bodyRecord: body, composerRecord: composer)) { _ in
            try await eventually { body.value != nil && composer.value != nil }
            #expect(body.value == HanlinHostSurface(control.surface).font(for: .body))
            #expect(composer.value == HanlinHostSurface(control.surface).font(for: .composer))
            #expect(body.value != composer.value)
            control.explicitComposerFont = .system(size: 41, weight: .black)
            try await eventually { composer.value == control.explicitComposerFont }
            control.surface = nil
            try await eventually { body.value == Font.footnote }
            #expect(composer.value == control.explicitComposerFont)
            control.explicitComposerFont = nil
            try await eventually { composer.value == Font.footnote }
        }
    }

    @Test(arguments: [HostTypographyRole.source, .metadata, .headline])
    func originalSwiftUILabelsRenderTheirSpecificRole(role: HostTypographyRole) async throws {
        let control = Control()
        let local = try localFont(size: 54)
        let token = HostTypographyToken(.body, installedFont: .init(postScriptName: local.fontName, basePointSize: 54))
        let typography: HostTypography = switch role {
        case .source: .init(source: token)
        case .metadata: .init(metadata: token)
        default: .init(headline: token)
        }
        try await withHosted(LabelsFixture(control: control, role: role).fixedSize()) { host in
            let original = host.sizeThatFits(in: CGSize(width: 900, height: 1_000))
            control.surface = .init(title: "Large role", typography: typography)
            try await eventually { host.sizeThatFits(in: CGSize(width: 900, height: 1_000)).height > original.height + 12 }
            control.surface = nil
            try await eventually { abs(host.sizeThatFits(in: CGSize(width: 900, height: 1_000)).height - original.height) < 1 }
        }
    }

    private func localFont(size: CGFloat) throws -> UIFont {
        try #require(["CourierNewPSMT", "Georgia", "TimesNewRomanPSMT", "Avenir-Book"]
            .compactMap { UIFont(name: $0, size: size) }.first, "The native fixture requires an actually installed font")
    }

    private func allRoles() throws -> HostSurfaceDescriptor {
        let name = try localFont(size: 20).fontName
        func token(_ style: HostTextStyle, _ size: Double) -> HostTypographyToken {
            .init(style, installedFont: .init(postScriptName: name, basePointSize: size))
        }
        return .init(title: "All roles", typography: .init(body: token(.body, 19),
            headline: token(.headline, 25), source: token(.caption, 13), code: token(.callout, 17),
            metadata: token(.caption2, 11), composer: token(.body, 23)))
    }

    private func eventually(_ condition: @MainActor () -> Bool) async throws {
        let clock = ContinuousClock(), deadline = ContinuousClock.now.advanced(by: .seconds(4))
        while !condition(), clock.now < deadline { try await Task.sleep(for: .milliseconds(20)) }
        try #require(condition(), "The actual original native consumer did not reach its expected state")
    }

    private func withHosted<Content: View>(_ content: Content,
        operation: @MainActor (UIHostingController<Content>) async throws -> Void) async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let previous = scene.windows.first { $0.isKeyWindow }
        let window = UIWindow(windowScene: scene)
        let host = UIHostingController(rootView: content)
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.loadViewIfNeeded()
        host.view.layoutIfNeeded()
        defer { host.view.endEditing(true); window.isHidden = true; window.rootViewController = nil; previous?.makeKey() }
        try await operation(host)
    }

    private func find<T: UIView>(_ type: T.Type, in view: UIView) -> T? {
        if let match = view as? T { return match }
        return view.subviews.lazy.compactMap { find(type, in: $0) }.first
    }

    @Observable fileprivate final class Control {
        var surface: HostSurfaceDescriptor?
        var dynamicType = DynamicTypeSize.large
        var direction = LayoutDirection.leftToRight
        var scheme = ColorScheme.light
        var draft = "שלום e\u{301} retained draft"
        var draftWrites = 0
        var height: CGFloat = 38
        var explicitComposerFont: Font?
        var useFinalOverride = false
        var overrideSize: CGFloat = 14
        init(surface: HostSurfaceDescriptor? = nil) { self.surface = surface }
    }

    @MainActor private final class MarkdownRecord {
        var config: MarkdownRenderConfig?
        var seenTitle: String?
        var renderedCount = 0
    }
    private struct MarkdownFixture: View {
        let control: Control
        let record: MarkdownRecord
        var body: some View {
            let override = control.useFinalOverride, size = control.overrideSize
            HanlinMarkdownView(text: "Original Markdown text", onRendered: { record.renderedCount += 1 })
                .hanlinMarkdownConfiguration { config in
                    record.config = config
                    record.seenTitle = HanlinHostSurface(control.surface).title
                    guard override else { return config }
                    let font = UIFont.systemFont(ofSize: size)
                    return config.withParagraphStyle(value: .init(textFonts: .init(normal: font,
                        italic: nil, bold: nil, boldItalic: nil, preferredLetterSpacing: nil, preferredLineHeight: nil), textColor: .primary))
                }
                .hanlinHostSurfaceStyle(control.surface)
                .environment(\.dynamicTypeSize, control.dynamicType)
                .environment(\.layoutDirection, control.direction)
                .environment(\.colorScheme, control.scheme)
        }
    }

    @MainActor private final class EditorRecord { var editor: UITextView?; var title: String? }
    private struct EditorFixture: View {
        @Bindable var control: Control
        let record: EditorRecord
        var body: some View {
            NativeMultilineTextEditor(text: Binding(get: { control.draft }, set: { control.draft = $0; control.draftWrites += 1 }), textHeight: $control.height,
                onLifecycleEvent: { view, event in
                    if case .attached = event { record.editor = view; record.title = control.surface?.title }
                })
                .frame(width: 320, height: 160)
                .hanlinHostSurfaceStyle(control.surface)
                .environment(\.dynamicTypeSize, control.dynamicType)
        }
    }
    private struct SearchFixture: View {
        @Bindable var control: Control
        let record: SearchRecord
        var body: some View {
            HanlinSearchField(text: Binding(get: { control.draft }, set: { control.draft = $0; control.draftWrites += 1 }),
                prompt: "Search", accessibilityIdentifier: "native-search-typography")
                .frame(width: 320)
                .background(SearchSurfaceProbe(record: record))
                .hanlinHostSurfaceStyle(control.surface)
                .environment(\.dynamicTypeSize, control.dynamicType)
        }
    }
    @MainActor private final class SearchRecord { var surface: HostSurfaceDescriptor? }
    private struct SearchSurfaceProbe: View {
        let record: SearchRecord
        @Environment(\.hanlinHostSurface) private var surface
        var body: some View {
            let _ = { record.surface = surface.resolution.descriptor }()
            Color.clear.frame(width: 0, height: 0)
        }
    }
    @MainActor private final class FontRecord { var value: Font? }
    private struct FontProbe: View {
        let record: FontRecord
        @Environment(\.font) private var font
        var body: some View { let _ = { record.value = font }(); Text("Original slot") }
    }
    private struct SlotFixture: View {
        let control: Control
        let bodyRecord: FontRecord
        let composerRecord: FontRecord
        var body: some View {
            HanlinChatView(shell: .init(id: "hanlin.standard", title: "Hanlin"), showsComposerBackdrop: false) {
                FontProbe(record: bodyRecord)
            } composer: { FontProbe(record: composerRecord) }
                .hanlinHostSurfaceStyle(control.surface)
                .hanlinChatAppearance(.init(conversationBackground: nil, composerFont: control.explicitComposerFont))
                .font(.footnote)
        }
    }
    private struct LabelsFixture: View {
        let control: Control
        let role: HostTypographyRole
        var body: some View {
            Group {
                if role == .headline {
                    HanlinToolActivityHeader(title: "Original title", status: "Done", symbol: "checkmark", isActive: false)
                } else {
                    HanlinSourcesButton(sources: [.init(id: "one", title: "Source", url: nil)], title: "Sources", action: {})
                }
            }.hanlinHostSurfaceStyle(control.surface).environment(\.dynamicTypeSize, .large)
        }
    }
}
#endif
