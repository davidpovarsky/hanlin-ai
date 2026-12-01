import Foundation

/// Friendly authoring inputs compile to the original OpenUI language and its
/// existing catalog. The original upstream parser owns the resulting program.
public enum HanlinRichDocumentTemplate: String, CaseIterable, Identifiable, Sendable {
    case text, checklist, card, table, chart, form, link, action
    public var id: String { rawValue }
    public var systemImage: String {
        switch self {
        case .text: "text.alignleading"
        case .checklist: "checklist"
        case .card: "rectangle.on.rectangle"
        case .table: "tablecells"
        case .chart: "chart.bar"
        case .form: "list.bullet.rectangle"
        case .link: "link"
        case .action: "bolt"
        }
    }
}

public struct HanlinRichDocumentTemplateInput: Sendable {
    public var title: String
    /// Text; one checklist/form item per line; table/chart rows as label | value.
    public var content: String
    public var action: HanlinRichDocumentAction?
    public var editLabel: String
    public init(title: String = "", content: String = "", action: HanlinRichDocumentAction? = nil,
                editLabel: String = "Edit content") {
        self.title = title; self.content = content; self.action = action; self.editLabel = editLabel
    }
}

public enum HanlinRichDocumentAuthoring {
    public enum InputError: Error, LocalizedError, Sendable {
        case emptyContent, invalidRows, invalidURL, missingAction
        public var errorDescription: String? {
            switch self {
            case .emptyContent: "Add content before inserting this block."
            case .invalidRows: "Enter one row per line as a label, a | separator and a number."
            case .invalidURL: "Enter a complete https or http link."
            case .missingAction: "Choose an available action."
            }
        }
    }

    public static func appending(_ template: HanlinRichDocumentTemplate,
                                 input: HanlinRichDocumentTemplateInput,
                                 to document: HanlinRichDocument,
                                 blockID: UUID = UUID()) throws -> HanlinRichDocument {
        let block = try source(template, input: input, blockID: blockID)
        var next = document
        next.source += (next.source.isEmpty ? "" : "\n\n") + block
        let fallback = [input.title, input.content, input.action?.title ?? ""]
            .filter { !$0.isEmpty }.joined(separator: "\n")
        next.plainText = document.plainTextBase
            + (document.plainTextBase.isEmpty || fallback.isEmpty ? "" : "\n\n") + fallback
        next = try next.updatingSnapshot(next.snapshot)
        // Validate the complete envelope before replacing the editor's draft.
        _ = try next.encodedJSON()
        return next
    }

