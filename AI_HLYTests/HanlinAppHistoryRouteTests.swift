import Foundation
import SwiftUI
import Testing
import HanlinHostContracts
@testable import AI_Hanlin

@MainActor
@Suite("Shared app history routes and lifecycle")
struct HanlinAppHistoryRouteTests {
    @Test func compactRoutesPreserveCanonicalIdentityAndIsolateTheOriginalComposer() {
        let id = UUID()
        let route = HanlinSharedHistoryRoute.conversation(id, originApp: "lorvex")
        let path = HanlinCompactWorkspaceRoute.path(for: route)
        #expect(path == [.appHistory("lorvex"), .sharedConversation(id, originApp: "lorvex")])
        #expect(path.last?.sharedHistoryRoute == route)
        #expect(!HanlinCompactChatWorkspace.isComposerVisible(for: path))
        #expect(!HanlinCompactChatWorkspace.isComposerVisible(for: [.appHistory("lorvex")]))
        #expect(!HanlinCompactChatWorkspace.isComposerVisible(for: [.allConversations]))
        #expect(HanlinCompactChatWorkspace.isComposerVisible(for: []))
        #expect(HanlinCompactChatWorkspace.isComposerVisible(for: [.chat(id)]))
        #expect(HanlinCompactChatWorkspace.activeComposerKey(for: [.chat(id)]) == id.uuidString)
    }

