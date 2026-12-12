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
    private let recordedRun: HanlinWorkspaceRecordedRun?
    private let lifetime: HanlinConversationLifetime?
    private struct Scope: Hashable {
        let run: HanlinWorkspaceRecordedRun?
        let lifetime: ObjectIdentifier?
    }
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @State private var center: HanlinWorkspaceBrowserCenter?
    @State private var initializationError: String?

    init(profileID: UUID, lifetime: HanlinConversationLifetime? = nil) {
        self.profileID = profileID; original = nil; recordedRun = nil
        self.lifetime = lifetime
    }
    init(conversation: ChatRecords, conversationID: UUID, owner: HanlinAppAgentSessionOwner,
         modelContext: ModelContext, temporary: Bool,
         lifetime: HanlinConversationLifetime? = nil) {
        profileID = nil; recordedRun = nil
        self.lifetime = lifetime
        original = .init(conversation: conversation, conversationID: conversationID, owner: owner,
            modelContext: modelContext, temporary: temporary)
    }

    /// Use a run actually returned by the current application's agentWorkspaceRuns.
    /// Discovery and open revalidate the exact persisted root/run on every refresh.
    init(rootConversationID: UUID, runID: UUID, lifetime: HanlinConversationLifetime? = nil) {
        profileID = nil; original = nil
        self.lifetime = lifetime
        recordedRun = .init(rootConversationID: rootConversationID, runID: runID)
    }

    var body: some View {
        Group {
            if let center, center.recordedRun == recordedRun, center.matches(lifetime: lifetime) {
                HanlinWorkspaceLibrary(center: center)
            }
            else if let initializationError {
                ContentUnavailableView(HanlinWorkspaceText.value("workspace.unavailable"),
                    systemImage: "folder.badge.questionmark", description: Text(initializationError))
            } else { ProgressView() }
        }
        .navigationTitle(HanlinWorkspaceText.value("workspace.title"))
        .navigationBarTitleDisplayMode(.inline)
        .task(id: Scope(run: recordedRun, lifetime: lifetime.map(ObjectIdentifier.init))) {
            if let center, center.recordedRun == recordedRun, center.matches(lifetime: lifetime) { return }
            center = nil; initializationError = nil
            guard let application = HanlinApplicationContextRegistry.context(for: modelContext.container) else {
                initializationError = HanlinWorkspaceText.value("workspace.contextUnavailable")
                return
            }
            let value = HanlinWorkspaceBrowserCenter(application: application, profileID: profileID,
                original: original, recordedRun: recordedRun, lifetime: lifetime)
            center = value; value.refresh()
        }
        .onChange(of: lifetime?.isInvalidated ?? false) { _, invalidated in
            if invalidated { center?.refresh() }
        }
        .onChange(of: scenePhase) { _, phase in if phase == .active { center?.refresh() } }
    }
}

@MainActor
private struct HanlinWorkspaceLibrary: View {
    let center: HanlinWorkspaceBrowserCenter
    @State private var search = ""
    @State private var showsRemoved = false
    @State private var filters = HanlinWorkspaceArtifactFilters()
    @State private var showsFilters = false
    @State private var creating: HanlinWorkspaceShelf?
    @State private var actionFailed = false

    private struct Item: Identifiable {
        let shelf: HanlinWorkspaceShelf
        let group: HanlinWorkspaceArtifactGroup
        let current: HanlinAgentArtifactDescriptor
        var id: String { shelf.id + "/" + group.id.uuidString }
    }

    private func unfilteredItems(search: String) -> [Item] {
        center.shelves.flatMap { shelf in
            HanlinWorkspaceArtifactPresentation.visibleGroups(shelf.center.artifacts,
                search: search, showsRemoved: showsRemoved).compactMap { group -> Item? in
                    guard let current = group.versions.first else { return nil }
                    return Item(shelf: shelf, group: group, current: current)
                }
        }.sorted {
            if $0.current.updatedAt != $1.current.updatedAt { return $0.current.updatedAt > $1.current.updatedAt }
            return $0.id < $1.id
        }
    }

    private var items: [Item] {
        unfilteredItems(search: search).filter {
            filters.includes(sourceKind: $0.current.source.kind.rawValue,
                retentionKind: $0.current.retention.kind.rawValue, mimeType: $0.current.mimeType,
                workspaceID: $0.shelf.id)
        }
    }

    private var filterOptions: HanlinWorkspaceArtifactFilters.Options {
        let available = unfilteredItems(search: "")
        return .init(
            sources: available.map { .init(value: $0.current.source.kind.rawValue,
                title: HanlinWorkspaceArtifactFilterText.source($0.current.source.kind.rawValue)) },
            retentions: available.map { .init(value: $0.current.retention.kind.rawValue,
                title: HanlinWorkspaceArtifactFilterText.retention($0.current.retention.kind.rawValue)) },
            mimeTypes: available.map { .init(value: $0.current.mimeType, title: $0.current.mimeType) },
            workspaces: available.map { .init(value: $0.shelf.id, title: destinationName($0.shelf)) })
    }

    private func text(_ key: String) -> String { HanlinWorkspaceText.value(key) }

