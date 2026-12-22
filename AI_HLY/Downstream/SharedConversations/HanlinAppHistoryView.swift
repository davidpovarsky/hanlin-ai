import Foundation
import HanlinPlatformContracts
import SwiftUI
import HanlinChatUI
import HanlinHostContracts
import HanlinLocalization
import HanlinPresentationKit

enum HanlinSharedHistoryText {
    static func value(_ key: String, _ fallback: String) -> String {
        NSLocalizedString(key, tableName: "SharedHistory", bundle: HanlinLocalization.bundle,
                          value: fallback, comment: "")
    }
}

/// The app's history replaces the main panel. The sidebar itself keeps Hanlin's
/// native appearance; only this host surface inherits the trusted descriptor.
struct HanlinAppHistoryView: View {
    let coordinator: HanlinSharedHistoryCoordinator
    let appID: String
    let onSelect: (HanlinSharedConversationSummary) -> Void

    var body: some View {
        Group {
            if let application = coordinator.application(appID) {
                HanlinAppHistoryContent(coordinator: coordinator,
                    application: application, onSelect: onSelect)
                    .id(appID)
                    .id(ObjectIdentifier(coordinator))
                    .hanlinHostSurfaceStyle(application.presentation?.surface)
            } else {
                HanlinSharedHistoryUnavailable()
            }
        }
    }
}

@MainActor
private struct HanlinAppHistoryContent: View {
    let coordinator: HanlinSharedHistoryCoordinator
    let application: HanlinSharedHistoryApplication
    let onSelect: (HanlinSharedConversationSummary) -> Void
    @Environment(\.hanlinHostSurface) private var surface
    @Environment(\.hanlinHostColors) private var hostColors
    @Environment(\.scenePhase) private var scenePhase
    @State private var query = ""
    @State private var sort: HanlinSharedConversationSort = .recent
    @State private var model: HanlinSharedHistoryModel
    @State private var pageTask: Task<Void, Never>?

    init(coordinator: HanlinSharedHistoryCoordinator,
         application: HanlinSharedHistoryApplication,
         onSelect: @escaping (HanlinSharedConversationSummary) -> Void) {
        self.coordinator = coordinator
        self.application = application
        self.onSelect = onSelect
        _model = State(initialValue: HanlinSharedHistoryModel(loadPage: coordinator.history))
    }

    private struct Request: Hashable {
        let app: String
        let query: String
        let sort: HanlinSharedConversationSort
        let refresh: UUID
    }

    private var request: Request {
        .init(app: application.id, query: query, sort: sort, refresh: coordinator.refreshID)
    }

