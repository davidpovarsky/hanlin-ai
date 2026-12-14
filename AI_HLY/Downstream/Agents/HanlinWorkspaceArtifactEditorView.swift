import HanlinLocalization
import SwiftUI
import UniformTypeIdentifiers

enum HanlinWorkspaceArtifactEditorMode: Identifiable {
    case create
    case metadata(HanlinAgentArtifactDescriptor)
    case version(HanlinAgentArtifactDescriptor, expectedLatestVersion: UInt64)

    var id: String {
        switch self {
        case .create: "create"
        case .metadata(let artifact): "metadata/" + artifact.referenceID + "/" + String(artifact.metadataRevision)
        case .version(let artifact, let latest): "version/" + artifact.referenceID + "/" + String(latest)
        }
    }
    var artifact: HanlinAgentArtifactDescriptor? {
        switch self { case .create: nil; case .metadata(let value), .version(let value, _): value }
    }
    var isMetadata: Bool { if case .metadata = self { true } else { false } }
}

@MainActor
struct HanlinWorkspaceArtifactEditorView: View {
    private typealias TextLoading = HanlinWorkspaceArtifactTextLoading
    let center: HanlinWorkspaceArtifactCenter
    let mode: HanlinWorkspaceArtifactEditorMode
    @Environment(\.dismiss) private var dismiss
    @State private var title: String
    @State private var mimeType: String
    @State private var textContent = ""
    @State private var usesFile = false
    @State private var imported: HanlinWorkspaceImportedFile?
    @State private var importing = false
    @State private var importTask: Task<Void, Never>?
    @State private var importID: UUID?
    @State private var retentionKind: HanlinAgentArtifactDescriptor.Retention.Kind
    @State private var expires: Bool
    @State private var expiresAt: Date
    @State private var error: String?
    @State private var submitting = false
    @State private var presentationID = UUID()
    @State private var textLoadingPresentation: TextLoading.Presentation
    @State private var activeTextLoad: TextLoading.Request?
    @State private var textLoadTask: Task<Void, Never>?
    @State private var pendingTextReplacement: TextLoading.Request?
    private func text(_ key: String) -> String { HanlinWorkspaceText.value(key) }

    init(center: HanlinWorkspaceArtifactCenter, mode: HanlinWorkspaceArtifactEditorMode) {
        self.center = center; self.mode = mode
        _textLoadingPresentation = State(initialValue: .init(center: ObjectIdentifier(center), modeID: mode.id))
        _title = State(initialValue: mode.artifact.map { HanlinWorkspaceArtifactPresentation.displayTitle($0) } ?? "")
        _mimeType = State(initialValue: mode.artifact?.mimeType ?? "text/plain")
        let retention = mode.artifact?.retention ?? .durable
        _retentionKind = State(initialValue: retention.kind)
        _expires = State(initialValue: retention.expiresAt != nil)
        _expiresAt = State(initialValue: retention.expiresAt ?? .now.addingTimeInterval(86_400))
    }

    private var navigationTitle: String {
        switch mode {
        case .create: text("workspace.newArtifact")
        case .metadata: text("workspace.editMetadata")
        case .version: text("workspace.newVersion")
        }
    }

