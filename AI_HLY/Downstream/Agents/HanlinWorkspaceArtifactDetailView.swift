import SwiftUI
import QuickLook
import UniformTypeIdentifiers
import HanlinHostContracts

@MainActor
struct HanlinWorkspaceArtifactDetailView: View {
    let center: HanlinWorkspaceArtifactCenter
    let reference: String
    @State private var editor: HanlinWorkspaceArtifactEditorMode?
    @State private var exportSelection: HanlinAgentArtifactDescriptor?
    @State private var error: String?
    @State private var relatedSelection: HanlinWorkspaceArtifactProvenance.Selection?
    @State private var presentedContext: HanlinWorkspaceArtifactProvenance.Context
    private func text(_ key: String) -> String { HanlinWorkspaceText.value(key) }

    init(center: HanlinWorkspaceArtifactCenter, reference: String) {
        self.center = center
        self.reference = reference
        _presentedContext = State(initialValue: .init(center: ObjectIdentifier(center),
            handle: ObjectIdentifier(center.handle), reference: reference))
    }

    private var provenanceContext: HanlinWorkspaceArtifactProvenance.Context {
        .init(center: ObjectIdentifier(center), handle: ObjectIdentifier(center.handle), reference: reference)
    }

    var body: some View {
        Group {
            if let artifact = center.artifact(reference) { detail(artifact) }
            else { ContentUnavailableView(text("workspace.artifactUnavailable"), systemImage: "doc.questionmark") }
        }
        .navigationTitle(text("workspace.artifactDetails"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { center.refresh() } label: { Label(text("workspace.refresh"), systemImage: "arrow.clockwise") }
            }
        }
        .sheet(item: $editor) { mode in
            NavigationStack { HanlinWorkspaceArtifactEditorView(center: center, mode: mode) }
        }
        .sheet(item: $exportSelection) { artifact in
            NavigationStack { HanlinWorkspaceArtifactExportView(center: center, artifact: artifact) }
        }
        .navigationDestination(isPresented: Binding(
            get: { relatedSelection != nil },
            set: { if !$0 { relatedSelection = nil } })) {
                if let selection = relatedSelection,
                   selection.isCurrent(context: provenanceContext, workspace: center.handle.identity,
                                       available: center.artifacts) {
                    HanlinWorkspaceArtifactDetailView(center: center, reference: selection.target.referenceID)
                } else {
                    ContentUnavailableView(artifactProvenanceText("Related artifact unavailable"),
                        systemImage: "doc.questionmark",
                        description: Text(artifactProvenanceText("The recorded relationship changed. Return and refresh before opening it.")))
                }
            }
        .onChange(of: provenanceContext, initial: true) { _, current in
            if presentedContext != current { relatedSelection = nil }
            presentedContext = current
        }
        .alert(text("workspace.requestFailed"), isPresented: Binding(
            get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button(text("workspace.ok"), role: .cancel) {}
            } message: { Text(error ?? "") }
    }

    private func openRelated(_ selection: HanlinWorkspaceArtifactProvenance.Selection) {
        do {
            let issued = center.handle
            let current = provenanceContext
            guard presentedContext == current, selection.context == current else {
                throw HanlinWorkspaceArtifactProvenance.Failure.changedSelection
            }
            // Metadata-only reads still use the original live authority closure.
            let source = try issued.artifact(reference: reference)
            let target = try issued.artifact(reference: selection.target.referenceID)
            guard presentedContext == current, provenanceContext == current else {
                throw HanlinWorkspaceArtifactProvenance.Failure.changedSelection
            }
            _ = try selection.resolve(context: current, workspace: issued.identity,
                source: source, target: target, available: center.artifacts)
            // No await separates the final original-context check and navigation.
            relatedSelection = selection
        } catch is HanlinWorkspaceArtifactProvenance.Failure {
            error = artifactProvenanceText("The recorded relationship changed. Refresh before opening it.")
        } catch {
            self.error = HanlinWorkspaceArtifactPresentation.failureMessage(error)
        }
    }

    private struct PayloadIdentity: Hashable {
        let center: ObjectIdentifier
        let handle: ObjectIdentifier
        let artifact: HanlinAgentArtifactDescriptor
    }

    private func detail(_ artifact: HanlinAgentArtifactDescriptor) -> some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    HanlinWorkspaceArtifactSummary(artifact: artifact)
                    if artifact.removedAt == nil {
                        HanlinWorkspaceTextPreview(center: center, artifact: artifact)
                            .id(PayloadIdentity(center: ObjectIdentifier(center),
                                                handle: ObjectIdentifier(center.handle), artifact: artifact))
                    }
                }
                LabeledContent(text("workspace.created")) { Text(artifact.createdAt, format: .dateTime) }
                LabeledContent(text("workspace.updated")) { Text(artifact.updatedAt, format: .dateTime) }
                if let removed = artifact.removedAt {
                    LabeledContent(text("workspace.removedAt")) { Text(removed, format: .dateTime) }
                }
                LabeledContent(text("workspace.retention"),
                    value: text(artifact.retention.kind == .durable ? "workspace.durable" : "workspace.cache"))
                if let date = artifact.retention.expiresAt {
                    LabeledContent(text("workspace.expires")) { Text(date, format: .dateTime) }
                }
            }

            HanlinWorkspaceArtifactProvenanceView(
                snapshot: try? .init(context: provenanceContext, workspace: center.handle.identity,
                                     source: artifact, available: center.artifacts),
                sourceLabel: text(artifact.source.kind == .hostFile ? "workspace.hostFile" : "workspace.toolResult"),
                titleFor: HanlinWorkspaceArtifactPresentation.displayTitle,
                onOpen: openRelated)

            if artifact.removedAt == nil {
                Section(text("workspace.previewAndShare")) {
                    if let file = HanlinWorkspaceArtifactPresentation.previewFile(artifact) {
                        NativeRetainedFileRow(reference: file, onLaunchRequest: nil, showsMetadata: false)
                            .environment(\.nativeUIRetainedFileAccess,
                                .workspace(center.handle, artifactReference: artifact.referenceID))
                    } else if artifact.source.kind == .toolResult {
                        HanlinWorkspacePayloadActions(center: center, artifact: artifact)
                            .id(PayloadIdentity(center: ObjectIdentifier(center),
                                                handle: ObjectIdentifier(center.handle), artifact: artifact))
                    }
                }
                Section {
                    NavigationLink(text("workspace.readContents")) {
                        HanlinWorkspaceArtifactReadView(center: center, artifact: artifact)
                    }
                    Button { editor = .metadata(artifact) } label: {
                        Label(text("workspace.editMetadata"), systemImage: "pencil")
                    }
                    Button { exportSelection = artifact } label: {
                        Label(text("workspace.exportFile"), systemImage: "square.and.arrow.up")
                    }
                    .disabled(center.pendingExports.contains(reference))
                    if center.pendingExports.contains(reference) { ProgressView(text("workspace.exporting")) }
                    Button(role: .destructive) {
                        do { try center.forget(artifact) } catch { self.error = HanlinWorkspaceArtifactPresentation.failureMessage(error) }
                    } label: { Label(text("workspace.forgetVersion"), systemImage: "trash") }
                    .accessibilityIdentifier("hanlin-artifact-forget-" + artifact.referenceID)
                } footer: { Text(text("workspace.forgetFooter")) }
            } else {
                Section { Text(text("workspace.tombstoneFooter")) }
            }
            if let latest = center.latestVersion(artifact.id) {
                if artifact.removedAt == nil {
                    Section {
                        Button {
                            Task { @MainActor in
                                do { try await center.restore(artifact, expectedLatestVersion: latest) }
                                catch { self.error = HanlinWorkspaceArtifactPresentation.failureMessage(error) }
                            }
                        } label: { Label(text("workspace.restoreVersion"), systemImage: "arrow.uturn.backward") }
                        .disabled(center.pendingRestores.contains(artifact.id))
                        .accessibilityIdentifier("hanlin-artifact-restore-" + artifact.referenceID)
                        if center.pendingRestores.contains(artifact.id) { ProgressView(text("workspace.restoring")) }
                    } footer: { Text(text("workspace.restoreFooter")) }
                }
                Section {
                    Button { editor = .version(artifact, expectedLatestVersion: latest) } label: {
                        Label(text("workspace.newVersion"), systemImage: "doc.badge.plus")
                    }
                } footer: { Text(text("workspace.versionFooter")) }
            }

            let receipts = center.exports.filter { $0.originalReference == artifact.referenceID }
            if !receipts.isEmpty {
                Section(text("workspace.exportReceipts")) {
                    ForEach(receipts) { HanlinWorkspaceFileReceiptView(receipt: $0.receipt, handle: center.handle) }
                }
            }

            let restores = center.restores.filter { $0.originalReference == artifact.referenceID }
            if !restores.isEmpty {
                Section(text("workspace.restoreReceipts")) {
                    ForEach(restores) { item in
                        HanlinWorkspaceFileReceiptView(receipt: item.receipt, handle: center.handle)
                        if let restored = item.receipt.artifact {
                            NavigationLink(text("workspace.openRestoredVersion")) {
                                HanlinWorkspaceArtifactDetailView(center: center, reference: restored.referenceID)
                            }
                        }
                    }
                }
            }

        }
        .accessibilityIdentifier("hanlin-artifact-detail-list")
        .refreshable { center.refresh() }
    }
}

