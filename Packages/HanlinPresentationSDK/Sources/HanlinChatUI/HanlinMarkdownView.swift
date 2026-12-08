#if canImport(UIKit)
import SwiftUI
import UIKit
import SwiftStreamingMarkdown
import HanlinPresentationKit
import HanlinRichUI

/// The original Hanlin paragraph, code, LaTeX, media and selection renderer.
/// Host persistence/navigation stays in callbacks and the original renderer's
/// environment modifiers. This does not introduce another Markdown parser.
@MainActor
public struct HanlinMarkdownView: View {
    public let text: String
    private let isStreaming: Bool
    private let isLiveResponse: Bool
    private let retentionID: String?
    @Environment(\.hanlinResponseMotion) private var responseMotion
    @Environment(\.chatMotion) private var chatMotion
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.scenePhase) private var scene
    @Environment(\.hanlinActivityBranchVisible) private var branchVisible
    private let imageConfig: ImageConfig
    private let mediaPolicy: OpenUIMediaPolicy
    private let documentParts: [MarkdownDocumentPart]?
    private let citationGroups: [HanlinCitationGroup]
    private let contextMenuItems: [TextContextMenuItem]
    private let onRendered: (@MainActor @Sendable () -> Void)?
    private let onSelectionAction: (@MainActor @Sendable (String, MarkdownTextSelection) -> Void)?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.hanlinHostSurface) private var hostSurface
    @Environment(\.hanlinMarkdownConfigurationTransform) private var configurationTransform
    @State private var listener = HanlinMarkdownListener()
    @State private var citationIcons: [URL: Data] = [:]

    public init(text: String, imageConfig: ImageConfig = .disabled,
                citationGroups: [HanlinCitationGroup] = [],
                contextMenuItems: [TextContextMenuItem] = [],
                onRendered: (@MainActor @Sendable () -> Void)? = nil,
                onSelectionAction: (@MainActor @Sendable (String, MarkdownTextSelection) -> Void)? = nil,
                documentParts: [MarkdownDocumentPart]? = nil, isStreaming: Bool = false, isLiveResponse: Bool? = nil,
                retentionID: String? = nil, mediaPolicy: OpenUIMediaPolicy = .inherited) {
        self.text = text; self.imageConfig = imageConfig; self.isStreaming = isStreaming
        self.isLiveResponse = isLiveResponse ?? isStreaming
        self.retentionID = retentionID
        self.mediaPolicy = mediaPolicy
        self.documentParts = documentParts
        self.citationGroups = citationGroups; self.contextMenuItems = contextMenuItems
        self.onRendered = onRendered; self.onSelectionAction = onSelectionAction
    }

    public var body: some View {
        let _ = dynamicTypeSize
        let _ = listener.update(onSelectionAction: onSelectionAction, onRendered: onRendered)
        MarkdownView(text: text, config: config, listener: listener, documentParts: documentParts,
            retentionID: retentionID, retainsCompletedDocument: !isLiveResponse)
            .id(mediaPolicy)
            .markdownParagraphLayout(.interface)
            .markdownLiveParagraphRenderer(liveParagraphRenderer)
            .transaction { if responseMotion.streaming == .wordReveal { $0.animation = nil } }
            // A growing sentence or a new part changes its scoped link, not
            // the source icon. Do not cancel/restart downloads for each delta.
            .task(id: citationIconURLs) { await loadCitationIcons() }
            .frame(maxWidth: .infinity, alignment: .leading)
            .environment(\.layoutDirection, presentationDirection)
    }

    /// Match the original Flow's direction only for simple homogeneous prose.
    /// Do not change the layout of rich Markdown or Hanlin Original.
    private var presentationDirection: LayoutDirection {
        guard responseMotion.streaming == .wordReveal, documentParts == nil,
              citationGroups.isEmpty, !imageConfig.enabled,
              text.rangeOfCharacter(from: CharacterSet(charactersIn: "\n\r\t*_`[]#|>")) == nil,
              let direction = HanlinML231Paragraph.uniformDirection(in: text)
        else { return layoutDirection }
        return direction
    }

    private var liveParagraphRenderer: MarkdownLiveParagraphRenderer? {
        guard isLiveResponse, responseMotion.streaming == .wordReveal,
              chatMotion.isAnimated, !reduceMotion, !voiceOver else { return nil }
        // Visibility is a clock gate, not a different document renderer.
        let animating = isStreaming && branchVisible && scene == .active
        return { content in
            guard let paragraph = HanlinML231Paragraph.words(in: content) else { return nil }
            return AnyView(HanlinML231RetainedParagraph(words: paragraph.words, rightToLeft: paragraph.rtl, isAnimating: animating, retentionID: retentionID))
        }
    }

    private var config: MarkdownRenderConfig {
        func fonts(_ style: UIFont.TextStyle, role: HostTypographyRole) -> TextFonts {
            let normal = hostSurface.uiFont(for: role, dynamicTypeSize: dynamicTypeSize) ?? HanlinTypography.uiFont(style)
            func variant(_ traits: UIFontDescriptor.SymbolicTraits) -> UIFont? {
                normal.fontDescriptor.withSymbolicTraits(traits).map { UIFont(descriptor: $0, size: 0) }
            }
            return TextFonts(normal: normal, italic: variant(.traitItalic), bold: variant(.traitBold),
                boldItalic: variant([.traitBold, .traitItalic]), preferredLetterSpacing: nil, preferredLineHeight: nil)
        }
        let body = MarkdownRenderConfig.MarkdownTextStyle(textFonts: fonts(.body, role: .body), textColor: .primary)
        let codeStyle = CodeBlockConfig.default
        let hostCodeFont = hostSurface.uiFont(for: .code, dynamicTypeSize: dynamicTypeSize)
        let codeFonts = TextFonts(normal: hostCodeFont ?? UIFont.monospacedSystemFont(ofSize: HanlinTypography.uiFont(.callout).pointSize, weight: .regular),
            italic: nil, bold: nil, boldItalic: nil, preferredLetterSpacing: nil, preferredLineHeight: nil)
        var original = MarkdownRenderConfig.default
            .withCitationConfig(value: .init(font: hostSurface.uiFont(for: .source, dynamicTypeSize: dynamicTypeSize) ?? HanlinTypography.uiFont(.caption1),
                textColor: .secondary, backgroundColor: Color.secondary.opacity(0.10),
                iconsByCitationURL: iconsByCitationURL, iconOnTrailingEdge: layoutDirection == .rightToLeft))
            .withImageConfig(imageConfig)
            .withShouldAnimateText(value: false)
            .withBlockSpacing(value: 12)
            .withParagraphStyle(value: body)
            .withCodeBlockConfig(value: .init(theme: codeStyle.theme, backgroundColor: codeStyle.backgroundColor,
                foregroundColor: codeStyle.foregroundColor, codeTextFonts: codeFonts, chromeTextFonts: fonts(.caption1, role: .metadata)))
            .withOrderedListStyle(value: body)
            .withBlockQuoteStyle(value: body)
            .withHeadingStyle(value: .init(h1Font: fonts(.title1, role: .headline), h2Font: fonts(.title2, role: .headline), h3Font: fonts(.title3, role: .headline),
                h4Font: fonts(.headline, role: .headline), h5Font: fonts(.subheadline, role: .headline), h6Font: fonts(.subheadline, role: .headline), textColor: .primary))
            .withTextSelectionConfig(value: .init(isEnabled: false, continuousSelection: true))
            .withTextContextMenu(value: contextMenuItems.isEmpty ? nil : TextContextMenu(menuGroups: [
                TextContextMenuGroup(title: nil, image: nil, displayInline: true, items: contextMenuItems)
            ]))
        // These paths previously used the renderer's defaults. Only an explicit
        // role changes them; nil keeps every original font and decoration.
        let hostBodyFont = hostSurface.uiFont(for: .body, dynamicTypeSize: dynamicTypeSize)
        if hostBodyFont != nil {
            let table = original.tableStyle
            original = original.withTableStyle(value: .init(textFonts: body.textFonts,
                headerTextColor: table.headerTextColor, regularTextColor: table.regularTextColor,
                headerBackgroundColor: table.headerBackgroundColor, borderColor: table.borderColor,
                actionButtonColor: table.actionButtonColor))
        }
        if hostBodyFont != nil || hostCodeFont != nil {
            let inline = original.inlineStyle
            original = original.withInlineStyle(value: .init(boldTextColor: inline.boldTextColor,
                linkTextFont: hostBodyFont ?? inline.linkTextFont, linkTextColor: inline.linkTextColor,
                linkUnderlineStyle: inline.linkUnderlineStyle, codeTextFont: hostCodeFont ?? inline.codeTextFont,
                codeTextColor: inline.codeTextColor, codeBackgroundColor: inline.codeBackgroundColor,
                codeUnderlineColor: inline.codeUnderlineColor))
        }
        // Apply the acquisition boundary after the host style hook; a style
        // transform may not silently re-enable network media for an embedded note.
        let configured = configurationTransform(original)
        return configured.withImageConfig(Self.permittedImageConfiguration(configured.imageConfig, policy: mediaPolicy))
    }

    private var citationIconURLs: [URL] {
        guard mediaPolicy == .inherited else { return [] }
        var seen = Set<URL>()
        return Array(citationGroups.compactMap { $0.sources.first?.iconURL }
            .filter { $0.scheme == "https" && seen.insert($0).inserted }.prefix(24))
    }

    private var iconsByCitationURL: [String: Data] {
        guard mediaPolicy == .inherited else { return [:] }
        var result: [String: Data] = [:]
        for group in citationGroups {
            if let url = group.sources.first?.iconURL, let data = citationIcons[url] {
                result[group.url.absoluteString] = data
            }
        }
        return result
    }

    static func permittedImageConfiguration(_ image: ImageConfig, policy: OpenUIMediaPolicy) -> ImageConfig {
        guard policy == .bundledOnly else { return image }
        // These are the original Markdown renderer's bundled-only resolvers.
        // They reject arbitrary file/data/http paths and do not acquire URLs.
        return ImageConfig(enabled: image.enabled, allowedImageTypes: image.allowedImageTypes.filter {
            switch $0 {
            case .assetCatalog, .bundledResource: true
            case .remote: false
            }
        }, fullscreenViewerEnabled: image.fullscreenViewerEnabled)
    }

    private func loadCitationIcons() async {
        let visibleKeys = Set(citationIconURLs)
        var loaded = citationIcons.filter { visibleKeys.contains($0.key) }
        let missing = citationIconURLs.filter { loaded[$0] == nil }
        // Each thumbnail already has a byte/decode/time bound. Fetch distinct
        // sites together so one slow favicon cannot block all following sites.
        await withTaskGroup(of: (URL, Data?).self) { group in
            for url in missing {
                group.addTask { (url, try? await HanlinIconThumbnailLoader.png(from: url)) }
            }
            for await (url, data) in group {
                if let data { loaded[url] = data }
            }
        }
        // One publication per source batch. Each icon must not rebuild the full
        // Markdown layout while the answer is being streamed.
        guard !Task.isCancelled, loaded != citationIcons else { return }
        citationIcons = loaded
    }
}


