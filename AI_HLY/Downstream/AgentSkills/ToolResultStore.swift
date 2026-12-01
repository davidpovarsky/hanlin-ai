import Foundation
import CryptoKit
import HanlinAgentActivityCore
import HanlinHostContracts
import HanlinMiniAppCore
import HanlinPlatformContracts

public typealias BoundedToolResultStore = ToolResultStore

public struct ToolResultSlice: Sendable {
    public let text: String
    public let chunk: String
    public let offset: Int
    public let sliceLength: Int
    public let totalLength: Int
    public let totalBytes: Int
    public let hasMore: Bool
    public init(chunk: String, offset: Int, totalBytes: Int, hasMore: Bool) {
        self.text = chunk; self.chunk = chunk; self.offset = offset
        self.sliceLength = chunk.utf8.count; self.totalLength = totalBytes
        self.totalBytes = totalBytes; self.hasMore = hasMore
    }
}

/// The original disk-backed result index. Typed artifacts extend its existing ref_.json
/// entries; Host files remain in their original service and are never copied into this store.
/// Retention is unbounded unless a caller explicitly selects a budget or removes a version.
public final class ToolResultStore: @unchecked Sendable {
    private struct Record: Codable {
        let referenceID: String
        let byteCount: Int
        let mimeType: String
        let createdAt: Date
        let metadata: [String: String]
        let artifact: HanlinAgentArtifactDescriptor?
        var isRemoved: Bool { artifact?.removedAt != nil }
        var hasPayload: Bool { !isRemoved && artifact?.source.kind != .hostFile }
        var storedBytes: Int { hasPayload ? byteCount : 0 }
    }

    public static let defaultReadLimit = 4096
    public static let maxReadLimit = Int.max
    public let directory: URL
    public let workspaceIdentity: HanlinAgentWorkspaceIdentity?
    private let scopedRoot: URL?
    public let maxEntries: Int?
    public let maxTotalBytes: Int?
    private let lock = NSLock()
    private var entries: [String: Record] = [:]
    private var totalBytes = 0
    private var storageError: String?

    public var lastStorageError: String? {
        lock.lock(); defer { lock.unlock() }
        return storageError
    }
    public var currentTotalBytes: Int {
        (try? withIndex { totalBytes }) ?? 0
    }

    public convenience init(maxEntries: Int? = nil, maxTotalBytes: Int? = nil, directory: URL? = nil) {
        self.init(maxEntries: maxEntries, maxTotalBytes: maxTotalBytes, directory: directory,
                  scopedRoot: nil, workspace: nil)
    }
    private init(maxEntries: Int?, maxTotalBytes: Int?, directory: URL?,
                 scopedRoot: URL?, workspace: HanlinAgentWorkspaceIdentity?) {
        self.scopedRoot = scopedRoot; self.workspaceIdentity = workspace
        self.maxEntries = maxEntries; self.maxTotalBytes = maxTotalBytes
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        self.directory = directory ?? base.appending(path: "Hanlin/ToolResults/\(UUID().uuidString)", directoryHint: .isDirectory)
        do {
            try HanlinStoreFileAccess.withExclusiveAccess {
                try validateScopedDirectory()
                try FileManager.default.createDirectory(at: self.directory, withIntermediateDirectories: true)
                try validateScopedDirectory()
                try reloadIndex()
            }
        } catch { storageError = error.localizedDescription }
    }
    public convenience init(workspace: HanlinAgentWorkspaceIdentity,
                            maxEntries: Int? = nil, maxTotalBytes: Int? = nil) {
        let base = workspace.isTemporary ? FileManager.default.temporaryDirectory
            : FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
        let root = base.standardizedFileURL.resolvingSymlinksInPath()
        self.init(maxEntries: maxEntries, maxTotalBytes: maxTotalBytes,
            directory: root.appending(path: "Hanlin/ToolResults/Scoped/\(workspace.storageIdentifier)",
                                      directoryHint: .isDirectory), scopedRoot: root, workspace: workspace)
    }
    public convenience init(maxStoredBytes: Int) {
        self.init(maxEntries: nil, maxTotalBytes: maxStoredBytes)
    }

