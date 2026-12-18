#if canImport(SwiftUI)
import SwiftUI
import HanlinMiniAppCore
#if canImport(UIKit)
import UIKit
#endif
#if canImport(AppKit)
import AppKit
#endif

// MARK: - Root View

public struct NativeAppTextStudioRootView: View {
    private enum Tab: Hashable { case editor, analyze, transform, history }

    public let service: NativeAppTextStudioService
    public let storage: any TextStudioStorage
    public let pasteboard: any TextStudioPasteboard
    public let initialText: String?
    public let initialTransform: NativeAppTextStudioTransform?
    public let initialScreen: String?
    public let onReturn: (@MainActor @Sendable (String) async throws -> Void)?
    @State private var isReturning = false
    @State private var returnError: String?

    @StateObject private var store: NativeAppTextStudioStore
    @State private var selectedTab: Tab = .editor
    @State private var didApplyInitialText = false
    private let instanceSession: NativeAppTextStudioInstanceSession?

    public init(
        service: NativeAppTextStudioService = NativeAppTextStudioService(),
        storage: any TextStudioStorage = UserDefaultsTextStudioStorage(),
        pasteboard: any TextStudioPasteboard = StandardTextStudioPasteboard(),
        initialText: String? = nil,
        initialTransform: NativeAppTextStudioTransform? = nil,
        initialScreen: String? = nil,
        onReturn: (@MainActor @Sendable (String) async throws -> Void)? = nil
    ) {
        self.service = service
        self.storage = storage
        self.pasteboard = pasteboard
        self.initialText = initialText
        self.initialTransform = initialTransform
        self.initialScreen = initialScreen
        self.onReturn = onReturn
        self.instanceSession = nil
        _store = StateObject(wrappedValue: NativeAppTextStudioStore(storage: storage))
        if let initialScreen {
            switch initialScreen {
            case "editor": _selectedTab = State(initialValue: .editor)
            case "transform": _selectedTab = State(initialValue: .transform)
            default: break
            }
        }
    }

    @MainActor
    init(instanceSession: NativeAppTextStudioInstanceSession) {
        service = NativeAppTextStudioService()
        storage = instanceSession.storage
        pasteboard = NativeAppTextStudioUnavailablePasteboard()
        initialText = nil
        initialTransform = nil
        initialScreen = nil
        onReturn = nil
        self.instanceSession = instanceSession
        _store = StateObject(wrappedValue: instanceSession.store)
    }

    public var body: some View {
        TabView(selection: $selectedTab) {
            NativeAppTextStudioEditorView(store: store, pasteboard: pasteboard,
                                          instanceSession: instanceSession)
                .tabItem { Label("Editor", systemImage: "square.and.pencil") }
                .tag(Tab.editor)

            NativeAppTextStudioAnalysisView(service: service, store: store)
                .tabItem { Label("Analyze", systemImage: "chart.bar.doc.horizontal") }
                .tag(Tab.analyze)

            NativeAppTextStudioTransformView(
                service: service,
                store: store,
                pasteboard: pasteboard,
                initialTransform: initialTransform
            )
            .tabItem { Label("Transform", systemImage: "wand.and.stars") }
            .tag(Tab.transform)

            NativeAppTextStudioHistoryView(store: store)
                .tabItem { Label("History", systemImage: "clock.arrow.circlepath") }
                .tag(Tab.history)
        }
        .id(store.instanceInputEpoch)
        .disabled(store.isInstanceOwned && !store.instanceEditingEnabled)
        .navigationTitle(Text("Text Studio", tableName: "TextStudio", bundle: .module))
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            if let onReturn {
                ToolbarItem(placement: .confirmationAction) {
                    Button(Locale.current.language.languageCode?.identifier == "he" ? "החזרת הטקסט" : "Return text") {
                        guard !isReturning else { return }
                        isReturning = true
                        Task {
                            defer { isReturning = false }
                            do { try await onReturn(store.draft) }
                            catch { returnError = error.localizedDescription }
                        }
                    }
                    .disabled(isReturning)
                    .accessibilityIdentifier("miniapps.textstudio.return")
                }
            }
        }
        .alert("MiniApps", isPresented: Binding(
            get: { returnError != nil || store.instanceInputError != nil },
            set: {
                if !$0 {
                    returnError = nil
                    store.clearInstanceInputError()
                }
            }
        )) {
            Button("OK") {
                returnError = nil
                store.clearInstanceInputError()
            }
        } message: { Text(returnError ?? store.instanceInputError ?? "") }
        .task {
            if !didApplyInitialText, let initialText {
                didApplyInitialText = true
                store.draft = initialText
            }
        }
    }
}

