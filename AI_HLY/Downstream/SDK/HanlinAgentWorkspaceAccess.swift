import Foundation
import HanlinAgentActivityCore
import HanlinHostContracts
import HanlinPlatformContracts
import SwiftData

/// Display choices from actual original records. Selecting one does not grant access;
/// the corresponding sealed handle revalidates the original host, row and lineage.
public struct HanlinAgentWorkspaceRun: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let conversationID: UUID
    public let profileID: UUID?
    public let profileName: String?
    public let rowID: UUID?
    public let isDelegated: Bool
}

public typealias HanlinAgentArtifactExport = HanlinAgentArtifactFileReceipt

public struct HanlinAgentArtifactFileReceipt: Codable, Hashable, Sendable {
    /// Actual bytes were saved once by the original Host file service.
    public let file: HanlinAgentActivityCore.NativeUIFileReference
    public let artifact: HanlinAgentArtifactDescriptor?
    /// A metadata-only failure is not permission to repeat the completed export.
    public let registrationError: String?
    /// True when directory fsync succeeded after publication; false is still a
    /// completed publication. Nil preserves decoding of older export receipts.
    public let publicationDurable: Bool?
}

/// An omitted lifetime keeps the original standalone workspace contract. Once
/// supplied, a released or retired source can never become the legacy nil path.
@MainActor
struct HanlinWorkspaceLifetimeBinding {
    private weak var lifetime: HanlinConversationLifetime?
    private let wasSupplied: Bool

    private let producerRunID: UUID?

    init(_ lifetime: HanlinConversationLifetime?, producerRunID: UUID? = nil) {
        self.producerRunID = producerRunID
        self.lifetime = lifetime
        wasSupplied = lifetime != nil
    }

    func requireCurrent(application: HanlinApplicationContext? = nil,
                        conversationID: UUID? = nil,
                        owner: HanlinAppAgentSessionOwner? = nil) throws -> HanlinConversationLifetime? {
        guard wasSupplied else { return nil }
        guard let lifetime else { throw HanlinHostError.staleContext }
        if let producerRunID, lifetime.turnState.activeAgentCoordinator != nil {
            try lifetime.validateProducer(runID: producerRunID)
        } else {
            try lifetime.validateMountedSource()
        }
        guard application == nil || lifetime.context === application,
              conversationID == nil || lifetime.conversationID == conversationID else {
            throw HanlinHostError.staleContext
        }
        if let owner, !lifetime.admits(owner: owner, sourceID: lifetime.executionSceneID) {
            throw HanlinHostError.staleContext
        }
        return lifetime
    }

    func matches(_ other: Self) -> Bool {
        guard wasSupplied == other.wasSupplied else { return false }
        guard wasSupplied else { return true }
        guard let lifetime, let otherLifetime = other.lifetime else { return false }
        return lifetime === otherLifetime
    }
}

/// Retains one original pull iterator only when a displayed lifetime was supplied.
/// No producer task or buffer is introduced; the original reader owns its handle.
@MainActor
final class HanlinWorkspaceLifetimeStream {
    private let displayedLifetime: HanlinWorkspaceLifetimeBinding
    private var iterator: AsyncThrowingStream<Data, Error>.Iterator?
    private var isPulling = false

    private init(_ original: AsyncThrowingStream<Data, Error>,
                 lifetime: HanlinWorkspaceLifetimeBinding) {
        displayedLifetime = lifetime
        iterator = original.makeAsyncIterator()
    }

    static func following(_ original: AsyncThrowingStream<Data, Error>,
                          lifetime: HanlinWorkspaceLifetimeBinding) throws -> AsyncThrowingStream<Data, Error> {
        guard try lifetime.requireCurrent() != nil else { return original }
        let pull = HanlinWorkspaceLifetimeStream(original, lifetime: lifetime)
        return AsyncThrowingStream(unfolding: { try await pull.next() })
    }

    private func next() async throws -> Data? {
        // AsyncThrowingStream also forbids concurrent calls to the same iterator.
        precondition(!isPulling, "Concurrent workspace stream pulls are not supported.")
        guard var original = iterator else { return nil }
        iterator = nil
        isPulling = true
        defer { isPulling = false }
        return try await HanlinConversationLifetime.withOriginalOperation(
            lifetime: try displayedLifetime.requireCurrent()) {
            let value = try await original.next(isolation: MainActor.shared)
            // End, failure, cancellation or a rejected source releases this iterator;
            // the unchanged original reader performs its own close/error handling.
            if value != nil && !Task.isCancelled { self.iterator = original }
            return value
        }
    }
}