    /// All instances of this original store use the existing process-wide file-store
    /// critical section. Version/CAS checks reload the actual index before mutation.
    private func withIndex<T>(_ operation: () throws -> T) throws -> T {
        lock.lock(); defer { lock.unlock() }
        do {
            let value = try HanlinStoreFileAccess.withExclusiveAccess {
                try validateScopedDirectory()
                try reloadIndex()
                return try operation()
            }
            storageError = nil
            return value
        } catch {
            storageError = error.localizedDescription
            throw error
        }
    }

    private func reloadIndex() throws {
        var loaded: [String: Record] = [:], bytes = 0
        var versions = Set<String>()
        for file in try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            where file.pathExtension == "json" {
            try validateScopedFile(file)
            let record = try JSONDecoder().decode(Record.self, from: Data(contentsOf: file))
            guard Self.validReference(record.referenceID), record.byteCount >= 0,
                  file.deletingPathExtension().lastPathComponent == record.referenceID else { throw HanlinHostError.invalidRecord }
            if let artifact = record.artifact {
                try artifact.validate()
                guard let workspaceIdentity, artifact.owner.isSameWorkspace(as: workspaceIdentity),
                      artifact.referenceID == record.referenceID, artifact.byteCount == record.byteCount,
                      artifact.mimeType == record.mimeType,
                      versions.insert(artifact.id.uuidString + ":" + String(artifact.version)).inserted else {
                    throw HanlinHostError.invalidRecord
                }
            }
            if record.hasPayload {
                let payload = payloadURL(record.referenceID)
                if FileManager.default.fileExists(atPath: payload.path) { try validateScopedFile(payload) }
                else if record.artifact == nil { continue }
                // A missing artifact payload remains a recorded missing version. It must
                // never erase a canonical native effect receipt or authorize replay.
            }
            let sum = bytes.addingReportingOverflow(record.storedBytes)
            guard !sum.overflow else { throw HanlinHostError.storageLimitExceeded }
            bytes = sum.partialValue; loaded[record.referenceID] = record
        }
        entries = loaded; totalBytes = bytes
    }

    private func validateScopedDirectory() throws {
        guard let scopedRoot else { return }
        let rootParts = scopedRoot.standardizedFileURL.pathComponents
        let parts = directory.standardizedFileURL.pathComponents
        guard parts.starts(with: rootParts), parts.count > rootParts.count else { throw CocoaError(.fileReadNoPermission) }
        var candidate = scopedRoot
        for part in parts.dropFirst(rootParts.count) {
            candidate.append(path: part)
            if let attributes = try? FileManager.default.attributesOfItem(atPath: candidate.path),
               attributes[.type] as? FileAttributeType == .typeSymbolicLink { throw CocoaError(.fileReadNoPermission) }
        }
    }
    private func validateScopedFile(_ url: URL) throws {
        guard scopedRoot != nil else { return }
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        guard attributes[.type] as? FileAttributeType == .typeRegular else { throw CocoaError(.fileReadNoPermission) }
    }
    private static func validReference(_ value: String) -> Bool {
        value.hasPrefix("ref_") && value.count == 36
            && value.dropFirst(4).allSatisfy { "0123456789abcdef".contains($0) }
    }
    private static func newReference() -> String {
        "ref_" + UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
    }
    private func payloadURL(_ reference: String) -> URL { directory.appending(path: reference + ".payload") }
    private func metadataURL(_ reference: String) -> URL { directory.appending(path: reference + ".json") }

    private func nextVersion(id: UUID?, expectedLatestVersion: UInt64?) throws -> (UUID, UInt64) {
        guard let id else {
            guard expectedLatestVersion == nil else { throw HanlinHostError.invalidArguments }
            return (UUID(), 1)
        }
        let versions = entries.values.compactMap(\.artifact).filter { $0.id == id }.map(\.version)
        guard let latest = versions.max(), expectedLatestVersion == latest, latest < UInt64.max else {
            throw HanlinHostError.storeConflict
        }
        return (id, latest + 1)
    }
    private func requireDependencies(_ dependencies: [HanlinAgentArtifactDescriptor.VersionReference]) throws {
        for dependency in dependencies {
            guard entries.values.contains(where: {
                $0.artifact?.versionReference == dependency
            }) else { throw HanlinHostError.invalidRecord }
        }
    }