// MARK: - Editor View

public struct NativeAppTextStudioEditorView: View {
    @ObservedObject public var store: NativeAppTextStudioStore
    public let pasteboard: any TextStudioPasteboard

    private let inputEpoch: UUID?
    private let instanceSession: NativeAppTextStudioInstanceSession?

    private let sample = "Hanlin Native Apps share one Core between the full app and Assistant tools. Visit https://example.com or email hello@example.com to test extraction."

    public init(
        store: NativeAppTextStudioStore,
        pasteboard: any TextStudioPasteboard = StandardTextStudioPasteboard()
    ) {
        self.store = store
        self.pasteboard = pasteboard
        self.inputEpoch = store.instanceInputEpoch
        self.instanceSession = nil
    }

    @MainActor
    init(store: NativeAppTextStudioStore, pasteboard: any TextStudioPasteboard,
         instanceSession: NativeAppTextStudioInstanceSession?) {
        self.store = store
        self.pasteboard = pasteboard
        self.inputEpoch = store.instanceInputEpoch
        self.instanceSession = instanceSession
    }

    @ViewBuilder
    private var textEditor: some View {
        if let instanceSession {
            #if canImport(UIKit) || canImport(AppKit)
            NativeAppTextStudioInstanceEditor(session: instanceSession, inputEpoch: inputEpoch)
            #else
            // This platform cannot be admitted by the instance provider.
            EmptyView()
            #endif
        } else {
            TextEditor(text: $store.draft)
        }
    }

    public var body: some View {
        VStack(spacing: 0) {
            textEditor
                .accessibilityIdentifier("miniapps.textstudio.editor")
                .font(.body.monospaced())
                .padding(12)
                #if canImport(UIKit)
                .background(Color(uiColor: .secondarySystemGroupedBackground))
                #endif

            Divider()

            HStack {
                if !store.isInstanceOwned {
                    Button("Paste") {
                        store.performInputAction(expected: inputEpoch) {
                            store.draft = pasteboard.readString() ?? store.draft
                        }
                    }
                }
                Button {
                    store.performInputAction(expected: inputEpoch) {
                        store.draft = sample
                    }
                } label: {
                    Text("Insert Sample Text", tableName: "TextStudio", bundle: .module)
                }
                Button("Clear", role: .destructive) {
                    store.performInputAction(expected: inputEpoch) {
                        store.draft = ""
                    }
                }
                Spacer()
                Text("\(store.draft.count) characters", tableName: "TextStudio", bundle: .module)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if !store.isInstanceOwned {
                    Button {
                        store.performInputAction(expected: inputEpoch) {
                            pasteboard.writeString(store.draft)
                        }
                    } label: {
                        Image(systemName: "doc.on.doc")
                    }
                    .disabled(store.draft.isEmpty)
                }
            }
            .buttonStyle(.bordered)
            .padding()
        }
        .navigationTitle("Editor")
    }
}

// MARK: - Analysis View

public struct NativeAppTextStudioAnalysisView: View {
    public let service: NativeAppTextStudioService
    @ObservedObject public var store: NativeAppTextStudioStore

    private let inputEpoch: UUID?
    @State private var analysis: NativeAppTextStudioAnalysis?

    public init(
        service: NativeAppTextStudioService,
        store: NativeAppTextStudioStore
    ) {
        self.service = service
        self.store = store
        self.inputEpoch = store.instanceInputEpoch
    }

