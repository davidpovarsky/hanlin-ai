import HanlinLocalization
import SwiftUI
import SafariServices
import SwiftStreamingMarkdown
import UIKit
import HanlinPresentationKit
import HanlinChatUI

/// The shared renderer inside the original message bubble and translated/transcript text.
struct ChatMarkdownView: View {
    let text: String
    /// The current assistant row supplies its existing response lifecycle.
    /// History, translations and selection previews remain completed by default.
    var isStreaming = false
    /// Ordered model parts parse independently, so their block IDs need a stable namespace.
    var selectionPartID: UUID? = nil
    var messageText: String? = nil
    var documentParts: [MarkdownDocumentPart]? = nil
    var embeddedBlockRenderer: MarkdownEmbeddedBlockRenderer? = nil
    /// Exact aliases supplied by the composing host for historical leading OpenUI quotes.
    var sourceBlockPrefixAliases: [String: String] = [:]
    var savePersonal: (@MainActor @Sendable (ChatTextQuote) -> Void)?
    var saveKnowledge: (@MainActor @Sendable (String) -> Void)?
    var onRendered: (@MainActor @Sendable () -> Void)?
    var documentSelectionMode = false
    var onSelectionChanged: (@MainActor (ChatTextQuote) -> Void)?
    var selectAllRequest: Binding<Bool>?
    var allowsRemoteImages = true
    @Environment(\.hanlinMessageCitations) private var citations
    @Environment(\.chatExcerptSource) private var source
    @Environment(\.chatAttachReplyQuote) private var attachReplyQuote
    @Environment(\.chatSourceDestination) private var destination
    @Environment(\.chatMarkdownSelectionActivity) private var selectionActivity
    @Environment(\.chatMarkdownDidRender) private var markdownDidRender
    @State private var highlightedRequestID: UUID?

    var body: some View {
        let input = projectedDocument
        HanlinMessageMarkdownView(text: input.text, imageConfig: imageConfig,
            citationGroups: input.groups, contextMenuItems: contextMenuItems,
            documentParts: input.parts, embeddedBlockRenderer: embeddedBlockRenderer,
            onRendered: renderedHandler, onSelectionAction: selectionActionHandler,
            onSelectionActivity: selectionActivityHandler,
            onSelectionChanged: selectionChangedHandler,
            onTrace: { event, fields in NativeToolTraceLogger.shared.log(event, fields) },
            highlight: highlight, documentSelectionMode: documentSelectionMode,
            selectAllRequest: selectAllRequest, isStreaming: isStreaming,
            retentionID: documentSelectionMode ? nil : source.map {
                "app:" + $0.messageID.uuidString + ":" + (selectionPartID?.uuidString ?? "document")
            })
            // The original host keeps its own navigation and persisted source policy.
            .modifier(ChatLinkPresentation(citationGroups: input.groups))
            .task(id: destination?.id) { await updateHighlightLifetime() }
    }

    /// Citation rewriting stays scoped to the original Markdown parts. The
    /// surrounding native document owns selection across their boundaries.
    private var projectedDocument: (text: String, parts: [MarkdownDocumentPart]?, groups: [HanlinCitationGroup]) {
        guard let documentParts else {
            let projection = citations?.projection(for: text, partID: selectionPartID?.uuidString)
            return (projection?.markdown ?? text, nil, projection?.groups ?? [])
        }
        var groups: [HanlinCitationGroup] = []
        var urls = Set<URL>()
        let parts = documentParts.map { part -> MarkdownDocumentPart in
            guard case .markdown(let markdown) = part.content else { return part }
            let projection = citations?.projection(for: markdown, partID: part.id)
            for group in projection?.groups ?? [] where urls.insert(group.url).inserted { groups.append(group) }
            return MarkdownDocumentPart(id: part.id, sourcePrefix: part.sourcePrefix,
                markdown: projection?.markdown ?? markdown)
        }
        return (text, parts, groups)
    }