    var body: some View {
        List {
            Section {
                Label(surface.title ?? application.title,
                      systemImage: surface.systemImageName ?? application.systemImageName)
                    .font(surface.font(for: .headline) ?? .headline)
                    .foregroundStyle(surface.foreground ?? hostColors.foreground ?? .primary)
                if model.hasLoaded {
                    Text(String(format: HanlinSharedHistoryText.value("shown_count", "%lld conversations shown"),
                                locale: .current, Int64(model.rows.count)))
                        .font(surface.font(for: .metadata) ?? .caption)
                        .foregroundStyle(surface.secondaryForeground ?? hostColors.secondaryForeground ?? .secondary)
                        .accessibilityIdentifier("hanlin-app-history-count")
                }
            }
            .listRowBackground(Color.clear)
            .listRowInsets(surface.contentInsets)

            if model.rows.isEmpty {
                emptyState
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            } else {
                ForEach(HanlinSharedHistoryGrouping.sections(model.rows, sort: sort)) { section in
                    Section {
                        ForEach(section.rows, id: \.conversationID) { row in
                            Button { onSelect(row) } label: {
                                HanlinSharedHistoryRow(summary: row,
                                    applicationTitle: application.title)
                            }
                            .buttonStyle(.plain)
                            .listRowBackground(rowBackground)
                            .listRowInsets(surface.contentInsets)
                            .accessibilityIdentifier("hanlin-app-history-row-\(row.conversationID.uuidString)")
                        }
                    } header: {
                        if let title = section.title { Text(title).textCase(nil).hanlinHostSecondaryText() }
                    }
                }

                if model.failed {
                    retryButton
                } else if model.nextCursor != nil {
                    Button {
                        pageTask?.cancel()
                        pageTask = Task { await model.loadMore() }
                    } label: {
                        if model.isLoadingMore { ProgressView() }
                        else { Text(HanlinSharedHistoryText.value("load_more", "Load more")) }
                    }
                    .disabled(model.isLoadingMore)
                    .accessibilityIdentifier("hanlin-app-history-load-more")
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(surface.background ?? hostColors.background ?? Color(uiColor: .systemBackground))
        .foregroundStyle(surface.foreground ?? hostColors.foreground ?? .primary)
        .font(surface.font(for: .body) ?? .body)
        .tint(surface.accent ?? hostColors.accent)
        .navigationTitle(surface.title ?? application.title)
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query,
                    prompt: Text(HanlinSharedHistoryText.value("search", "Search conversations")))
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Picker(HanlinSharedHistoryText.value("sort", "Sort"), selection: $sort) {
                        Text(HanlinSharedHistoryText.value("recent", "Most recent"))
                            .tag(HanlinSharedConversationSort.recent)
                        Text(HanlinSharedHistoryText.value("oldest", "Oldest first"))
                            .tag(HanlinSharedConversationSort.oldest)
                        Text(HanlinSharedHistoryText.value("title", "Title"))
                            .tag(HanlinSharedConversationSort.title)
                    }
                } label: {
                    Label(HanlinSharedHistoryText.value("sort", "Sort"),
                          systemImage: "arrow.up.arrow.down")
                }
                .accessibilityIdentifier("hanlin-app-history-sort")
            }
        }
        .task(id: request) {
            model.clear()
            if !query.isEmpty {
                do { try await Task.sleep(for: .milliseconds(250)) }
                catch { return }
            }
            guard !Task.isCancelled else { return }
            await reload()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { coordinator.refresh() }
        }
        .refreshable { await reload() }
        .onDisappear {
            pageTask?.cancel()
            pageTask = nil
            model.clear()
        }
        .accessibilityIdentifier("hanlin-app-history-\(application.id)")
    }

    @ViewBuilder
    private var rowBackground: some View {
        if let material = surface.material {
            Rectangle().fill(material)
                .background(surface.surface ?? hostColors.surface ?? Color.clear)
        } else {
            surface.surface ?? hostColors.surface ?? Color.clear
        }
    }

    private func reload() async {
        await model.reload(.init(originApp: application.id, search: query,
                                 sort: sort, limit: 50))
    }

    @ViewBuilder
    private var emptyState: some View {
        if model.isLoading || (!model.hasLoaded && !model.failed) {
            ProgressView(HanlinSharedHistoryText.value("loading", "Loading conversations"))
                .frame(maxWidth: .infinity)
        } else if model.failed {
            VStack(spacing: 12) {
                ContentUnavailableView(HanlinSharedHistoryText.value("load_failed", "History unavailable"),
                    systemImage: "exclamationmark.triangle",
                    description: Text(HanlinSharedHistoryText.value("load_failed_body",
                        "Check your connection and account, then try again.")))
                retryButton
            }
        } else {
            ContentUnavailableView(
                query.isEmpty
                    ? HanlinSharedHistoryText.value("empty", "No conversations yet")
                    : HanlinSharedHistoryText.value("no_matches", "No matching conversations"),
                systemImage: query.isEmpty ? "bubble.left.and.bubble.right" : "magnifyingglass",
                description: Text(query.isEmpty
                    ? HanlinSharedHistoryText.value("empty_body",
                        "Shared conversations from this app will appear here.")
                    : HanlinSharedHistoryText.value("no_matches_body", "Try a different search.")))
        }
    }

    private var retryButton: some View {
        Button(HanlinSharedHistoryText.value("retry", "Try again")) {
            pageTask?.cancel()
            pageTask = Task {
                if model.rows.isEmpty { await reload() }
                else { await model.loadMore() }
            }
        }
        .accessibilityIdentifier("hanlin-app-history-retry")
    }
}

private struct HanlinSharedHistoryRow: View {
    let summary: HanlinSharedConversationSummary
    let applicationTitle: String
    @Environment(\.hanlinHostSurface) private var surface
    @Environment(\.hanlinHostColors) private var hostColors

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(summary.title.isEmpty
                 ? HanlinSharedHistoryText.value("untitled", "Untitled conversation")
                 : summary.title)
                .font(surface.font(for: .headline) ?? .headline)
                .foregroundStyle(surface.foreground ?? hostColors.foreground ?? .primary)
                .lineLimit(2)
            HStack {
                Text(applicationTitle)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Text(summary.updatedAt, style: .date)
            }
            .font(surface.font(for: .metadata) ?? .caption)
            .foregroundStyle(surface.secondaryForeground ?? hostColors.secondaryForeground ?? .secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 6)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

enum HanlinSharedHistoryGrouping {
    struct Section: Identifiable {
        let id: String
        let title: String?
        let rows: [HanlinSharedConversationSummary]
    }