    public var body: some View {
        List {
            Section {
                Button {
                    analyze()
                } label: {
                    Label("Analyze Current Draft", systemImage: "chart.bar.doc.horizontal")
                }
                .disabled(store.draft.isEmpty)
            }

            if let analysis {
                Section("Statistics") {
                    LabeledContent("Characters", value: "\(analysis.characters)")
                    LabeledContent("Without Spaces", value: "\(analysis.charactersWithoutSpaces)")
                    LabeledContent("Words", value: "\(analysis.words)")
                    LabeledContent("Sentences", value: "\(analysis.sentences)")
                    LabeledContent("Paragraphs", value: "\(analysis.paragraphs)")
                    LabeledContent("Lines", value: "\(analysis.lines)")
                }

                Section("Top Words") {
                    if analysis.topWords.isEmpty {
                        Text("No repeated words found.").foregroundStyle(.secondary)
                    } else {
                        ForEach(analysis.topWords) { item in
                            LabeledContent(item.word, value: "\(item.count)")
                        }
                    }
                }

                Section("Detected Content") {
                    NativeAppTextStudioDetectedList(title: "Links", values: analysis.links, allowTextSelection: !store.isInstanceOwned)
                    NativeAppTextStudioDetectedList(title: "Emails", values: analysis.emails, allowTextSelection: !store.isInstanceOwned)
                    NativeAppTextStudioDetectedList(title: "Numbers", values: analysis.numbers, allowTextSelection: !store.isInstanceOwned)
                }
            } else {
                Section {
                    ContentUnavailableView(
                        "No Analysis Yet",
                        systemImage: "chart.bar.doc.horizontal",
                        description: Text("Write or paste text in the Editor, then analyze it here.")
                    )
                }
            }
        }
        .navigationTitle("Analyze")
    }

    private func analyze() {
        store.performInputAction(expected: inputEpoch) {
            let value = service.analyze(store.draft)
            analysis = value
            store.addHistory(
                operation: "Analysis",
                input: store.draft,
                output: "Words: \(value.words), Sentences: \(value.sentences), Links: \(value.links.count)"
            )
        }
    }
}

private struct NativeAppTextStudioDetectedList: View {
    let title: String
    let values: [String]
    let allowTextSelection: Bool

    var body: some View {
        DisclosureGroup("\(title) (\(values.count))") {
            if values.isEmpty {
                Text("None").foregroundStyle(.secondary)
            } else {
                ForEach(values, id: \.self) { value in
                    Text(value).modifier(NativeAppTextStudioSelection(allowed: allowTextSelection))
                }
            }
        }
    }
}

// MARK: - History View

public struct NativeAppTextStudioHistoryView: View {
    @ObservedObject public var store: NativeAppTextStudioStore
    private let inputEpoch: UUID?

    public init(store: NativeAppTextStudioStore) {
        self.store = store
        self.inputEpoch = store.instanceInputEpoch
    }

    public var body: some View {
        List {
            if store.history.isEmpty {
                ContentUnavailableView(
                    "No History",
                    systemImage: "clock.arrow.circlepath",
                    description: Text("Analyses and transformations will appear here.")
                )
            } else {
                ForEach(store.history) { item in
                    NavigationLink {
                        NativeAppTextStudioHistoryDetailView(item: item, allowTextSelection: !store.isInstanceOwned)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.operation).font(.headline)
                            Text(item.createdAt, style: .date)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Text(item.output).font(.caption).lineLimit(2)
                        }
                    }
                }
                .onDelete { offsets in
                    store.performInputAction(expected: inputEpoch) {
                        store.removeHistory(at: offsets)
                    }
                }
            }
        }
        .navigationTitle("History")
        .toolbar {
            if !store.history.isEmpty {
                Button("Clear", role: .destructive) {
                    store.performInputAction(expected: inputEpoch) { store.clearHistory() }
                }
            }
        }
    }
}

private struct NativeAppTextStudioHistoryDetailView: View {
    let item: NativeAppTextStudioHistoryItem
    let allowTextSelection: Bool

