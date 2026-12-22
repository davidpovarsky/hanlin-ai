import SwiftUI
import SwiftData
import HanlinLocalization
import HanlinPlatformContracts

enum HanlinWorkspaceText {
    static func value(_ key: String) -> String {
        String(localized: String.LocalizationValue(key), table: "AgentWorkspace", bundle: HanlinLocalization.bundle)
    }
}

@MainActor
struct HanlinAgentWorkspaceBrowserView: View {
    let profileID: UUID?
    let original: HanlinWorkspaceConversationOrigin?
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @State private var center: HanlinWorkspaceBrowserCenter?
    @State private var initializationError: String?

    init(profileID: UUID) { self.profileID = profileID; original = nil }
    init(conversation: ChatRecords, conversationID: UUID, owner: HanlinAppAgentSessionOwner,
         modelContext: ModelContext, temporary: Bool) {
        profileID = nil
        original = .init(conversation: conversation, conversationID: conversationID, owner: owner,
            modelContext: modelContext, temporary: temporary)
    }

    var body: some View {
        Group {
            if let center { HanlinWorkspaceRunList(center: center) }
            else if let initializationError {
                ContentUnavailableView(HanlinWorkspaceText.value("workspace.unavailable"),
                    systemImage: "folder.badge.questionmark", description: Text(initializationError))
            } else { ProgressView() }
        }
        .navigationTitle(HanlinWorkspaceText.value("workspace.title"))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            guard center == nil else { return }
            guard let application = HanlinApplicationContextRegistry.context(for: modelContext.container) else {
                initializationError = HanlinWorkspaceText.value("workspace.contextUnavailable")
                return
            }
            let value = HanlinWorkspaceBrowserCenter(application: application, profileID: profileID, original: original)
            center = value; value.refresh()
        }
        .onChange(of: scenePhase) { _, phase in if phase == .active { center?.refresh() } }
    }
}

@MainActor
private struct HanlinWorkspaceRunList: View {
    let center: HanlinWorkspaceBrowserCenter
    private func text(_ key: String) -> String { HanlinWorkspaceText.value(key) }

    var body: some View {
        HanlinHostList {
            Section {
                if center.entries.isEmpty {
                    ContentUnavailableView(text("workspace.noRuns"), systemImage: "folder",
                        description: Text(text("workspace.noRunsDetail")))
                }
                ForEach(center.entries) { entry in
                    NavigationLink {
                        HanlinWorkspaceRunDestination(browser: center, entry: entry).id(entry.id)
                    } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            Label(entry.run.profileName ?? text("workspace.originalRun"),
                                systemImage: entry.run.isDelegated ? "person.2" : "person.crop.circle")
                                .font(.headline)
                            if !entry.conversationTitle.isEmpty { Text(entry.conversationTitle).font(.subheadline) }
                            Text(text(entry.run.isDelegated ? "workspace.childRun" : "workspace.rootRun"))
                                .font(.caption).hanlinSecondaryForeground()
                            Text(entry.run.id.uuidString).font(.system(.caption2, design: .monospaced))
                                .hanlinSecondaryForeground().textSelection(.enabled)
                            if entry.temporary { Text(text("workspace.temporary")).font(.caption).hanlinSecondaryForeground() }
                        }
                    }
                    .accessibilityIdentifier("hanlin-workspace-run-" + entry.run.id.uuidString)
                }
            } footer: { Text(text("workspace.runSourceFooter")).hanlinHostSecondaryText() }
            if !center.warnings.isEmpty {
                Section(header: Text(text("workspace.historyWarnings")).hanlinHostSecondaryText()) {
                    ForEach(Array(center.warnings.enumerated()), id: \.offset) {
                        Text($0.element).font(.callout).textSelection(.enabled)
                    }
                }
            }
        }
        .refreshable { center.refresh() }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { center.refresh() } label: { Label(text("workspace.refresh"), systemImage: "arrow.clockwise") }
            }
        }
        .alert(text("workspace.requestFailed"), isPresented: Binding(
            get: { center.error != nil }, set: { if !$0 { center.error = nil } })) {
                Button(text("workspace.ok"), role: .cancel) {}
            } message: { Text(center.error ?? "") }
    }
}

