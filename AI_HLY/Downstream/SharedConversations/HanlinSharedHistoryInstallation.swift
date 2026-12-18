import Foundation
import HanlinHostContracts
import HanlinPersistenceAdapters
import HanlinLocalization
import SwiftUI

/// One authenticated, scene-scoped shared history installation. The host supplies
/// its verified account, trusted applications and original conversation renderer.
/// Creating or mounting it never creates a conversation, joins a membership or
/// restores an execution grant.
@MainActor
public final class HanlinSharedHistoryInstallation {
    let coordinator: HanlinSharedHistoryCoordinator
    private let access: HanlinSharedConversationAccess
    private let store: HanlinSQLiteConversationStore

    deinit { access.revoke() }

    public var context: HanlinHostContext { coordinator.context }
    public var isValid: Bool { coordinator.isValid }

    public init(store: HanlinSQLiteConversationStore,
                access: HanlinSharedConversationAccess,
                applications: [HanlinSharedHistoryApplication],
                migratedConversationIDs: Set<UUID> = [],
                conversationView: @escaping @MainActor (HanlinSharedConversationSummary) -> AnyView,
                openSource: (@MainActor (HanlinSharedConversationSummary) async throws -> Void)? = nil) throws {
        guard store.context == access.context, store.isBound(to: access) else {
            throw HanlinHostError.staleContext
        }
        self.access = access
        self.store = store
        coordinator = try .init(store: store, applications: applications,
            migratedConversationIDs: migratedConversationIDs,
            conversationView: conversationView, openSource: openSource)
    }

    /// Invoke before sign-out or account replacement. Revocation covers a database
    /// transaction through its commit; the next operation cannot use the old lease.
    public func invalidate() {
        access.revoke()
        coordinator.invalidate()
    }

    public func refresh() {
        guard isValid else { return }
        coordinator.refresh()
    }

    /// IDs are published only after the original writer is durably fenced and
    /// canonical migration readback succeeds. This does not perform that cutover.
    public func updateMigratedConversationIDs(_ ids: Set<UUID>) {
        coordinator.updateMigratedConversationIDs(ids)
    }

    static func inheritedCoordinator(_ candidate: HanlinSharedHistoryCoordinator?,
                                     for configuration: HanlinApplicationConfiguration)
        -> HanlinSharedHistoryCoordinator? {
        guard let candidate, candidate.isValid else { return nil }
        let namespace = candidate.context.namespace
        guard namespace.app.utf8.elementsEqual(configuration.appIdentifier.utf8),
              namespace.account.utf8.elementsEqual(configuration.accountIdentifier.utf8),
              namespace.workspace.utf8.elementsEqual(configuration.workspaceIdentifier.utf8) else { return nil }
        return candidate
    }

    func validate(for configuration: HanlinApplicationConfiguration, sceneID: UUID) throws {
        let namespace = context.namespace
        guard isValid, context.sceneID == sceneID,
              namespace.app.utf8.elementsEqual(configuration.appIdentifier.utf8),
              namespace.account.utf8.elementsEqual(configuration.accountIdentifier.utf8),
              namespace.workspace.utf8.elementsEqual(configuration.workspaceIdentifier.utf8) else {
            throw HanlinHostError.staleContext
        }
    }
}

/// Called for the actual receiving window after its original application context
/// exists. Issue a fresh verified context/lease and inject the original renderer.
/// The SDK does not infer a shared account or choose an App Group/signing policy.
public typealias HanlinSharedHistoryInstallationFactory =
    @MainActor @Sendable (_ sceneID: UUID) async throws -> HanlinSharedHistoryInstallation

