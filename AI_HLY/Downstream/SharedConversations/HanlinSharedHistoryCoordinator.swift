import Foundation
import Observation
import SwiftUI
import HanlinHostContracts
import HanlinPresentationKit
import HanlinPersistenceAdapters

/// A trusted, installed host descriptor. Display registration does not grant access.
public struct HanlinSharedHistoryApplication: Identifiable {
    public let id: String
    public let title: String
    public let systemImageName: String
    public let presentation: HostPresentationDescriptor?

    public init(id: String, title: String, systemImageName: String = "app",
         presentation: HostPresentationDescriptor? = nil) throws {
        guard !id.isEmpty, id.utf8.count <= 128,
              !title.isEmpty, title.utf8.count <= 256,
              !systemImageName.isEmpty, systemImageName.utf8.count <= 128,
              presentation.map({ $0.appID.utf8.elementsEqual(id.utf8) }) ?? true else {
            throw HanlinHostError.invalidArguments
        }
        self.id = id
        self.title = title
        self.systemImageName = systemImageName
        self.presentation = presentation
    }
}

/// A route restores only presentation. Every transcript load still checks live authority.
enum HanlinSharedHistoryRoute: Hashable, Codable, Sendable {
    case appHistory(String)
    case conversation(UUID, originApp: String)

    var appID: String {
        switch self {
        case .appHistory(let app): app
        case .conversation(_, let app): app
        }
    }
}

/// A bounded scene bookmark carries navigation only, never credentials, context
/// generations or execution grants. Live storage reauthorizes every restored ID.
struct HanlinSharedHistoryBookmark: Codable {
    let version: Int
    let namespace: HanlinConversationNamespace
    let route: HanlinSharedHistoryRoute

    static func encode(_ route: HanlinSharedHistoryRoute,
                       namespace: HanlinConversationNamespace) -> String? {
        guard !route.appID.isEmpty, route.appID.utf8.count <= 128,
              let data = try? JSONEncoder().encode(Self(version: 1, namespace: namespace, route: route)),
              data.count <= 4096 else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func decode(_ value: String, namespace: HanlinConversationNamespace,
                       registeredAppIDs: [String]) -> HanlinSharedHistoryRoute? {
        guard !value.isEmpty, value.utf8.count <= 4096,
              let data = value.data(using: .utf8),
              let bookmark = try? JSONDecoder().decode(Self.self, from: data),
              bookmark.version == 1, sameHostScope(bookmark.namespace, namespace),
              !bookmark.route.appID.isEmpty, bookmark.route.appID.utf8.count <= 128
        else { return nil }
        if case .appHistory = bookmark.route {
            guard registeredAppIDs.contains(where: { $0.utf8.elementsEqual(bookmark.route.appID.utf8) })
            else { return nil }
        }
        // A conversation can outlive its original app installation. Restoring
        // that hint still requires the canonical store's fresh authorization.
        return bookmark.route
    }

    // A source object's space belongs to its immutable execution context. The
    // shared history boundary is the current app/account/workspace instead.
    private static func sameHostScope(_ lhs: HanlinConversationNamespace,
                                      _ rhs: HanlinConversationNamespace) -> Bool {
        zip([lhs.app, lhs.account, lhs.workspace], [rhs.app, rhs.account, rhs.workspace])
            .allSatisfy { $0.utf8.elementsEqual($1.utf8) }
    }
}

/// The history UI accepts published reads only. Administrative recovery uses the raw store.
protocol HanlinPublishedHistoryReading: Sendable {
    var context: HanlinHostContext { get }
    func publishedHistory(_ query: HanlinSharedConversationQuery) async throws -> HanlinSharedConversationPage
    func publishedConversation(_ id: UUID) async throws -> HanlinSharedConversationSummary?
}

extension HanlinSQLiteConversationStore: HanlinPublishedHistoryReading {}

/// Scene-scoped presentation access to the canonical store. The product supplies
/// authenticated storage and its original conversation renderer. No local row,
/// execution grant, session or membership is created while navigating.
@MainActor
@Observable
final class HanlinSharedHistoryCoordinator {
    private let store: any HanlinPublishedHistoryReading
    let applications: [HanlinSharedHistoryApplication]
    private(set) var migratedConversationIDs: Set<UUID>
    private let conversationView: @MainActor (HanlinSharedConversationSummary) -> AnyView
    private let sourceAction: (@MainActor (HanlinSharedConversationSummary) async throws -> Void)?
    private(set) var isValid = true
    private(set) var refreshID = UUID()

    init(store: any HanlinPublishedHistoryReading,
         applications: [HanlinSharedHistoryApplication],
         migratedConversationIDs: Set<UUID> = [],
         conversationView: @escaping @MainActor (HanlinSharedConversationSummary) -> AnyView,
         openSource: (@MainActor (HanlinSharedConversationSummary) async throws -> Void)? = nil) throws {
        var identifiers = Set<Data>()
        guard applications.allSatisfy({ identifiers.insert(Data($0.id.utf8)).inserted }) else {
            throw HanlinHostError.invalidArguments
        }
        self.store = store
        self.applications = applications
        self.migratedConversationIDs = migratedConversationIDs
        self.conversationView = conversationView
        self.sourceAction = openSource
    }

    var context: HanlinHostContext { store.context }
    var supportsSourceNavigation: Bool { sourceAction != nil && isValid }

    func application(_ id: String) -> HanlinSharedHistoryApplication? {
        guard isValid else { return nil }
        return applications.first { $0.id.utf8.elementsEqual(id.utf8) }
    }

