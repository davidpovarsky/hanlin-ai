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
    var onPublication: (@MainActor () throws -> Void)?
    var context: HanlinHostCallContext
    init(_ context: HanlinHostCallContext) { self.context = context }
    func resolve() throws -> HanlinHostCallContext {
        guard active else { throw HanlinHostError.staleContext }
        if let root = revokeWhenPublishedUnder, let leaf = publishedLeaf,
           let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil) {
            for case let url as URL in enumerator where url.lastPathComponent == leaf {
                if FileManager.default.fileExists(atPath: url.path) {
                    if let action = onPublication {
                        onPublication = nil; revokeWhenPublishedUnder = nil
                        try action()
                        return context
                    }
                    throw HanlinHostError.staleContext
                }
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
        var restore = HanlinAgentWorkspaceCommand(operation: .restore)
        restore.reference = try #require(artifacts.first).referenceID
        restore.expectedLatestVersion = 1; restore.fileName = "restored.txt"
        let restoreJSON = String(decoding: try JSONEncoder().encode(restore), as: UTF8.self)
        let restored = await tool.execute(argumentsJSON: restoreJSON, context: execution)
        #expect(restored.outcome == .succeeded && !restored.isStoreEligible)
        let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601
        let restoredResponse = try decoder.decode(HanlinAgentWorkspaceResponse.self, from: Data(restored.modelText.utf8))
        let restoredReceipt = try decoder.decode(HanlinAgentArtifactFileReceipt.self,
            from: restoredResponse.result.canonicalJSONData(limits: .unbounded))
        let restoredURL = try await HanlinFileService.physicalURL(for: restoredReceipt.file.virtualPath,
            area: .documents, scope: .agent, context: host)
        defer { try? FileManager.default.removeItem(at: restoredURL.deletingLastPathComponent()) }
        #expect(restoredReceipt.artifact?.id == artifacts.first?.id && restoredReceipt.artifact?.version == 2)
        #expect(restoredReceipt.artifact?.provenance.call == call && restoredResponse.effectState == .confirmedCommitted)
        #expect(try Data(contentsOf: restoredURL) == Data("שמור את הבתים המקוריים".utf8))
        #expect(try store.artifacts().count == 2)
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
    @Test(arguments: [false, true])
    func restoreRetainedVersionPreservesBytesHistoryAndOriginalStore(nativeFile: Bool) async throws {
        let (_, context, store) = try fixture()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let access = try HanlinAgentWorkspaceAccess(context: context, store: store) { context }
        let bytes = Data(repeating: 0xa5, count: 131_073)
        var source = try await access.create(bytes, title: "Original", mimeType: "application/octet-stream")
        var nativeSource: URL?
        defer { if let nativeSource { try? FileManager.default.removeItem(at: nativeSource.deletingLastPathComponent()) } }
        if nativeFile {
            let exported = try await access.export(reference: source.referenceID, fileName: "original.bin")
            source = try #require(exported.artifact)
            nativeSource = try await HanlinFileService.physicalURL(for: exported.file.virtualPath,
                area: .documents, scope: .agent, context: context)
        }
        let second = try await access.create(Data("later version".utf8), title: "Later", mimeType: "text/plain",
            artifactID: source.id, expectedLatestVersion: 1)
        let receipt = try await access.restore(reference: source.referenceID, expectedLatestVersion: 2, fileName: "restored.bin")
        let published = try await HanlinFileService.physicalURL(for: receipt.file.virtualPath,
            area: .documents, scope: .agent, context: context)
        defer { try? FileManager.default.removeItem(at: published.deletingLastPathComponent()) }
        let restored = try #require(receipt.artifact)
        #expect(receipt.registrationError == nil && restored.id == source.id && restored.version == 3)
        #expect(restored.sha256 == source.sha256 && restored.byteCount == source.byteCount)
        #expect(restored.title == source.title && restored.mimeType == source.mimeType && restored.retention == source.retention)
        #expect(restored.source.kind == .hostFile && restored.dependencies == [source.versionReference])
        #expect(try Data(contentsOf: published) == bytes)
        #expect(try access.artifact(reference: source.referenceID) == source)
        #expect(try access.artifact(reference: second.referenceID) == second)
        if let nativeSource { #expect(try Data(contentsOf: nativeSource) == bytes) }
        else { #expect(try await access.read(reference: source.referenceID, limit: Int.max).data == bytes) }
        let reopenedStore = ToolResultStore(workspace: try #require(context.agentWorkspace))
        let reopened = try HanlinAgentWorkspaceAccess(context: context, store: reopenedStore) { context }
        #expect(try reopened.artifact(reference: restored.referenceID) == restored)
        #expect(try await reopened.read(reference: restored.referenceID, limit: Int.max).data == bytes)
    }

    @Test func restoreRejectsStaleReviewRemovedSourceAndForeignHandleBeforePublication() async throws {
        let (_, context, store) = try fixture()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let access = try HanlinAgentWorkspaceAccess(context: context, store: store) { context }
        let original = try await access.create(Data("retained".utf8), title: "Original", mimeType: "text/plain")
        _ = try await access.create(Data("newer".utf8), title: "Newer", mimeType: "text/plain",
            artifactID: original.id, expectedLatestVersion: 1)
        let directory = try await HanlinFileService.physicalURL(for: "AgentArtifacts", area: .documents, scope: .agent, context: context)
        let before = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
        do {
            _ = try await access.restore(reference: original.referenceID, expectedLatestVersion: 1, fileName: "stale.txt")
            Issue.record("A stale review published a restore")
        } catch HanlinHostError.storeConflict { }
        var missingReview = HanlinAgentWorkspaceCommand(operation: .restore)
        missingReview.reference = original.referenceID; missingReview.fileName = "missing.txt"
        do {
            _ = try await access.invokeWorkspace(payloadJSON: String(decoding: try JSONEncoder().encode(missingReview), as: UTF8.self))
            Issue.record("Restore accepted an absent reviewed version")
        } catch HanlinHostError.invalidArguments { }
        let (_, otherContext, otherStore) = try fixture()
        defer { try? FileManager.default.removeItem(at: otherStore.directory) }
        let otherAccess = try HanlinAgentWorkspaceAccess(context: otherContext, store: otherStore) { otherContext }
        do {
            _ = try await otherAccess.restore(reference: original.referenceID, expectedLatestVersion: 2, fileName: "foreign.txt")
            Issue.record("A different workspace restored the original artifact")
        } catch HanlinHostError.invalidRecord { }
        try access.forget(reference: original.referenceID, expectedMetadataRevision: original.metadataRevision)
        do {
            _ = try await access.restore(reference: original.referenceID, expectedLatestVersion: 2, fileName: "removed.txt")
            Issue.record("Removed bytes were restored")
        } catch HanlinHostError.invalidRecord { }
        let after = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
        #expect(after.sorted() == before.sorted())
        #expect(try access.artifacts(includeRemoved: true).count == 2)
    }

    @Test(arguments: [false, true])
    func committedRestorePreservesReceiptAfterIndexConflictOrRevocation(revoke: Bool) async throws {
        let (_, context, store) = try fixture()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let authority = ArtifactAuthorityFixture(context)
        let access = try HanlinAgentWorkspaceAccess(context: context, store: store) { try authority.resolve() }
        let bytes = Data("retained bytes for restore".utf8)
        let original = try await access.create(bytes, title: "Original", mimeType: "text/plain")
        authority.revokeWhenPublishedUnder = try await HanlinFileService.physicalURL(for: "AgentArtifacts",
            area: .documents, scope: .agent, context: context)
        authority.publishedLeaf = "restored.txt"
        if !revoke {
            authority.onPublication = {
                _ = try store.storeArtifact(Data("concurrent version".utf8), title: "Concurrent", mimeType: "text/plain",
                    artifactID: original.id, expectedLatestVersion: 1)
            }
        }
        var command = HanlinAgentWorkspaceCommand(operation: .restore)
        command.reference = original.referenceID; command.expectedLatestVersion = 1; command.fileName = "restored.txt"
        let json = try await access.invokeWorkspace(payloadJSON: String(decoding: try JSONEncoder().encode(command), as: UTF8.self))
        let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601
        let response = try decoder.decode(HanlinAgentWorkspaceResponse.self, from: Data(json.utf8))
        let receipt = try decoder.decode(HanlinAgentArtifactFileReceipt.self,
            from: response.result.canonicalJSONData(limits: .unbounded))
        let published = try await HanlinFileService.physicalURL(for: receipt.file.virtualPath,
            area: .documents, scope: .agent, context: context)
        defer { try? FileManager.default.removeItem(at: published.deletingLastPathComponent()) }
        #expect(response.effectState == .confirmedCommitted && response.authorityCurrent == !revoke)
        #expect(receipt.artifact == nil && receipt.registrationError != nil && receipt.file.sha256 == original.sha256)
        #expect(try Data(contentsOf: published) == bytes)
        #expect(try store.artifacts().count == (revoke ? 1 : 2))
        #expect(try store.artifact(reference: original.referenceID) == original)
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