    @Test func bookmarkRestoresWithinTheExactHostAccountAndWorkspace() throws {
        let namespace = try namespace()
        let route = HanlinSharedHistoryRoute.conversation(UUID(), originApp: "lorvex")
        let value = try #require(HanlinSharedHistoryBookmark.encode(route, namespace: namespace))
        #expect(HanlinSharedHistoryBookmark.decode(value, namespace: namespace,
            registeredAppIDs: ["lorvex", "gsd"]) == route)
        for other in [
            try self.namespace(app: "other"),
            try self.namespace(account: "other"),
            try self.namespace(workspace: "other")
        ] {
            #expect(HanlinSharedHistoryBookmark.decode(value, namespace: other,
                registeredAppIDs: ["lorvex"]) == nil)
        }
        #expect(HanlinSharedHistoryBookmark.decode(value, namespace: try self.namespace(space: "fresh-space"),
            registeredAppIDs: ["lorvex"]) == route,
            "Fresh source context cannot split the canonical conversation identity")
        #expect(HanlinSharedHistoryBookmark.decode(value, namespace: namespace,
            registeredAppIDs: ["gsd"]) == route,
            "Missing source presentation cannot revoke canonical store read access")
        let appRoute = try #require(HanlinSharedHistoryBookmark.encode(.appHistory("lorvex"),
            namespace: namespace))
        #expect(HanlinSharedHistoryBookmark.decode(appRoute, namespace: namespace,
            registeredAppIDs: ["gsd"]) == nil)
    }

    @Test func bookmarkRejectsUnknownVersionOversizeAndUnicodeAlias() throws {
        let namespace = try namespace()
        let route = HanlinSharedHistoryRoute.appHistory("cafe\u{301}")
        let encoded = try #require(HanlinSharedHistoryBookmark.encode(route, namespace: namespace))
        #expect(HanlinSharedHistoryBookmark.decode(encoded, namespace: namespace,
            registeredAppIDs: ["caf\u{E9}"]) == nil)
        #expect(HanlinSharedHistoryBookmark.decode(encoded, namespace: namespace,
            registeredAppIDs: ["cafe\u{301}"]) == route)

        let future = HanlinSharedHistoryBookmark(version: 2, namespace: namespace, route: route)
        let value = try #require(String(data: JSONEncoder().encode(future), encoding: .utf8))
        #expect(HanlinSharedHistoryBookmark.decode(value, namespace: namespace,
            registeredAppIDs: [route.appID]) == nil)
        #expect(HanlinSharedHistoryBookmark.decode(String(repeating: "x", count: 4097),
            namespace: namespace, registeredAppIDs: [route.appID]) == nil)
        #expect(HanlinSharedHistoryBookmark.encode(.appHistory(String(repeating: "x", count: 129)),
            namespace: namespace) == nil)
    }

    @Test func lateSearchResponseCannotReplaceTheCurrentSearch() async throws {
        let pages = ControlledHistoryPages()
        let model = HanlinSharedHistoryModel(loadPage: pages.load)
        let old = Task { await model.reload(.init(originApp: "lorvex", search: "old")) }
        await pages.waitUntilRequested("old")
        let current = Task { await model.reload(.init(originApp: "lorvex", search: "current")) }
        await pages.waitUntilRequested("current")

        let currentRow = try summary(title: "Current")
        try pages.finish("current", with: .init(conversations: [currentRow], nextCursor: nil))
        await current.value
        let oldRow = try summary(title: "Old")
        try pages.finish("old", with: .init(conversations: [oldRow], nextCursor: nil))
        await old.value

        #expect(model.rows.map(\.conversationID) == [currentRow.conversationID])
        #expect(model.hasLoaded)
        #expect(!model.isLoading)
        #expect(!model.failed)
    }

    @Test func clearingOrCancellingARequestCannotRepopulateHiddenHistory() async throws {
        for cancel in [false, true] {
            let pages = ControlledHistoryPages()
            let model = HanlinSharedHistoryModel(loadPage: pages.load)
            let task = Task { await model.reload(.init(search: "pending")) }
            await pages.waitUntilRequested("pending")
            if cancel { task.cancel() } else { model.clear() }
            try pages.finish("pending", with: .init(conversations: [try summary()], nextCursor: nil))
            await task.value
            #expect(model.rows.isEmpty)
            #expect(!model.hasLoaded)
            #expect(!model.isLoading)
            #expect(!model.failed)
        }
    }

    @Test func paginationRetainsScopeRetriesAndUsesTheNewestRevisionOfOneID() async throws {
        let first = try summary(title: "Before", revision: 1)
        let newer = try summary(id: first.conversationID, title: "After", revision: 2)
        let second = try summary(title: "Second")
        let cursor = HanlinSharedConversationCursor(position: Data("opaque-store-cursor".utf8))
        var queries: [HanlinSharedConversationQuery] = []
        let model = HanlinSharedHistoryModel { query in
            queries.append(query)
            switch queries.count {
            case 1: return .init(conversations: [first], nextCursor: cursor)
            case 2: throw HistoryTestError.unavailable
            default: return .init(conversations: [newer, second], nextCursor: nil)
            }
        }
        let initial = HanlinSharedConversationQuery(originApp: "lorvex", memberApp: "hanlin",
            search: "term", sort: .oldest, limit: 2)
        await model.reload(initial)
        await model.loadMore()
        #expect(model.failed)
        #expect(model.rows == [first])
        #expect(model.nextCursor == cursor)
        await model.loadMore()
        #expect(!model.failed)
        #expect(!model.isLoadingMore)
        #expect(model.nextCursor == nil)
        #expect(model.rows == [newer, second])
        #expect(queries.count == 3)
        for query in queries.dropFirst() {
            #expect(query.originApp == initial.originApp)
            #expect(query.memberApp == initial.memberApp)
            #expect(query.search == initial.search)
            #expect(query.sort == initial.sort)
            #expect(query.limit == initial.limit)
            #expect(query.cursor == cursor)
        }
    }

    @Test func failedInitialLoadCanRecoverWithoutStaleRows() async throws {
        let row = try summary()
        var attempts = 0
        let model = HanlinSharedHistoryModel { _ in
            attempts += 1
            if attempts == 1 { throw HistoryTestError.unavailable }
            return .init(conversations: [row], nextCursor: nil)
        }
        await model.reload(.init(originApp: "lorvex"))
        #expect(model.failed)
        #expect(!model.isLoading)
        #expect(model.rows.isEmpty)
        await model.reload(.init(originApp: "lorvex"))
        #expect(!model.failed)
        #expect(model.hasLoaded)
        #expect(model.rows == [row])
    }

    @Test func openingAndTrustedSourceNavigationNeverCreateMembership() async throws {
        let row = try summary()
        let context = HanlinHostContext(namespace: try namespace(), sceneID: UUID(), generation: UUID())
        let store = RecordingHistoryStore(context: context, row: row)
        var openedID: UUID?
        var renderCount = 0
        let coordinator = try HanlinSharedHistoryCoordinator(store: store,
            applications: [.init(id: "lorvex", title: "Lorvex")],
            conversationView: { _ in
                renderCount += 1
                return AnyView(EmptyView())
            },
            openSource: { openedID = $0.conversationID })
        let opened = try await coordinator.conversation(row.conversationID, originApp: "lorvex")
        _ = coordinator.destination(for: opened)
        try await coordinator.openSource(for: opened)
        #expect(opened.conversationID == row.conversationID)
        #expect(opened.origin == row.origin)
        #expect(openedID == row.conversationID)
        #expect(renderCount == 1)
        #expect(await store.readCount == 2)
        #expect(await store.writeCount == 0)

        coordinator.updateMigratedConversationIDs([row.conversationID])
        #expect(coordinator.migratedConversationIDs == [row.conversationID])
        coordinator.invalidate()
        coordinator.updateMigratedConversationIDs([])
        #expect(coordinator.migratedConversationIDs == [row.conversationID],
                "Invalidation cannot resurface a retired legacy writer")
        #expect(coordinator.application("lorvex") == nil)
        #expect(!coordinator.supportsSourceNavigation)
        do {
            _ = try await coordinator.conversation(row.conversationID, originApp: "lorvex")
            Issue.record("An invalidated coordinator read a conversation")
        } catch HanlinHostError.staleContext {
            // Expected before the canonical store is called again.
        } catch {
            Issue.record("Unexpected invalidation error: \(error)")
        }
        #expect(await store.readCount == 2)
        #expect(await store.writeCount == 0)
    }

    @Test func unavailableSourcePresentationDoesNotBlockAuthorizedHistory() async throws {
        let row = try summary()
        let context = HanlinHostContext(namespace: try namespace(), sceneID: UUID(), generation: UUID())
        let store = RecordingHistoryStore(context: context, row: row)
        var renderedID: UUID?
        var sourceOpened = false
        let coordinator = try HanlinSharedHistoryCoordinator(store: store, applications: [],
            conversationView: {
                renderedID = $0.conversationID
                return AnyView(EmptyView())
            }, openSource: { _ in sourceOpened = true })
        let opened = try await coordinator.conversation(row.conversationID, originApp: row.origin.app)
        _ = coordinator.destination(for: opened)
        #expect(renderedID == row.conversationID)
        #expect(opened.origin == row.origin)
        do {
            try await coordinator.openSource(for: opened)
            Issue.record("An unavailable source app was opened without trusted registration")
        } catch HanlinHostError.denied {
            // Read access and host navigation availability are separate decisions.
        } catch {
            Issue.record("Unexpected source availability error: \(error)")
        }
        #expect(!sourceOpened)
        #expect(await store.writeCount == 0)
    }

    @Test func groupingPreservesStoreOrderForEverySort() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(secondsFromGMT: 0))
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let today = calendar.startOfDay(for: now)
        let recent = try summary(title: "Today", updatedAt: today.addingTimeInterval(3600))
        let yesterday = try summary(title: "Yesterday", updatedAt: today.addingTimeInterval(-3600))
        let earlier = try summary(title: "Earlier", updatedAt: today.addingTimeInterval(-259200))
        let descending = [recent, yesterday, earlier]
        let sections = HanlinSharedHistoryGrouping.sections(descending, sort: .recent, calendar: calendar, now: now)
        #expect(sections.map(\.id) == ["today", "yesterday", "earlier"])
        #expect(sections.flatMap(\.rows) == descending)
        let ascending = Array(descending.reversed())
        #expect(HanlinSharedHistoryGrouping.sections(ascending, sort: .oldest, calendar: calendar, now: now)
            .flatMap(\.rows) == ascending)
        let titleOrder = [earlier, recent, yesterday]
        #expect(HanlinSharedHistoryGrouping.sections(titleOrder, sort: .title, calendar: calendar, now: now)
            .flatMap(\.rows) == titleOrder)
    }

    private func namespace(app: String = "hanlin", account: String = "account",
                           workspace: String = "workspace", space: String = "space") throws -> HanlinConversationNamespace {
        try .init(app: app, account: account, workspace: workspace, space: space)
    }

    private func summary(id: UUID = UUID(), title: String = "Conversation", revision: UInt64 = 1,
                         updatedAt: Date = Date(timeIntervalSince1970: 1_800_000_000)) throws -> HanlinSharedConversationSummary {
        .init(conversationID: id, origin: try namespace(app: "lorvex"), title: title,
              createdAt: updatedAt, updatedAt: updatedAt, revision: revision,
              messageCount: 1, memberships: [])
    }
}

