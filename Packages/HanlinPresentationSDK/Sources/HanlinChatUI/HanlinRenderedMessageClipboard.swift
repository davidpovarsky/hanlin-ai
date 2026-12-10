#if canImport(UIKit)
import Foundation
import UIKit
import UniformTypeIdentifiers
import HanlinPresentationKit
@preconcurrency import SwiftStreamingMarkdown
@preconcurrency import Markdown

/// Copy semantic content, not the model wire format. Both representations
/// are built from the same Markdown AST used by the original renderer.
/// A host may supply safe text exported by an already-rendered rich component;
/// an unevaluated program is never substituted for that text.
public struct HanlinRenderedClipboardPayload: Equatable, Sendable {
    public let plainText: String
    public let html: String
    let styledRuns: [HanlinClipboardStyledRun]

    /// Native rich text without importing model-supplied HTML or remote assets.
    @MainActor public func rtfData() -> Data? {
        HanlinClipboardNativeRTF.data(plainText: plainText, runs: styledRuns)
    }
    public var isEmpty: Bool { plainText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
}

public enum HanlinRenderedMessageClipboard {
    /// Source part IDs are the original splitter's stable identifiers.
    /// Rich values are supplied by the host's rendered result, not by the model DSL.
    public static func payload(markdown source: String,
                               identity: PresentationMessageIdentity,
                               citationLabels: [String: String] = [:],
                               renderedRichText: [String: String] = [:]) async -> HanlinRenderedClipboardPayload {
        let parts = OpenUIInlineParts.split(source, identity: identity, catalogs: [], isStreaming: false)
        return await payload(parts: parts, citationLabels: citationLabels, renderedRichText: renderedRichText)
    }

    public static func payload(parts: [MessageRichPart], citationLabels: [String: String] = [:],
                               renderedRichText: [String: String] = [:]) async -> HanlinRenderedClipboardPayload {
        var text: [String] = []
        var html: [String] = []
        var styledRuns: [HanlinClipboardStyledRun] = []
        var styledByteCount = 0
        var canWriteRTF = true
        func appendText(_ fragment: Fragment) {
            guard !fragment.text.isEmpty else { return }
            if canWriteRTF {
                let separatorCount = text.isEmpty ? 0 : 1
                let nextBytes = styledByteCount + fragment.text.utf8.count + separatorCount * 2
                if fragment.runs.isEmpty || nextBytes > HanlinClipboardNativeRTF.maximumTextBytes
                    || styledRuns.count + fragment.runs.count + separatorCount > HanlinClipboardNativeRTF.maximumRuns {
                    canWriteRTF = false
                    styledRuns.removeAll(keepingCapacity: false)
                } else {
                    if separatorCount != 0 { styledRuns.append(.init("\n\n")) }
                    styledRuns += fragment.runs
                    styledByteCount = nextBytes
                }
            }
            text.append(fragment.text)
        }
        for part in parts {
            switch part.payload {
            case .markdown(let markdown):
                let doc = await MarkdownParserImpl().parse(text: markdown)
                let rendered = Renderer(citationLabels: citationLabels).render(doc)
                appendText(rendered)
                if !rendered.html.isEmpty { html.append(rendered.html) }
            case .openUI:
                if let value = renderedRichText[part.id], !value.isEmpty {
                    appendText(Fragment(value))
                    html.append("<p style=\"white-space:pre-wrap\">" + escape(value) + "</p>")
                }
            }
        }
        return .init(plainText: text.joined(separator: "\n\n").trimmingCharacters(in: .whitespacesAndNewlines),
                     html: wrap(html.joined(separator: "\n")), styledRuns: styledRuns)
    }

    /// The selected text already comes from the native renderer. Do not parse
    /// a literal asterisk, code, or selected Markdown punctuation a second time.
    public static func selection(_ text: String) -> HanlinRenderedClipboardPayload {
        .init(plainText: text, html: wrap("<p style=\"white-space:pre-wrap\">" + escape(text) + "</p>"), styledRuns: [.init(text)])
    }

    @MainActor
    @discardableResult
    public static func copy(_ payload: HanlinRenderedClipboardPayload) -> Bool {
        copy(payload, to: .general)
    }

    /// Named pasteboards allow native verification without touching the user's
    /// general clipboard. All three representations are a single paste item.
    @MainActor @discardableResult
    static func copy(_ payload: HanlinRenderedClipboardPayload, to pasteboard: UIPasteboard) -> Bool {
        guard !payload.isEmpty else { return false }
        let html = Data(payload.html.utf8)
        var item: [String: Any] = [
            UTType.utf8PlainText.identifier: payload.plainText,
            UTType.html.identifier: html
        ]
        if let rtf = payload.rtfData() { item[UTType.rtf.identifier] = rtf }
        pasteboard.setItems([item])
        return true
    }

    private static func wrap(_ body: String) -> String {
        "<html><head><meta charset=\"utf-8\"></head><body dir=\"auto\">" + body + "</body></html>"
    }

    private static func escape(_ value: String) -> String {
        value.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&#39;")
    }

    private struct Fragment {
        var text: String
        var html: String
        var runs: [HanlinClipboardStyledRun]

        init(_ text: String = "", _ html: String = "", runs: [HanlinClipboardStyledRun]? = nil) {
            self.text = text
            self.html = html
            self.runs = runs ?? (text.isEmpty || text.utf8.count > HanlinClipboardNativeRTF.maximumTextBytes
                ? [] : [.init(text)])
        }

        func styled(_ change: (inout HanlinClipboardStyledRun) -> Void) -> Self {
            var result = self
            for index in result.runs.indices { change(&result.runs[index]) }
            return result
        }