    var body: some View {
        List {
            Section("Operation") {
                LabeledContent("Name", value: item.operation)
                LabeledContent("Date") { Text(item.createdAt, style: .date) }
            }
            Section("Input") {
                Text(item.input).modifier(NativeAppTextStudioSelection(allowed: allowTextSelection))
            }
            Section("Output") {
                Text(item.output).modifier(NativeAppTextStudioSelection(allowed: allowTextSelection))
            }
        }
        .navigationTitle(item.operation)
    }
}

// MARK: - Transform View

public struct NativeAppTextStudioTransformView: View {
    public let service: NativeAppTextStudioService
    @ObservedObject public var store: NativeAppTextStudioStore
    public let pasteboard: any TextStudioPasteboard
    public let initialTransform: NativeAppTextStudioTransform?

    private let inputEpoch: UUID?
    @State private var transform: NativeAppTextStudioTransform
    @State private var output = ""

    public init(
        service: NativeAppTextStudioService,
        store: NativeAppTextStudioStore,
        pasteboard: any TextStudioPasteboard = StandardTextStudioPasteboard(),
        initialTransform: NativeAppTextStudioTransform? = nil
    ) {
        self.service = service
        self.store = store
        self.inputEpoch = store.instanceInputEpoch
        self.pasteboard = pasteboard
        self.initialTransform = initialTransform
        _transform = State(initialValue: initialTransform ?? .trimWhitespace)
    }

    public var body: some View {
        List {
            Section("Transformation") {
                Picker("Operation", selection: $transform) {
                    ForEach(NativeAppTextStudioTransform.allCases) { item in
                        Text(item.title).tag(item)
                    }
                }

                Button {
                    runTransform()
                } label: {
                    Label("Run Transformation", systemImage: "wand.and.stars")
                }
                .disabled(store.draft.isEmpty)
            }

            Section("Before") {
                Text(store.draft.isEmpty ? "No text in the editor." : store.draft)
                    .foregroundStyle(store.draft.isEmpty ? .secondary : .primary)
                    .modifier(NativeAppTextStudioSelection(allowed: !store.isInstanceOwned))
            }

            Section("After") {
                Text(output.isEmpty ? "Run a transformation to see the result." : output)
                    .foregroundStyle(output.isEmpty ? .secondary : .primary)
                    .modifier(NativeAppTextStudioSelection(allowed: !store.isInstanceOwned))

                if !output.isEmpty {
                    Button("Replace Draft with Result") {
                        store.performInputAction(expected: inputEpoch) {
                            store.draft = output
                        }
                    }
                    if !store.isInstanceOwned {
                        Button("Copy Result") {
                            pasteboard.writeString(output)
                        }
                    }
                }
            }
        }
        .navigationTitle("Transform")
        .task {
            if initialTransform != nil && !store.draft.isEmpty && output.isEmpty {
                runTransform()
            }
        }
    }

    private func runTransform() {
        store.performInputAction(expected: inputEpoch) {
            let result = service.transform(store.draft, using: transform)
            output = result
            store.addHistory(
                operation: transform.title,
                input: store.draft,
                output: result
            )
        }
    }
}

private struct NativeAppTextStudioSelection: ViewModifier {
    let allowed: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if allowed {
            content.textSelection(.enabled)
        } else {
            content.textSelection(.disabled)
        }
    }
}

/// The instance route exposes no clipboard operation without an issued capability.
/// Existing standalone views keep their original StandardTextStudioPasteboard.
@MainActor
private struct NativeAppTextStudioUnavailablePasteboard: TextStudioPasteboard {
    func readString() -> String? { nil }
    func writeString(_ value: String) {}
}


// MARK: - Entered instance input

/// This endpoint is implemented by the actual native text view below, not by a
/// timer or a copied model. The original standalone TextEditor remains unchanged.
@MainActor
protocol NativeAppTextStudioInputEndpoint: AnyObject {
    var hasPendingInput: Bool { get }
    func beginInput() throws
    func finishInput() throws
    func synchronizeProgrammaticText(from previous: String, to replacement: String) throws
    func installAuthoritativeText(_ text: String) throws
    func retireInput()
}