    private var renderedHandler: @MainActor @Sendable () -> Void {
        { [onRendered, messageID = source?.messageID, markdownDidRender] in
            onRendered?()
            if let messageID { markdownDidRender?(messageID) }
        }
    }

    private var selectionActionHandler: @MainActor @Sendable (String, MarkdownTextSelection) -> Void {
        { [savePersonal = scopedSavePersonal, saveKnowledge, reply = scopedReplyQuote] actionID, selection in
            if actionID == "hanlin.savePersonal" {
                savePersonal?(ChatTextQuote(text: selection.text, renderedText: selection.renderedText,
                    range: selection.range, sourceBlockID: selection.sourceBlockID))
            } else if actionID == "hanlin.quote" {
                reply?(ChatTextQuote(text: selection.text, renderedText: selection.renderedText,
                    range: selection.range, sourceBlockID: selection.sourceBlockID))
            } else if actionID == "hanlin.saveKnowledge" {
                saveKnowledge?(selection.text)
            }
        }
    }

    private var selectionActivityHandler: @MainActor @Sendable (UUID, Bool) -> Void {
        { [selectionActivity] activityID, active in selectionActivity?(activityID, active) }
    }

    private var selectionChangedHandler: @MainActor (MarkdownTextSelection) -> Void {
        { [onSelectionChanged] selection in
            onSelectionChanged?(ChatTextQuote(text: selection.text, renderedText: selection.renderedText,
                range: selection.range, sourceBlockID: selection.sourceBlockID))
        }
    }

    private func updateHighlightLifetime() async {
        let requestID = destination?.id
        highlightedRequestID = requestID
        guard let requestID else { return }
        do { try await Task.sleep(for: .seconds(4)) } catch { return }
        if highlightedRequestID == requestID { highlightedRequestID = nil }
    }

    private var highlight: MarkdownSelectionHighlight? {
        guard let destination, highlightedRequestID == destination.id, destination.messageID == source?.messageID,
              destination.permitsStoredSelection(in: messageText ?? text),
              let selection = destination.selection, let storedBlockID = selection.sourceBlockID else { return nil }
        let blockID: String
        let messagePrefix = "hanlin-message:"
        if storedBlockID.hasPrefix(messagePrefix) {
            // Whole-document quotes have their own coordinate space. Reopen
            // that exact surface instead of guessing which model part matched.
            guard documentSelectionMode else { return nil }
            blockID = String(storedBlockID.dropFirst(messagePrefix.count))
        } else if documentParts != nil {
            // The composing host may retain an exact old prefix for its leading
            // OpenUI paragraph. Message, text and UTF-16 range validation remain
            // unchanged; repeated words in another model part are never searched.
            blockID = currentSourceBlockID(for: storedBlockID)
        } else if let selectionPartID {
            let prefix = "hanlin-part:\(selectionPartID.uuidString):"
            guard storedBlockID.hasPrefix(prefix) else { return nil }
            blockID = String(storedBlockID.dropFirst(prefix.count))
        } else {
            guard !storedBlockID.hasPrefix("hanlin-part:") else { return nil }
            blockID = storedBlockID
        }
        return MarkdownSelectionHighlight(sourceBlockID: blockID, renderedText: selection.renderedText, range: selection.range)
    }

    func currentSourceBlockID(for storedBlockID: String) -> String {
        guard let documentParts else { return storedBlockID }
        for (legacyPrefix, currentPrefix) in sourceBlockPrefixAliases.sorted(by: { $0.key.count > $1.key.count }) {
            guard storedBlockID.hasPrefix(legacyPrefix), documentParts.contains(where: { part in
                guard case .markdown = part.content else { return false }
                return part.sourcePrefix == currentPrefix
            }) else { continue }
            return currentPrefix + String(storedBlockID.dropFirst(legacyPrefix.count))
        }
        return storedBlockID
    }