@MainActor
struct HanlinSharedHistoryInstallationModifier: ViewModifier {
    let application: HanlinApplicationContext
    let sceneID: UUID
    let factory: HanlinSharedHistoryInstallationFactory?
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.hanlinSharedHistoryCoordinator) private var inheritedCoordinator
    @State private var installation: HanlinSharedHistoryInstallation?
    @State private var retryID = UUID()
    @State private var failed = false

    private struct MountKey: Hashable {
        let application: ObjectIdentifier
        let scene: UUID
        let active: Bool
        let retry: UUID
    }

    @ViewBuilder
    func body(content: Content) -> some View {
        if factory == nil {
            // Inheritance never carries another host/account/workspace into this component.
            content.hanlinSharedHistoryCoordinator(
                HanlinSharedHistoryInstallation.inheritedCoordinator(inheritedCoordinator,
                    for: application.configuration))
        } else {
            installedContent(content)
        }
    }

    private func installedContent(_ content: Content) -> some View {
        content
            .hanlinSharedHistoryCoordinator(installation?.coordinator)
            .safeAreaInset(edge: .top, spacing: 0) {
                if failed {
                    HStack {
                        Image(systemName: "exclamationmark.circle")
                        Text("load_failed", tableName: "SharedHistory", bundle: HanlinLocalization.bundle)
                        Spacer()
                        Button { retryID = UUID() } label: {
                            Text("retry", tableName: "SharedHistory", bundle: HanlinLocalization.bundle)
                        }
                    }
                    .font(.callout)
                    .padding()
                    .background(.regularMaterial)
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("hanlin.shared-history.connection-error")
                }
            }
            .task(id: MountKey(application: ObjectIdentifier(application), scene: sceneID,
                               active: scenePhase == .active, retry: retryID)) {
                invalidate()
                guard scenePhase == .active, let factory else { return }
                do {
                    let candidate = try await factory(sceneID)
                    do {
                        try Task.checkCancellation()
                        try candidate.validate(for: application.configuration, sceneID: sceneID)
                        installation = candidate
                        failed = false
                    } catch {
                        candidate.invalidate()
                        throw error
                    }
                } catch {
                    guard !Task.isCancelled else { return }
                    failed = true
                }
            }
            .onChange(of: scenePhase) { _, phase in
                if phase != .active { invalidate() }
            }
            .onDisappear { invalidate() }
    }

    private func invalidate() {
        installation?.invalidate()
        installation = nil
        failed = false
    }
}

/// A cursor issued by one live installation for one ordered SQLite transcript.
@MainActor
public struct HanlinSharedTranscriptCursor {
    fileprivate weak var installation: HanlinSharedHistoryInstallation?
    fileprivate let conversationID: UUID
    fileprivate let originApp: String
    fileprivate let version: HanlinPublishedTranscriptVersion
    fileprivate let ordinal: Int64
}

public struct HanlinSharedTranscriptRow: Identifiable, Sendable {
    public var id: UUID { message.id }
    /// Exact canonical value, including opaque source bytes and historical references.
    public let message: HanlinSharedConversationMessage
    /// Read-only display projection. Host-local URLs, active content, capability
    /// attachments and historical execution/grant payloads stay in the original bytes.
    public let snapshot: HanlinConversationMessageSnapshot
}

@MainActor
public struct HanlinSharedTranscriptPage {
    public let rows: [HanlinSharedTranscriptRow]
    public let revision: UInt64
    public let nextCursor: HanlinSharedTranscriptCursor?
}

@MainActor
public extension HanlinSharedHistoryInstallation {
    /// Reads one page without joining a membership, restoring a Session or fetching a blob.
    /// Supply a displayed summary's revision when opening it. Subsequent cursors always
    /// carry their publication identity and revision. A conflict requires reloading from the beginning.
    func transcriptPage(conversationID: UUID, originApp: String,
                        after cursor: HanlinSharedTranscriptCursor? = nil,
                        expectedRevision: UInt64? = nil, limit: Int = 50) async throws -> HanlinSharedTranscriptPage {
        try Task.checkCancellation()
        if let cursor {
            guard cursor.installation === self, cursor.conversationID == conversationID,
                  cursor.originApp.utf8.elementsEqual(originApp.utf8) else { throw HanlinHostError.staleContext }
        }
        guard isValid else { throw HanlinHostError.staleContext }
        let (page, version) = try await store.publishedMessages(conversationID, originApp: originApp,
            after: cursor?.ordinal, limit: limit, expecting: cursor?.version, expectedRevision: expectedRevision)
        try Task.checkCancellation()
        guard isValid else { throw HanlinHostError.staleContext }
        let rows = try await projectTranscript(page.messages, receiving: context.namespace)
        // A republished UUID can reuse revision zero while the native envelope is decoding.
        try await store.validatePublishedTranscript(version, originApp: originApp)
        try Task.checkCancellation()
        guard isValid else { throw HanlinHostError.staleContext }
        let next = page.nextCursor.map {
            HanlinSharedTranscriptCursor(installation: self, conversationID: conversationID, originApp: originApp,
                version: version, ordinal: $0)
        }
        return .init(rows: rows, revision: version.revision, nextCursor: next)
    }
}