    static func sections(_ rows: [HanlinSharedConversationSummary],
                         sort: HanlinSharedConversationSort,
                         calendar: Calendar = .current,
                         now: Date = .now) -> [Section] {
        guard sort != .title else { return [.init(id: "all", title: nil, rows: rows)] }
        let today = calendar.startOfDay(for: now)
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today) ?? today
        var result: [Section] = []
        var activeID: String?
        var activeRows: [HanlinSharedConversationSummary] = []
        func title(_ id: String) -> String {
            switch id {
            case "today": HanlinSharedHistoryText.value("today", "Today")
            case "yesterday": HanlinSharedHistoryText.value("yesterday", "Yesterday")
            default: HanlinSharedHistoryText.value("earlier", "Earlier")
            }
        }
        for row in rows {
            let id = row.updatedAt >= today ? "today" : (row.updatedAt >= yesterday ? "yesterday" : "earlier")
            if let activeID, activeID != id {
                result.append(.init(id: activeID, title: title(activeID), rows: activeRows))
                activeRows = []
            }
            activeID = id
            activeRows.append(row)
        }
        if let activeID { result.append(.init(id: activeID, title: title(activeID), rows: activeRows)) }
        return result
    }
}

/// Buttons only; opening an app never expands a nested conversation list.
struct HanlinSharedApplicationShortcuts: View {
    let coordinator: HanlinSharedHistoryCoordinator
    var selectedAppID: String?
    let onSelect: (String) -> Void

    var body: some View {
        if coordinator.isValid, !coordinator.applications.isEmpty {
            Section {
                ForEach(coordinator.applications) { application in
                    Button { onSelect(application.id) } label: {
                        Label(application.title, systemImage: application.systemImageName)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selectedAppID == application.id ? .isSelected : [])
                    .accessibilityIdentifier("hanlin-sidebar-app-\(application.id)")
                }
            }
        }
    }
}

/// Canonical Hanlin memberships share the regular history, without copying rows
/// into SwiftData. Existing legacy IDs are excluded so an ID appears only once.
@MainActor
struct HanlinSharedHistoryRecentSection: View {
    let coordinator: HanlinSharedHistoryCoordinator
    let excludingIDs: Set<UUID>
    let search: String
    let onSelect: (HanlinSharedConversationSummary) -> Void
    @State private var model: HanlinSharedHistoryModel
    @State private var pageTask: Task<Void, Never>?

    init(coordinator: HanlinSharedHistoryCoordinator, excludingIDs: Set<UUID>,
         search: String, onSelect: @escaping (HanlinSharedConversationSummary) -> Void) {
        self.coordinator = coordinator
        self.excludingIDs = excludingIDs
        self.search = search
        self.onSelect = onSelect
        _model = State(initialValue: HanlinSharedHistoryModel(loadPage: coordinator.history))
    }

    private struct Request: Hashable {
        let search: String
        let refresh: UUID
    }

    private var visibleRows: [HanlinSharedConversationSummary] {
        model.rows.filter { !excludingIDs.contains($0.conversationID) }
    }

