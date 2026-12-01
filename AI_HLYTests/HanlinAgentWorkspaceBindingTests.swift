import Foundation
import Testing
import HanlinHostContracts
import HanlinPlatformContracts
@testable import AI_Hanlin

@MainActor
struct HanlinAgentWorkspaceBindingTests {
    func session(account: String = "workspace-test", space: String = UUID().uuidString,
                 conversationID: UUID = UUID()) throws -> HanlinHostSession {
        .init(conversationID: conversationID, context: .init(
            namespace: try .init(app: "workspace-tests", account: account, workspace: "isolated", space: space),
            sceneID: UUID(), generation: UUID()))
    }

    @Test func capabilitiesBindOnceAndScopedResultsSurviveReopenWithoutCrossingOwner() throws {
        let original = try session()
        let capabilities = AssistantCapabilitySession(chatID: original.conversationID.uuidString, isTemporaryChat: true)
        try capabilities.bindHostSession(original)
        let context = try #require(capabilities.originalHostCallContext())
        let owner = try #require(context.agentWorkspace)
        let resultStore = capabilities.resultStore
        defer { try? FileManager.default.removeItem(at: resultStore.directory) }
        let reference = try #require(resultStore.store("retained original result"))
        try capabilities.bindHostSession(original)
        #expect(capabilities.resultStore === resultStore)
        let reopened = ToolResultStore(workspace: owner)
        #expect(reopened.fullPayload(for: reference) == "retained original result")

        let foreign = try session(account: "different-account", space: original.context.namespace.space,
                                  conversationID: original.conversationID)
        #expect(throws: HanlinHostError.staleContext) { try capabilities.bindHostSession(foreign) }
        let foreignOwner = try #require(HanlinHostCallContext.forAgent(
            session: foreign, profileID: nil, temporary: true).agentWorkspace)
        let foreignStore = ToolResultStore(workspace: foreignOwner)
        defer { try? FileManager.default.removeItem(at: foreignStore.directory) }
        #expect(foreignStore.fullPayload(for: reference) == nil)
        #expect(capabilities.hostSession == original)
    }

    @Test func resultStoreRejectsForeignOwnerDirectorySymlinkOnReopenAndExistingInstance() throws {
        let firstSession = try session(), secondSession = try session()
        let firstContext = HanlinHostCallContext.forAgent(session: firstSession, profileID: nil, temporary: true)
        let secondContext = HanlinHostCallContext.forAgent(session: secondSession, profileID: nil, temporary: true)
        let a = try #require(firstContext.agentWorkspace)
        let b = try #require(secondContext.agentWorkspace)
        let original = ToolResultStore(workspace: a)
        let other = ToolResultStore(workspace: b)
        defer {
            try? FileManager.default.removeItem(at: other.directory)
            try? FileManager.default.removeItem(at: original.directory)
        }
        let reference = try #require(original.store("only original owner bytes"))
        let before = try FileManager.default.contentsOfDirectory(atPath: original.directory.path).sorted()
        try FileManager.default.removeItem(at: other.directory)
        try FileManager.default.createSymbolicLink(at: other.directory, withDestinationURL: original.directory)
        let reopened = ToolResultStore(workspace: b)
        #expect(reopened.lastStorageError != nil)
        #expect(reopened.fullPayload(for: reference) == nil)
        #expect(reopened.store("must not cross namespace") == nil)
        #expect(other.store("existing instance must also reject") == nil)
        reopened.clear()
        let after = try FileManager.default.contentsOfDirectory(atPath: original.directory.path).sorted()
        #expect(after == before)
        #expect(original.fullPayload(for: reference) == "only original owner bytes")
    }

    @Test func explicitByteBudgetAddsNoEntryQuotaAndExplicitReadLengthIsPreserved() throws {
        let budgeted = ToolResultStore(maxStoredBytes: 10_000)
        defer { try? FileManager.default.removeItem(at: budgeted.directory) }
        var references: [String] = []
        for _ in 0..<105 {
            let retained = budgeted.store("one byte budget choice")
            references.append(try #require(retained))
        }
        #expect(budgeted.maxEntries == nil)
        for reference in references { #expect(budgeted.fullPayload(for: reference) != nil) }

        let unbounded = ToolResultStore()
        defer { try? FileManager.default.removeItem(at: unbounded.directory) }
        let payload = String(repeating: "שלום 😀 ", count: 8_000)
        let stored = unbounded.store(payload)
        let reference = try #require(stored)
        let read = unbounded.read(reference: reference, limit: Int.max)
        let slice = try #require(read)
        #expect(slice.chunk == payload && !slice.hasMore)
        #expect(slice.sliceLength > 16_384)
        #expect(unbounded.read(reference: reference, offset: -1, limit: 1) == nil)
        #expect(unbounded.read(reference: reference, limit: 0) == nil)
    }

    @Test func nestedRuntimeContextInheritsOnlyOriginalCapturedOwner() throws {
        let original = try session(), profileID = UUID()
        let context = HanlinHostCallContext.forAgent(session: original, profileID: profileID, temporary: true)
        let nested = HanlinHostCallContext.$current.withValue(context) {
            HanlinHostCallContext.forAgent(isFreeCode: true)
        }
        #expect(nested.agentWorkspace == context.agentWorkspace)
        #expect(nested.runtimeSessionID == context.runtimeSessionID)
        #expect(nested.appSessionID == context.appSessionID)
        #expect(HanlinHostCallContext.current == nil)
        let other = HanlinHostCallContext.forAgent(session: try session(), profileID: profileID, temporary: true)
        #expect(other.agentWorkspace?.storageIdentifier != context.agentWorkspace?.storageIdentifier)
    }

    @Test func originalFileServiceSeparatesSpacesAndRejectsScopedSymlinkEscape() async throws {
        let original = try session(), profileID = UUID()
        let context = HanlinHostCallContext.forAgent(session: original, profileID: profileID, temporary: true)
        let path = "proof/" + UUID().uuidString + ".txt"
        let file = try await HanlinFileService.physicalURL(for: path, area: .documents, scope: .agent, context: context)
        let scopeRoot = file.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        defer { try? FileManager.default.removeItem(at: scopeRoot) }
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("original bytes".utf8).write(to: file)
        let other = HanlinHostCallContext.forAgent(session: try session(
            space: UUID().uuidString, conversationID: original.conversationID), profileID: profileID, temporary: true)
        let foreign = try await HanlinFileService.physicalURL(for: path, area: .documents, scope: .agent, context: other)
        let foreignRoot = foreign.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        defer { try? FileManager.default.removeItem(at: foreignRoot) }
        #expect(file != foreign)
        #expect(!FileManager.default.fileExists(atPath: foreign.path))
        #expect(try Data(contentsOf: file) == Data("original bytes".utf8))

        let documents = file.deletingLastPathComponent().deletingLastPathComponent()
        let escape = documents.appending(path: "escape")
        try FileManager.default.createSymbolicLink(at: escape, withDestinationURL: foreignRoot)
        await #expect(throws: (any Error).self) {
            _ = try await HanlinFileService.physicalURL(for: "escape/foreign.txt",
                area: .documents, scope: .agent, context: context)
        }
    }
}
