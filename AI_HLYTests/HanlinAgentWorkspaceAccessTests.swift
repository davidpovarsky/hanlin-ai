import Foundation
import CryptoKit
import Testing
import HanlinAgentActivityCore
import HanlinHostContracts
import HanlinPlatformContracts
@testable import AI_Hanlin

@MainActor
private final class ArtifactAuthorityFixture {
    var active = true
    var revokeWhenPublishedUnder: URL?
    var publishedLeaf: String?
    var context: HanlinHostCallContext
    init(_ context: HanlinHostCallContext) { self.context = context }
    func resolve() throws -> HanlinHostCallContext {
        guard active else { throw HanlinHostError.staleContext }
        if let root = revokeWhenPublishedUnder, let leaf = publishedLeaf,
           let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil) {
            for case let url as URL in enumerator where url.lastPathComponent == leaf {
                if FileManager.default.fileExists(atPath: url.path) { throw HanlinHostError.staleContext }
            }
        }
        return context
    }
}

@MainActor
struct HanlinAgentWorkspaceAccessTests {
    func fixture() throws -> (HanlinHostSession, HanlinHostCallContext, ToolResultStore) {
        let session = HanlinHostSession(conversationID: UUID(), context: .init(
            namespace: try .init(app: "workspace-access-tests", account: UUID().uuidString,
                workspace: "test", space: UUID().uuidString), sceneID: UUID(), generation: UUID()))
        let context = HanlinHostCallContext.forAgent(session: session, profileID: nil, temporary: true)
        let owner = try #require(context.agentWorkspace)
        return (session, context, ToolResultStore(workspace: owner))
    }

    @Test func issuedAccessAndStreamingRejectRevocationWithoutDeletingOriginalBytes() async throws {
        let (_, context, store) = try fixture()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let authority = ArtifactAuthorityFixture(context)
        let access = try HanlinAgentWorkspaceAccess(context: context, store: store) { try authority.resolve() }
        let source = Data("exact original workspace bytes".utf8)
        let artifact = try await access.create(source, title: "Original", mimeType: "text/plain")
        let stream = try await access.stream(reference: artifact.referenceID, chunkSize: 5)
        var iterator = stream.makeAsyncIterator()
        let first = try await iterator.next()
        #expect(first == source.prefix(5))
        authority.active = false
        do { _ = try await iterator.next(); Issue.record("A revoked workspace stream returned another chunk") }
        catch HanlinHostError.staleContext {}
        #expect(throws: HanlinHostError.staleContext) { _ = try access.artifacts() }
        #expect(store.fullPayload(for: artifact.referenceID) == String(decoding: source, as: UTF8.self))
        authority.active = true
        let (_, foreign, foreignStore) = try fixture()
        defer { try? FileManager.default.removeItem(at: foreignStore.directory) }
        authority.context = foreign
        #expect(throws: HanlinHostError.staleContext) { _ = try access.artifacts() }
    }

    @Test func explicitExportWritesOriginalHostFileAndRetainsSourceVersion() async throws {
        let (_, context, store) = try fixture()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let access = try HanlinAgentWorkspaceAccess(context: context, store: store) { context }
        let data = Data("column,value\nשלום,42\n".utf8)
        let original = try await access.create(data, title: "Table", mimeType: "text/csv")
        let receipt = try await access.export(reference: original.referenceID, fileName: "table.csv")
        let url = try await HanlinFileService.physicalURL(for: receipt.file.virtualPath,
            area: .documents, scope: .agent, context: context)
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        #expect(receipt.registrationError == nil)
        #expect(receipt.file.virtualPath.hasPrefix("AgentArtifacts/"))
        #expect(try Data(contentsOf: url) == data)
        #expect(receipt.file.sha256 == original.sha256)
        let exported = try #require(receipt.artifact)
        #expect(exported.dependencies == [original.versionReference])
        #expect(store.fullPayload(for: original.referenceID) == String(decoding: data, as: UTF8.self))
        #expect(try access.artifacts().count == 2)
    }