    var body: some View {
        if coordinator.isValid {
            Section {
                ForEach(visibleRows, id: \.conversationID) { summary in
                    Button { onSelect(summary) } label: {
                        HanlinSharedHistoryRow(summary: summary,
                            applicationTitle: coordinator.application(summary.origin.app)?.title
                                ?? summary.origin.app)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("hanlin-shared-recent-\(summary.conversationID.uuidString)")
                }
                if model.isLoading {
                    ProgressView().accessibilityLabel(HanlinSharedHistoryText.value("loading", "Loading conversations"))
                } else if model.failed {
                    Button(HanlinSharedHistoryText.value("retry", "Try again")) {
                        pageTask?.cancel()
                        pageTask = Task {
                            if model.rows.isEmpty { await reload() }
                            else { await model.loadMore() }
                        }
                    }
                } else if model.nextCursor != nil {
                    Button(HanlinSharedHistoryText.value("load_more", "Load more")) {
                        pageTask?.cancel()
                        pageTask = Task { await model.loadMore() }
                    }
                    .disabled(model.isLoadingMore)
                }
            }
            .task(id: Request(search: search, refresh: coordinator.refreshID)) {
                model.clear()
                if !search.isEmpty {
                    do { try await Task.sleep(for: .milliseconds(250)) }
                    catch { return }
                }
                guard !Task.isCancelled else { return }
                await reload()
            }
            .onDisappear {
                pageTask?.cancel()
                model.clear()
            }
        }
    }

    private func reload() async {
        // Global sidebar search spans authorized shared chats. An empty search
        // shows only memberships of this authenticated Hanlin host.
        await model.reload(.init(memberApp: search.isEmpty ? coordinator.context.namespace.app : nil,
                                 search: search, limit: 20))
    }
}

/// Loads current authorization before mounting the original injected chat.
/// Restored UUIDs and app names are navigation hints, never authority.
@MainActor
struct HanlinSharedHistoryConversationView: View {
    let coordinator: HanlinSharedHistoryCoordinator
    let conversationID: UUID
    let originApp: String
    @State private var summary: HanlinSharedConversationSummary?
    @State private var loadedCoordinatorID: ObjectIdentifier?
    @State private var failed = false
    @State private var sourceFailed = false
    @State private var sourceTask: Task<Void, Never>?

    private struct Request: Hashable {
        let coordinatorID: ObjectIdentifier
        let conversationID: UUID
        let originApp: String
        let refreshID: UUID
    }

    var body: some View {
        Group {
            if !coordinator.isValid {
                HanlinSharedHistoryUnavailable()
            } else if let summary, loadedCoordinatorID == ObjectIdentifier(coordinator),
                      summary.conversationID == conversationID,
                      summary.origin.app.utf8.elementsEqual(originApp.utf8) {
                coordinator.destination(for: summary)
                    .safeAreaInset(edge: .top, spacing: 0) {
                        HStack {
                            Label(coordinator.application(originApp)?.title ?? originApp,
                                  systemImage: coordinator.application(originApp)?.systemImageName ?? "app")
                                .font(.caption)
                            Spacer(minLength: 8)
                            if coordinator.supportsSourceNavigation,
                               coordinator.application(originApp) != nil {
                                Button(HanlinSharedHistoryText.value("open_source", "Open source app")) {
                                    sourceTask?.cancel()
                                    sourceTask = Task {
                                        do { try await coordinator.openSource(for: summary) }
                                        catch { if !Task.isCancelled { sourceFailed = true } }
                                    }
                                }
                                .font(.caption)
                                .accessibilityIdentifier("hanlin-shared-open-source")
                            }
                        }
                        .padding(.horizontal)
                        .padding(.vertical, 8)
                        .background(.bar)
                        .accessibilityIdentifier("hanlin-shared-provenance")
                    }
            } else if failed {
                HanlinSharedHistoryUnavailable()
            } else {
                ProgressView(HanlinSharedHistoryText.value("loading", "Loading conversations"))
            }
        }
        .task(id: Request(coordinatorID: ObjectIdentifier(coordinator),
                          conversationID: conversationID, originApp: originApp,
                          refreshID: coordinator.refreshID)) {
            sourceTask?.cancel()
            summary = nil
            loadedCoordinatorID = nil
            failed = false
            do {
                let current = try await coordinator.conversation(conversationID, originApp: originApp)
                guard !Task.isCancelled else { return }
                loadedCoordinatorID = ObjectIdentifier(coordinator)
                summary = current
            } catch {
                if !Task.isCancelled { failed = true }
            }
        }
        .onDisappear {
            sourceTask?.cancel()
            summary = nil
            loadedCoordinatorID = nil
        }
        .alert(HanlinSharedHistoryText.value("source_unavailable", "Source app unavailable"),
               isPresented: $sourceFailed) {
            Button(HanlinSharedHistoryText.value("ok", "OK"), role: .cancel) {}
        }
        .accessibilityIdentifier("hanlin-shared-conversation-\(conversationID.uuidString)")
    }
}

struct HanlinSharedHistoryUnavailable: View {
    var body: some View {
        ContentUnavailableView(HanlinSharedHistoryText.value("unavailable", "Conversation unavailable"),
            systemImage: "bubble.left.and.exclamationmark.bubble.right",
            description: Text(HanlinSharedHistoryText.value("unavailable_body",
                "The connected app or account is unavailable. Reconnect it to open this conversation.")))
    }
}