// Keep decoding off the receiving scene's actor; SQLite already bounded the encoded page bytes.
@concurrent
private func projectTranscript(_ messages: [HanlinSharedConversationMessage],
                               receiving: HanlinConversationNamespace) async throws -> [HanlinSharedTranscriptRow] {
    try messages.map { message in
        try Task.checkCancellation()
        let author = message.namespace
        if author.app.utf8.elementsEqual(receiving.app.utf8),
           author.account.utf8.elementsEqual(receiving.account.utf8),
           author.workspace.utf8.elementsEqual(receiving.workspace.utf8),
           message.legacyMediaType == "application/vnd.hanlin.legacy-message+json;version=1",
           let bytes = message.legacyPayload,
           let snapshot = try? HanlinLegacyDisplayFields(bytes).snapshot(for: message) {
            return .init(message: message, snapshot: snapshot)
        }
        return .init(message: message, snapshot: .init(id: message.id, role: message.role.rawValue,
            text: message.text, reasoning: message.reasoning, modelName: message.model?.modelID,
            timestamp: message.createdAt))
    }
}

/// The v1 exporter serializes each field independently inside a JSON dictionary of Data.
/// Decode only the inert fields consumed by the display projection. Unrecognized raw fields
/// and action-bearing payloads remain available verbatim on HanlinSharedTranscriptRow.message.
private struct HanlinLegacyDisplayFields {
    let fields: [String: Data]

    init(_ bytes: Data) throws {
        fields = try JSONDecoder().decode([String: Data].self, from: bytes)
    }

    func read<Value: Decodable>(_ key: String, as type: Value.Type) throws -> Value {
        guard let value = fields[key] else { throw HanlinHostError.invalidRecord }
        return try JSONDecoder().decode(type, from: value)
    }

    func snapshot(for message: HanlinSharedConversationMessage) throws -> HanlinConversationMessageSnapshot {
        let role = try read("role", as: String.self)
        guard (HanlinSharedMessageRole(rawValue: role) ?? .system) == message.role,
              try read("text", as: String.self).utf8.elementsEqual(message.text.utf8),
              try read("reasoning", as: String.self).utf8.elementsEqual(message.reasoning.utf8),
              try read("timestamp", as: Date.self) == message.createdAt else { throw HanlinHostError.invalidRecord }
        let marked = try fields["forkDisplayOnly"].map { try JSONDecoder().decode(Bool.self, from: $0) } == true
        if marked {
            guard message.role == .system, HanlinConversationForkRequest.isDisplayRole(role),
                  message.executionReferences.isEmpty else { throw HanlinHostError.invalidRecord }
            return try .init(id: message.id, role: role, text: message.text, reasoning: message.reasoning,
                searchEngine: read("searchEngine", as: String?.self), timestamp: message.createdAt)
        }
        let snapshot = try HanlinConversationMessageSnapshot(id: message.id, role: message.role.rawValue,
            text: message.text, reasoning: message.reasoning,
            reasoningTime: read("reasoningTime", as: String?.self),
            searchEngine: read("searchEngine", as: String?.self), imageData: read("images", as: Data?.self),
            documentText: read("documentText", as: String?.self),
            modelName: message.model?.modelID, modelDisplayName: read("modelDisplayName", as: String?.self),
            groupID: read("groupID", as: UUID.self), timestamp: message.createdAt,
            finishReason: read("finishReason", as: String?.self))
        // The exporter also preserves malformed legacy image bytes. Promote only
        // a value the original snapshot's image reader can actually consume.
        _ = try snapshot.decodedImageData()
        return snapshot
    }
}