enum HanlinArtifactTextPreview {
    // Only an unfinished final scalar can be deferred to the next range.
    static func decode(_ data: Data, hasMore: Bool) -> String? {
        if let value = String(validating: data, as: UTF8.self) {
            return hasMore ? value + "…" : value
        }
        guard hasMore, let start = data.suffix(3).lastIndex(where: { $0 & 0xC0 != 0x80 }) else { return nil }
        let width: Int
        switch data[start] {
        case 0xC2...0xDF: width = 2
        case 0xE0...0xEF: width = 3
        case 0xF0...0xF4: width = 4
        default: return nil
        }
        let count = data.endIndex - start
        guard count < width else { return nil }
        if count > 1 {
            switch (data[start], data[start + 1]) {
            case (0xE0, ..<0xA0), (0xED, 0xA0...), (0xF0, ..<0x90), (0xF4, 0x90...): return nil
            default: break
            }
        }
        return String(validating: data[..<start], as: UTF8.self).map { $0 + "…" }
    }
}

@MainActor
private struct HanlinWorkspaceTextPreview: View {
    let center: HanlinWorkspaceArtifactCenter
    let artifact: HanlinAgentArtifactDescriptor
    @State private var preview: String?

    var body: some View {
        VStack(alignment: .leading) {
            if let preview {
                Text(preview).font(.system(.body, design: .monospaced))
                    .lineLimit(10).textSelection(.enabled)
            }
        }
        .task(id: artifact.referenceID) {
            preview = nil
            let type = UTType(mimeType: artifact.mimeType)
            guard artifact.mimeType.hasPrefix("text/") || type?.conforms(to: .text) == true ||
                  type?.conforms(to: .json) == true || type?.conforms(to: .xml) == true else { return }
            guard let slice = try? await center.read(artifact, offset: 0, limit: 4096), !Task.isCancelled else { return }
            preview = HanlinArtifactTextPreview.decode(slice.data, hasMore: slice.hasMore)
        }
    }
}

