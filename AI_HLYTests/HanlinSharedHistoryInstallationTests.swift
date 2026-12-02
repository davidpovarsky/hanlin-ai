import Foundation
import HanlinHostContracts
import HanlinPersistenceAdapters
import SwiftUI
import Testing
@testable import AI_Hanlin

@MainActor
@Suite(.serialized)
struct HanlinSharedHistoryInstallationTests {
    private func fixture(_ directory: URL, scene: UUID = UUID()) throws
        -> (HanlinSQLiteConversationStore, HanlinSharedConversationAccess, HanlinHostContext) {
        let namespace = try HanlinConversationNamespace(app: "hanlin", account: "fixture-account",
            workspace: "fixture-workspace", space: "history")
        let context = HanlinHostContext(namespace: namespace, sceneID: scene, generation: UUID())
        let access = try HanlinSharedConversationAccess(verifiedContext: context,
            isTemporary: false, isPrivate: false)
        return (try .init(directory: directory, access: access), access, context)
    }

    private var configuration: HanlinApplicationConfiguration {
        .init(appIdentifier: "hanlin", accountIdentifier: "fixture-account",
              workspaceIdentifier: "fixture-workspace", storage: .inMemory)
    }

    @Test func invalidationRevokesDatabaseAccessBeforeHidingTheInstallation() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let (store, access, context) = try fixture(directory)
        let id = UUID()
        _ = try await store.createConversation(id: id, title: "Original", createdAt: .now)
        let installation = try HanlinSharedHistoryInstallation(store: store, access: access,
            applications: [], migratedConversationIDs: [id], conversationView: { _ in AnyView(EmptyView()) })
        try installation.validate(for: configuration, sceneID: context.sceneID)
        #expect(try await store.conversation(id) != nil)
        installation.invalidate()
        #expect(!installation.isValid && !installation.coordinator.isValid)
        await #expect(throws: HanlinHostError.staleContext) {
            _ = try await store.conversation(id)
        }
        installation.updateMigratedConversationIDs([])
        #expect(installation.coordinator.migratedConversationIDs == [id])
        installation.invalidate()
    }

    @Test func installationRejectsAnotherLeaseAndSceneOrAccountScope() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let (store, access, context) = try fixture(directory)
        let foreignContext = HanlinHostContext(namespace: context.namespace, sceneID: UUID(), generation: UUID())
        let foreignAccess = try HanlinSharedConversationAccess(verifiedContext: foreignContext,
            isTemporary: false, isPrivate: false)
        #expect(throws: HanlinHostError.staleContext) {
            try HanlinSharedHistoryInstallation(store: store, access: foreignAccess,
                applications: [], conversationView: { _ in AnyView(EmptyView()) })
        }
        let sameContextDifferentLease = try HanlinSharedConversationAccess(verifiedContext: context,
            isTemporary: false, isPrivate: false)
        #expect(throws: HanlinHostError.staleContext) {
            try HanlinSharedHistoryInstallation(store: store, access: sameContextDifferentLease,
                applications: [], conversationView: { _ in AnyView(EmptyView()) })
        }
        let installation = try HanlinSharedHistoryInstallation(store: store, access: access,
            applications: [], conversationView: { _ in AnyView(EmptyView()) })
        #expect(throws: HanlinHostError.staleContext) {
            try installation.validate(for: configuration, sceneID: UUID())
        }
        for config in [
            HanlinApplicationConfiguration(appIdentifier: "other", accountIdentifier: "fixture-account",
                workspaceIdentifier: "fixture-workspace", storage: .inMemory),
            HanlinApplicationConfiguration(appIdentifier: "hanlin", accountIdentifier: "other",
                workspaceIdentifier: "fixture-workspace", storage: .inMemory),
            HanlinApplicationConfiguration(appIdentifier: "hanlin", accountIdentifier: "fixture-account",
                workspaceIdentifier: "other", storage: .inMemory)
        ] {
            #expect(throws: HanlinHostError.staleContext) {
                try installation.validate(for: config, sceneID: context.sceneID)
            }
        }
        try installation.validate(for: configuration, sceneID: context.sceneID)
        installation.invalidate()
    }

    @Test func releasingAnUnusedInstallationRevokesItsLease() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let (store, access, _) = try fixture(directory)
        var installation: HanlinSharedHistoryInstallation? = try .init(store: store, access: access,
            applications: [], conversationView: { _ in AnyView(EmptyView()) })
        #expect(installation?.isValid == true)
        installation = nil
        await #expect(throws: HanlinHostError.staleContext) {
            _ = try await store.history(.init())
        }
    }
    @Test func inheritedInstallationCannotCrossAnEmbeddedHostScope() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let (store, access, _) = try fixture(directory)
        let installation = try HanlinSharedHistoryInstallation(store: store, access: access,
            applications: [], conversationView: { _ in AnyView(EmptyView()) })
        #expect(HanlinSharedHistoryInstallation.inheritedCoordinator(installation.coordinator,
            for: configuration) === installation.coordinator)
        for config in [
            HanlinApplicationConfiguration(appIdentifier: "other", accountIdentifier: "fixture-account",
                workspaceIdentifier: "fixture-workspace", storage: .inMemory),
            HanlinApplicationConfiguration(appIdentifier: "hanlin", accountIdentifier: "other",
                workspaceIdentifier: "fixture-workspace", storage: .inMemory),
            HanlinApplicationConfiguration(appIdentifier: "hanlin", accountIdentifier: "fixture-account",
                workspaceIdentifier: "other", storage: .inMemory)
        ] {
            #expect(HanlinSharedHistoryInstallation.inheritedCoordinator(installation.coordinator,
                for: config) == nil)
        }
        // Rejecting a child's inherited reference must not revoke its valid parent.
        #expect(installation.isValid)
        #expect(try await store.history(.init()).conversations.isEmpty)
        installation.invalidate()
        #expect(HanlinSharedHistoryInstallation.inheritedCoordinator(installation.coordinator,
            for: configuration) == nil)
    }

}
