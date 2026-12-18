#if canImport(SwiftUI) && canImport(WebKit) && (canImport(UIKit) || canImport(AppKit))
import SwiftUI
import Foundation
import Observation
import HanlinPresentationKit
import HanlinRichUI
import HanlinLocalization
#if canImport(UIKit)
import UIKit
#endif

/// Inline document content uses precisely the same original Markdown and OpenUI
/// implementations as Hanlin chat. Hosts persist each returned snapshot through
/// their existing task/reminder mutation, undo, outbox and sync path.
@MainActor
public struct HanlinRichDocumentView: View {
    public let document: HanlinRichDocument
    public let configuration: OpenUIRendererConfiguration
    @Environment(\.openURL) private var inheritedOpenURL
    public let onChange: @MainActor (HanlinRichDocument) -> Void
    public let perform: @MainActor (PresentationAction) async throws -> PresentationValue
    private let suppliedController: HanlinRichDocumentController?
    @State private var ownedController = HanlinRichDocumentController()
    @State private var session: HanlinRichDocumentSession

    private var controller: HanlinRichDocumentController { suppliedController ?? ownedController }

    public init(document: HanlinRichDocument,
                controller: HanlinRichDocumentController? = nil,
                configuration: OpenUIRendererConfiguration = .bundled,
                onChange: @escaping @MainActor (HanlinRichDocument) -> Void,
                perform: @escaping @MainActor (PresentationAction) async throws -> PresentationValue) {
        self.document = document; self.onChange = onChange; self.perform = perform
        self.configuration = configuration
        self.suppliedController = controller
        _session = State(initialValue: HanlinRichDocumentSession(document: document))
    }