    var body: some View {
        Form {
            Section {
                TextField(text("workspace.artifactTitle"), text: $title)
                    .accessibilityIdentifier("hanlin-artifact-title")
                if !mode.isMetadata {
                    TextField(text("workspace.mimeType"), text: $mimeType)
                        .autocorrectionDisabled().textInputAutocapitalization(.never)
                }
                if let artifact = mode.artifact {
                    LabeledContent(text("workspace.selectedVersion"), value: artifact.version.formatted())
                }
                if case .version(_, let latest) = mode {
                    LabeledContent(text("workspace.expectedLatest"), value: latest.formatted())
                }
            } footer: { Text(text("workspace.editReceiptFooter")) }

            if !mode.isMetadata {
                Section {
                    Picker(text("workspace.contentSource"), selection: $usesFile) {
                        Text(text("workspace.textContent")).tag(false)
                        Text(text("workspace.importFile")).tag(true)
                    }.pickerStyle(.segmented)
                    if usesFile {
                        Button(text("workspace.chooseFile")) { importing = true }
                        if let imported {
                            Label(imported.name, systemImage: "doc")
                            if let byteCount = imported.byteCount {
                                Text(ByteCountFormatter.string(fromByteCount: Int64(byteCount), countStyle: .file))
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Text(text("workspace.importOnSave")).font(.caption).foregroundStyle(.secondary)
                        }
                        if importID != nil {
                            HStack {
                                ProgressView(text("workspace.importing"))
                                Spacer()
                                Button(text("workspace.cancelRead")) { cancelImport() }
                            }
                        }
                    } else {
                        textLoadingControls
                        TextEditor(text: $textContent).frame(minHeight: 180)
                            .accessibilityLabel(text("workspace.textContent"))
                            .accessibilityIdentifier("hanlin-artifact-content")
                    }
                } footer: { Text(text("workspace.newContentFooter")) }
            }

            Section {
                Picker(text("workspace.retention"), selection: $retentionKind) {
                    Text(text("workspace.durable")).tag(HanlinAgentArtifactDescriptor.Retention.Kind.durable)
                    Text(text("workspace.cache")).tag(HanlinAgentArtifactDescriptor.Retention.Kind.cache)
                }
                if retentionKind == .cache {
                    Toggle(text("workspace.expiresToggle"), isOn: $expires)
                    if expires {
                        DatePicker(text("workspace.expires"), selection: $expiresAt,
                            displayedComponents: [.date, .hourAndMinute])
                    }
                }
            } footer: { Text(text("workspace.retentionFooter")) }
            if let error { Section { Text(error).foregroundStyle(.red).textSelection(.enabled) } }
            if submitting { Section { ProgressView(text("workspace.saving")) } }
        }
        .disabled(submitting)
        .navigationTitle(navigationTitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button(text("workspace.close")) { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button(text("workspace.save")) { save() }
                    .disabled(submitting || title.isEmpty || (!mode.isMetadata && (mimeType.isEmpty || (usesFile && imported == nil))) || importID != nil || activeTextLoad != nil)
                    .accessibilityIdentifier("hanlin-artifact-save")
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.item]) { result in
            switch result {
            case .success(let url): load(url)
            case .failure(let failure): error = HanlinWorkspaceArtifactPresentation.failureMessage(failure)
            }
        }
        .confirmationDialog(textLoadingLabel("artifact.text.replaceTitle"),
            isPresented: Binding(get: { pendingTextReplacement != nil },
                set: { if !$0 { pendingTextReplacement = nil } }),
            titleVisibility: .visible) {
                Button(textLoadingLabel("artifact.text.replace"), role: .destructive) {
                    guard let request = pendingTextReplacement else { return }
                    pendingTextReplacement = nil
                    beginTextLoading(request)
                }
                Button(textLoadingLabel("artifact.text.keepDraft"), role: .cancel) { pendingTextReplacement = nil }
            } message: {
                Text(textLoadingLabel("artifact.text.replaceMessage"))
            }
        .onChange(of: textLoadingContext) { _, current in
            guard textLoadingPresentation != current else { return }
            cancelTextLoading()
            pendingTextReplacement = nil
            textLoadingPresentation = current
        }
        .onChange(of: usesFile) { _, _ in
            if usesFile { cancelTextLoading(); pendingTextReplacement = nil }
            else { cancelImport() }
        }
        .onChange(of: TextLoading.ExactText(textContent)) { _, _ in
            let current = TextLoading.ExactText(textContent)
            if let request = activeTextLoad, current != request.openingDraft { cancelTextLoading() }
            if let request = pendingTextReplacement, current != request.openingDraft { pendingTextReplacement = nil }
        }
        .onDisappear {
            if textLoadingPresentation == textLoadingContext {
                cancelTextLoading()
                pendingTextReplacement = nil
            }
            cancelImport(); presentationID = UUID()
        }
    }

    private var textLoadingContext: TextLoading.Presentation {
        .init(center: ObjectIdentifier(center), modeID: mode.id)
    }

    private var selectedTextSource: HanlinAgentArtifactDescriptor? {
        guard case .version(let source, _) = mode, source.removedAt == nil else { return nil }
        let type = UTType(mimeType: source.mimeType)
        guard source.mimeType.hasPrefix("text/") || type?.conforms(to: .text) == true ||
                type?.conforms(to: .json) == true || type?.conforms(to: .xml) == true else { return nil }
        return source
    }

    private func textLoadingLabel(_ key: String) -> String {
        String(localized: String.LocalizationValue(key), table: "ArtifactTextEditing", bundle: HanlinLocalization.bundle)
    }

    @ViewBuilder private var textLoadingControls: some View {
        if let source = selectedTextSource {
            LabeledContent(textLoadingLabel("artifact.text.sourceSize"),
                value: ByteCountFormatter.string(fromByteCount: Int64(source.byteCount), countStyle: .file))
            Button(textLoadingLabel("artifact.text.load")) { requestTextLoading(source) }
                .disabled(activeTextLoad != nil || importID != nil)
                .accessibilityIdentifier("hanlin-artifact-load-selected-text")
            if activeTextLoad != nil {
                HStack {
                    ProgressView(textLoadingLabel("artifact.text.loading"))
                    Spacer()
                    Button(textLoadingLabel("artifact.text.cancel")) { cancelTextLoading() }
                        .accessibilityIdentifier("hanlin-artifact-cancel-text-loading")
                }
            }
            Text(textLoadingLabel("artifact.text.footer")).font(.caption).foregroundStyle(.secondary)
        }
    }

    private func requestTextLoading(_ source: HanlinAgentArtifactDescriptor) {
        guard !submitting, activeTextLoad == nil, importID == nil, !usesFile,
              textLoadingPresentation == textLoadingContext else { return }
        do {
            let request = try TextLoading.Request(presentation: textLoadingContext, source: source, draft: textContent)
            if textContent.isEmpty { beginTextLoading(request) }
            else { pendingTextReplacement = request }
        } catch {
            self.error = textLoadingFailure(error)
        }
    }

    private func beginTextLoading(_ request: TextLoading.Request) {
        guard !submitting, activeTextLoad == nil, importID == nil,
              textLoadingPresentation == textLoadingContext,
              request.matches(presentation: textLoadingPresentation, draft: textContent, usesFile: usesFile) else { return }
        activeTextLoad = request
        error = nil
        textLoadTask = Task { @MainActor in
            defer {
                if activeTextLoad?.id == request.id { activeTextLoad = nil; textLoadTask = nil }
            }
            do {
                let loaded = try await TextLoading.load(request) { offset, limit in
                    try await center.read(request.source, offset: offset, limit: limit)
                }
                try Task.checkCancellation()
                guard request.accepts(activeID: activeTextLoad?.id, presentation: textLoadingPresentation,
                    draft: textContent, usesFile: usesFile) else { return }
                // Refresh only original metadata/authority after the decoding await.
                // Content is still read exactly once through center.read.
                guard request.matchesSource(try center.handle.artifact(reference: request.source.referenceID)) else {
                    throw TextLoading.Failure.unavailableSource
                }
                textContent = loaded
            } catch is CancellationError { }
            catch {
                if request.accepts(activeID: activeTextLoad?.id, presentation: textLoadingPresentation,
                    draft: textContent, usesFile: usesFile) {
                    self.error = textLoadingFailure(error)
                }
            }
        }
    }

    private func cancelTextLoading() {
        activeTextLoad = nil
        textLoadTask?.cancel()
        textLoadTask = nil
    }

    private func textLoadingFailure(_ failure: Error) -> String {
        switch failure as? TextLoading.Failure {
        case .unavailableSource: text("workspace.artifactUnavailable")
        case .incompleteRead: textLoadingLabel("artifact.text.incomplete")
        case .changedContent: textLoadingLabel("artifact.text.changed")
        case .invalidUTF8: textLoadingLabel("artifact.text.invalidUTF8")
        case nil: HanlinWorkspaceArtifactPresentation.failureMessage(failure)
        }
    }

    private func save() {
        guard !submitting else { return }
        let retention = HanlinAgentArtifactDescriptor.Retention(kind: retentionKind,
            expiresAt: retentionKind == .cache && expires ? expiresAt : nil)
        let selectedFile = usesFile && !mode.isMetadata ? imported : nil
        if usesFile && !mode.isMetadata && selectedFile == nil { return }
        let bytes = selectedFile == nil && !mode.isMetadata ? Data(textContent.utf8) : Data()
        let selectedTitle = title, selectedMIME = mimeType, selectedMode = mode
        let originalPresentation = presentationID
        submitting = true
        error = nil
        Task { @MainActor in
            defer { if presentationID == originalPresentation { submitting = false } }
            do {
                switch selectedMode {
                case .metadata(let reviewed):
                    let unchanged = selectedTitle == HanlinWorkspaceArtifactPresentation.displayTitle(reviewed)
                    try center.update(reviewed, title: unchanged ? reviewed.title : selectedTitle, retention: retention)
                case .create:
                    if let selectedFile {
                        try await center.importFile(selectedFile, title: selectedTitle, mimeType: selectedMIME,
                            versionOf: nil, expectedLatestVersion: nil, retention: retention)
                    } else {
                        try await center.create(bytes, title: selectedTitle, mimeType: selectedMIME, versionOf: nil,
                            expectedLatestVersion: nil, retention: retention)
                    }
                case .version(let artifact, let expected):
                    if let selectedFile {
                        try await center.importFile(selectedFile, title: selectedTitle, mimeType: selectedMIME,
                            versionOf: artifact, expectedLatestVersion: expected, retention: retention)
                    } else {
                        try await center.create(bytes, title: selectedTitle, mimeType: selectedMIME, versionOf: artifact,
                            expectedLatestVersion: expected, retention: retention)
                    }
                }
                if presentationID == originalPresentation {
                    textContent = ""; imported = nil; dismiss()
                }
            } catch {
                if presentationID == originalPresentation { self.error = HanlinWorkspaceArtifactPresentation.failureMessage(error) }
            }
        }
    }

    private func cancelImport() { importID = nil; importTask?.cancel(); importTask = nil }
    private func load(_ url: URL) {
        guard usesFile else { return }
        cancelImport()
        let id = UUID()
        importID = id; error = nil; imported = nil
        importTask = Task { @MainActor in
            defer { if importID == id { importID = nil; importTask = nil } }
            do {
                let selected = try await HanlinWorkspaceImportedFile.metadata(url)
                try Task.checkCancellation()
                guard importID == id, usesFile else { return }
                imported = selected; mimeType = selected.mimeType
                if title.isEmpty { title = selected.name }
            } catch is CancellationError { }
            catch { if importID == id, usesFile { self.error = HanlinWorkspaceArtifactPresentation.failureMessage(error) } }
        }
    }
}
