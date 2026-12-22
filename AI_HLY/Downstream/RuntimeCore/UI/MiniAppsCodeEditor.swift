import Foundation
import SwiftUI
import UIKit
import HanlinPlatformContracts

// The original Developer Studio text view and TypeScript inspection model,
// shared by MiniApp projects and the native API playground.
struct MiniAppsEditorInspection: Decodable, Sendable {
    struct Completion: Decodable, Identifiable, Sendable {
        let name: String
        let kind: String
        let insertText: String
        let replacementStart: Int?
        let replacementLength: Int?
        var id: String { name }
    }
    let version: Int
    let file: String
    let compilerVersion: String
    let completions: [Completion]
    let display: String
    let documentation: String
    let signature: String
    let argumentIndex: Int?
    let diagnostics: [HanlinMiniAppAuthoringDiagnostic]
    let documentationURL: URL

    static func completionPrefixRange(in source: NSString, at position: Int) -> NSRange {
        let prefix = source.substring(to: min(max(0, position), source.length)) as NSString
        let expression = try? NSRegularExpression(pattern: #"[$\p{L}\p{N}\p{M}_]+$"#)
        return expression?.firstMatch(in: prefix as String, range: NSRange(location: 0, length: prefix.length))?.range
            ?? NSRange(location: min(max(0, position), source.length), length: 0)
    }

    func matchingCompletions(in text: String, atUTF16Position position: Int) -> [Completion] {
        let source = text as NSString
        let range = Self.completionPrefixRange(in: source, at: min(position, source.length))
        let prefix = source.substring(with: range)
        return prefix.isEmpty ? completions : completions.filter { $0.name.hasPrefix(prefix) }
    }
}


@MainActor
struct MiniAppsCodeEditor: View {
    @Binding var text: String
    @Binding var selection: NSRange
    let inspection: MiniAppsEditorInspection?
    let showsSuggestions: Bool
    let fontName: String
    let fontSize: Double
    let onApply: (MiniAppsEditorInspection.Completion) -> Void
    let onDocumentation: (MiniAppsEditorInspection.Completion) -> Void
    @State private var caret = CGRect.zero

    var body: some View {
        GeometryReader { geometry in
            MiniAppsCodeTextView(text: $text, selection: $selection,
                fontName: fontName, fontSize: fontSize, caret: $caret)
                .environment(\.layoutDirection, .leftToRight)
                .overlay(alignment: .topLeading) {
                    if showsSuggestions, let inspection {
                        let completions = inspection.matchingCompletions(in: text,
                            atUTF16Position: selection.location)
                        if !completions.isEmpty {
                            completionList(completions)
                                .frame(width: min(320, max(100, geometry.size.width - 16)),
                                       height: min(150, geometry.size.height / 2))
                                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
                                .shadow(radius: 3)
                                .offset(x: min(max(8, caret.minX), max(8, geometry.size.width - 328)),
                                        y: min(max(8, caret.maxY + 4), max(8, geometry.size.height - 160)))
                        }
                    }
                }
        }
    }

    private func completionList(_ completions: [MiniAppsEditorInspection.Completion]) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(completions) { completion in
                    HStack {
                        Button(completion.name) { onApply(completion) }
                            .font(.callout.monospaced())
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Button { onDocumentation(completion) } label: { Image(systemName: "info.circle") }
                            .accessibilityLabel(ApplePlaygroundText.value("playground.documentation") + ": " + completion.name)
                    }
                    .padding(.horizontal, 10).padding(.vertical, 5)
                }
            }
        }
    }
}

struct MiniAppsCodeTextView: UIViewRepresentable {
    @Binding var text: String
    @Binding var selection: NSRange
    @Environment(\.isEnabled) private var isEnabled
    let fontName: String
    let fontSize: Double
    @Binding var caret: CGRect

    init(text: Binding<String>, selection: Binding<NSRange>, fontName: String,
         fontSize: Double, caret: Binding<CGRect>) {
        _text = text; _selection = selection; self.fontName = fontName
        self.fontSize = fontSize; _caret = caret
    }