    private static func markdown(_ text: String, mediaPolicy: OpenUIMediaPolicy) -> AttributedString {
        var value = (try? AttributedString(markdown: text)) ?? AttributedString(text)
        if mediaPolicy == .bundledOnly { value.imageURL = nil; value.link = nil }
        return value
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if session.isUnavailable, let error = session.error {
                Label { localized(error) } icon: { Image(systemName: "exclamationmark.circle") }
                    .font(.callout).foregroundStyle(.secondary)
                    .accessibilityIdentifier("hanlin-rich-document-error")
                if !document.plainText.isEmpty { Text(document.plainText).textSelection(.enabled) }
            } else {
                ForEach(session.document.parts) { part in
                    switch part.payload {
                    case .markdown(let text):
                        #if canImport(UIKit)
                        HanlinMarkdownView(text: text, mediaPolicy: configuration.mediaPolicy)
                        #else
                        Text(Self.markdown(text, mediaPolicy: configuration.mediaPolicy)).textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        #endif
                    case .openUI:
                        OpenUIBlock(part: part, state: session.state, configuration: configuration, commitScope: controller.inputScope,
                            validateState: session.validateRendererSnapshot, perform: perform)
                    }
                }
                if let error = session.error {
                    localized(error).font(.callout).foregroundStyle(.secondary)
                        .accessibilityIdentifier("hanlin-rich-document-state-error")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .hanlinRichDocumentInputHost(controller)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("hanlin-rich-document")
        .environment(\.openURL, configuration.mediaPolicy == .bundledOnly
            ? OpenURLAction { _ in .discarded } : inheritedOpenURL)
        .allowsHitTesting(!controller.isCommitting)
        .onAppear { controller.attach(session); session.onChange = onChange; session.receive(document) }
        .onDisappear { controller.detach(session) }
        .onChange(of: document) { _, next in
            session.onChange = onChange; session.receive(next)
            controller.inputScope.refresh()
        }
    }
}

@MainActor @Observable
final class HanlinRichDocumentSession {
    let id = UUID()
    private(set) var document: HanlinRichDocument
    private(set) var state: MessageOpenUIStateStore
    private(set) var error: String?
    private(set) var isUnavailable = false
    private(set) var replacementRevision: UInt64 = 0
    private var emissionSequence: UInt64 = 0
    @ObservationIgnored var onChange: (@MainActor (HanlinRichDocument) -> Void)?

    init(document: HanlinRichDocument) {
        self.document = document
        state = MessageOpenUIStateStore(snapshot: document.snapshot)
        do { _ = try document.encodedJSON() }
        catch { self.error = error.localizedDescription; isUnavailable = true }
        observeState()
    }

    func receive(_ document: HanlinRichDocument, replacing: Bool = false) {
        guard replacing || document != self.document || isUnavailable else { return }
        do {
            let encoded = try document.encodedJSON()
            if !replacing, document.isUnchangedPresentationEmission(origin: id,
                through: emissionSequence, encodedValue: encoded) { return }
        }
        catch { self.error = error.localizedDescription; isUnavailable = true; return }
        self.document = document; error = nil; isUnavailable = false
        replacementRevision &+= 1
        state.onChange = nil
        state = MessageOpenUIStateStore(snapshot: document.snapshot)
        observeState()
    }

    func validateRendererSnapshot(_ snapshot: MessagePresentationSnapshot) throws {
        _ = try document.updatingSnapshot(snapshot).encodedJSON()
    }

    private func observeState() {
        state.onChange = { [weak self] snapshot in
            guard let self else { return }
            do {
                var next = try document.updatingSnapshot(snapshot)
                let encoded = try next.encodedJSON()
                emissionSequence &+= 1
                next.recordPresentationEmission(origin: id, sequence: emissionSequence, encodedValue: encoded)
                document = next; error = nil; onChange?(next)
            } catch {
                // Keep the durable document and the live editable input. The
                // next smaller/corrected update can recover without losing the
                // user's visible draft. A save barrier reports this error.
                self.error = error.localizedDescription
            }
        }
    }
}

/// Human authoring adds original catalog blocks and edits their native controls.
/// Source code is never required in the normal content-creation flow.
@MainActor
public struct HanlinRichDocumentEditor: View {
    @Binding private var document: HanlinRichDocument
    private let actions: [HanlinRichDocumentAction]
    private let presentsComponentChooserOnEntryIfEmpty: Bool
    private let configuration: OpenUIRendererConfiguration
    private let perform: @MainActor (PresentationAction) async throws -> PresentationValue
    private let validateBinding: @MainActor () throws -> Void
    private let applyDocument: (@MainActor (HanlinRichDocument) throws -> Void)?
    private let suppliedController: HanlinRichDocumentController?
    @State private var ownedController = HanlinRichDocumentController()
    @State private var insertion: HanlinRichDocumentTemplate?
    @State private var choosingTemplate = false
    @State private var pendingInsertion: HanlinRichDocumentTemplate?
    @State private var hasHandledEntryAppearance = false
    @State private var editingText = false
    @State private var textDrafts: [String: String] = [:]
    @State private var arrangingContent = false
    @State private var partDrafts: [MessageRichPart] = []
    @State private var error: String?

    private var controller: HanlinRichDocumentController { suppliedController ?? ownedController }
    private var isSourceEmpty: Bool { document.source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    /// A host whose native draft stage can reject an edit supplies applyDocument.
    /// It updates this same binding or throws; success is not a persistence ACK.
    ///
    /// Set `presentsComponentChooserOnEntryIfEmpty` to open the component chooser on
    /// the first appearance of an empty editor. Dismissing it leaves the editor open.
    public init(document: Binding<HanlinRichDocument>, controller: HanlinRichDocumentController? = nil,
                configuration: OpenUIRendererConfiguration = .bundled,
                actions: [HanlinRichDocumentAction] = [],
                presentsComponentChooserOnEntryIfEmpty: Bool = false,
                validateBinding: @escaping @MainActor () throws -> Void = {},
                applyDocument: (@MainActor (HanlinRichDocument) throws -> Void)? = nil,
                perform: @escaping @MainActor (PresentationAction) async throws -> PresentationValue) {
        _document = document; self.actions = actions; self.perform = perform
        self.validateBinding = validateBinding
        self.applyDocument = applyDocument
        self.configuration = configuration
        self.suppliedController = controller
        self.presentsComponentChooserOnEntryIfEmpty = presentsComponentChooserOnEntryIfEmpty
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Menu {
                    templateChoices { template in
                        afterPendingInput { insertion = template }
                    }
                } label: { Label { localized("Add content") } icon: { Image(systemName: "plus.circle") } }
                .accessibilityIdentifier("hanlin-rich-document-add")
                .disabled(controller.isCommitting)
                Spacer()
                if !document.parts.isEmpty {
                    Button {
                        afterPendingInput { partDrafts = document.parts; arrangingContent = true }
                    } label: { Image(systemName: "list.bullet") }
                    .accessibilityLabel(Text("Arrange content", bundle: HanlinLocalization.bundle))
                    .accessibilityIdentifier("hanlin-rich-document-arrange")
                    .disabled(controller.isCommitting)
                }
                if document.parts.contains(where: { if case .markdown = $0.payload { true } else { false } }) {
                    Button {
                        afterPendingInput {
                            textDrafts = Dictionary(uniqueKeysWithValues: document.parts.compactMap { part in
                                if case .markdown(let text) = part.payload { return (part.id, text) }
                                return nil
                            })
                            editingText = true
                        }
                    } label: { localized("Edit text") }
                    .accessibilityIdentifier("hanlin-rich-document-edit-text")
                    .disabled(controller.isCommitting)
                }
            }
            if isSourceEmpty {
                ContentUnavailableView {
                    Label { localized("Rich content") } icon: { Image(systemName: "doc.richtext") }
                }
            } else {
                HanlinRichDocumentView(document: document, controller: controller, configuration: configuration, onChange: { document = $0 }, perform: perform)
            }
            if let error { localized(error).font(.callout).foregroundStyle(.red).accessibilityIdentifier("hanlin-rich-editor-error") }
        }
        .hanlinRichDocumentInputHost(controller)
        .onAppear(perform: presentTemplateChooserOnEntry)
        .sheet(isPresented: $choosingTemplate, onDismiss: finishTemplateSelection) {
            templatePickerSheet
        }
        .sheet(item: $insertion) { template in
            HanlinRichDocumentInsertion(template: template, actions: actions) { input in
                try await commitAuthoringInput()
                let next = try HanlinRichDocumentAuthoring.appending(template, input: input, to: document)
                try controller.applyAuthoredDocument(next, to: $document,
                    validateBinding: validateBinding, applyDocument: applyDocument)
            }
            .hanlinRichDocumentInputHost(controller)
        }
        .sheet(isPresented: $editingText) { textEditorSheet.hanlinRichDocumentInputHost(controller) }
        .sheet(isPresented: $arrangingContent) { arrangementSheet.hanlinRichDocumentInputHost(controller) }
    }

    private func presentTemplateChooserOnEntry() {
        guard !hasHandledEntryAppearance else { return }
        hasHandledEntryAppearance = true
        guard presentsComponentChooserOnEntryIfEmpty, isSourceEmpty,
              document.plainText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !controller.isCommitting else { return }
        choosingTemplate = true
    }

    private var templatePickerSheet: some View {
        NavigationStack {
            List {
                templateChoices { template in
                    pendingInsertion = template
                    choosingTemplate = false
                }
            }
            .navigationTitle(Text("Add content", bundle: HanlinLocalization.bundle))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        pendingInsertion = nil
                        choosingTemplate = false
                    } label: { localized("Cancel") }
                    .accessibilityIdentifier("hanlin-rich-template-chooser-cancel")
                }
            }
        }
    }

    private func templateChoices(_ select: @escaping (HanlinRichDocumentTemplate) -> Void) -> some View {
        ForEach(HanlinRichDocumentTemplate.allCases.filter { $0 != .action || !actions.isEmpty }) { template in
            Button { select(template) } label: {
                Label { templateLabel(template) } icon: { Image(systemName: template.systemImage) }
            }
            .accessibilityIdentifier("hanlin-rich-template-\(template.rawValue)")
        }
    }

    private func finishTemplateSelection() {
        guard let template = pendingInsertion else { return }
        pendingInsertion = nil
        afterPendingInput { insertion = template }
    }

    /// The same native owner must survive the original input frontier. The
    /// validator is supplied by that owner; document equality grants no authority.
    func commitAuthoringInput() async throws {
        try validateBinding()
        try await controller.commitPendingChanges()
        try validateBinding()
    }

    private func afterPendingInput(_ action: @escaping @MainActor () throws -> Void) {
        Task { @MainActor in
            do {
                try await commitAuthoringInput()
                try action(); error = nil
            } catch { self.error = error.localizedDescription }
        }
    }

    private var textEditorSheet: some View {
            NavigationStack {
                VStack(alignment: .leading, spacing: 12) {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 16) {
                            ForEach(document.parts) { part in
                                if case .markdown = part.payload {
                                    TextEditor(text: Binding(get: { textDrafts[part.id] ?? "" },
                                        set: { textDrafts[part.id] = $0 }))
                                        .frame(minHeight: 150)
                                        .accessibilityLabel(Text("Text", bundle: HanlinLocalization.bundle))
                                        .accessibilityIdentifier("hanlin-rich-document-text-\(part.streamOrder)")
                                }
                            }
                        }
                    }
                    if let error { localized(error).foregroundStyle(.red) }
                }
                .padding()
                .navigationTitle(Text("Edit text", bundle: HanlinLocalization.bundle))
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button { editingText = false; error = nil } label: { localized("Cancel") }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button {
                            afterPendingInput {
                                var next = document
                                next.plainText = document.plainTextBase
                                // Preserve rich programs, field state and the original
                                // chronology of prose between interactive sections.
                                let sections = document.parts.map { part -> String in
                                    switch part.payload {
                                    case .markdown(let previous):
                                        let replacement = textDrafts[part.id] ?? previous
                                        if !previous.isEmpty {
                                            next.plainText = next.plainText.replacingOccurrences(of: previous,
                                                with: replacement)
                                        }
                                        return replacement
                                    case .openUI(let program, let target):
                                        return "```openui-lang renderTarget=\(target.rawValue)\n\(program)\n```"
                                    }
                                }
                                next.source = sections.joined(separator: "\n")
                                next = try next.updatingSnapshot(next.snapshot)
                                try controller.applyAuthoredDocument(next, to: $document,
                                    validateBinding: validateBinding, applyDocument: applyDocument)
                                editingText = false; error = nil
                            }
                        } label: { localized("Save") }
                        .disabled(controller.isCommitting)
                    }
                }
            }
            .frame(minWidth: 320, minHeight: 280)
    }

    private var arrangementSheet: some View {
            NavigationStack {
                List {
                    ForEach(partDrafts) { part in
                        HStack {
                            switch part.payload {
                            case .markdown(let text): Text(text).lineLimit(2)
                            case .openUI: Label { localized("Rich content") } icon: { Image(systemName: "rectangle.and.hand.point.up.left") }
                            }
                            Spacer()
                            Menu {
                                Button {
                                    if let index = partDrafts.firstIndex(where: { $0.id == part.id }), index > 0 {
                                        partDrafts.swapAt(index, index - 1)
                                    }
                                } label: { localized("Move up") }
                                .disabled(partDrafts.first?.id == part.id)
                                Button {
                                    if let index = partDrafts.firstIndex(where: { $0.id == part.id }), index < partDrafts.count - 1 {
                                        partDrafts.swapAt(index, index + 1)
                                    }
                                } label: { localized("Move down") }
                                .disabled(partDrafts.last?.id == part.id)
                                Button(role: .destructive) { partDrafts.removeAll { $0.id == part.id } } label: { localized("Remove") }
                                    .accessibilityIdentifier("hanlin-rich-arrange-remove-\(part.streamOrder)")
                            } label: { Image(systemName: "ellipsis.circle") }
                            .accessibilityLabel(Text("Edit content", bundle: HanlinLocalization.bundle))
                        }
                    }
                    .onMove { partDrafts.move(fromOffsets: $0, toOffset: $1) }
                    .onDelete { partDrafts.remove(atOffsets: $0) }
                }
                .navigationTitle(Text("Arrange content", bundle: HanlinLocalization.bundle))
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button { arrangingContent = false; error = nil } label: { localized("Cancel") }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button {
                            afterPendingInput {
                                var next = document
                                next.source = partDrafts.map { part in
                                    switch part.payload {
                                    case .markdown(let text): return text
                                    case .openUI(let program, let target):
                                        return "```openui-lang renderTarget=\(target.rawValue)\n\(program)\n```"
                                    }
                                }.joined(separator: "\n")
                                if partDrafts.isEmpty { next.plainText = ""; next.snapshot.values = [:] }
                                try controller.applyAuthoredDocument(next, to: $document,
                                    validateBinding: validateBinding, applyDocument: applyDocument)
                                arrangingContent = false; error = nil
                            }
                        } label: { localized("Save") }
                        .disabled(controller.isCommitting)
                        .accessibilityIdentifier("hanlin-rich-arrange-save")
                    }
                }
            }
            .frame(minWidth: 320, minHeight: 280)
    }

}