    private func persistNew(_ record: Record, data: Data?) throws {
        guard entries[record.referenceID] == nil else { throw HanlinHostError.duplicateInvocation }
        if let maximum = maxTotalBytes, record.storedBytes > maximum { throw HanlinHostError.storageLimitExceeded }
        if let maximum = maxEntries, maximum < 1 { throw HanlinHostError.storageLimitExceeded }
        let sum = totalBytes.addingReportingOverflow(record.storedBytes)
        guard !sum.overflow else { throw HanlinHostError.storageLimitExceeded }
        let active = entries.values.filter { !$0.isRemoved }
        var projectedBytes = sum.partialValue, projectedCount = active.count + 1
        var eligible = active.filter { $0.artifact == nil || $0.artifact?.retention.kind == .cache }
            .sorted { $0.createdAt > $1.createdAt }
        var evictions: [Record] = []
        while (maxEntries.map { projectedCount > $0 } ?? false)
            || (maxTotalBytes.map { projectedBytes > $0 } ?? false) {
            // A user's optional budget never silently discards durable artifacts.
            guard let oldest = eligible.popLast() else { throw HanlinHostError.storageLimitExceeded }
            evictions.append(oldest); projectedCount -= 1; projectedBytes -= oldest.storedBytes
        }
        if let data { try data.write(to: payloadURL(record.referenceID), options: .atomic) }
        do { try JSONEncoder().encode(record).write(to: metadataURL(record.referenceID), options: .atomic) }
        catch {
            if data != nil { try? FileManager.default.removeItem(at: payloadURL(record.referenceID)) }
            throw error
        }
        for old in evictions { try removeRecord(old) }
        entries[record.referenceID] = record; totalBytes += record.storedBytes
    }
    private func removeRecord(_ record: Record) throws {
        if let artifact = record.artifact {
            if artifact.removedAt == nil {
                guard artifact.metadataRevision < UInt64.max else { throw HanlinHostError.storeConflict }
                let now = Date()
                let tombstone = HanlinAgentArtifactDescriptor(id: artifact.id, version: artifact.version,
                    metadataRevision: artifact.metadataRevision + 1, referenceID: artifact.referenceID,
                    owner: artifact.owner, title: artifact.title, mimeType: artifact.mimeType,
                    byteCount: artifact.byteCount, sha256: artifact.sha256, createdAt: artifact.createdAt,
                    updatedAt: now, source: artifact.source, provenance: artifact.provenance,
                    dependencies: artifact.dependencies, retention: artifact.retention, removedAt: now)
                let next = Record(referenceID: record.referenceID, byteCount: record.byteCount,
                    mimeType: record.mimeType, createdAt: record.createdAt, metadata: record.metadata, artifact: tombstone)
                try JSONEncoder().encode(next).write(to: metadataURL(record.referenceID), options: .atomic)
                entries[record.referenceID] = next; totalBytes -= record.storedBytes
            }
            // Preserve the immutable version/provenance tombstone even if payload deletion
            // fails. A later explicit cleanup may finish only this owned-payload removal.
            if artifact.source.kind == .toolResult, FileManager.default.fileExists(atPath: payloadURL(record.referenceID).path) {
                try FileManager.default.removeItem(at: payloadURL(record.referenceID))
            }
        } else {
            try FileManager.default.removeItem(at: metadataURL(record.referenceID))
            if FileManager.default.fileExists(atPath: payloadURL(record.referenceID).path) {
                try FileManager.default.removeItem(at: payloadURL(record.referenceID))
            }
            entries.removeValue(forKey: record.referenceID); totalBytes -= record.storedBytes
        }
    }

    @discardableResult
    public func store(_ payload: String, mimeType: String = "text/plain", metadata: [String: String] = [:],
                      provenance: HanlinAgentArtifactDescriptor.Provenance = .init()) -> String? {
        try? withIndex {
            let data = Data(payload.utf8), reference = Self.newReference(), now = Date()
            let artifact = workspaceIdentity.map { owner in
                HanlinAgentArtifactDescriptor(id: UUID(), version: 1, referenceID: reference, owner: owner,
                    title: metadata["title"] ?? metadata["tool"] ?? "Tool result", mimeType: mimeType,
                    byteCount: data.count, sha256: Self.hash(data), createdAt: now, updatedAt: now,
                    source: .toolResult(reference), provenance: provenance)
            }
            try artifact?.validate()
            try persistNew(.init(referenceID: reference, byteCount: data.count, mimeType: mimeType,
                createdAt: now, metadata: metadata, artifact: artifact), data: data)
            return reference
        }
    }
    @discardableResult
    public func store(payload: String, mimeType: String = "text/plain", metadata: [String: String] = [:]) -> String? {
        store(payload, mimeType: mimeType, metadata: metadata)
    }

