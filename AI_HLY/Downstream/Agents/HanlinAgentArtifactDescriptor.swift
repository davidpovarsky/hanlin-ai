import Foundation
import HanlinAgentActivityCore
import HanlinHostContracts
import HanlinPlatformContracts

/// Version metadata for bytes held by the existing tool-result or Host file store.
/// Descriptors are references and provenance, never an execution or access grant.
public struct HanlinAgentArtifactDescriptor: Codable, Hashable, Sendable, Identifiable {
    public struct Retention: Codable, Hashable, Sendable {
        public enum Kind: String, Codable, Sendable { case durable, cache }
        public var kind: Kind
        public var expiresAt: Date?
        public init(kind: Kind = .durable, expiresAt: Date? = nil) {
            self.kind = kind; self.expiresAt = expiresAt
        }
        public static let durable = Self()
        public func canCleanUp(at date: Date) -> Bool {
            kind == .cache && expiresAt.map { $0 <= date } == true
        }
    }
    public struct VersionReference: Codable, Hashable, Sendable {
        public let id: UUID
        public let version: UInt64
        public let sha256: String
        public init(id: UUID, version: UInt64, sha256: String) {
            self.id = id; self.version = version; self.sha256 = sha256
        }
    }
    public struct Provenance: Codable, Hashable, Sendable {
        /// Populated only from the original Host invocation, not a model-supplied ID.
        public let call: HanlinHostCallIdentity?
        public let workflowRunID: UUID?
        public let checkpointPath: String?
        public init(call: HanlinHostCallIdentity? = nil, workflowRunID: UUID? = nil, checkpointPath: String? = nil) {
            self.call = call; self.workflowRunID = workflowRunID; self.checkpointPath = checkpointPath
        }
    }
    public struct Source: Codable, Hashable, Sendable {
        public enum Kind: String, Codable, Sendable { case toolResult, hostFile }
        public let kind: Kind
        public let resultReference: String?
        public let file: HanlinAgentActivityCore.NativeUIFileReference?
        public static func toolResult(_ reference: String) -> Self {
            .init(kind: .toolResult, resultReference: reference, file: nil)
        }
        public static func hostFile(_ file: HanlinAgentActivityCore.NativeUIFileReference) -> Self {
            .init(kind: .hostFile, resultReference: nil, file: file)
        }
    }

    public let id: UUID
    public let version: UInt64
    public let metadataRevision: UInt64
    /// The existing ref_ index entry, also used for large-result reconciliation.
    public let referenceID: String
    public let owner: HanlinAgentWorkspaceIdentity
    public let title: String
    public let mimeType: String
    public let byteCount: Int
    public let sha256: String
    public let createdAt: Date
    public let updatedAt: Date
    /// Tombstone in the same original index: an allocated content version is never reused.
    public let removedAt: Date?
    public let source: Source
    public let provenance: Provenance
    public let dependencies: [VersionReference]
    public let retention: Retention

    public init(id: UUID, version: UInt64, metadataRevision: UInt64 = 1, referenceID: String,
                owner: HanlinAgentWorkspaceIdentity, title: String, mimeType: String,
                byteCount: Int, sha256: String, createdAt: Date = .now, updatedAt: Date = .now,
                source: Source, provenance: Provenance = .init(),
                dependencies: [VersionReference] = [], retention: Retention = .durable, removedAt: Date? = nil) {
        self.id = id; self.version = version; self.metadataRevision = metadataRevision
        self.referenceID = referenceID; self.owner = owner; self.title = title; self.mimeType = mimeType
        self.byteCount = byteCount; self.sha256 = sha256; self.createdAt = createdAt; self.updatedAt = updatedAt
        self.source = source; self.provenance = provenance; self.dependencies = dependencies; self.retention = retention
        self.removedAt = removedAt
    }

    public var versionReference: VersionReference { .init(id: id, version: version, sha256: sha256) }

    public func validate() throws {
        guard version > 0, metadataRevision > 0, byteCount >= 0, !title.isEmpty, !mimeType.isEmpty,
              Self.validHash(sha256), referenceID.hasPrefix("ref_"), referenceID.count == 36,
              referenceID.dropFirst(4).allSatisfy({ "0123456789abcdef".contains($0) }),
              retention.kind == .cache || retention.expiresAt == nil else { throw HanlinHostError.invalidRecord }
        switch source.kind {
        case .toolResult:
            guard source.resultReference == referenceID, source.file == nil else { throw HanlinHostError.invalidRecord }
        case .hostFile:
            guard source.resultReference == nil, let file = source.file,
                  file.scope == .agent, file.agentWorkspace?.isSameWorkspace(as: owner) == true,
                  file.byteCount == byteCount, file.sha256 == sha256,
                  file.mimeType == mimeType else { throw HanlinHostError.invalidRecord }
        }
        for dependency in dependencies {
            guard dependency.version > 0, Self.validHash(dependency.sha256),
                  dependency.id != id || dependency.version < version else { throw HanlinHostError.invalidRecord }
        }
        if let call = provenance.call {
            let namespace = call.session.context.namespace
            guard call.session.conversationID == owner.conversationID,
                  zip([namespace.app, namespace.account, namespace.workspace, namespace.space],
                      [owner.app, owner.account, owner.workspace, owner.space])
                    .allSatisfy({ $0.utf8.elementsEqual($1.utf8) }) else { throw HanlinHostError.invalidRecord }
        }
    }

    private static func validHash(_ hash: String) -> Bool {
        hash.count == 64 && hash.allSatisfy { "0123456789abcdef".contains($0) }
    }
}

public struct HanlinAgentArtifactDataSlice: Sendable {
    public let data: Data
    public let offset: Int
    public let totalBytes: Int
    public var nextOffset: Int { offset + data.count }
    public var hasMore: Bool { nextOffset < totalBytes }
    public init(data: Data, offset: Int, totalBytes: Int) {
        self.data = data; self.offset = offset; self.totalBytes = totalBytes
    }
}
