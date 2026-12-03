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
    private func text(_ key: String) -> String { HanlinWorkspaceText.value(key) }

    init(center: HanlinWorkspaceArtifactCenter, mode: HanlinWorkspaceArtifactEditorMode) {
        self.center = center; self.mode = mode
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
                    .disabled(submitting || title.isEmpty || (!mode.isMetadata && (mimeType.isEmpty || (usesFile && imported == nil))) || importID != nil)
                    .accessibilityIdentifier("hanlin-artifact-save")
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.item]) { result in
            switch result {
            case .success(let url): load(url)
            case .failure(let failure): error = HanlinWorkspaceArtifactPresentation.failureMessage(failure)
            }
        }
        .onDisappear { cancelImport(); presentationID = UUID() }
    }

    private func save() {
        let retention = HanlinAgentArtifactDescriptor.Retention(kind: retentionKind,
            expiresAt: retentionKind == .cache && expires ? expiresAt : nil)
        let selectedFile = usesFile && !mode.isMetadata ? imported : nil
        if usesFile && !mode.isMetadata && selectedFile == nil { return }
        let bytes = selectedFile == nil && !mode.isMetadata ? Data(textContent.utf8) : Data()
        let selectedTitle = title, selectedMIME = mimeType, selectedMode = mode
        let originalPresentation = presentationID
        submitting = true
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
        cancelImport()
        let id = UUID()
        importID = id; error = nil; imported = nil
        importTask = Task { @MainActor in
            defer { if importID == id { importID = nil; importTask = nil } }
            do {
                let selected = try await HanlinWorkspaceImportedFile.metadata(url)
                try Task.checkCancellation()
                guard importID == id else { return }
                imported = selected; mimeType = selected.mimeType
                if title.isEmpty { title = selected.name }
            } catch is CancellationError { }
            catch { if importID == id { self.error = HanlinWorkspaceArtifactPresentation.failureMessage(error) } }
        }
    }
}
