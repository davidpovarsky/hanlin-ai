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
        for part in parts {
            switch part.payload {
            case .markdown(let markdown):
                let doc = await MarkdownParserImpl().parse(text: markdown)
                let rendered = Renderer(citationLabels: citationLabels).render(doc)
                if !rendered.text.isEmpty { text.append(rendered.text) }
                if !rendered.html.isEmpty { html.append(rendered.html) }
            case .openUI:
                if let value = renderedRichText[part.id], !value.isEmpty {
                    text.append(value)
                    html.append("<p style=\"white-space:pre-wrap\">" + escape(value) + "</p>")
                }
            }
        }
        return .init(plainText: text.joined(separator: "\n\n").trimmingCharacters(in: .whitespacesAndNewlines),
                     html: wrap(html.joined(separator: "\n")))
    }

    /// The selected text already comes from the native renderer. Do not parse
    /// a literal asterisk, code, or selected Markdown punctuation a second time.
    public static func selection(_ text: String) -> HanlinRenderedClipboardPayload {
        .init(plainText: text, html: wrap("<p style=\"white-space:pre-wrap\">" + escape(text) + "</p>"))
    }

    @MainActor
    @discardableResult
    public static func copy(_ payload: HanlinRenderedClipboardPayload) -> Bool {
        guard !payload.isEmpty else { return false }
        let html = Data(payload.html.utf8)
        UIPasteboard.general.setItems([[
            UTType.utf8PlainText.identifier: payload.plainText,
            UTType.html.identifier: html
        ]])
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
        init(_ text: String = "", _ html: String = "") { self.text = text; self.html = html }
    }

    private struct Renderer {
        let citationLabels: [String: String]

        private func join(_ node: any Markup, separator: String = "") -> Fragment {
            let values = node.children.map { render($0) }
            return Fragment(values.map(\.text).joined(separator: separator),
                            values.map(\.html).joined(separator: separator == "" ? "" : "\n"))
        }

        private func tag(_ name: String, _ body: Fragment) -> Fragment {
            Fragment(body.text, "<" + name + ">" + body.html + "</" + name + ">")
        }

        func render(_ node: any Markup) -> Fragment {
            switch node {
            case let item as Markdown.Text: return Fragment(item.string, escape(item.string))
            case let item as InlineCode: return Fragment(item.code, "<code>" + escape(item.code) + "</code>")
            case let item as CodeBlock:
                // Preserve literal code, including punctuation, but not fencing.
                return Fragment(item.code, "<pre><code>" + escape(item.code) + "</code></pre>")
            case let item as Heading: return tag("h\(min(6, max(1, item.level)))", join(item))
            case is Paragraph: return tag("p", join(node))
            case is Strong: return tag("strong", join(node))
            case is Emphasis: return tag("em", join(node))
            case is Strikethrough: return tag("s", join(node))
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
                    return Fragment(label.text, "<a href=\"" + escape(destination) + "\">" + label.html + "</a>")
                }
                return content
            case let item as Markdown.Image:
                // Clipboard HTML has no remote loads or hidden image URL.
                return join(item)
            case let item as OrderedList:
                let children = item.children.map { render($0) }
                let start = item.startIndex
                let rows = children.enumerated().map { offset, child in
                    "\(start + UInt(offset)). " + child.text
                }
                return Fragment(rows.joined(separator: "\n"),
                    "<ol start=\"\(start)\">" + children.map(\.html).joined() + "</ol>")
            case is UnorderedList:
                let children = node.children.map { render($0) }
                return Fragment(children.map { "• " + $0.text }.joined(separator: "\n"),
                                "<ul>" + children.map(\.html).joined() + "</ul>")
            case let item as ListItem:
                var body = join(item, separator: "\n")
                if let box = item.checkbox {
                    let prefix = box == .checked ? "☑ " : "☐ "
                    body = Fragment(prefix + body.text, prefix + body.html)
                }
                return tag("li", body)
            case is BlockQuote:
                return tag("blockquote", join(node, separator: "\n\n"))
            case let table as Markdown.Table:
                let header = table.head.children.map { render($0) }
                let rows = table.body.children.map { row in row.children.map { render($0) } }
                let text = ([header] + rows).map { $0.map(\.text).joined(separator: "\t") }.joined(separator: "\n")
                let headerHTML = "<thead><tr>" + header.map { tag("th", $0).html }.joined() + "</tr></thead>"
                let bodyHTML = "<tbody>" + rows.map { row in
                    "<tr>" + row.map { tag("td", $0).html }.joined() + "</tr>"
                }.joined() + "</tbody>"
                return Fragment(text, "<table border=\"1\">" + headerHTML + bodyHTML + "</table>")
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