/// An issued view of the original store, not another workspace engine or registry.
/// The retained authority closure rechecks its original host/row before every operation.
@MainActor
public final class HanlinAgentWorkspaceAccess: Sendable {
    public let identity: HanlinAgentWorkspaceIdentity
    private let store: ToolResultStore
    private let provenance: HanlinAgentArtifactDescriptor.Provenance
    private let resolveContext: @MainActor @Sendable () throws -> HanlinHostCallContext
    let displayedLifetime: HanlinWorkspaceLifetimeBinding

    init(context: HanlinHostCallContext, store: ToolResultStore? = nil,
         lifetime: HanlinConversationLifetime? = nil,
         provenance: HanlinAgentArtifactDescriptor.Provenance = .init(),
         resolveContext: @escaping @MainActor @Sendable () throws -> HanlinHostCallContext) throws {
        let displayedLifetime = HanlinWorkspaceLifetimeBinding(lifetime)
        _ = try displayedLifetime.requireCurrent()
        guard let identity = context.agentWorkspace else { throw HanlinHostError.invalidContext }
        let selectedStore = store ?? ToolResultStore(workspace: identity)
        guard selectedStore.workspaceIdentity?.isSameWorkspace(as: identity) == true else { throw HanlinHostError.invalidContext }
        self.identity = identity; self.store = selectedStore
        self.displayedLifetime = displayedLifetime
        self.resolveContext = {
            _ = try displayedLifetime.requireCurrent()
            let current = try resolveContext()
            _ = try displayedLifetime.requireCurrent()
            return current
        }
        self.provenance = provenance
        if lifetime != nil { _ = try requireContext() }
    }

    private func requireContext() throws -> HanlinHostCallContext {
        try Task.checkCancellation()
        let context = try resolveContext()
        guard context.agentWorkspace?.isSameWorkspace(as: identity) == true,
              case .agent = context.storageScope else { throw HanlinHostError.staleContext }
        return context
    }

    private var validateAuthority: @Sendable () async throws -> Void {
        { [weak self] in
            guard let self else { throw HanlinHostError.staleContext }
            _ = try await self.requireContext()
        }
    }

    public func artifacts(includeAllVersions: Bool = true, includeRemoved: Bool = false) throws -> [HanlinAgentArtifactDescriptor] {
        _ = try requireContext()
        return try store.artifacts(includeAllVersions: includeAllVersions, includeRemoved: includeRemoved)
    }
    public func artifact(reference: String) throws -> HanlinAgentArtifactDescriptor? {
        _ = try requireContext()
        return try store.artifact(reference: reference)
    }
    public func read(reference: String, offset: Int = 0, limit: Int = 65_536) async throws -> HanlinAgentArtifactDataSlice {
        return try await HanlinConversationLifetime.withOriginalOperation(
            lifetime: try displayedLifetime.requireCurrent()) {
            let context = try requireContext()
            let value = try await store.readArtifact(reference: reference, offset: offset, limit: limit, context: context)
            _ = try requireContext()
            return value
        }
    }
    public func stream(reference: String, chunkSize: Int = 65_536) async throws -> AsyncThrowingStream<Data, Error> {
        return try await HanlinConversationLifetime.withOriginalOperation(
            lifetime: try displayedLifetime.requireCurrent()) {
            let context = try requireContext()
            let original = try await store.streamArtifact(reference: reference, chunkSize: chunkSize, context: context,
                validateAuthority: validateAuthority)
            return try HanlinWorkspaceLifetimeStream.following(original, lifetime: displayedLifetime)
        }
    }

    /// UI preview uses the original retained-file resolver with this handle's issued
    /// authority. A serialized artifact never chooses or changes its Host owner.
    public func resolvePreview(_ reference: HanlinAgentActivityCore.NativeUIFileReference) async throws -> URL {
        return try await HanlinConversationLifetime.withOriginalOperation(
            lifetime: try displayedLifetime.requireCurrent()) {
            let context = try requireContext()
            let url = try await NativeUIRetainedFileResolver.resolve(reference, context: context)
            _ = try requireContext()
            return url
        }
    }