    public func storeArtifact(_ data: Data, title: String, mimeType: String,
                              artifactID: UUID? = nil, expectedLatestVersion: UInt64? = nil,
                              retention: HanlinAgentArtifactDescriptor.Retention = .durable,
                              dependencies: [HanlinAgentArtifactDescriptor.VersionReference] = [],
                              provenance: HanlinAgentArtifactDescriptor.Provenance = .init()) throws -> HanlinAgentArtifactDescriptor {
        try commitArtifact(data, digest: Self.hash(data), title: title, mimeType: mimeType,
            artifactID: artifactID, expectedLatestVersion: expectedLatestVersion, retention: retention,
            dependencies: dependencies, provenance: provenance)
    }

    #if compiler(>=6.2)
    @concurrent
    #endif
    func storeArtifact(_ data: Data, title: String, mimeType: String,
                       artifactID: UUID? = nil, expectedLatestVersion: UInt64? = nil,
                       retention: HanlinAgentArtifactDescriptor.Retention = .durable,
                       dependencies: [HanlinAgentArtifactDescriptor.VersionReference] = [],
                       provenance: HanlinAgentArtifactDescriptor.Provenance = .init(),
                       validateAuthority: @escaping @Sendable () async throws -> Void) async throws -> HanlinAgentArtifactDescriptor {
        var hasher = SHA256()
        var position = data.startIndex
        while position < data.endIndex {
            try Task.checkCancellation()
            let end = data.index(position, offsetBy: min(65_536, data.distance(from: position, to: data.endIndex)))
            hasher.update(data: data[position..<end]); position = end
        }
        let digest = hasher.finalize().map { String(format: "%02x", $0) }.joined()
        try await validateAuthority()
        try Task.checkCancellation()
        return try commitArtifact(data, digest: digest, title: title, mimeType: mimeType,
            artifactID: artifactID, expectedLatestVersion: expectedLatestVersion, retention: retention,
            dependencies: dependencies, provenance: provenance)
    }

    private func commitArtifact(_ data: Data, digest: String, title: String, mimeType: String,
                                artifactID: UUID?, expectedLatestVersion: UInt64?,
                                retention: HanlinAgentArtifactDescriptor.Retention,
                                dependencies: [HanlinAgentArtifactDescriptor.VersionReference],
                                provenance: HanlinAgentArtifactDescriptor.Provenance) throws -> HanlinAgentArtifactDescriptor {
        try withIndex {
            guard let owner = workspaceIdentity else { throw HanlinHostError.invalidContext }
            let (id, version) = try nextVersion(id: artifactID, expectedLatestVersion: expectedLatestVersion)
            try requireDependencies(dependencies)
            let reference = Self.newReference(), now = Date()
            let artifact = HanlinAgentArtifactDescriptor(id: id, version: version, referenceID: reference,
                owner: owner, title: title, mimeType: mimeType, byteCount: data.count, sha256: digest,
                createdAt: now, updatedAt: now, source: .toolResult(reference), provenance: provenance,
                dependencies: dependencies, retention: retention)
            try artifact.validate()
            try persistNew(.init(referenceID: reference, byteCount: data.count, mimeType: mimeType,
                createdAt: now, metadata: [:], artifact: artifact), data: data)
            return artifact
        }
    }