    private var scopedSavePersonal: (@MainActor @Sendable (ChatTextQuote) -> Void)? {
        guard let savePersonal else { return nil }
        if documentSelectionMode {
            return { quote in
                savePersonal(ChatTextQuote(text: quote.text, renderedText: quote.renderedText, range: quote.range,
                    sourceBlockID: quote.sourceBlockID.map { "hanlin-message:\($0)" }))
            }
        }
        guard documentParts == nil, let selectionPartID else { return savePersonal }
        return { quote in
            savePersonal(ChatTextQuote(text: quote.text, renderedText: quote.renderedText, range: quote.range,
                sourceBlockID: quote.sourceBlockID.map { "hanlin-part:\(selectionPartID.uuidString):\($0)" }))
        }
    }

    private var scopedReplyQuote: (@MainActor @Sendable (ChatTextQuote) -> Void)? {
        guard let attachReplyQuote, messageText != nil || documentSelectionMode else { return nil }
        let prefix: String
        if documentSelectionMode { prefix = "hanlin-message:" }
        else if documentParts == nil, let selectionPartID { prefix = "hanlin-part:\(selectionPartID.uuidString):" }
        else { prefix = "" }
        return { selection in
            attachReplyQuote(selection.text, .init(text: selection.text, renderedText: selection.renderedText,
                range: selection.range, sourceBlockID: selection.sourceBlockID.map { prefix + $0 }))
        }
    }

    private var contextMenuItems: [TextContextMenuItem] {
        var items: [TextContextMenuItem] = []
        if scopedReplyQuote != nil {
            items.append(TextContextMenuItem(id: "hanlin.quote", title: HanlinQuoteCopyStrings.quote,
                image: UIImage(systemName: "quote.bubble")))
        }
        if savePersonal != nil { items.append(TextContextMenuItem(id: "hanlin.savePersonal", title: String(localized: "Save for myself", bundle: HanlinLocalization.bundle), image: UIImage(systemName: "bookmark"))) }
        if saveKnowledge != nil { items.append(TextContextMenuItem(id: "hanlin.saveKnowledge", title: String(localized: "Save to knowledge", bundle: HanlinLocalization.bundle), image: UIImage(systemName: "backpack"))) }
        return items
    }

    private var imageConfig: ImageConfig {
        guard allowsRemoteImages else { return .disabled }
        #if HANLIN_A2UI_POC
        return ImageConfig(enabled: true,
            allowedImageTypes: [.remote(allowedDomains: [])], fullscreenViewerEnabled: true)
        #else
        return .disabled
        #endif
    }
}

struct ChatLinkPresentation: ViewModifier {
    var citationGroups: [HanlinCitationGroup] = []
    @State private var browser = ChatWebBrowser()
    @State private var citationGroup: HanlinCitationGroup?

    func body(content: Content) -> some View {
        content
            .background { browser.presentationAnchor }
            .environment(\.openURL, OpenURLAction { url in
                if url.scheme == "hanlin-citation" {
                    guard let group = citationGroups.first(where: { $0.url == url }) else { return .discarded }
                    citationGroup = group
                    return .handled
                }
                return browser.open(url) ? .handled : .discarded
            })
            .sheet(item: $citationGroup) { group in
                ChatResourceSourcesSheet(sources: group.sources)
            }
    }
}

struct ChatResourceSourcesSheet: View {
    let sources: [HanlinSourceReference]
    var openKnowledge: ((String) -> Void)? = nil
    @State private var browser = ChatWebBrowser()

    var body: some View {
        HanlinSourcesList(sources: sources, title: String(localized: "reference_materials", bundle: HanlinLocalization.bundle)) { source in
            if let url = source.url, url.scheme != nil {
                browser.open(url)
            } else {
                openKnowledge?(source.title)
            }
        }
        .background { browser.presentationAnchor }
    }
}