    public func create(_ data: Data, title: String, mimeType: String, artifactID: UUID? = nil,
                       expectedLatestVersion: UInt64? = nil,
                       retention: HanlinAgentArtifactDescriptor.Retention = .durable,
                       dependencies: [HanlinAgentArtifactDescriptor.VersionReference] = []) async throws -> HanlinAgentArtifactDescriptor {
        return try await HanlinConversationLifetime.withOriginalOperation(
            lifetime: try displayedLifetime.requireCurrent()) {
            _ = try requireContext()
            return try await store.storeArtifact(data, title: title, mimeType: mimeType, artifactID: artifactID,
                expectedLatestVersion: expectedLatestVersion, retention: retention,
                dependencies: dependencies, provenance: provenance, validateAuthority: validateAuthority)
        }
    }

    public func register(_ file: HanlinAgentActivityCore.NativeUIFileReference, title: String? = nil, artifactID: UUID? = nil,
                         expectedLatestVersion: UInt64? = nil,
                         retention: HanlinAgentArtifactDescriptor.Retention = .durable,
                         dependencies: [HanlinAgentArtifactDescriptor.VersionReference] = []) async throws -> HanlinAgentArtifactDescriptor {
        return try await HanlinConversationLifetime.withOriginalOperation(
            lifetime: try displayedLifetime.requireCurrent()) {
            let context = try requireContext()
            let value = try await store.registerRetainedFile(file, context: context, title: title,
                artifactID: artifactID, expectedLatestVersion: expectedLatestVersion, retention: retention,
                dependencies: dependencies, provenance: provenance, validateAuthority: validateAuthority)
            // The index has acknowledged a committed mutation. Retiring authority now
            // prevents future access; it must not discard this receipt or suggest replay.
            return value
        }
    }
    public func update(reference: String, expectedMetadataRevision: UInt64, title: String? = nil,
                       retention: HanlinAgentArtifactDescriptor.Retention? = nil) throws -> HanlinAgentArtifactDescriptor {
        _ = try requireContext()
        return try store.updateArtifact(reference: reference, expectedMetadataRevision: expectedMetadataRevision,
                                        title: title, retention: retention)
    }
    public func forget(reference: String, expectedMetadataRevision: UInt64) throws {
        _ = try requireContext()
        try store.removeArtifact(reference: reference, expectedMetadataRevision: expectedMetadataRevision)
    }
    public func cleanUpExpiredCache(at now: Date = .now) throws -> [String] {
        _ = try requireContext()
        return try store.cleanUpExpiredCache(at: now)
    }

    /// Imports an explicitly supplied native document URL. No serialized workspace
    /// command can manufacture this source grant or change the destination owner.
    public func importFile(_ source: URL, title: String, mimeType: String, artifactID: UUID? = nil,
                           expectedLatestVersion: UInt64? = nil,
                           retention: HanlinAgentArtifactDescriptor.Retention = .durable,
                           dependencies: [HanlinAgentArtifactDescriptor.VersionReference] = []) async throws -> HanlinAgentArtifactFileReceipt {
        return try await HanlinConversationLifetime.withOriginalOperation(
            lifetime: try displayedLifetime.requireCurrent()) {
            let context = try requireContext()
            let fileName = source.lastPathComponent
            guard !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !mimeType.isEmpty,
                  !fileName.isEmpty, fileName != ".", fileName != "..", !fileName.contains("/"),
                  !fileName.contains("\\"), !fileName.contains("\0") else { throw HanlinHostError.invalidArguments }
            let path = "AgentArtifacts/" + UUID().uuidString.lowercased() + "/" + fileName
            let publication = try await HanlinFileService.importFile(source, virtualPath: path,
                area: .documents, context: context, validateAuthority: validateAuthority)
            return await registerPublication(publication, path: path, fileName: fileName, mimeType: mimeType,
                context: context, title: title, artifactID: artifactID, expectedLatestVersion: expectedLatestVersion,
                retention: retention, dependencies: dependencies)
        }
    }