    /// Verify the actual retained file through the original Host service, then register
    /// only its locator. No duplicate payload is created in this index.
    #if compiler(>=6.2)
    @concurrent
    #endif
    public func registerRetainedFile(_ file: NativeUIFileReference, context: HanlinHostCallContext,
                                     title: String? = nil, artifactID: UUID? = nil,
                                     expectedLatestVersion: UInt64? = nil,
                                     retention: HanlinAgentArtifactDescriptor.Retention = .durable,
                                     dependencies: [HanlinAgentArtifactDescriptor.VersionReference] = [],
                                     provenance: HanlinAgentArtifactDescriptor.Provenance = .init(),
                                     validateAuthority: @escaping @Sendable () async throws -> Void = {}) async throws -> HanlinAgentArtifactDescriptor {
        let url = try await retainedFileURL(file, context: context)
        let fingerprint = try Self.fingerprint(url)
        guard fingerprint.bytes == file.byteCount, fingerprint.sha256 == file.sha256 else { throw HanlinHostError.resultMismatch }
        try await validateAuthority()
        try Task.checkCancellation()
        return try withIndex {
            guard let owner = workspaceIdentity else { throw HanlinHostError.invalidContext }
            if artifactID == nil, expectedLatestVersion == nil,
               let existing = entries.values.compactMap(\.artifact).first(where: {
                   guard $0.removedAt == nil, let original = $0.source.file else { return false }
                   return original.scope == file.scope && original.area == file.area
                       && original.virtualPath.utf8.elementsEqual(file.virtualPath.utf8)
                       && original.sha256 == file.sha256 && original.byteCount == file.byteCount
                       && original.agentWorkspace?.isSameWorkspace(as: owner) == true
               }) { return existing }
            let (id, version) = try nextVersion(id: artifactID, expectedLatestVersion: expectedLatestVersion)
            try requireDependencies(dependencies)
            let reference = Self.newReference(), now = Date()
            let artifact = HanlinAgentArtifactDescriptor(id: id, version: version, referenceID: reference,
                owner: owner, title: title ?? file.fileName, mimeType: file.mimeType, byteCount: file.byteCount,
                sha256: file.sha256, createdAt: now, updatedAt: now, source: .hostFile(file),
                provenance: provenance, dependencies: dependencies, retention: retention)
            try artifact.validate()
            try persistNew(.init(referenceID: reference, byteCount: file.byteCount, mimeType: file.mimeType,
                createdAt: now, metadata: [:], artifact: artifact), data: nil)
            return artifact
        }
    }

    public func artifacts(includeAllVersions: Bool = true, includeRemoved: Bool = false) throws -> [HanlinAgentArtifactDescriptor] {
        try withIndex {
            let all = entries.values.compactMap(\.artifact).filter { includeRemoved || $0.removedAt == nil }
            let selected = includeAllVersions ? all : Dictionary(grouping: all, by: \.id).values.compactMap {
                $0.max { $0.version < $1.version }
            }
            return selected.sorted {
                $0.updatedAt == $1.updatedAt ? $0.referenceID < $1.referenceID : $0.updatedAt > $1.updatedAt
            }
        }
    }
    public func artifact(reference: String) throws -> HanlinAgentArtifactDescriptor? {
        try withIndex {
            guard Self.validReference(reference) else { throw HanlinHostError.invalidArguments }
            return entries[reference]?.artifact
        }
    }

    public func updateArtifact(reference: String, expectedMetadataRevision: UInt64, title: String? = nil,
                               retention: HanlinAgentArtifactDescriptor.Retention? = nil) throws -> HanlinAgentArtifactDescriptor {
        try withIndex {
            guard let record = entries[reference], let old = record.artifact,
                  old.removedAt == nil, old.metadataRevision == expectedMetadataRevision, old.metadataRevision < UInt64.max else {
                throw HanlinHostError.storeConflict
            }
            let updated = HanlinAgentArtifactDescriptor(id: old.id, version: old.version,
                metadataRevision: old.metadataRevision + 1, referenceID: old.referenceID, owner: old.owner,
                title: title ?? old.title, mimeType: old.mimeType, byteCount: old.byteCount, sha256: old.sha256,
                createdAt: old.createdAt, updatedAt: .now, source: old.source, provenance: old.provenance,
                dependencies: old.dependencies, retention: retention ?? old.retention)
            try updated.validate()
            let next = Record(referenceID: record.referenceID, byteCount: record.byteCount,
                mimeType: record.mimeType, createdAt: record.createdAt, metadata: record.metadata, artifact: updated)
            try JSONEncoder().encode(next).write(to: metadataURL(reference), options: .atomic)
            entries[reference] = next
            return updated
        }
    }