struct ChatWebLink {
    let url: URL

    init?(_ url: URL) {
        guard url.baseURL == nil, var parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let scheme = parts.scheme?.lowercased(), scheme == "http" || scheme == "https",
              let host = parts.host, !host.isEmpty,
              host.rangeOfCharacter(from: .whitespacesAndNewlines.union(.controlCharacters)) == nil,
              parts.user == nil, parts.password == nil else { return nil }
        parts.scheme = scheme
        guard let normalized = parts.url else { return nil }
        self.url = normalized
    }

    var chromeURL: URL? {
        var parts = URLComponents(url: url, resolvingAgainstBaseURL: false)
        parts?.scheme = url.scheme?.lowercased() == "https" ? "googlechromes" : "googlechrome"
        return parts?.url
    }
}

@MainActor
final class ChatWebBrowser: NSObject, @MainActor SFSafariViewControllerDelegate {
    private weak var anchor: UIView?

    var presentationAnchor: some View {
        Anchor(browser: self)
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    @discardableResult
    func open(_ url: URL) -> Bool {
        guard let link = ChatWebLink(url), var presenter = anchor?.window?.rootViewController else { return false }
        while let presented = presenter.presentedViewController {
            if presented is SFSafariViewController { return true }
            guard !presented.isBeingDismissed else { return false }
            presenter = presented
        }
        guard !presenter.isBeingPresented, presenter.viewIfLoaded?.window != nil else { return false }

        let safari = SFSafariViewController(url: link.url)
        safari.delegate = self
        presenter.present(safari, animated: true)
        return true
    }

    func safariViewController(
        _ controller: SFSafariViewController,
        activityItemsFor url: URL,
        title: String?
    ) -> [UIActivity] {
        guard let link = ChatWebLink(url) else { return [] }
        var activities: [UIActivity] = [
            ExternalBrowserActivity(destination: link.url, identifier: "default",
                title: String(localized: "Open in default browser", bundle: HanlinLocalization.bundle),
                symbol: "arrow.up.right.square")
        ]
        if let chrome = link.chromeURL, UIApplication.shared.canOpenURL(chrome) {
            activities.append(ExternalBrowserActivity(destination: chrome, identifier: "chrome",
                title: String(localized: "Open in Chrome", bundle: HanlinLocalization.bundle),
                symbol: "globe"))
        }
        return activities
    }

    private struct Anchor: UIViewRepresentable {
        let browser: ChatWebBrowser

        func makeUIView(context: Context) -> UIView {
            let view = UIView()
            view.isUserInteractionEnabled = false
            browser.anchor = view
            return view
        }

        func updateUIView(_ view: UIView, context: Context) {
            browser.anchor = view
        }
    }

    private final class ExternalBrowserActivity: UIActivity {
        let destination: URL
        let identifier: String
        let title: String
        let symbol: String
        private let opener: Opener

        @MainActor
        init(destination: URL, identifier: String, title: String, symbol: String) {
            self.destination = destination
            self.identifier = identifier
            self.title = title
            self.symbol = symbol
            opener = Opener()
            super.init()
            opener.activity = self
        }

        override var activityType: UIActivity.ActivityType? { .init("hanlin.browser." + identifier) }
        override var activityTitle: String? { title }
        override var activityImage: UIImage? { UIImage(systemName: symbol) }
        override func canPerform(withActivityItems activityItems: [Any]) -> Bool { true }

        override func perform() {
            let destination = destination
            let opener = opener
            MainActor.assumeIsolated {
                opener.open(destination)
            }
        }

        // UIActivity.perform is nonisolated; keep its escaping completion on MainActor.
        @MainActor
        private final class Opener {
            weak var activity: UIActivity?

            func open(_ destination: URL) {
                guard let activity else { return }
                UIApplication.shared.open(destination, options: [:]) { opened in
                    activity.activityDidFinish(opened)
                }
            }
        }
    }
}