    /// Index failure, an edited version, or retired authority after publication cannot
    /// erase a file receipt or authorize replay of the completed native write.
    private func registerPublication(_ publication: HanlinFilePublicationReceipt, path: String,
                                     fileName: String, mimeType: String, context: HanlinHostCallContext,
                                     title: String? = nil, artifactID: UUID? = nil,
                                     expectedLatestVersion: UInt64? = nil,
                                     retention: HanlinAgentArtifactDescriptor.Retention = .durable,
                                     dependencies: [HanlinAgentArtifactDescriptor.VersionReference]) async -> HanlinAgentArtifactFileReceipt {
        let file = NativeUIFileReference(virtualPath: path, fileName: fileName, mimeType: mimeType,
            byteCount: publication.byteCount, sha256: publication.sha256, agentWorkspace: context.agentWorkspace)
        do {
            _ = try requireContext()
            let registered = try await store.registerRetainedFile(file, context: context, title: title,
                artifactID: artifactID, expectedLatestVersion: expectedLatestVersion, retention: retention,
                dependencies: dependencies, provenance: provenance, validateAuthority: validateAuthority)
            return .init(file: file, artifact: registered, registrationError: nil, publicationDurable: publication.publicationDurable)
        } catch {
            return .init(file: file, artifact: nil, registrationError: AgentDiagnosticsRedactor.sanitize(error.localizedDescription),
                publicationDurable: publication.publicationDurable)
        }
    }

    /// Explicit export copies the selected version once through the existing Host file
    /// service. The receipt survives index failure; registration never repeats that write.
    public func export(reference: String, fileName: String) async throws -> HanlinAgentArtifactExport {
        return try await HanlinConversationLifetime.withOriginalOperation(
            lifetime: try displayedLifetime.requireCurrent()) {
            guard !fileName.isEmpty, fileName != ".", fileName != "..", !fileName.contains("/"),
                  !fileName.contains("\\"), !fileName.contains("\0") else { throw HanlinHostError.invalidArguments }
            guard let artifact = try artifact(reference: reference) else { throw HanlinHostError.invalidRecord }
            let chunks = try await stream(reference: reference)
            let context = try requireContext()
            let path = "AgentArtifacts/" + UUID().uuidString.lowercased() + "/" + fileName
            let publication = try await HanlinFileService.writeStream(chunks, virtualPath: path,
                area: .documents, context: context, expectedByteCount: artifact.byteCount,
                expectedSHA256: artifact.sha256, validateAuthority: validateAuthority)
            return await registerPublication(publication, path: path, fileName: fileName,
                mimeType: artifact.mimeType, context: context, dependencies: [artifact.versionReference])
        }
    }

    /// Restores retained bytes as a new version of the same artifact. Earlier versions
    /// and tombstones are unchanged; bytes that have been removed cannot be restored.
    /// A concurrent index change after publication preserves the actual file receipt.
    public func restore(reference: String, expectedLatestVersion: UInt64,
                        fileName: String) async throws -> HanlinAgentArtifactFileReceipt {
        return try await HanlinConversationLifetime.withOriginalOperation(
            lifetime: try displayedLifetime.requireCurrent()) {
            guard expectedLatestVersion > 0, !fileName.isEmpty, fileName != ".", fileName != "..",
                  !fileName.contains("/"), !fileName.contains("\\"), !fileName.contains("\0") else {
                throw HanlinHostError.invalidArguments
            }
            guard let artifact = try artifact(reference: reference), artifact.removedAt == nil else {
                throw HanlinHostError.invalidRecord
            }
            let latest = try artifacts(includeAllVersions: true, includeRemoved: true)
                .filter { $0.id == artifact.id }.map(\.version).max()
            guard latest == expectedLatestVersion else { throw HanlinHostError.storeConflict }
            let chunks = try await stream(reference: reference)
            let context = try requireContext()
            let path = "AgentArtifacts/" + UUID().uuidString.lowercased() + "/" + fileName
            let publication = try await HanlinFileService.writeStream(chunks, virtualPath: path,
                area: .documents, context: context, expectedByteCount: artifact.byteCount,
                expectedSHA256: artifact.sha256, validateAuthority: validateAuthority)
            return await registerPublication(publication, path: path, fileName: fileName,
                mimeType: artifact.mimeType, context: context, title: artifact.title,
                artifactID: artifact.id, expectedLatestVersion: expectedLatestVersion,
                retention: artifact.retention, dependencies: [artifact.versionReference])
        }
    }
}

