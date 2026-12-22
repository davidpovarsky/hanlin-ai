import HanlinPlatformContracts
import SwiftUI
import HanlinHostContracts

@MainActor
struct HanlinWorkspaceArtifactDetailView: View {
    let center: HanlinWorkspaceArtifactCenter
    let reference: String
    @State private var editor: HanlinWorkspaceArtifactEditorMode?
    @State private var exportSelection: HanlinAgentArtifactDescriptor?
    @State private var error: String?
    private func text(_ key: String) -> String { HanlinWorkspaceText.value(key) }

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
        .alert(text("workspace.requestFailed"), isPresented: Binding(
            get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button(text("workspace.ok"), role: .cancel) {}
            } message: { Text(error ?? "") }
    }

    private func detail(_ artifact: HanlinAgentArtifactDescriptor) -> some View {
        HanlinHostList {
            Section {
                HanlinWorkspaceArtifactSummary(artifact: artifact)
                LabeledContent(text("workspace.metadataRevision"), value: artifact.metadataRevision.formatted())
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

            if artifact.removedAt == nil {
                if let file = HanlinWorkspaceArtifactPresentation.previewFile(artifact) {
                    Section(header: Text(text("workspace.previewAndShare")).hanlinHostSecondaryText()) {
                        NativeRetainedFileRow(reference: file, onLaunchRequest: nil)
                            .environment(\.nativeUIRetainedFileAccess,
                                .workspace(center.handle, artifactReference: artifact.referenceID))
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
                        do { try center.forget(artifact) } catch { self.error = error.localizedDescription }
                    } label: { Label(text("workspace.forgetVersion"), systemImage: "trash") }
                    .accessibilityIdentifier("hanlin-artifact-forget-" + artifact.referenceID)
                } footer: { Text(text("workspace.forgetFooter")).hanlinHostSecondaryText() }
            } else {
                Section { Text(text("workspace.tombstoneFooter")) }
            }
            if let latest = center.latestVersion(artifact.id) {
                Section {
                    Button { editor = .version(artifact, expectedLatestVersion: latest) } label: {
                        Label(text("workspace.newVersion"), systemImage: "doc.badge.plus")
                    }
                } footer: { Text(text("workspace.versionFooter")).hanlinHostSecondaryText() }
            }

            let receipts = center.exports.filter { $0.originalReference == artifact.referenceID }
            if !receipts.isEmpty {
                Section(header: Text(text("workspace.exportReceipts")).hanlinHostSecondaryText()) {
                    ForEach(receipts) { HanlinWorkspaceFileReceiptView(receipt: $0.receipt, handle: center.handle) }
                }
            }

            Section(header: Text(text("workspace.provenance")).hanlinHostSecondaryText()) {
                LabeledContent(text("workspace.source"),
                    value: text(artifact.source.kind == .hostFile ? "workspace.hostFile" : "workspace.toolResult"))
                if let call = artifact.provenance.call {
                    LabeledContent(text("workspace.sourceRun"), value: call.runID.uuidString)
                    LabeledContent(text("workspace.sourceSession"), value: call.session.id.uuidString)
                    LabeledContent(text("workspace.toolCall"), value: call.providerCallID)
                    DisclosureGroup(text("workspace.originalInvocation")) { json(call) }
                } else { Text(text("workspace.noToolProvenance")).hanlinSecondaryForeground() }
                if let id = artifact.provenance.workflowRunID {
                    LabeledContent(text("workspace.workflowRun"), value: id.uuidString)
                }
                if let path = artifact.provenance.checkpointPath {
                    LabeledContent(text("workspace.checkpoint"), value: path)
                }
                if !artifact.dependencies.isEmpty {
                    DisclosureGroup(text("workspace.dependencies")) { json(artifact.dependencies) }
                }
                DisclosureGroup(text("workspace.originalOwner")) { HanlinWorkspaceIdentityView(identity: artifact.owner) }
            }
            .font(.caption).textSelection(.enabled)

            Section {
                LabeledContent(text("workspace.artifactID"), value: artifact.id.uuidString)
                LabeledContent(text("workspace.referenceID"), value: artifact.referenceID)
                LabeledContent("SHA-256", value: artifact.sha256)
                DisclosureGroup(text("workspace.fullDescriptor")) { json(artifact) }
            }
            .font(.caption).textSelection(.enabled)
        }
        .refreshable { center.refresh() }
    }

    private func json<T: Encodable>(_ value: T) -> some View {
        Text((try? HanlinWorkflowJSON.display(value)) ?? "")
            .font(.system(.caption, design: .monospaced)).textSelection(.enabled)
            .environment(\.layoutDirection, .leftToRight)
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
        HanlinHostForm {
            Section {
                HanlinWorkspaceArtifactSummary(artifact: artifact)
                TextField(text("workspace.fileName"), text: $fileName)
                    .autocorrectionDisabled().textInputAutocapitalization(.never)
            } footer: { Text(text("workspace.exportFooter")).hanlinHostSecondaryText() }
            if exporting { Section { ProgressView(text("workspace.exporting")) } }
            if let error { Section { Text(error).foregroundStyle(.red).textSelection(.enabled) } }
        }
        .navigationTitle(text("workspace.exportFile"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button(text("workspace.close")) { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button(text("workspace.export")) {
                    exporting = true
                    let selectedName = fileName, originalPresentation = presentationID
                    Task { @MainActor in
                        defer { if presentationID == originalPresentation { exporting = false } }
                        do {
                            _ = try await center.export(artifact, fileName: selectedName)
                            if presentationID == originalPresentation { dismiss() }
                        } catch {
                            if presentationID == originalPresentation { self.error = error.localizedDescription }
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
    @State private var requestID: UUID?
    @State private var task: Task<Void, Never>?
    @State private var error: String?
    @Environment(\.layoutDirection) private var layoutDirection
    private func text(_ key: String) -> String { HanlinWorkspaceText.value(key) }

    var body: some View {
        HanlinHostForm {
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
            } footer: { Text(text("workspace.readFooter")).hanlinHostSecondaryText() }
            if let slice {
                Section(header: Text(text("workspace.content")).hanlinHostSecondaryText()) {
                    LabeledContent(text("workspace.returnedOffset"), value: slice.offset.formatted())
                    LabeledContent(text("workspace.returnedBytes"), value: slice.data.count.formatted())
                    LabeledContent(text("workspace.totalBytes"), value: slice.totalBytes.formatted())
                    if base64 { content(slice.data.base64EncodedString()) }
                    else if let value = String(data: slice.data, encoding: .utf8) { content(value) }
                    else { Text(text("workspace.invalidUTF8")).hanlinSecondaryForeground() }
                    if slice.hasMore {
                        Button(text("workspace.nextRange")) { offset = slice.nextOffset; read() }
                    }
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

    private func cancel() { requestID = nil; task?.cancel(); task = nil }
    private func read() {
        cancel()
        let id = UUID(), requestedOffset = offset, requestedLimit = limit
        requestID = id; error = nil; slice = nil
        task = Task { @MainActor in
            defer { if requestID == id { requestID = nil; task = nil } }
            do {
                let actual = try await center.read(artifact, offset: requestedOffset, limit: requestedLimit)
                try Task.checkCancellation()
                guard requestID == id else { return }
                slice = actual
            } catch is CancellationError { }
            catch { if requestID == id { self.error = error.localizedDescription } }
        }
    }
}
