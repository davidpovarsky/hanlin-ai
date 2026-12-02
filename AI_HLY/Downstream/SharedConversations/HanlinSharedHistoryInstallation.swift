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