extension HanlinAgentWorkspaceAccess {
    /// Shared wire entry used by the original Host broker, runtime transports, MiniApps
    /// and the built-in tool. No transport supplies or reconstructs this handle's authority.
    public func invokeWorkspace(payloadJSON: String) async throws -> String {
        return try await HanlinConversationLifetime.withOriginalOperation(
            lifetime: try displayedLifetime.requireCurrent()) {
            let value = try await executeWorkspace(payloadJSON: payloadJSON).response
            let encoder = JSONEncoder(); encoder.dateEncodingStrategy = .iso8601
            return String(decoding: try encoder.encode(value), as: UTF8.self)
        }
    }

    func executeWorkspace(payloadJSON: String) async throws -> HanlinAgentWorkspaceInvocationOutput {
        return try await HanlinConversationLifetime.withOriginalOperation(
            lifetime: try displayedLifetime.requireCurrent()) {
            _ = try requireContext()
            let original = try HanlinJSONValue.decodeCanonicalJSON(Data(payloadJSON.utf8), limits: .unbounded)
            guard case .object(let object) = original else { throw HanlinHostError.invalidArguments }
            let allowed: Set<String> = ["operation","reference","artifactID","expectedLatestVersion",
                "expectedMetadataRevision","title","mimeType","text","dataBase64","file","fileName",
                "retention","dependencies","includeAllVersions","includeRemoved","offset","limit","encoding"]
            guard object.allSatisfy({ allowed.contains($0.key) }) else { throw HanlinHostError.invalidArguments }
            let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601
            let command = try decoder.decode(HanlinAgentWorkspaceCommand.self,
                from: original.canonicalJSONData(limits: .unbounded))
            let value: HanlinJSONValue
            var presentedArtifacts: [HanlinAgentArtifactDescriptor] = []
            var file: NativeUIFileReference?
            switch command.operation {
            case .list:
                let all = try artifacts(includeAllVersions: command.includeAllVersions ?? true, includeRemoved: command.includeRemoved ?? false)
                let offset = command.offset ?? 0, limit = command.limit ?? 50
                guard offset >= 0, limit > 0 else { throw HanlinHostError.invalidArguments }
                let start = min(offset, all.count), count = min(limit, all.count - min(offset, all.count))
                presentedArtifacts = Array(all[start..<(start + count)])
                value = .object(["artifacts": try workspaceJSON(presentedArtifacts), "total": .integer(Int64(all.count)),
                    "offset": .integer(Int64(start)),
                    "nextOffset": start + count < all.count ? .integer(Int64(start + count)) : .null])
            case .get:
                let artifact = try requireArtifact(command)
                presentedArtifacts = [artifact]; value = try workspaceJSON(artifact)
            case .read:
                let artifact = try requireArtifact(command)
                let slice = try await self.read(reference: artifact.referenceID,
                    offset: command.offset ?? 0, limit: command.limit ?? 65_536)
                let encoding = command.encoding ?? "text"
                guard encoding == "text" || encoding == "base64" else { throw HanlinHostError.invalidArguments }
                let content: String
                if encoding == "base64" { content = slice.data.base64EncodedString() }
                else {
                    guard let text = String(data: slice.data, encoding: .utf8) else {
                        throw HanlinAgentProfileError.invalid("This byte range is not valid UTF-8. Read it as base64 or choose a valid text boundary.")
                    }
                    content = text
                }
                value = .object(["reference": .string(artifact.referenceID), "encoding": .string(encoding),
                    "content": .string(content), "offset": .integer(Int64(slice.offset)),
                    "bytes": .integer(Int64(slice.data.count)), "totalBytes": .integer(Int64(slice.totalBytes)),
                    "nextOffset": slice.hasMore ? .integer(Int64(slice.nextOffset)) : .null])
            case .create:
                guard let title = command.title, !title.isEmpty,
                      (command.text == nil) != (command.dataBase64 == nil) else { throw HanlinHostError.invalidArguments }
                let bytes: Data
                if let text = command.text { bytes = Data(text.utf8) }
                else if let encoded = command.dataBase64, let decoded = Data(base64Encoded: encoded) { bytes = decoded }
                else { throw HanlinHostError.invalidArguments }
                let artifact = try await self.create(bytes, title: title,
                    mimeType: command.mimeType ?? (command.text != nil ? "text/plain" : "application/octet-stream"),
                    artifactID: command.artifactID, expectedLatestVersion: command.expectedLatestVersion,
                    retention: command.retention ?? .durable, dependencies: command.dependencies ?? [])
                presentedArtifacts = [artifact]; value = try workspaceJSON(artifact)
            case .register:
                guard let selected = command.file else { throw HanlinHostError.invalidArguments }
                let artifact = try await self.register(selected, title: command.title,
                    artifactID: command.artifactID, expectedLatestVersion: command.expectedLatestVersion,
                    retention: command.retention ?? .durable, dependencies: command.dependencies ?? [])
                presentedArtifacts = [artifact]; value = try workspaceJSON(artifact)
            case .update:
                guard let reference = command.reference, let expected = command.expectedMetadataRevision else {
                    throw HanlinHostError.invalidArguments
                }
                let artifact = try self.update(reference: reference, expectedMetadataRevision: expected,
                    title: command.title, retention: command.retention)
                presentedArtifacts = [artifact]; value = try workspaceJSON(artifact)
            case .export:
                guard let reference = command.reference, let fileName = command.fileName else { throw HanlinHostError.invalidArguments }
                let receipt = try await self.export(reference: reference, fileName: fileName)
                file = receipt.file; presentedArtifacts = receipt.artifact.map { [$0] } ?? []; value = try workspaceJSON(receipt)
            case .restore:
                guard let reference = command.reference, let expected = command.expectedLatestVersion,
                      let fileName = command.fileName else { throw HanlinHostError.invalidArguments }
                let receipt = try await self.restore(reference: reference, expectedLatestVersion: expected, fileName: fileName)
                file = receipt.file; presentedArtifacts = receipt.artifact.map { [$0] } ?? []; value = try workspaceJSON(receipt)
            case .forget:
                guard let reference = command.reference, let expected = command.expectedMetadataRevision else {
                    throw HanlinHostError.invalidArguments
                }
                try self.forget(reference: reference, expectedMetadataRevision: expected)
                value = .object(["forgottenReference": .string(reference), "canonicalEffectReceiptsPreserved": .bool(true)])
            case .cleanup:
                value = .object(["removedExpiredCacheReferences": try workspaceJSON(self.cleanUpExpiredCache())])
            }
            let effect: HanlinHostEffectState = switch command.operation {
            case .list, .get, .read: .confirmedNoEffect
            default: .confirmedCommitted
            }
            let authorityCurrent: Bool
            do { _ = try requireContext(); authorityCurrent = true }
            catch {
                if effect == .confirmedNoEffect { throw error }
                // A mutation has already returned its actual acknowledgment. A retired
                // context blocks further access, not preservation of the original receipt.
                authorityCurrent = false
            }
            return .init(response: .init(schemaRevision: 1, operation: command.operation,
                effectState: effect, authorityCurrent: authorityCurrent, result: value),
                artifacts: presentedArtifacts, file: file)
        }
    }