@MainActor
private struct HanlinWorkspaceRunDestination: View {
    let browser: HanlinWorkspaceBrowserCenter
    let entry: HanlinWorkspaceRunEntry
    @State private var center: HanlinWorkspaceArtifactCenter?
    @State private var error: String?

    var body: some View {
        Group {
            if let center {
                HanlinWorkspaceArtifactGallery(center: center, entry: entry, application: browser.application)
            } else if let error {
                ContentUnavailableView(HanlinWorkspaceText.value("workspace.unavailable"),
                    systemImage: "folder.badge.questionmark", description: Text(error))
            } else { ProgressView() }
        }
        .navigationTitle(HanlinWorkspaceText.value("workspace.artifacts"))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            guard center == nil else { return }
            do { let value = HanlinWorkspaceArtifactCenter(handle: try browser.open(entry)); center = value; value.refresh() }
            catch { self.error = error.localizedDescription }
        }
    }
}

@MainActor
private struct HanlinWorkspaceArtifactGallery: View {
    let center: HanlinWorkspaceArtifactCenter
    let entry: HanlinWorkspaceRunEntry
    let application: HanlinApplicationContext
    @State private var showsRemoved = false
    @State private var search = ""
    @State private var creating = false
    private func text(_ key: String) -> String { HanlinWorkspaceText.value(key) }

    private var groups: [HanlinWorkspaceArtifactGroup] {
        HanlinWorkspaceArtifactPresentation.groups(center.artifacts).compactMap { group in
            let versions = group.versions.filter {
                (showsRemoved || $0.removedAt == nil) && (search.isEmpty ||
                    [$0.title, $0.mimeType, $0.referenceID].contains { $0.localizedCaseInsensitiveContains(search) })
            }
            return versions.isEmpty ? nil : .init(id: group.id, versions: versions)
        }
    }

    var body: some View {
        HanlinHostList {
            Section {
                Text(entry.run.profileName ?? text("workspace.originalRun")).font(.headline)
                LabeledContent(text("workspace.runID"), value: entry.run.id.uuidString).font(.caption).textSelection(.enabled)
                if !entry.temporary {
                    NavigationLink(text("workspace.openConversation")) {
                        HanlinConversationView(context: application, conversationID: entry.rootConversationID,
                            matchedMessageID: entry.run.isDelegated ? nil : entry.run.rowID)
                    }
                }
                Toggle(text("workspace.showRemoved"), isOn: $showsRemoved)
                DisclosureGroup(text("workspace.originalOwner")) {
                    HanlinWorkspaceIdentityView(identity: center.handle.identity)
                }
            } footer: { Text(text(entry.temporary ? "workspace.temporaryFooter" : "workspace.ownerFooter")).hanlinHostSecondaryText() }
            if groups.isEmpty {
                ContentUnavailableView(text("workspace.noArtifacts"), systemImage: "archivebox",
                    description: Text(text("workspace.noArtifactsDetail")))
            }
            ForEach(groups) { group in
                Section {
                    ForEach(group.versions, id: \.referenceID) { artifact in
                        NavigationLink {
                            HanlinWorkspaceArtifactDetailView(center: center, reference: artifact.referenceID)
                        } label: { HanlinWorkspaceArtifactSummary(artifact: artifact) }
                        .accessibilityIdentifier("hanlin-artifact-" + artifact.referenceID)
                    }
                } header: { Text(group.versions.first?.title ?? group.id.uuidString).hanlinHostSecondaryText() }
            }
            if let last = center.lastCreated {
                Section(header: Text(text("workspace.savedVersion")).hanlinHostSecondaryText()) {
                    HanlinWorkspaceArtifactSummary(artifact: center.artifact(last.referenceID) ?? last)
                }
            }
            if let forgotten = center.lastForgotten {
                Section(header: Text(text("workspace.versionForgotten")).hanlinHostSecondaryText()) { Text(forgotten).font(.caption).textSelection(.enabled) }
            }
            if let cleaned = center.lastCleanedReferences {
                Section(header: Text(text("workspace.cleanupReceipt")).hanlinHostSecondaryText()) {
                    LabeledContent(text("workspace.removedCount"), value: cleaned.count.formatted())
                    ForEach(cleaned, id: \.self) { Text($0).font(.caption).textSelection(.enabled) }
                }
            }
            if !center.exports.isEmpty {
                Section(header: Text(text("workspace.exportReceipts")).hanlinHostSecondaryText()) {
                    ForEach(center.exports) { HanlinWorkspaceFileReceiptView(receipt: $0.receipt, handle: center.handle) }
                }
            }
            if !center.imports.isEmpty {
                Section(header: Text(text("workspace.importReceipts")).hanlinHostSecondaryText()) {
                    ForEach(center.imports, id: \.file.virtualPath) {
                        HanlinWorkspaceFileReceiptView(receipt: $0, handle: center.handle)
                    }
                }
            }
        }
        .searchable(text: $search, prompt: text("workspace.search"))
        .refreshable { center.refresh() }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button { creating = true } label: { Label(text("workspace.newArtifact"), systemImage: "plus") }
                    Button { center.refresh() } label: { Label(text("workspace.refresh"), systemImage: "arrow.clockwise") }
                    Button {
                        do { try center.cleanUpExpiredCache() } catch { center.error = error.localizedDescription }
                    } label: { Label(text("workspace.cleanExpired"), systemImage: "trash") }
                } label: { Label(text("workspace.actions"), systemImage: "ellipsis.circle") }
            }
        }
        .sheet(isPresented: $creating) {
            NavigationStack { HanlinWorkspaceArtifactEditorView(center: center, mode: .create) }
        }
        .alert(text("workspace.requestFailed"), isPresented: Binding(
            get: { center.error != nil }, set: { if !$0 { center.error = nil } })) {
                Button(text("workspace.ok"), role: .cancel) {}
            } message: { Text(center.error ?? "") }
    }
}