@MainActor
private struct HanlinWorkspacePayloadActions: View {
    let center: HanlinWorkspaceArtifactCenter
    let artifact: HanlinAgentArtifactDescriptor
    @State private var preview: HanlinWorkspacePreviewCopy?
    @State private var share: HanlinWorkspacePreviewCopy?
    @State private var request: Task<Void, Never>?
    @State private var failed = false

    var body: some View {
        Button { prepare(sharing: false) } label: {
            Label(NativeResultText.value("nativeResults.previewFile"), systemImage: "doc.text.magnifyingglass")
        }
        .disabled(request != nil)
        .quickLookPreview(Binding(get: { preview?.url }, set: { if $0 == nil { preview = nil } }))
        .alert(HanlinWorkspaceText.value("workspace.artifactUnavailable"), isPresented: $failed) {
            Button(HanlinWorkspaceText.value("workspace.ok"), role: .cancel) {}
        }
        Button { prepare(sharing: true) } label: {
            Label(NativeResultText.value("nativeResults.shareFile"), systemImage: "square.and.arrow.up")
        }
        .disabled(request != nil)
        .sheet(item: $share) { copy in
            ActivityViewController(activityItems: [copy.url], retainedOwner: copy)
        }
        .onDisappear { request?.cancel() }
        if request != nil { ProgressView() }
    }