    /// Explicit removal retires discoverability and its own payload while retaining a
    /// monotonic version tombstone in the SAME original index. Referenced native files
    /// and original canonical run/effect receipts are preserved.
    public func removeArtifact(reference: String, expectedMetadataRevision: UInt64) throws {
        try withIndex {
            guard let record = entries[reference], let artifact = record.artifact,
                  artifact.metadataRevision == expectedMetadataRevision else { throw HanlinHostError.storeConflict }
            try removeRecord(record)
        }
    }
    public func cleanUpExpiredCache(at now: Date = .now) throws -> [String] {
        try withIndex {
            let expired = entries.values.filter { !$0.isRemoved && $0.artifact?.retention.canCleanUp(at: now) == true }
            for record in expired { try removeRecord(record) }
            return expired.map(\.referenceID)
        }
    }

    public func read(reference: String, offset: Int = 0, limit: Int = defaultReadLimit) -> ToolResultSlice? {
        try? withIndex {
            guard Self.validReference(reference), let record = entries[reference], record.hasPayload,
                  offset >= 0, limit > 0 else { throw HanlinHostError.invalidArguments }
            try validateScopedFile(payloadURL(reference))
            if offset >= record.byteCount { return .init(chunk: "", offset: offset, totalBytes: record.byteCount, hasMore: false) }
            let handle = try FileHandle(forReadingFrom: payloadURL(reference))
            defer { try? handle.close() }
            try handle.seek(toOffset: UInt64(offset))
            let remaining = record.byteCount - offset, requested = min(limit, remaining)
            let count = requested + min(4, remaining - requested)
            let data = try handle.read(upToCount: count) ?? Data()
            var start = 0
            while start < data.count && (data[start] & 0xC0) == 0x80 { start += 1 }
            var end = start + min(requested, data.count - start)
            while end > start && end < data.count && (data[end] & 0xC0) == 0x80 { end -= 1 }
            if end == start {
                end = min(start + 1, data.count)
                while end < data.count && (data[end] & 0xC0) == 0x80 { end += 1 }
            }
            guard let text = String(data: data[start..<end], encoding: .utf8) else { throw HanlinHostError.invalidRecord }
            return .init(chunk: text, offset: offset + start, totalBytes: record.byteCount,
                         hasMore: offset + end < record.byteCount)
        }
    }
    public func fullPayload(for reference: String) -> String? {
        try? withIndex {
            guard Self.validReference(reference), let record = entries[reference], record.hasPayload else {
                throw HanlinHostError.invalidArguments
            }
            try validateScopedFile(payloadURL(reference))
            let data = try Data(contentsOf: payloadURL(reference))
            if let artifact = record.artifact {
                guard data.count == artifact.byteCount, Self.hash(data) == artifact.sha256 else { throw HanlinHostError.resultMismatch }
            }
            guard let text = String(data: data, encoding: .utf8) else { throw HanlinHostError.invalidRecord }
            return text
        }
    }

    #if compiler(>=6.2)
    @concurrent
    #endif
    public func readArtifact(reference: String, offset: Int = 0, limit: Int = 65_536,
                             context: HanlinHostCallContext) async throws -> HanlinAgentArtifactDataSlice {
        guard offset >= 0, limit > 0 else { throw HanlinHostError.invalidArguments }
        let verified = try await verifiedArtifactFile(reference: reference, context: context)
        let artifact = verified.artifact, handle = verified.handle
        defer { try? handle.close() }
        guard offset < artifact.byteCount else {
            return .init(data: Data(), offset: offset, totalBytes: artifact.byteCount)
        }
        try handle.seek(toOffset: UInt64(offset))
        let bytes = try handle.read(upToCount: min(limit, artifact.byteCount - offset)) ?? Data()
        return .init(data: bytes, offset: offset, totalBytes: artifact.byteCount)
    }