    var body: some View {
        let visible = items
        let receipts = center.publicationWarnings
        List {
            if center.error != nil || !center.warnings.isEmpty {
                Label(text("workspace.partial"), systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.secondary)
            }
            if filters.isActive {
                HanlinWorkspaceArtifactFilterSummary(filters: $filters)
            }
            if visible.isEmpty && receipts.isEmpty && center.error == nil && center.warnings.isEmpty {
                ContentUnavailableView(text(search.isEmpty && !filters.isActive ? "workspace.empty" : "workspace.noArtifacts"),
                    systemImage: "folder")
                    .accessibilityIdentifier("hanlin-artifacts-empty")
            }
            ForEach(visible) { item in
                Section {
                    link(item.current, center: item.shelf.center)
                    if item.group.versions.count > 1 {
                        DisclosureGroup(text("workspace.versions")) {
                            ForEach(item.group.versions.dropFirst(), id: \.referenceID) { version in
                                link(version, center: item.shelf.center)
                            }
                        }
                    }
                }
            }
            ForEach(receipts) { row in
                HanlinWorkspaceFileReceiptView(receipt: row.receipt, handle: row.handle)
            }
        }
        .searchable(text: $search, prompt: text("workspace.search"))
        .refreshable { center.refresh() }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button { showsFilters = true } label: {
                        Label(HanlinWorkspaceArtifactFilterText.value("Filter artifacts"),
                              systemImage: filters.isActive ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                    }
                    .accessibilityIdentifier("hanlin-artifact-filters")
                    if let shelf = center.shelves.first, center.shelves.count == 1 {
                        Button { creating = shelf } label: { Label(text("workspace.newArtifact"), systemImage: "plus") }
                    } else if !center.shelves.isEmpty {
                        Menu(text("workspace.newArtifact")) {
                            ForEach(center.shelves) { shelf in
                                Button(destinationName(shelf)) { creating = shelf }
                            }
                        }
                    }
                    Toggle(text("workspace.showRemoved"), isOn: $showsRemoved)
                    Button { center.refresh() } label: { Label(text("workspace.refresh"), systemImage: "arrow.clockwise") }
                    if !center.shelves.isEmpty {
                        Menu(text("workspace.cleanExpired")) {
                            ForEach(center.shelves) { shelf in
                                Button(destinationName(shelf), role: .destructive) {
                                    do { try shelf.center.cleanUpExpiredCache() }
                                    catch { actionFailed = true }
                                }
                            }
                        }
                    }
                } label: { Label(text("workspace.actions"), systemImage: "ellipsis.circle") }
            }
        }
        .sheet(item: $creating) { shelf in
            NavigationStack { HanlinWorkspaceArtifactEditorView(center: shelf.center, mode: .create) }
        }
        .sheet(isPresented: $showsFilters) {
            NavigationStack { HanlinWorkspaceArtifactFilterView(filters: $filters, options: filterOptions) }
        }
        .alert(text("workspace.requestFailed"), isPresented: $actionFailed) {
            Button(text("workspace.ok"), role: .cancel) {}
        }
    }

    private func destinationName(_ shelf: HanlinWorkspaceShelf) -> String {
        let entry = shelf.entry
        return entry.run.profileName ?? (entry.conversationTitle.isEmpty ? text("workspace.originalRun") : entry.conversationTitle)
    }

    private func link(_ artifact: HanlinAgentArtifactDescriptor, center: HanlinWorkspaceArtifactCenter) -> some View {
        NavigationLink {
            HanlinWorkspaceArtifactDetailView(center: center, reference: artifact.referenceID)
        } label: { HanlinWorkspaceArtifactSummary(artifact: artifact) }
        .accessibilityIdentifier("hanlin-artifact-" + artifact.referenceID)
    }
}

struct HanlinWorkspaceArtifactSummary: View {
    let artifact: HanlinAgentArtifactDescriptor
    private func text(_ key: String) -> String { HanlinWorkspaceText.value(key) }
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(HanlinWorkspaceArtifactPresentation.displayTitle(artifact), systemImage: HanlinWorkspaceArtifactPresentation.icon(artifact))
                .font(.headline)
            HStack {
                Text(ByteCountFormatter.string(fromByteCount: Int64(artifact.byteCount), countStyle: .file))
                if artifact.version > 1 { Text(text("workspace.version") + " " + artifact.version.formatted()) }
                if artifact.removedAt != nil { Text(text("workspace.removed")) }
            }.font(.caption).foregroundStyle(.secondary)
            Text(artifact.updatedAt, style: .relative).font(.caption).foregroundStyle(.secondary)
        }
    }
}

@MainActor
struct HanlinWorkspaceFileReceiptView: View {
    let receipt: HanlinAgentArtifactFileReceipt
    let handle: HanlinAgentWorkspaceAccess?
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(HanlinWorkspaceArtifactPresentation.receiptTitle(receipt), systemImage: "doc")
            if receipt.publicationDurable == false {
                Text(HanlinWorkspaceText.value("workspace.exportDurabilityNote"))
                    .font(.callout).foregroundStyle(.secondary)
            }
            if receipt.registrationError != nil {
                Text(HanlinWorkspaceText.value("workspace.fileIndexWarning"))
                    .font(.callout).foregroundStyle(.secondary)
            }
            if let handle {
                NativeRetainedFileRow(reference: receipt.file, onLaunchRequest: nil, showsMetadata: false)
                    .environment(\.nativeUIRetainedFileAccess, .workspace(handle))
            } else {
                Text(HanlinWorkspaceText.value("workspace.contextUnavailable"))
                    .font(.callout).foregroundStyle(.secondary)
            }
        }
    }
}