    private func prepare(sharing: Bool) {
        guard request == nil else { return }
        request = Task { @MainActor in
            defer { request = nil }
            do {
                let copy = try await center.previewCopy(artifact)
                try Task.checkCancellation()
                if sharing { share = copy } else { preview = copy }
            } catch {
                if !Task.isCancelled { failed = true }
            }
        }
    }
}

@MainActor
private struct HanlinWorkspaceArtifactExportView: View {
    let center: HanlinWorkspaceArtifactCenter
    let artifact: HanlinAgentArtifactDescriptor
    @Environment(\.dismiss) private var dismiss
    @State private var fileName: String
    @State private var exporting = false
    @State private var error: String?
    @State private var presentationID = UUID()
    private func text(_ key: String) -> String { HanlinWorkspaceText.value(key) }

    init(center: HanlinWorkspaceArtifactCenter, artifact: HanlinAgentArtifactDescriptor) {
        self.center = center; self.artifact = artifact
        _fileName = State(initialValue: HanlinWorkspaceArtifactPresentation.suggestedFileName(artifact))
    }

    var body: some View {
        Form {
            Section {
                HanlinWorkspaceArtifactSummary(artifact: artifact)
                TextField(text("workspace.fileName"), text: $fileName)
                    .autocorrectionDisabled().textInputAutocapitalization(.never)
            } footer: { Text(text("workspace.exportFooter")) }
            if exporting { Section { ProgressView(text("workspace.exporting")) } }
            if let error { Section { Text(error).foregroundStyle(.red).textSelection(.enabled) } }
        }
        .navigationTitle(text("workspace.exportFile"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button(text("workspace.close")) { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button(text("workspace.export")) {
                    guard !exporting else { return }
                    exporting = true
                    error = nil
                    let selectedName = fileName, originalPresentation = presentationID
                    Task { @MainActor in
                        defer { if presentationID == originalPresentation { exporting = false } }
                        do {
                            _ = try await center.export(artifact, fileName: selectedName)
                            if presentationID == originalPresentation { dismiss() }
                        } catch {
                            if presentationID == originalPresentation { self.error = HanlinWorkspaceArtifactPresentation.failureMessage(error) }
                        }
                    }
                }.disabled(exporting || !HanlinWorkspaceArtifactPresentation.validFileName(fileName))
            }
        }
        .onDisappear { presentationID = UUID() }
    }
}

@MainActor
struct HanlinWorkspaceArtifactReadView: View {
    let center: HanlinWorkspaceArtifactCenter
    let artifact: HanlinAgentArtifactDescriptor
    @State private var offset = 0
    @State private var limit = 65_536
    @State private var base64 = false
    @State private var slice: HanlinAgentArtifactDataSlice?
    @State private var sliceID: UUID?
    @State private var formattedContent: (request: FormattingRequest, text: String?)?
    private struct FormattingRequest: Hashable {
        let sliceID: UUID
        let asBase64: Bool
    }
    @State private var requestID: UUID?
    @State private var task: Task<Void, Never>?
    @State private var error: String?
    @Environment(\.layoutDirection) private var layoutDirection
    private func text(_ key: String) -> String { HanlinWorkspaceText.value(key) }