    /// Pull-driven streaming holds one original file handle and reads only when the
    /// consumer asks for the next chunk. There is no accumulating producer queue.
    #if compiler(>=6.2)
    @concurrent
    #endif
    public func streamArtifact(reference: String, chunkSize: Int = 65_536,
                               context: HanlinHostCallContext,
                               validateAuthority: @escaping @Sendable () async throws -> Void = {}) async throws -> AsyncThrowingStream<Data, Error> {
        guard chunkSize > 0 else { throw HanlinHostError.invalidArguments }
        let verified = try await verifiedArtifactFile(reference: reference, context: context)
        let reader = ArtifactReader(handle: verified.handle, byteCount: verified.artifact.byteCount, chunkSize: chunkSize)
        return AsyncThrowingStream(unfolding: {
            try await validateAuthority()
            try Task.checkCancellation()
            let bytes = try await reader.next()
            try await validateAuthority()
            return bytes
        })
    }

    private func verifiedArtifactFile(reference: String, context: HanlinHostCallContext) async throws
        -> (handle: FileHandle, artifact: HanlinAgentArtifactDescriptor) {
        guard let owner = workspaceIdentity, context.agentWorkspace?.isSameWorkspace(as: owner) == true,
              case .agent = context.storageScope else { throw HanlinHostError.denied }
        guard let artifact = try artifact(reference: reference), artifact.removedAt == nil else { throw HanlinHostError.invalidRecord }
        let url: URL
        switch artifact.source.kind {
        case .toolResult:
            url = try withIndex {
                try validateScopedFile(payloadURL(reference))
                return payloadURL(reference)
            }
        case .hostFile:
            guard let file = artifact.source.file else { throw HanlinHostError.invalidRecord }
            url = try await retainedFileURL(file, context: context)
        }
        let handle = try FileHandle(forReadingFrom: url)
        do {
            let actual = try Self.fingerprint(handle)
            guard actual.bytes == artifact.byteCount, actual.sha256 == artifact.sha256 else { throw HanlinHostError.resultMismatch }
            try handle.seek(toOffset: 0)
            return (handle, artifact)
        } catch {
            try? handle.close()
            throw error
        }
    }

    private func retainedFileURL(_ file: NativeUIFileReference, context: HanlinHostCallContext) async throws -> URL {
        guard let owner = workspaceIdentity, context.agentWorkspace?.isSameWorkspace(as: owner) == true,
              file.agentWorkspace?.isSameWorkspace(as: owner) == true,
              file.scope == .agent, case .agent = context.storageScope,
              let area = HanlinMiniAppDataArea(rawValue: file.area.rawValue) else { throw HanlinHostError.denied }
        try await HanlinHostServicesBroker.shared.requireCapability("files", context: context)
        return try await HanlinFileService.physicalURL(for: file.virtualPath, area: area, scope: .agent, context: context)
    }

    private static func hash(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
    private static func fingerprint(_ url: URL) throws -> (bytes: Int, sha256: String) {
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        guard attributes[.type] as? FileAttributeType == .typeRegular else { throw HanlinHostError.invalidRecord }
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        return try fingerprint(handle)
    }

    private static func fingerprint(_ handle: FileHandle) throws -> (bytes: Int, sha256: String) {
        try handle.seek(toOffset: 0)
        var hasher = SHA256(), count = 0
        while let bytes = try handle.read(upToCount: 65_536), !bytes.isEmpty {
            try Task.checkCancellation()
            let sum = count.addingReportingOverflow(bytes.count)
            guard !sum.overflow else { throw HanlinHostError.storageLimitExceeded }
            count = sum.partialValue; hasher.update(data: bytes)
        }
        return (count, hasher.finalize().map { String(format: "%02x", $0) }.joined())
    }

    public func clear() {
        _ = try? withIndex {
            for record in Array(entries.values) { try removeRecord(record) }
        }
    }

    private final class ArtifactReader: @unchecked Sendable {
        private let handle: FileHandle
        private let lock = NSLock()
        private let chunkSize: Int
        private var remaining: Int
        init(handle: FileHandle, byteCount: Int, chunkSize: Int) {
            self.handle = handle; remaining = byteCount; self.chunkSize = chunkSize
        }
        deinit { try? handle.close() }
        #if compiler(>=6.2)
        @concurrent
        #endif
        func next() async throws -> Data? { try readNext() }
        private func readNext() throws -> Data? {
            lock.lock(); defer { lock.unlock() }
            guard remaining > 0 else { return nil }
            guard let data = try handle.read(upToCount: min(chunkSize, remaining)), !data.isEmpty else {
                throw HanlinHostError.resultMismatch
            }
            remaining -= data.count
            return data
        }
    }
}