private struct HanlinMarkdownConfigurationKey: EnvironmentKey {
    static let defaultValue: @MainActor @Sendable (MarkdownRenderConfig) -> MarkdownRenderConfig = { $0 }
}

private extension EnvironmentValues {
    var hanlinMarkdownConfigurationTransform: @MainActor @Sendable (MarkdownRenderConfig) -> MarkdownRenderConfig {
        get { self[HanlinMarkdownConfigurationKey.self] }
        set { self[HanlinMarkdownConfigurationKey.self] = newValue }
    }
}

public extension View {
    /// Customizes the original renderer's complete configuration after Hanlin
    /// installs its original fonts, citations, media and selection callbacks.
    /// The identity transform is the default; the parser and view stay shared.
    func hanlinMarkdownConfiguration(
        _ transform: @escaping @MainActor @Sendable (MarkdownRenderConfig) -> MarkdownRenderConfig
    ) -> some View {
        environment(\.hanlinMarkdownConfigurationTransform, transform)
    }
}

/// The renderer retains its listener while streaming. Update callbacks without replacing
/// the native text view, so menu actions always save against the current source snapshot.
@MainActor
private final class HanlinMarkdownListener: MarkdownListener {
    private var onSelectionAction: (@MainActor @Sendable (String, MarkdownTextSelection) -> Void)?
    private var onRendered: (@MainActor @Sendable () -> Void)?

    func update(onSelectionAction: (@MainActor @Sendable (String, MarkdownTextSelection) -> Void)?,
                onRendered: (@MainActor @Sendable () -> Void)?) {
        self.onSelectionAction = onSelectionAction
        self.onRendered = onRendered
    }
    func onRender(markdown: RenderableDocument) async {
        if markdown != .empty { onRendered?() }
    }
    func onTextSelectionAction(id: String, selection: MarkdownTextSelection) async {
        guard !selection.text.isEmpty else { return }
        onSelectionAction?(id, selection)
    }

    func onContextMenuAppear(id: String, selectedContent: String) async {}
    func onContextMenuTap(id: String, selectedContent: String) async {}
    func onTableCopyTap(content: String) async { UIPasteboard.general.string = content }
    func onTableDownloadTap(content: String) async { UIPasteboard.general.string = content }
    func onImageTap(image: MarkdownImage) async {}
}


#endif