    var body: some View {
        Form {
            Section {
                LabeledContent(text("workspace.byteOffset")) {
                    TextField(text("workspace.byteOffset"), value: $offset, format: .number)
                        .keyboardType(.numberPad).multilineTextAlignment(.trailing)
                }
                LabeledContent(text("workspace.byteLimit")) {
                    TextField(text("workspace.byteLimit"), value: $limit, format: .number)
                        .keyboardType(.numberPad).multilineTextAlignment(.trailing)
                }
                Toggle(text("workspace.showBase64"), isOn: $base64)
                Button(text("workspace.readRange")) { read() }.disabled(offset < 0 || limit <= 0)
                Button(text("workspace.readRemaining")) {
                    limit = max(1, artifact.byteCount - min(max(0, offset), artifact.byteCount)); read()
                }.disabled(offset < 0)
                if requestID != nil {
                    HStack {
                        ProgressView(text("workspace.reading"))
                        Spacer()
                        Button(text("workspace.cancelRead")) { cancel() }
                    }
                }
            } footer: { Text(text("workspace.readFooter")) }
            if let slice, let sourceID = sliceID {
                let formatting = FormattingRequest(sliceID: sourceID, asBase64: base64)
                Section(text("workspace.content")) {
                    LabeledContent(text("workspace.returnedOffset"), value: slice.offset.formatted())
                    LabeledContent(text("workspace.returnedBytes"), value: slice.data.count.formatted())
                    LabeledContent(text("workspace.totalBytes"), value: slice.totalBytes.formatted())
                    if let formatted = formattedContent, formatted.request == formatting {
                        if let value = formatted.text { content(value) }
                        else { Text(text("workspace.invalidUTF8")).foregroundStyle(.secondary) }
                    } else {
                        ProgressView(text("workspace.reading"))
                    }
                    if slice.hasMore {
                        Button(text("workspace.nextRange")) { offset = slice.nextOffset; read() }
                    }
                }
                .task(id: formatting) {
                    await format(slice.data, for: formatting)
                }
            }
            if let error { Section { Text(error).foregroundStyle(.red).textSelection(.enabled) } }
        }
        .navigationTitle(text("workspace.readContents"))
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { cancel() }
    }

    private func content(_ value: String) -> some View {
        Text(value).font(.system(.caption, design: .monospaced)).textSelection(.enabled)
            .environment(\.layoutDirection, base64 ? .leftToRight : layoutDirection)
    }

    private func format(_ data: Data, for requested: FormattingRequest) async {
        guard !Task.isCancelled, sliceID == requested.sliceID,
              base64 == requested.asBase64 else { return }
        if formattedContent?.request == requested { return }
        formattedContent = nil
        let asBase64 = requested.asBase64
        // Format the original returned bytes outside the UI actor. Cancellation
        // retires this result; it does not interrupt an in-progress conversion.
        let worker = Task.detached(priority: .userInitiated) { () -> String? in
            guard !Task.isCancelled else { return nil }
            let value: String? = asBase64
                ? data.base64EncodedString()
                : String(validating: data, as: UTF8.self)
            return Task.isCancelled ? nil : value
        }
        let value = await withTaskCancellationHandler {
            await worker.value
        } onCancel: {
            worker.cancel()
        }
        guard !Task.isCancelled, sliceID == requested.sliceID,
              base64 == requested.asBase64 else { return }
        formattedContent = (requested, value)
    }

    private func cancel() { requestID = nil; task?.cancel(); task = nil }
    private func read() {
        cancel()
        let id = UUID(), requestedOffset = offset, requestedLimit = limit
        requestID = id; error = nil; slice = nil
        sliceID = nil; formattedContent = nil
        task = Task { @MainActor in
            defer { if requestID == id { requestID = nil; task = nil } }
            do {
                let actual = try await center.read(artifact, offset: requestedOffset, limit: requestedLimit)
                try Task.checkCancellation()
                guard requestID == id else { return }
                sliceID = id
                slice = actual
            } catch is CancellationError { }
            catch { if requestID == id { self.error = HanlinWorkspaceArtifactPresentation.failureMessage(error) } }
        }
    }
}
