import HanlinLocalization
import SwiftData
import SwiftUI

/// A transient navigation request; the original SwiftData record remains the owner.
struct HanlinConversationSelection: Identifiable {
    let id = UUID()
    let conversationID: UUID
    var source: ChatSourceDestination?
    var messageID: UUID?
}

/// The same compact sidebar controls in narrow and wide workspaces.
struct HanlinSidebarActions: View {
    let onOpenSettings: () -> Void
    let onOpenVision: () -> Void

    var body: some View {
        GlassEffectContainer(spacing: 12) {
            HStack {
                Button(action: onOpenVision) {
                    Label(String(localized: "视觉", bundle: HanlinLocalization.bundle), systemImage: "eye")
                        .frame(minWidth: 44, minHeight: 44)
                        .padding(7)
                        .contentShape(Circle())
                        .glassEffect(.regular.interactive(), in: Circle())
                }
                .accessibilityIdentifier("hanlin-vision-tab")
                .accessibilityActivationPoint(UnitPoint.center)
                Spacer(minLength: 12)
                Button(action: onOpenSettings) {
                    Label(hanlin: "Settings", systemImage: "gearshape")
                        .frame(minWidth: 44, minHeight: 44)
                        .padding(7)
                        .contentShape(Circle())
                        .glassEffect(.regular.interactive(), in: Circle())
                }
                .accessibilityIdentifier("hanlin-settings-tab")
                .accessibilityActivationPoint(UnitPoint.center)
            }
            .labelStyle(.iconOnly)
            .font(.title2)
            .foregroundStyle(.primary)
            // Keep each native Button's accessibility target separate from its glass artwork.
            .buttonStyle(.plain)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("hanlin-sidebar-actions")
        }
    }
}

struct HanlinPersonalLibraryView: View {
    let onOpenProfile: () -> Void
    let onOpenMiniApps: () -> Void
    let onOpenVision: () -> Void
    let onOpenConversation: (HanlinConversationSelection) -> Void
    var onDone: (@MainActor @Sendable () -> Void)? = nil
    @State private var sheet: LibrarySheet?

    private enum LibrarySheet: String, Identifiable {
        case knowledge, saved
        var id: String { rawValue }
    }

    var body: some View {
        NavigationStack {
            List {
                Section(hanlin: "Personal library") {
                    Button { sheet = .knowledge } label: {
                        Label(hanlin: "Knowledge", systemImage: "books.vertical")
                    }
                    .accessibilityIdentifier("hanlin-library-knowledge")
                    NavigationLink { MemoryArchiveView() } label: {
                        Label(hanlin: "Memory", systemImage: "archivebox")
                    }
                    .accessibilityIdentifier("hanlin-library-memory")
                    NavigationLink { PromptRepoView() } label: {
                        Label(hanlin: "Prompts", systemImage: "text.bubble")
                    }
                    .accessibilityIdentifier("hanlin-library-prompts")
                    NavigationLink {
                        HanlinCanvasLibraryView(onOpenConversation: onOpenConversation)
                    } label: {
                        Label(hanlin: "Canvas", systemImage: "doc.richtext")
                    }
                    .accessibilityIdentifier("hanlin-library-canvas")
                    Button { sheet = .saved } label: {
                        Label(hanlin: "Saved messages", systemImage: "bookmark")
                    }
                    .accessibilityIdentifier("hanlin-library-saved")
                }
            }
            .navigationTitle(Text("Library", bundle: HanlinLocalization.bundle))
            .accessibilityIdentifier("hanlin-personal-library")
            .toolbar {
                if let onDone {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(hanlin: "Done", action: onDone)
                            .accessibilityIdentifier("hanlin-library-done")
                    }
                }
            }
        }
        .sheet(item: $sheet) { destination in
            switch destination {
            case .knowledge:
                KnowledgeListView(isPresentedInSheet: true)
            case .saved:
                ChatSavedExcerptsView()
                    .environment(\.chatOpenSavedSource, { record, source in
                        guard let id = record.id else { return }
                        onOpenConversation(.init(conversationID: id, source: source, messageID: source.messageID))
                    })
            }
        }
    }
}

private struct HanlinCanvasLibraryView: View {
    @Query(sort: \ChatRecords.lastEdited, order: .reverse) private var conversations: [ChatRecords]
    let onOpenConversation: (HanlinConversationSelection) -> Void
    @State private var query = ""

    private var records: [ChatRecords] {
        conversations.filter { record in
            guard record.id != nil, let canvas = record.canvas, !canvas.content.isEmpty else { return false }
            return query.isEmpty || canvas.title.localizedStandardContains(query)
                || canvas.content.localizedStandardContains(query)
                || (record.name ?? "").localizedStandardContains(query)
        }
    }

    var body: some View {
        List(records, id: \.id) { record in
            Button {
                guard let id = record.id else { return }
                let message = record.messages?.filter { $0.showCanvas == true }
                    .max(by: { $0.timestamp < $1.timestamp })
                onOpenConversation(.init(conversationID: id, messageID: message?.id))
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text((record.canvas?.title.isEmpty == false ? record.canvas?.title : nil) ?? String(localized: "Canvas", bundle: HanlinLocalization.bundle))
                    Text(record.name ?? String(localized: "Chat", bundle: HanlinLocalization.bundle))
                        .font(HanlinTypography.caption).foregroundStyle(.secondary)
                    Text("Open in conversation", bundle: HanlinLocalization.bundle).font(HanlinTypography.caption2).foregroundStyle(.secondary)
                }
            }
            .accessibilityIdentifier("hanlin-library-canvas-\(record.id?.uuidString ?? "unavailable")")
        }
        .navigationTitle(Text("Canvas", bundle: HanlinLocalization.bundle))
        .accessibilityIdentifier("hanlin-canvas-library")
        .searchable(text: $query)
        .overlay {
            if records.isEmpty {
                ContentUnavailableView(hanlin: "No canvases", systemImage: "doc.richtext",
                    description: Text("Canvases remain in their original conversations.", bundle: HanlinLocalization.bundle))
            }
        }
    }
}