@MainActor
final class NativeAppTextStudioInputFrontier {
    private weak var store: NativeAppTextStudioStore?
    private weak var endpoint: (any NativeAppTextStudioInputEndpoint)?
    private var entered = false
    private var cleanlyDetached = true
    private var retired = false
    private var failure: (any Error)?

    init(store: NativeAppTextStudioStore) {
        self.store = store
    }

    var hasPendingInput: Bool {
        if failure != nil { return true }
        if let endpoint { return endpoint.hasPendingInput }
        return entered && !cleanlyDetached
    }

    func attach(_ next: any NativeAppTextStudioInputEndpoint) throws {
        guard !retired, let store, store.acceptsInput else {
            throw NativeAppTextStudioInstanceError.inputUnavailable
        }
        if let failure { throw failure }
        if let endpoint {
            if endpoint === next { return }
            // Inline/fullscreen view transfer retains one real store and session.
            // Finish and revoke the old native input before admitting the new one.
            try endpoint.finishInput()
            endpoint.retireInput()
        } else if entered && !cleanlyDetached {
            throw NativeAppTextStudioInstanceError.inputUnavailable
        }
        endpoint = next
        entered = true
        cleanlyDetached = false
        try next.beginInput()
    }

    fileprivate func detach(_ previous: any NativeAppTextStudioInputEndpoint) {
        guard let endpoint, endpoint === previous else { return }
        if retired {
            previous.retireInput()
            self.endpoint = nil
            return
        }
        do {
            try previous.finishInput()
            cleanlyDetached = true
        } catch {
            failure = error
            cleanlyDetached = false
        }
        previous.retireInput()
        self.endpoint = nil
    }

    func recordFailure(_ error: any Error) {
        failure = error
    }

    func commitInput() throws {
        guard !retired else { throw HanlinMiniAppInstanceError.closed }
        if let failure { throw failure }
        if let endpoint {
            try endpoint.finishInput()
        } else {
            guard !entered || cleanlyDetached else {
                throw NativeAppTextStudioInstanceError.inputUnavailable
            }
        }
    }

    func synchronizeProgrammaticText(from previous: String, to replacement: String) throws {
        guard !retired, let store, store.acceptsInput,
              store.draft.utf8.elementsEqual(replacement.utf8) else {
            throw NativeAppTextStudioInstanceError.inputUnavailable
        }
        if let failure { throw failure }
        if let endpoint {
            try endpoint.synchronizeProgrammaticText(from: previous, to: replacement)
        } else {
            guard !entered || cleanlyDetached else {
                throw NativeAppTextStudioInstanceError.inputUnavailable
            }
        }
    }

    func installAuthoritativeText(_ text: String) throws {
        guard !retired else { throw HanlinMiniAppInstanceError.closed }
        if let failure { throw failure }
        if let endpoint {
            try endpoint.installAuthoritativeText(text)
        } else {
            guard !entered || cleanlyDetached else {
                throw NativeAppTextStudioInstanceError.inputUnavailable
            }
        }
    }

    func revoke() {
        guard !retired else { return }
        retired = true
        endpoint?.retireInput()
        endpoint = nil
        // Explicit cancellation does not complete or persist pending native input.
    }
}

#if canImport(UIKit)
private struct NativeAppTextStudioInstanceEditor: UIViewRepresentable {
    let session: NativeAppTextStudioInstanceSession
    let inputEpoch: UUID?

    func makeUIView(context: Context) -> NativeAppTextStudioInstanceTextView {
        let view = NativeAppTextStudioInstanceTextView()
        view.store = session.store
        view.expectedInputEpoch = inputEpoch
        view.frontier = session.input
        view.delegate = view
        view.text = session.store.draft
        view.backgroundColor = .clear
        let basePointSize = UIFont.preferredFont(
            forTextStyle: .body,
            compatibleWith: UITraitCollection(preferredContentSizeCategory: .large)).pointSize
        view.font = UIFontMetrics(forTextStyle: .body).scaledFont(
            for: .monospacedSystemFont(ofSize: basePointSize, weight: .regular))
        view.adjustsFontForContentSizeCategory = true
        view.textAlignment = .natural
        view.accessibilityIdentifier = "miniapps.textstudio.editor"
        view.isEditable = false
        do { try session.input.attach(view) }
        catch {
            session.input.recordFailure(error)
            view.retireInput()
        }
        return view
    }