    func makeUIView(context: Context) -> UITextView {
        let view = UITextView()
        view.delegate = context.coordinator
        view.autocorrectionType = .no
        view.autocapitalizationType = .none
        view.smartQuotesType = .no
        view.smartDashesType = .no
        view.isFindInteractionEnabled = true
        view.textAlignment = .left
        view.semanticContentAttribute = .forceLeftToRight
        view.textContainerInset = UIEdgeInsets(top: 10, left: 8, bottom: 20, right: 8)
        return view
    }

    func updateUIView(_ view: UITextView, context: Context) {
        context.coordinator.parent = self
        // UIKit does not read the SwiftUI environment: the host's card colour is set by hand.
        view.backgroundColor = context.environment.hanlinHostColors.surface.map(UIColor.init)
            ?? .secondarySystemGroupedBackground
        if view.isEditable != isEnabled { view.isEditable = isEnabled }
        if view.text != text { view.text = text }
        let font = UIFont(name: fontName, size: fontSize) ?? .monospacedSystemFont(ofSize: fontSize, weight: .regular)
        if view.font != font { view.font = font }
        if view.selectedRange != selection, NSMaxRange(selection) <= (view.text as NSString).length { view.selectedRange = selection }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: MiniAppsCodeTextView
        init(_ parent: MiniAppsCodeTextView) { self.parent = parent }
        func textViewDidChange(_ textView: UITextView) {
            if parent.text != textView.text { parent.text = textView.text }
            updateSelection(textView)
        }
        func textViewDidChangeSelection(_ textView: UITextView) { updateSelection(textView) }
        func scrollViewDidScroll(_ scrollView: UIScrollView) {
            if let text = scrollView as? UITextView { updateCaret(text) }
        }
        private func updateSelection(_ view: UITextView) {
            if parent.selection != view.selectedRange { parent.selection = view.selectedRange }
            updateCaret(view)
        }
        private func updateCaret(_ view: UITextView) {
            guard let range = view.selectedTextRange else { return }
            let rect = view.caretRect(for: range.end).offsetBy(dx: -view.contentOffset.x, dy: -view.contentOffset.y)
            if parent.caret != rect { parent.caret = rect }
        }
    }
}


@MainActor
struct MiniAppsCodeInspectionView: View {
    let inspection: MiniAppsEditorInspection
    var body: some View {
        if !inspection.display.isEmpty || !inspection.signature.isEmpty || !inspection.documentation.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                Text(inspection.signature.isEmpty ? inspection.display : inspection.signature)
                    .font(.caption.monospaced()).textSelection(.enabled)
                    .environment(\.layoutDirection, .leftToRight)
                if !inspection.documentation.isEmpty {
                    Text(inspection.documentation).font(.caption).lineLimit(4).textSelection(.enabled)
                }
                Link(ApplePlaygroundText.value("playground.openReference"),
                     destination: inspection.documentationURL).font(.caption)
            }
            .padding(10).frame(maxWidth: .infinity, alignment: .leading).background(.thinMaterial)
        }
    }
}

@MainActor
struct MiniAppsCodeDiagnosticsView: View {
    let diagnostics: [HanlinMiniAppAuthoringDiagnostic]
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            HanlinHostList { ForEach(diagnostics) { diagnostic in
                VStack(alignment: .leading, spacing: 5) {
                    Text(diagnostic.message).textSelection(.enabled)
                    Text([diagnostic.file, diagnostic.line.map { String($0) }, diagnostic.code]
                        .compactMap { $0 }.joined(separator: " · "))
                        .font(.caption).hanlinSecondaryForeground()
                }
            } }
            .navigationTitle(ApplePlaygroundText.value("playground.diagnostics"))
            .toolbar { ToolbarItem(placement: .confirmationAction) {
                Button(ApplePlaygroundText.value("playground.done")) { dismiss() }
            } }
        }
    }
}