        static func combined(_ values: [Self], separator: String = "") -> Self {
            let text = values.map(\.text).joined(separator: separator)
            let html = values.map(\.html).joined(separator: separator.isEmpty ? "" : "\n")
            guard text.utf8.count <= HanlinClipboardNativeRTF.maximumTextBytes else {
                return .init(text, html, runs: [])
            }
            var runs: [HanlinClipboardStyledRun] = []
            for (index, value) in values.enumerated() {
                let separatorCount = index > 0 && !separator.isEmpty ? 1 : 0
                guard (value.text.isEmpty || !value.runs.isEmpty),
                      runs.count + value.runs.count + separatorCount <= HanlinClipboardNativeRTF.maximumRuns else {
                    return .init(text, html, runs: [])
                }
                if separatorCount != 0 { runs.append(.init(separator)) }
                runs += value.runs
            }
            return .init(text, html, runs: runs)
        }

        func prefixed(_ prefix: String) -> Self {
            let combined = prefix + text
            let styles = (text.isEmpty || !runs.isEmpty)
                && combined.utf8.count <= HanlinClipboardNativeRTF.maximumTextBytes
                && runs.count < HanlinClipboardNativeRTF.maximumRuns ? [.init(prefix)] + runs : []
            return .init(combined, escape(prefix) + html, runs: styles)
        }
    }

    private struct Renderer {
        let citationLabels: [String: String]

        private func join(_ node: any Markup, separator: String = "") -> Fragment {
            Fragment.combined(node.children.map { render($0) }, separator: separator)
        }

        private func tag(_ name: String, _ body: Fragment) -> Fragment {
            Fragment(body.text, "<" + name + ">" + body.html + "</" + name + ">", runs: body.runs)
        }

        func render(_ node: any Markup) -> Fragment {
            switch node {
            case let item as Markdown.Text: return Fragment(item.string, escape(item.string))
            case let item as InlineCode: return Fragment(item.code, "<code>" + escape(item.code) + "</code>").styled { $0.code = true }
            case let item as CodeBlock:
                // Preserve literal code, including punctuation, but not fencing.
                return Fragment(item.code, "<pre><code>" + escape(item.code) + "</code></pre>").styled { $0.code = true }
            case let item as Heading: return tag("h\(min(6, max(1, item.level)))", join(item)).styled { $0.heading = item.level }
            case is Paragraph: return tag("p", join(node))
            case is Strong: return tag("strong", join(node)).styled { $0.bold = true }
            case is Emphasis: return tag("em", join(node)).styled { $0.italic = true }
            case is Strikethrough: return tag("s", join(node)).styled { $0.strike = true }
            case is SoftBreak: return Fragment(" ", " ")
            case is LineBreak: return Fragment("\n", "<br>")
            case is ThematicBreak: return Fragment("────────", "<hr>")
            case let item as Markdown.Link:
                let content = join(item)
                let destination = item.destination ?? ""
                if let label = citationLabels[destination] {
                    return Fragment(label, escape(label))
                }
                if let url = URL(string: destination),
                   ["https", "http", "mailto"].contains(url.scheme?.lowercased() ?? ""),
                   url.user == nil, url.password == nil {
                    let label = content.text.isEmpty ? Fragment(destination, escape(destination)) : content
                    return Fragment(label.text, "<a href=\"" + escape(destination) + "\">" + label.html + "</a>",
                                    runs: label.runs).styled { $0.link = destination }
                }
                return content
            case let item as Markdown.Image:
                // Clipboard HTML has no remote loads or hidden image URL.
                return join(item)
            case let item as OrderedList:
                let children = item.children.map { render($0) }
                let start = item.startIndex
                let rows = children.enumerated().map { offset, child in
                    // Saturation avoids an arithmetic trap on hostile list markers.
                    let (number, overflow) = start.addingReportingOverflow(UInt(offset))
                    return child.prefixed("\(overflow ? UInt.max : number). ")
                }
                let combined = Fragment.combined(rows, separator: "\n")
                return Fragment(combined.text,
                    "<ol start=\"\(start)\">" + children.map(\.html).joined() + "</ol>", runs: combined.runs)
            case is UnorderedList:
                let children = node.children.map { render($0) }
                let combined = Fragment.combined(children.map { $0.prefixed("• ") }, separator: "\n")
                return Fragment(combined.text, "<ul>" + children.map(\.html).joined() + "</ul>", runs: combined.runs)
            case let item as ListItem:
                var body = join(item, separator: "\n")
                if let box = item.checkbox {
                    let prefix = box == .checked ? "☑ " : "☐ "
                    body = body.prefixed(prefix)
                }
                return tag("li", body)
            case is BlockQuote:
                return tag("blockquote", join(node, separator: "\n\n"))
            case let table as Markdown.Table:
                let header = table.head.children.map { render($0) }
                let rows = table.body.children.map { row in row.children.map { render($0) } }
                let styledHeader = header.map { $0.styled { $0.bold = true } }
                let grid = Fragment.combined(([styledHeader] + rows).map {
                    Fragment.combined($0, separator: "\t")
                }, separator: "\n")
                let headerHTML = "<thead><tr>" + header.map { tag("th", $0).html }.joined() + "</tr></thead>"
                let bodyHTML = "<tbody>" + rows.map { row in
                    "<tr>" + row.map { tag("td", $0).html }.joined() + "</tr>"
                }.joined() + "</tbody>"
                return Fragment(grid.text, "<table border=\"1\">" + headerHTML + bodyHTML + "</table>", runs: grid.runs)
            case is HTMLBlock, is InlineHTML:
                // Do not put untrusted active markup or hidden transport in clipboard.
                return Fragment()
            case is Document: return join(node, separator: "\n\n")
            default: return join(node)
            }
        }
    }
}
#endif