@MainActor
private extension View {
    @ViewBuilder
    func hanlinRichDocumentInputHost(_ controller: HanlinRichDocumentController) -> some View {
        #if canImport(UIKit)
        background(HanlinRichDocumentInputHost(controller: controller).frame(width: 0, height: 0))
        #else
        self
        #endif
    }
}

#if canImport(UIKit)
/// A non-interactive mount witness for the existing document/editor, including
/// its original sheets. It supplies no input, layout or presentation owner.
@MainActor
private struct HanlinRichDocumentInputHost: UIViewRepresentable {
    let controller: HanlinRichDocumentController

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> UIView {
        let view = UIView(frame: .zero)
        view.isUserInteractionEnabled = false
        view.isAccessibilityElement = false
        view.accessibilityElementsHidden = true
        context.coordinator.bind(view, to: controller)
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        context.coordinator.bind(view, to: controller)
    }

    static func dismantleUIView(_ view: UIView, coordinator: Coordinator) {
        coordinator.close(view)
    }

    @MainActor
    final class Coordinator {
        private weak var controller: HanlinRichDocumentController?
        private weak var view: UIView?

        func bind(_ view: UIView, to controller: HanlinRichDocumentController) {
            if self.view !== view || self.controller !== controller {
                if let previous = self.view { self.controller?.unregisterInputHost(previous) }
                self.view = view
                self.controller = controller
            }
            controller.registerInputHost(view)
        }