    private func requireArtifact(_ command: HanlinAgentWorkspaceCommand) throws -> HanlinAgentArtifactDescriptor {
        guard let reference = command.reference, let artifact = try artifact(reference: reference) else {
            throw HanlinHostError.invalidArguments
        }
        return artifact
    }
    private func workspaceJSON<T: Encodable>(_ value: T) throws -> HanlinJSONValue {
        let encoder = JSONEncoder(); encoder.dateEncodingStrategy = .iso8601
        return try HanlinJSONValue.decodeCanonicalJSON(encoder.encode(value), limits: .unbounded)
    }
}

public extension HanlinApplicationContext {
    func agentWorkspaceRuns(conversationID: UUID) throws -> [HanlinAgentWorkspaceRun] {
        let row = try record(conversationID)
        let namespace = try configuration.namespace(conversationID: conversationID, temporary: false)
        let store = HanlinAppConversationStore(context: modelContainer.mainContext, conversation: row,
            namespace: namespace, conversationID: conversationID, temporary: false)
        guard let root = try store.canonicalHistorySnapshot() else { return [] }
        return try HanlinAgentWorkspaceAccess.runChoices(root: root, children: store.childRecordSnapshots())
    }

    /// Opens the exact original run's workspace, including an independently recorded
    /// child only when its canonical lineage reaches this conversation's actual root.
    /// Calling this method starts no model, Session, tool, or workflow.
    func agentWorkspace(conversationID: UUID, runID: UUID,
                        lifetime: HanlinConversationLifetime? = nil) throws -> HanlinAgentWorkspaceAccess {
        let displayedLifetime = HanlinWorkspaceLifetimeBinding(lifetime)
        _ = try displayedLifetime.requireCurrent(application: self)
        let row = try record(conversationID)
        let context = try originalArtifactContext(conversation: row, conversationID: conversationID, runID: runID)
        let originalSessionID = context.appSessionID
        return try HanlinAgentWorkspaceAccess(context: context, lifetime: lifetime) { [weak self, weak row] in
            guard let self, let row,
                  HanlinApplicationContextRegistry.context(for: self.modelContainer) === self,
                  try self.record(conversationID) === row else { throw HanlinHostError.staleContext }
            _ = try displayedLifetime.requireCurrent(application: self)
            let actual = try self.originalArtifactContext(conversation: row,
                conversationID: conversationID, runID: runID)
            guard actual.appSessionID == originalSessionID, actual.agentWorkspace == context.agentWorkspace else {
                throw HanlinHostError.staleContext
            }
            return actual
        }
    }