    func updateUIView(_ view: NativeAppTextStudioInstanceTextView, context: Context) {
        view.refreshFromStore()
    }

    static func dismantleUIView(_ view: NativeAppTextStudioInstanceTextView, coordinator: Void) {
        view.frontier?.detach(view)
        view.delegate = nil
    }
}

@MainActor
final class NativeAppTextStudioInstanceTextView:
    UITextView, UITextViewDelegate, NativeAppTextStudioInputEndpoint {
    weak var store: NativeAppTextStudioStore?
    weak var frontier: NativeAppTextStudioInputFrontier?
    private var admitted = false
    var expectedInputEpoch: UUID?

    var hasPendingInput: Bool {
        guard let store else { return true }
        return isFirstResponder || markedTextRange != nil
            || !(text ?? "").utf8.elementsEqual(store.draft.utf8)
    }

    override var canBecomeFirstResponder: Bool {
        admitted && (store?.acceptsInput(expected: expectedInputEpoch) ?? false) && super.canBecomeFirstResponder
    }

    func beginInput() throws {
        guard let store, store.acceptsInput(expected: expectedInputEpoch) else {
            throw NativeAppTextStudioInstanceError.inputUnavailable
        }
        text = store.draft
        admitted = true
        isEditable = true
        isSelectable = true
    }

    func finishInput() throws {
        guard admitted, let store else {
            throw NativeAppTextStudioInstanceError.inputUnavailable
        }
        if !store.acceptsInput(expected: expectedInputEpoch) {
            guard !hasPendingInput else {
                throw NativeAppTextStudioInstanceError.inputUnavailable
            }
            return
        }
        unmarkText()
        if isFirstResponder && !resignFirstResponder() {
            throw NativeAppTextStudioInstanceError.inputNotFinished
        }
        guard markedTextRange == nil, !isFirstResponder else {
            throw NativeAppTextStudioInstanceError.inputNotFinished
        }
        let finalText = text ?? ""
        if !finalText.utf8.elementsEqual(store.draft.utf8) {
            guard let expectedInputEpoch,
                  store.acceptNativeInput(finalText, expected: expectedInputEpoch) else {
                throw NativeAppTextStudioInstanceError.inputNotFinished
            }
        }
        guard finalText.utf8.elementsEqual(store.draft.utf8) else {
            throw NativeAppTextStudioInstanceError.inputNotFinished
        }
    }

    func synchronizeProgrammaticText(from previous: String, to replacement: String) throws {
        guard admitted, let store, store.acceptsInput(expected: expectedInputEpoch),
              !isFirstResponder, markedTextRange == nil,
              (text ?? "").utf8.elementsEqual(previous.utf8),
              store.draft.utf8.elementsEqual(replacement.utf8) else {
            throw NativeAppTextStudioInstanceError.inputNotFinished
        }
        text = replacement
        guard store.acceptsInput(expected: expectedInputEpoch),
              (text ?? "").utf8.elementsEqual(replacement.utf8),
              store.draft.utf8.elementsEqual(replacement.utf8) else {
            throw NativeAppTextStudioInstanceError.inputNotFinished
        }
    }

    func installAuthoritativeText(_ replacement: String) throws {
        guard admitted, let store, !isFirstResponder, markedTextRange == nil,
              (text ?? "").utf8.elementsEqual(store.draft.utf8) else {
            throw NativeAppTextStudioInstanceError.inputNotFinished
        }
        text = replacement
    }

    func retireInput() {
        admitted = false
        isEditable = false
        isSelectable = false
        _ = resignFirstResponder()
    }

    func refreshFromStore() {
        guard admitted, let store else { return }
        isEditable = store.acceptsInput(expected: expectedInputEpoch)
        guard isEditable else { return }
        // Never overwrite an entered marked-text composition from a render pass.
        if markedTextRange == nil && !isFirstResponder
            && !(text ?? "").utf8.elementsEqual(store.draft.utf8) {
            text = store.draft
        }
    }

    func textViewShouldBeginEditing(_ textView: UITextView) -> Bool {
        admitted && (store?.acceptsInput(expected: expectedInputEpoch) ?? false)
    }

    func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange,
                  replacementText text: String) -> Bool {
        admitted && (store?.acceptsInput(expected: expectedInputEpoch) ?? false)
    }

    func textViewDidChange(_ textView: UITextView) {
        guard admitted, let store, let expectedInputEpoch,
              store.acceptsInput(expected: expectedInputEpoch) else { return }
        store.acceptNativeInput(textView.text ?? "", expected: expectedInputEpoch)
    }

    func textViewDidEndEditing(_ textView: UITextView) {
        guard admitted, let store, let expectedInputEpoch,
              store.acceptsInput(expected: expectedInputEpoch) else { return }
        store.acceptNativeInput(textView.text ?? "", expected: expectedInputEpoch)
    }

    // This instance has no issued clipboard capability. Keep the original
    // standalone path intact and expose no direct instance clipboard actions.
    override func copy(_ sender: Any?) {}
    override func cut(_ sender: Any?) {}
    override func paste(_ sender: Any?) {}

    override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        guard admitted, store?.acceptsInput(expected: expectedInputEpoch) == true else { return false }
        if action == #selector(copy(_:)) || action == #selector(cut(_:))
            || action == #selector(paste(_:)) { return false }
        return super.canPerformAction(action, withSender: sender)
    }
}
#elseif canImport(AppKit)
private struct NativeAppTextStudioInstanceEditor: NSViewRepresentable {
    let session: NativeAppTextStudioInstanceSession
    let inputEpoch: UUID?

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        let view = NativeAppTextStudioInstanceTextView(frame: .zero)
        view.store = session.store
        view.expectedInputEpoch = inputEpoch
        view.frontier = session.input
        view.delegate = view
        view.string = session.store.draft
        view.isRichText = false
        view.isVerticallyResizable = true
        view.isHorizontallyResizable = false
        view.autoresizingMask = [.width]
        view.textContainer?.widthTracksTextView = true
        view.drawsBackground = false
        view.font = .monospacedSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        view.setAccessibilityIdentifier("miniapps.textstudio.editor")
        view.isEditable = false
        scroll.documentView = view
        do { try session.input.attach(view) }
        catch {
            session.input.recordFailure(error)
            view.retireInput()
        }
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        (scroll.documentView as? NativeAppTextStudioInstanceTextView)?.refreshFromStore()
    }

    static func dismantleNSView(_ scroll: NSScrollView, coordinator: Void) {
        guard let view = scroll.documentView as? NativeAppTextStudioInstanceTextView else { return }
        view.frontier?.detach(view)
        view.delegate = nil
    }
}