    public static func source(_ template: HanlinRichDocumentTemplate,
                              input: HanlinRichDocumentTemplateInput,
                              blockID: UUID = UUID()) throws -> String {
        let prefix = "doc_" + blockID.uuidString.replacingOccurrences(of: "-", with: "").lowercased()
        let title = input.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let content = input.content.trimmingCharacters(in: .whitespacesAndNewlines)
        let rows = content.split(whereSeparator: \.isNewline).map(String.init)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        if template == .text {
            guard !content.isEmpty else { throw InputError.emptyContent }
            return content
        }
        var declarations: [String] = []
        var controls: [String] = []
        func field(_ key: String, initial: String, multiline: Bool = false) -> String {
            let name = prefix + "_" + key
            declarations.append("$\(name) = \(quote(initial))")
            let component = multiline
                ? "TextArea(\(quote(name)), \(quote(initial)), 3, null, $\(name))"
                : "Input(\(quote(name)), \(quote(initial)), \"text\", null, $\(name))"
            controls.append("FormControl(\(quote(initial.isEmpty ? key : initial)), \(component))")
            return "$" + name
        }
        func editor() -> String {
            "Accordion([AccordionItem(\(quote(prefix + "_edit")), \(quote(input.editLabel)), [Form(\(quote(prefix + "_form")), Buttons([]), [\(controls.joined(separator: ", "))])])])"
        }
        var root: String
        var target = "swiftui"
        switch template {
        case .text: fatalError("Handled before original program construction")
        case .card:
            guard !title.isEmpty || !content.isEmpty else { throw InputError.emptyContent }
            let heading = field("title", initial: title)
            let body = field("text", initial: content, multiline: true)
            root = "Card([Stack([TextContent(\(heading), \"large-heavy\"), TextContent(\(body)), \(editor())])])"
        case .checklist:
            guard !rows.isEmpty else { throw InputError.emptyContent }
            let heading = field("title", initial: title)
            let items = rows.enumerated().map { index, row in
                let label = field("item\(index)", initial: row)
                return "CheckBoxItem(\(label), \"\", \(quote("item\(index)")))"
            }
            declarations.append("$\(prefix)_checked = {}")
            root = "Card([Stack([TextContent(\(heading), \"large-heavy\"), CheckBoxGroup(\(quote(prefix)), [\(items.joined(separator: ", "))], null, $\(prefix)_checked), \(editor())])])"
        case .table:
            guard !rows.isEmpty else { throw InputError.emptyContent }
            let values = rows.enumerated().map { index, row in
                let cells = row.split(separator: "|", maxSplits: 1, omittingEmptySubsequences: false)
                    .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
                return "{id: \(quote("row\(index)")), values: [\(quote(cells[0])), \(quote(cells.count == 2 ? cells[1] : ""))]}"
            }
            let labels = title.split(separator: "|", maxSplits: 1).map { String($0).trimmingCharacters(in: .whitespaces) }
            let first = labels.first ?? ""
            let second = labels.count > 1 ? labels[1] : ""
            root = "EditableTable(\(quote(prefix)), [{type: \"text\", key: \"label\", header: \(quote(first))}, {type: \"text\", key: \"value\", header: \(quote(second))}], [\(values.joined(separator: ", "))])"
            // EditableTable is part of the full original React catalog. No native
            // substitute or unimplemented native component is advertised.
            target = "react"
        case .chart:
            guard !rows.isEmpty else { throw InputError.emptyContent }
            var labels: [String] = [], values: [String] = []
            for (index, row) in rows.enumerated() {
                let cells = row.split(separator: "|", maxSplits: 1).map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
                guard cells.count == 2, let value = Double(cells[1]), value.isFinite else { throw InputError.invalidRows }
                labels.append(field("label\(index)", initial: cells[0]))
                let name = prefix + "_value\(index)"
                declarations.append("$\(name) = [\(value)]")
                let doubled = value * 2
                let rangeValue = doubled.isFinite ? doubled : value
                let lower = min(0, rangeValue), upper = max(100, rangeValue)
                controls.append("FormControl(\(quote(cells[0])), Slider(\(quote(name)), \"continuous\", \(lower), \(upper), 1, [\(value)], \(quote(cells[0])), null, $\(name)))")
                values.append("$\(name)[0]")
            }
            root = "Card([Stack([TextContent(\(quote(title)), \"large-heavy\"), BarChart([\(labels.joined(separator: ", "))], [Series(\(quote(title)), [\(values.joined(separator: ", "))])]), \(editor())])])"
        case .form:
            guard !rows.isEmpty else { throw InputError.emptyContent }
            let fields = rows.enumerated().map { index, row in
                let name = prefix + "_field\(index)"
                declarations.append("$\(name) = \"\"")
                return "FormControl(\(quote(row)), Input(\(quote(name)), \(quote(row)), \"text\", null, $\(name)))"
            }
            // Original field bindings persist as the user edits; an empty button
            // list does not invent an AI send or a canonical task mutation.
            root = "Card([TextContent(\(quote(title)), \"large-heavy\"), Form(\(quote(prefix)), Buttons([]), [\(fields.joined(separator: ", "))])])"
        case .link:
            guard let url = URL(string: content), ["http", "https"].contains(url.scheme?.lowercased() ?? ""),
                  url.host != nil, url.user == nil, url.password == nil else { throw InputError.invalidURL }
            root = "Buttons([Button(\(quote(title.isEmpty ? content : title)), @OpenUrl(\(quote(content))))])"
        case .action:
            guard let action = input.action, !action.id.isEmpty else { throw InputError.missingAction }
            root = "Buttons([Button(\(quote(action.title)), @ToAssistant(\(quote(action.title)), {hanlinDocumentAction: \(quote(action.id))}))])"
        }
        return "```openui-lang renderTarget=\(target)\n" + (declarations + ["root = Stack([\(root)])"]).joined(separator: "\n") + "\n```"
    }

    private static func quote(_ value: String) -> String {
        // JSON escaping is the original language's string literal contract.
        let encoder = JSONEncoder(); encoder.outputFormatting = [.withoutEscapingSlashes]
        return String(decoding: (try? encoder.encode(value)) ?? Data("\"\"".utf8), as: UTF8.self)
    }
}