    private func originalArtifactContext(conversation: ChatRecords, conversationID: UUID,
                                         runID: UUID) throws -> HanlinHostCallContext {
        let namespace = try configuration.namespace(conversationID: conversationID, temporary: false)
        let originalStore = HanlinAppConversationStore(context: modelContainer.mainContext, conversation: conversation,
            namespace: namespace, conversationID: conversationID, temporary: false)
        guard let root = try originalStore.canonicalHistorySnapshot() else { throw HanlinHostError.invalidRecord }
        return try HanlinAgentWorkspaceAccess.originalContext(root: root,
            children: originalStore.childRecordSnapshots(), runID: runID, temporary: false)
    }
}

extension HanlinAgentWorkspaceAccess {
    private struct OriginalRun {
        let display: HanlinAgentWorkspaceRun
        let session: HanlinHostSession
    }

    /// Resolves only identities already persisted by the original Session. This pure
    /// projection is shared by the registered SDK context and the original transient owner.
    static func originalContext(root: HanlinConversationRecord, children: [HanlinConversationRecord],
                                runID: UUID, temporary: Bool) throws -> HanlinHostCallContext {
        guard let selected = try originalRuns(root: root, children: children).first(where: { $0.display.id == runID }) else {
            throw HanlinHostError.invalidRecord
        }
        return .forAgent(session: selected.session, profileID: selected.display.profileID, temporary: temporary)
    }

    static func runChoices(root: HanlinConversationRecord, children: [HanlinConversationRecord]) throws -> [HanlinAgentWorkspaceRun] {
        try originalRuns(root: root, children: children).map(\.display)
    }

    private static func originalRuns(root: HanlinConversationRecord,
                                     children: [HanlinConversationRecord]) throws -> [OriginalRun] {
        try root.validate()
        let roots = try HanlinAppAgentSessionOwner.historicalBindings(in: root)
        var admitted: [UUID: OriginalRun] = [:]
        var ordered: [OriginalRun] = []
        for binding in roots {
            if let previous = admitted[binding.canonicalRunID] {
                guard previous.session == binding.session else { throw HanlinHostError.invalidRecord }
                continue
            }
            let profile = root.agentProfileSnapshots?[binding.canonicalRunID]
            let run = OriginalRun(display: .init(id: binding.canonicalRunID,
                conversationID: binding.session.conversationID, profileID: profile?.id,
                profileName: profile?.name, rowID: binding.reference.rowID, isDelegated: false),
                session: binding.session)
            admitted[run.display.id] = run; ordered.append(run)
        }

        var identities: [UUID: HanlinHostSession] = [:]
        var records: [UUID: HanlinConversationRecord] = [:]
        for record in children {
            try record.validate()
            guard record.namespace == root.namespace else { throw HanlinHostError.invalidRecord }
            for entry in record.entries {
                guard case .hostResultIdentity(_, let call) = entry.payload else { continue }
                guard call.session.conversationID == record.conversationID,
                      call.session.context.namespace == record.namespace else { throw HanlinHostError.invalidRecord }
                if let old = identities[call.runID], old != call.session { throw HanlinHostError.invalidRecord }
                if let old = records[call.runID], old.conversationID != record.conversationID { throw HanlinHostError.invalidRecord }
                guard admitted[call.runID] == nil else { throw HanlinHostError.invalidRecord }
                identities[call.runID] = call.session; records[call.runID] = record
            }
        }

        var childrenByParent: [UUID: [UUID]] = [:]
        for (runID, record) in records {
            guard let lineage = record.agentRunLineage?[runID],
                  lineage.delegationID == record.conversationID,
                  identities[runID]?.conversationID == record.conversationID else { continue }
            childrenByParent[lineage.parentRunID, default: []].append(runID)
        }
        // Traverse real parents once. Disconnected, cyclic and malformed lineage never
        // becomes a selectable grant, and this walk has no arbitrary depth/agent cap.
        var cursor = 0
        while cursor < ordered.count {
            let parent = ordered[cursor]; cursor += 1
            for childID in (childrenByParent[parent.display.id] ?? []).sorted(by: { $0.uuidString < $1.uuidString }) {
                guard admitted[childID] == nil, let record = records[childID],
                      let session = identities[childID], let lineage = record.agentRunLineage?[childID],
                      lineage.parentSessionID == parent.session.id else { continue }
                let profile = record.agentProfileSnapshots?[childID]
                let run = OriginalRun(display: .init(id: childID, conversationID: session.conversationID,
                    profileID: profile?.id, profileName: profile?.name, rowID: nil, isDelegated: true), session: session)
                admitted[childID] = run; ordered.append(run)
            }
        }
        return ordered
    }
}