    func refresh() { refreshID = UUID() }

    /// Publish only IDs with verified canonical readback after the host has fenced
    /// every original legacy writer. This set retires a UI projection; it grants
    /// no store or execution access. Revocation deliberately retains retirement.
    func updateMigratedConversationIDs(_ ids: Set<UUID>) {
        guard isValid, ids != migratedConversationIDs else { return }
        migratedConversationIDs = ids
        refresh()
    }

    /// The account/scene owner must call this before replacing authentication.
    /// Retained navigation can never make a revoked history visible again.
    func invalidate() {
        isValid = false
        refreshID = UUID()
    }

    func history(_ query: HanlinSharedConversationQuery) async throws -> HanlinSharedConversationPage {
        guard isValid else { throw HanlinHostError.staleContext }
        let page = try await store.publishedHistory(query)
        try Task.checkCancellation()
        guard isValid else { throw HanlinHostError.staleContext }
        return page
    }

    func conversation(_ id: UUID, originApp: String) async throws -> HanlinSharedConversationSummary {
        guard isValid else { throw HanlinHostError.staleContext }
        guard let summary = try await store.publishedConversation(id) else { throw HanlinHostError.staleContext }
        try Task.checkCancellation()
        guard isValid, summary.conversationID == id,
              summary.origin.app.utf8.elementsEqual(originApp.utf8) else {
            throw HanlinHostError.staleContext
        }
        return summary
    }

    func destination(for summary: HanlinSharedConversationSummary) -> AnyView {
        guard isValid else { return AnyView(EmptyView()) }
        return conversationView(summary)
    }

    func openSource(for summary: HanlinSharedConversationSummary) async throws {
        guard isValid, application(summary.origin.app) != nil, let sourceAction else {
            throw HanlinHostError.denied
        }
        // Read fresh authorization; never open a URL or restored grant from the transcript.
        let current = try await conversation(summary.conversationID, originApp: summary.origin.app)
        try Task.checkCancellation()
        guard isValid else { throw HanlinHostError.staleContext }
        try await sourceAction(current)
    }
}

private struct HanlinSharedHistoryCoordinatorKey: EnvironmentKey {
    static let defaultValue: HanlinSharedHistoryCoordinator? = nil
}

extension EnvironmentValues {
    var hanlinSharedHistoryCoordinator: HanlinSharedHistoryCoordinator? {
        get { self[HanlinSharedHistoryCoordinatorKey.self] }
        set { self[HanlinSharedHistoryCoordinatorKey.self] = newValue }
    }
}

extension View {
    /// Install once per authentic scene/account context, never as global state.
    func hanlinSharedHistoryCoordinator(_ coordinator: HanlinSharedHistoryCoordinator?) -> some View {
        environment(\.hanlinSharedHistoryCoordinator, coordinator)
    }
}

/// UI state only. Each history surface owns a separate instance; the only data
/// source is the injected canonical store query.
@MainActor
@Observable
final class HanlinSharedHistoryModel {
    private let loadPage: @MainActor (HanlinSharedConversationQuery) async throws -> HanlinSharedConversationPage
    private var generation = UUID()
    private var query: HanlinSharedConversationQuery?
    private(set) var rows: [HanlinSharedConversationSummary] = []
    private(set) var nextCursor: HanlinSharedConversationCursor?
    private(set) var isLoading = false
    private(set) var isLoadingMore = false
    private(set) var hasLoaded = false
    private(set) var failed = false

    init(loadPage: @escaping @MainActor (HanlinSharedConversationQuery) async throws -> HanlinSharedConversationPage) {
        self.loadPage = loadPage
    }

    func clear() {
        generation = UUID()
        query = nil
        rows = []
        nextCursor = nil
        isLoading = false
        isLoadingMore = false
        hasLoaded = false
        failed = false
    }

    func reload(_ newQuery: HanlinSharedConversationQuery) async {
        clear()
        query = newQuery
        let request = generation
        isLoading = true
        defer { if request == generation { isLoading = false } }
        do {
            let page = try await loadPage(newQuery)
            guard !Task.isCancelled, request == generation else { return }
            rows = Self.unique(page.conversations)
            nextCursor = page.nextCursor
            hasLoaded = true
        } catch {
            guard !Task.isCancelled, request == generation else { return }
            failed = true
        }
    }

    func loadMore() async {
        guard let query, let nextCursor, !isLoading, !isLoadingMore else { return }
        let request = generation
        isLoadingMore = true
        defer { if request == generation { isLoadingMore = false } }
        failed = false
        do {
            let page = try await loadPage(.init(originApp: query.originApp,
                memberApp: query.memberApp, search: query.search, sort: query.sort,
                limit: query.limit, cursor: nextCursor))
            guard !Task.isCancelled, request == generation else { return }
            rows = Self.unique(rows + page.conversations)
            self.nextCursor = page.nextCursor
        } catch {
            guard !Task.isCancelled, request == generation else { return }
            failed = true
        }
    }

    static func unique(_ rows: [HanlinSharedConversationSummary]) -> [HanlinSharedConversationSummary] {
        var indices: [UUID: Int] = [:]
        var unique: [HanlinSharedConversationSummary] = []
        for row in rows {
            if let index = indices[row.conversationID] {
                if row.revision > unique[index].revision { unique[index] = row }
            } else {
                indices[row.conversationID] = unique.count
                unique.append(row)
            }
        }
        return unique
    }
}