private enum HistoryTestError: Error { case unavailable, missingRequest }

@MainActor
private final class ControlledHistoryPages {
    private var pending: [String: CheckedContinuation<HanlinSharedConversationPage, any Error>] = [:]
    private var arrivals: [String: CheckedContinuation<Void, Never>] = [:]

    func load(_ query: HanlinSharedConversationQuery) async throws -> HanlinSharedConversationPage {
        try await withCheckedThrowingContinuation { continuation in
            pending[query.search] = continuation
            arrivals.removeValue(forKey: query.search)?.resume()
        }
    }

    func waitUntilRequested(_ search: String) async {
        guard pending[search] == nil else { return }
        await withCheckedContinuation { arrivals[search] = $0 }
    }

    func finish(_ search: String, with page: HanlinSharedConversationPage) throws {
        guard let continuation = pending.removeValue(forKey: search) else {
            throw HistoryTestError.missingRequest
        }
        continuation.resume(returning: page)
    }
}

private actor RecordingHistoryStore: HanlinSharedConversationStore, HanlinPublishedHistoryReading {
    nonisolated let context: HanlinHostContext
    let row: HanlinSharedConversationSummary
    private(set) var readCount = 0
    private(set) var writeCount = 0

    init(context: HanlinHostContext, row: HanlinSharedConversationSummary) {
        self.context = context
        self.row = row
    }

    func publishedHistory(_ query: HanlinSharedConversationQuery) async throws -> HanlinSharedConversationPage {
        try await history(query)
    }

    func publishedConversation(_ id: UUID) async throws -> HanlinSharedConversationSummary? {
        try await conversation(id)
    }

    func history(_ query: HanlinSharedConversationQuery) async throws -> HanlinSharedConversationPage {
        .init(conversations: [row], nextCursor: nil)
    }

    func conversation(_ id: UUID) async throws -> HanlinSharedConversationSummary? {
        readCount += 1
        return row.conversationID == id ? row : nil
    }

    func messages(_ id: UUID, after cursor: Int64?, limit: Int) async throws -> HanlinSharedMessagePage {
        .init(messages: [], nextCursor: nil, conversationRevision: row.revision)
    }

    func executionRecords(_ id: UUID) async throws -> [HanlinConversationRecord] { [] }

    func continueConversation(_ id: UUID, replacing revision: UInt64, operationID: UUID) async throws -> HanlinSharedConversationSummary {
        writeCount += 1
        return row
    }

    func removeMembership(_ id: UUID, replacing revision: UInt64, operationID: UUID) async throws -> HanlinSharedConversationSummary {
        writeCount += 1
        return row
    }

    func deleteConversation(_ id: UUID, replacing revision: UInt64, operationID: UUID) async throws {
        writeCount += 1
    }
}