@MainActor
final class NativeAppTextStudioInstanceTextView:
    NSTextView, NSTextViewDelegate, NativeAppTextStudioInputEndpoint {
    weak var store: NativeAppTextStudioStore?
    weak var frontier: NativeAppTextStudioInputFrontier?
    private var admitted = false
    var expectedInputEpoch: UUID?

    var hasPendingInput: Bool {
        guard let store else { return true }
        return window?.firstResponder === self || hasMarkedText()
            || !string.utf8.elementsEqual(store.draft.utf8)
    }

    override func becomeFirstResponder() -> Bool {
        guard admitted, store?.acceptsInput(expected: expectedInputEpoch) == true else { return false }
        return super.becomeFirstResponder()
    }

    func beginInput() throws {
        guard let store, store.acceptsInput(expected: expectedInputEpoch) else {
            throw NativeAppTextStudioInstanceError.inputUnavailable
        }
        string = store.draft
        admitted = true
        isEditable = true
        isSelectable = true
    }

    func finishInput() throws {
        guard admitted, let store else {
            throw NativeAppTextStudioInstanceError.inputUnavailable
        }
        if !store.acceptsInput(expected: expectedInputEpoch) {
            guard !hasPendingInput else {
                throw NativeAppTextStudioInstanceError.inputUnavailable
            }
            return
        }
        unmarkText()
        if let window, window.firstResponder === self, !window.makeFirstResponder(nil) {
            throw NativeAppTextStudioInstanceError.inputNotFinished
        }
        guard !hasMarkedText(), window?.firstResponder !== self else {
            throw NativeAppTextStudioInstanceError.inputNotFinished
        }
        let finalText = string
        if !finalText.utf8.elementsEqual(store.draft.utf8) {
            guard let expectedInputEpoch,
                  store.acceptNativeInput(finalText, expected: expectedInputEpoch) else {
                throw NativeAppTextStudioInstanceError.inputNotFinished
            }
        }
        guard finalText.utf8.elementsEqual(store.draft.utf8) else {
            throw NativeAppTextStudioInstanceError.inputNotFinished
        }
    }

    func synchronizeProgrammaticText(from previous: String, to replacement: String) throws {
        guard admitted, let store, store.acceptsInput(expected: expectedInputEpoch),
              window?.firstResponder !== self, !hasMarkedText(),
              string.utf8.elementsEqual(previous.utf8),
              store.draft.utf8.elementsEqual(replacement.utf8) else {
            throw NativeAppTextStudioInstanceError.inputNotFinished
        }
        string = replacement
        guard store.acceptsInput(expected: expectedInputEpoch),
              string.utf8.elementsEqual(replacement.utf8),
              store.draft.utf8.elementsEqual(replacement.utf8) else {
            throw NativeAppTextStudioInstanceError.inputNotFinished
        }
    }

    func installAuthoritativeText(_ replacement: String) throws {
        guard admitted, let store, window?.firstResponder !== self, !hasMarkedText(),
              string.utf8.elementsEqual(store.draft.utf8) else {
            throw NativeAppTextStudioInstanceError.inputNotFinished
        }
        string = replacement
    }

    func retireInput() {
        admitted = false
        isEditable = false
        isSelectable = false
        if let window, window.firstResponder === self {
            _ = window.makeFirstResponder(nil)
        }
    }

    func refreshFromStore() {
        guard admitted, let store else { return }
        isEditable = store.acceptsInput(expected: expectedInputEpoch)
        guard isEditable else { return }
        if !hasMarkedText() && window?.firstResponder !== self
            && !string.utf8.elementsEqual(store.draft.utf8) {
            string = store.draft
        }
    }

    func textShouldBeginEditing(_ textObject: NSText) -> Bool {
        admitted && (store?.acceptsInput(expected: expectedInputEpoch) ?? false)
    }

    func textView(_ textView: NSTextView, shouldChangeTextIn affectedCharRange: NSRange,
                  replacementString: String?) -> Bool {
        admitted && (store?.acceptsInput(expected: expectedInputEpoch) ?? false)
    }

    func textDidChange(_ notification: Notification) {
        guard admitted, let store, let expectedInputEpoch,
              store.acceptsInput(expected: expectedInputEpoch) else { return }
        store.acceptNativeInput(string, expected: expectedInputEpoch)
    }

    func textDidEndEditing(_ notification: Notification) {
        guard admitted, let store, let expectedInputEpoch,
              store.acceptsInput(expected: expectedInputEpoch) else { return }
        store.acceptNativeInput(string, expected: expectedInputEpoch)
    }

    override func copy(_ sender: Any?) {}
    override func cut(_ sender: Any?) {}
    override func paste(_ sender: Any?) {}

    override func validateUserInterfaceItem(_ item: any NSValidatedUserInterfaceItem) -> Bool {
        guard admitted, store?.acceptsInput(expected: expectedInputEpoch) == true else { return false }
        if item.action == #selector(copy(_:)) || item.action == #selector(cut(_:))
            || item.action == #selector(paste(_:)) { return false }
        return super.validateUserInterfaceItem(item)
    }
}
#endif
#endif