extension HanlinAppAgentSessionOwner {
    func agentWorkspaceRuns(conversation: ChatRecords, conversationID: UUID,
                            modelContext: ModelContext, temporary: Bool) throws -> [HanlinAgentWorkspaceRun] {
        guard let root = try canonicalPresentationSnapshot(conversation: conversation,
            conversationID: conversationID, modelContext: modelContext, temporary: temporary) else { return [] }
        return try HanlinAgentWorkspaceAccess.runChoices(root: root,
            children: canonicalPresentationChildSnapshots(conversation: conversation,
                conversationID: conversationID, modelContext: modelContext, temporary: temporary))
    }

    /// Reads this original owner's retained root/child records, including the private
    /// transient root. It starts no Session and never persists a temporary conversation.
    func agentWorkspace(conversation: ChatRecords, conversationID: UUID,
                        modelContext: ModelContext, temporary: Bool, runID: UUID,
                        lifetime: HanlinConversationLifetime? = nil) throws -> HanlinAgentWorkspaceAccess {
        let displayedLifetime = HanlinWorkspaceLifetimeBinding(lifetime)
        let application = HanlinApplicationContextRegistry.context(for: modelContext.container)
        if lifetime != nil, application == nil { throw HanlinHostError.staleContext }
        _ = try displayedLifetime.requireCurrent(application: application, conversationID: conversationID, owner: self)
        let context = try originalWorkspaceContext(conversation: conversation, conversationID: conversationID,
            modelContext: modelContext, temporary: temporary, runID: runID)
        return try HanlinAgentWorkspaceAccess(context: context, lifetime: lifetime) { [weak self, weak conversation, weak application] in
            guard let self, let conversation else { throw HanlinHostError.staleContext }
            if let displayed = try displayedLifetime.requireCurrent(conversationID: conversationID, owner: self) {
                guard let application, displayed.context === application,
                      application.modelContainer === modelContext.container,
                      HanlinApplicationContextRegistry.context(for: modelContext.container) === application else {
                    throw HanlinHostError.staleContext
                }
            }
            let current = try self.originalWorkspaceContext(conversation: conversation, conversationID: conversationID,
                modelContext: modelContext, temporary: temporary, runID: runID)
            guard current.appSessionID == context.appSessionID,
                  current.agentWorkspace == context.agentWorkspace else { throw HanlinHostError.staleContext }
            return current
        }
    }

    private func originalWorkspaceContext(conversation: ChatRecords, conversationID: UUID,
                                         modelContext: ModelContext, temporary: Bool,
                                         runID: UUID) throws -> HanlinHostCallContext {
        guard let root = try canonicalPresentationSnapshot(conversation: conversation,
            conversationID: conversationID, modelContext: modelContext, temporary: temporary) else {
            throw HanlinHostError.invalidRecord
        }
        let children = try canonicalPresentationChildSnapshots(conversation: conversation,
            conversationID: conversationID, modelContext: modelContext, temporary: temporary)
        return try HanlinAgentWorkspaceAccess.originalContext(root: root, children: children,
            runID: runID, temporary: temporary)
    }
}