    @Test func committedExportSurvivesPostWriteRevocationAndWireRejectsInventedAuthority() async throws {
        let (_, context, store) = try fixture()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let authority = ArtifactAuthorityFixture(context)
        let access = try HanlinAgentWorkspaceAccess(context: context, store: store) { try authority.resolve() }
        let original = try await access.create(Data("actual export bytes".utf8), title: "Original", mimeType: "text/plain")
        do {
            _ = try await access.invokeWorkspace(payloadJSON: #"{"operation":"cleanup","owner":"foreign"}"#)
            Issue.record("Wire command accepted caller-invented authority")
        } catch HanlinHostError.invalidArguments {}
        #expect(try store.artifacts().count == 1)
        var command = HanlinAgentWorkspaceCommand(operation: .export)
        command.reference = original.referenceID; command.fileName = "actual.txt"
        let payload = String(decoding: try JSONEncoder().encode(command), as: UTF8.self)
        // Revoke only after the real destination exists, independent of how many
        // staging/chunk/authority checks the original writer performs.
        authority.revokeWhenPublishedUnder = try await HanlinFileService.physicalURL(for: "AgentArtifacts",
            area: .documents, scope: .agent, context: context)
        authority.publishedLeaf = "actual.txt"
        let responseJSON = try await access.invokeWorkspace(payloadJSON: payload)
        let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601
        let receipt = try decoder.decode(HanlinAgentWorkspaceResponse.self, from: Data(responseJSON.utf8))
        #expect(receipt.effectState == .confirmedCommitted && !receipt.authorityCurrent)
        let exported = try decoder.decode(HanlinAgentArtifactExport.self,
            from: receipt.result.canonicalJSONData(limits: .unbounded))
        let url = try await HanlinFileService.physicalURL(for: exported.file.virtualPath,
            area: .documents, scope: .agent, context: context)
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        #expect(try Data(contentsOf: url) == Data("actual export bytes".utf8))
        #expect(exported.artifact == nil && exported.registrationError != nil)
        #expect(try store.artifacts().count == 1)
    }

    @Test func originalWorkspaceToolRequiresActualHostCallAndDoesNotIndexItsOwnListing() async throws {
        let (identity, host, _) = try fixture()
        let capabilities = AssistantCapabilitySession(chatID: identity.conversationID.uuidString, isTemporaryChat: true)
        try capabilities.bindHostSession(identity)
        let store = capabilities.resultStore
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let tool = HanlinAgentWorkspaceTool()
        let denied = await tool.execute(argumentsJSON: #"{"operation":"list"}"#,
            context: .init(localeIdentifier: "en", capabilitySession: capabilities))
        #expect(denied.outcome != .succeeded)
        let call = HanlinHostCallIdentity(session: identity, runID: UUID(), step: 0, providerCallID: "actual-fixture-call",
            invocationID: try .init(validating: UUID().uuidString.lowercased()),
            logicalToolID: .init(providerInstanceID: try .init(validating: HanlinAgentAssistantToolExports.providerID),
                                localToolID: try .init(validating: HanlinAgentWorkspaceTool.toolName)))
        capabilities.hostCallIdentities[call.providerCallID] = call
        let execution = NativeToolExecutionContext(localeIdentifier: "he", toolCallID: call.providerCallID,
            capabilitySession: capabilities)
        let result = await tool.execute(argumentsJSON: #"{"operation":"create","title":"תוצר","text":"שמור את הבתים המקוריים"}"#,
                                        context: execution)
        #expect(result.outcome == .succeeded)
        let artifacts = try store.artifacts()
        #expect(artifacts.count == 1 && artifacts.first?.provenance.call == call)
        let listed = await tool.execute(argumentsJSON: #"{"operation":"list","limit":1000}"#, context: execution)
        #expect(listed.outcome == .succeeded && !listed.isStoreEligible)
        #expect(try store.artifacts().count == 1)
        let originalContext = try capabilities.originalHostCallContext(
            toolCallID: call.providerCallID, modelContext: nil, isFreeCode: true)
        let runtimeContext = try #require(originalContext)
        let issued = try #require(runtimeContext.agentWorkspaceAccess)
        let wire = try await issued.invokeWorkspace(payloadJSON: #"{"operation":"list","includeRemoved":true}"#)
        let receipt = try JSONDecoder().decode(HanlinAgentWorkspaceResponse.self, from: Data(wire.utf8))
        #expect(receipt.effectState == .confirmedNoEffect && receipt.authorityCurrent)
        capabilities.hostCallIdentities.removeValue(forKey: call.providerCallID)
        do { _ = try await issued.invokeWorkspace(payloadJSON: #"{"operation":"list"}"#)
            Issue.record("A retired original call retained workspace transport authority")
        } catch HanlinHostError.staleContext {}
        let revoked = await tool.execute(argumentsJSON: #"{"operation":"list"}"#, context: execution)
        #expect(revoked.outcome != .succeeded)
        let currentOwner = try #require(capabilities.originalHostCallContext()?.agentWorkspace)
        #expect(host.agentWorkspace?.isSameWorkspace(as: currentOwner) == true)
    }
    @Test func nativeImportUsesCurrentSourceAndPreservesPublishedFileOnVersionConflict() async throws {
        let (_, context, store) = try fixture()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let access = try HanlinAgentWorkspaceAccess(context: context, store: store) { context }
        let source = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString + ".txt")
        defer { try? FileManager.default.removeItem(at: source) }
        try Data("selection-time bytes".utf8).write(to: source)
        let latest = Data("actual save-time bytes".utf8)
        try latest.write(to: source, options: .atomic)
        let first = try await access.importFile(source, title: "Imported original", mimeType: "text/plain")
        let firstURL = try await HanlinFileService.physicalURL(for: first.file.virtualPath,
            area: .documents, scope: .agent, context: context)
        defer { try? FileManager.default.removeItem(at: firstURL.deletingLastPathComponent()) }
        let initial = try #require(first.artifact)
        #expect(first.registrationError == nil)
        #expect(try Data(contentsOf: firstURL) == latest)
        #expect(initial.source.kind == .hostFile && store.fullPayload(for: initial.referenceID) == nil)
        let second = try await access.create(Data("newer retained version".utf8), title: "Version two",
            mimeType: "text/plain", artifactID: initial.id, expectedLatestVersion: 1)
        let conflict = try await access.importFile(source, title: "Reviewed old version", mimeType: "text/plain",
            artifactID: initial.id, expectedLatestVersion: 1, dependencies: [initial.versionReference])
        let conflictURL = try await HanlinFileService.physicalURL(for: conflict.file.virtualPath,
            area: .documents, scope: .agent, context: context)
        defer { try? FileManager.default.removeItem(at: conflictURL.deletingLastPathComponent()) }
        #expect(conflict.artifact == nil && conflict.registrationError != nil)
        #expect(try Data(contentsOf: conflictURL) == latest)
        #expect(try access.artifacts().count == 2 && second.version == 2)
        #expect(try Data(contentsOf: source) == latest)
    }

}