        func close(_ view: UIView) {
            guard self.view === view else { return }
            controller?.unregisterInputHost(view)
            self.view = nil
            controller = nil
        }
    }
}
#endif

@MainActor
private struct HanlinRichDocumentInsertion: View {
    private struct Row: Identifiable { let id: Int; var label = ""; var value = "" }
    let template: HanlinRichDocumentTemplate
    let actions: [HanlinRichDocumentAction]
    let insert: @MainActor (HanlinRichDocumentTemplateInput) async throws -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var content = ""
    @State private var actionID = ""
    @State private var rows = [Row(id: 0)]
    @State private var firstColumn = ""
    @State private var secondColumn = ""
    @State private var error: String?
    @State private var isSaving = false

    var body: some View {
        NavigationStack {
            Form {
                if template == .action {
                    Picker(selection: $actionID) {
                        localized("Choose action").tag("")
                        ForEach(actions) { action in Text(action.title).tag(action.id) }
                    } label: { localized("Action") }
                    .accessibilityIdentifier("hanlin-rich-insert-action")
                } else {
                    if template == .table {
                        TextField(text: $firstColumn) { localized("First column") }
                            .accessibilityIdentifier("hanlin-rich-insert-first-column")
                        TextField(text: $secondColumn) { localized("Second column") }
                            .accessibilityIdentifier("hanlin-rich-insert-second-column")
                    } else if template != .text {
                        TextField(text: $title) {
                            localized("Title")
                        }
                        .accessibilityIdentifier("hanlin-rich-insert-title")
                    }
                    if template == .link {
                        TextField("https://", text: $content)
                            .accessibilityLabel(Text("Link", bundle: HanlinLocalization.bundle))
                    } else if [.checklist, .table, .chart, .form].contains(template) {
                        Section {
                            ForEach($rows) { $row in
                                HStack(alignment: .top) {
                                    TextField(text: $row.label) { localized(template == .form ? "Field label" : "Label") }
                                        .accessibilityIdentifier("hanlin-rich-insert-row-label-\(row.id)")
                                    if template == .table || template == .chart {
                                        TextField(text: $row.value) { localized("Value") }
                                            .accessibilityIdentifier("hanlin-rich-insert-row-value-\(row.id)")
                                    }
                                    if rows.count > 1 {
                                        Button { rows.removeAll { $0.id == row.id } } label: {
                                            Image(systemName: "minus.circle")
                                        }
                                        .buttonStyle(.borderless)
                                        .accessibilityLabel(Text("Remove row", bundle: HanlinLocalization.bundle))
                                    }
                                }
                            }
                            Button { rows.append(Row(id: (rows.map(\.id).max() ?? -1) + 1)) } label: {
                                Label { localized("Add row") } icon: { Image(systemName: "plus.circle") }
                            }
                            .accessibilityIdentifier("hanlin-rich-insert-add-row")
                        } header: { localized("Items") }
                    } else {
                        VStack(alignment: .leading, spacing: 8) {
                            insertionHint(template).font(.callout).foregroundStyle(.secondary)
                            TextEditor(text: $content).frame(minHeight: 150)
                                .accessibilityLabel(Text("Content", bundle: HanlinLocalization.bundle))
                                .accessibilityIdentifier("hanlin-rich-insert-content")
                        }
                    }
                }
                if let error { localized(error).foregroundStyle(.red).accessibilityIdentifier("hanlin-rich-insert-error") }
            }
            .navigationTitle(templateTitle(template))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { localized("Cancel") }
                        .disabled(isSaving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        Task { @MainActor in
                          isSaving = true
                          defer { isSaving = false }
                          do {
                            let body: String
                            if [.checklist, .form].contains(template) {
                                body = rows.map(\.label).joined(separator: "\n")
                            } else if [.table, .chart].contains(template) {
                                body = rows.filter { !$0.label.isEmpty || !$0.value.isEmpty }
                                    .map { $0.label + " | " + $0.value }.joined(separator: "\n")
                            } else { body = content }
                            let heading = template == .table ? firstColumn + " | " + secondColumn : title
                            try await insert(.init(title: heading, content: body,
                                action: actions.first { $0.id == actionID },
                                editLabel: String(localized: "Edit content", bundle: HanlinLocalization.bundle)))
                            dismiss()
                          } catch { self.error = error.localizedDescription }
                        }
                    } label: { localized("Add") }
                    .disabled(isSaving)
                    .accessibilityIdentifier("hanlin-rich-insert-confirm")
                }
            }
        }
        .frame(minWidth: 320, minHeight: 360)
        .interactiveDismissDisabled(isSaving)
    }
}

private func localized(_ key: String) -> Text { Text(LocalizedStringKey(key), bundle: HanlinLocalization.bundle) }

private func templateTitle(_ template: HanlinRichDocumentTemplate) -> Text {
    switch template {
    case .text: localized("Text")
    case .checklist: localized("Checklist")
    case .card: localized("Card")
    case .table: localized("Table")
    case .chart: localized("Chart")
    case .form: localized("Form")
    case .link: localized("Link")
    case .action: localized("Action")
    }
}

private func templateLabel(_ template: HanlinRichDocumentTemplate) -> Text { templateTitle(template) }

private func insertionHint(_ template: HanlinRichDocumentTemplate) -> Text {
    switch template {
    case .checklist: localized("Enter one checklist item per line.")
    case .table: localized("Enter one row per line: first value | second value.")
    case .chart: localized("Enter one row per line: label | number.")
    case .form: localized("Enter one field label per line. Values can be filled in the content.")
    default: localized("Content")
    }
}
#endif