struct HanlinWorkspaceArtifactSummary: View {
    let artifact: HanlinAgentArtifactDescriptor
    private func text(_ key: String) -> String { HanlinWorkspaceText.value(key) }
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(artifact.title, systemImage: artifact.removedAt == nil ? "doc" : "doc.badge.ellipsis")
                .font(.headline)
            Text(text("workspace.version") + " " + artifact.version.formatted() + " · " + artifact.mimeType)
                .font(.caption).hanlinSecondaryForeground()
            HStack {
                Text(ByteCountFormatter.string(fromByteCount: Int64(artifact.byteCount), countStyle: .file))
                Text("·")
                Text(text(artifact.removedAt == nil ? "workspace.active" : "workspace.removed"))
            }.font(.caption).hanlinSecondaryForeground()
            Text(artifact.updatedAt, style: .relative).font(.caption).hanlinSecondaryForeground()
        }
    }
}

struct HanlinWorkspaceIdentityView: View {
    let identity: HanlinAgentWorkspaceIdentity
    private func text(_ key: String) -> String { HanlinWorkspaceText.value(key) }
    var body: some View {
        LabeledContent(text("workspace.app"), value: identity.app)
        LabeledContent(text("workspace.account"), value: identity.account)
        LabeledContent(text("workspace.namespace"), value: identity.workspace)
        LabeledContent(text("workspace.space"), value: identity.space)
        LabeledContent(text("workspace.conversationID"), value: identity.conversationID.uuidString)
        if let id = identity.profileID { LabeledContent(text("workspace.profileID"), value: id.uuidString) }
    }
}

@MainActor
struct HanlinWorkspaceFileReceiptView: View {
    let receipt: HanlinAgentArtifactFileReceipt
    let handle: HanlinAgentWorkspaceAccess
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            NativeRetainedFileRow(reference: receipt.file, onLaunchRequest: nil)
                .environment(\.nativeUIRetainedFileAccess, .workspace(handle))
            if receipt.publicationDurable == false {
                Text(HanlinWorkspaceText.value("workspace.exportDurabilityNote"))
                    .font(.callout).hanlinSecondaryForeground()
            }
            if let error = receipt.registrationError {
                Text(HanlinWorkspaceText.value("workspace.fileIndexWarning"))
                    .font(.callout).hanlinSecondaryForeground()
                Text(error).font(.caption).textSelection(.enabled)
            }
        }
    }
}
