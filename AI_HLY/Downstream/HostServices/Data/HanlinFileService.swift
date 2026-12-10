import Foundation
import CryptoKit
import Darwin
import HanlinPlatformContracts
import HanlinMiniAppCore

struct HanlinFilePublicationReceipt: Sendable {
    let byteCount: Int
    let sha256: String
    /// Directory fsync succeeded after atomic publication. False still means published.
    let publicationDurable: Bool
}

/// Additional file service utilities for Mini App engines.
/// The primary file operations are on `HanlinHostServicesBroker`; this
/// provides path validation and physical URL resolution helpers.
enum HanlinFileService {


    // MARK: - Streamed atomic publication

    /// Writes bounded chunks to a private staging file in the original authorized
    /// directory. The destination is published atomically and is never overwritten.
    /// A returned receipt means publication happened; later cancellation/directory-sync
    /// failures cannot turn that acknowledgment into a request to repeat the operation.
    #if compiler(>=6.2)
    @concurrent
    #endif
    nonisolated static func writeStream(
        _ chunks: AsyncThrowingStream<Data, Error>,
        virtualPath: String,
        area: HanlinMiniAppDataArea,
        context: HanlinHostCallContext,
        expectedByteCount: Int? = nil,
        expectedSHA256: String? = nil,
        validateAuthority: @escaping @Sendable () async throws -> Void = {}
    ) async throws -> HanlinFilePublicationReceipt {
        guard expectedByteCount.map({ $0 >= 0 }) ?? true,
              expectedSHA256.map({ $0.count == 64 && $0.allSatisfy { "0123456789abcdef".contains($0) } }) ?? true else {
            throw HanlinHostServiceError.invalidRequest("Invalid expected file fingerprint.")
        }
        try await HanlinHostServicesBroker.shared.requireCapability("files", context: context)
        try await validateAuthority()
        try Task.checkCancellation()
        let url = try await physicalURL(for: virtualPath, area: area, scope: context.storageScope, context: context)
        let scopedAgent: Bool
        if case .agent = context.storageScope { scopedAgent = context.agentWorkspace != nil }
        else { scopedAgent = false }
        let directory = try openPublicationDirectory(fileURL: url, virtualPath: virtualPath,
            create: true, strictBase: scopedAgent)
        defer { _ = Darwin.close(directory) }
        let temporaryName = ".hanlin-write-" + UUID().uuidString.lowercased()
        let descriptor = temporaryName.withCString {
            Darwin.openat(directory, $0, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, mode_t(0o600))
        }
        guard descriptor >= 0 else { throw posixError() }
        let file = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        defer {
            try? file.close()
            _ = temporaryName.withCString { Darwin.unlinkat(directory, $0, 0) }
        }
        var hasher = SHA256(), byteCount = 0
        for try await chunk in chunks {
            try Task.checkCancellation()
            try await validateAuthority()
            guard !chunk.isEmpty else { continue }
            let total = byteCount.addingReportingOverflow(chunk.count)
            guard !total.overflow, expectedByteCount.map({ total.partialValue <= $0 }) ?? true else {
                throw HanlinHostServiceError.invalidRequest("The stream exceeds the declared source length.")
            }
            try file.write(contentsOf: chunk)
            hasher.update(data: chunk); byteCount = total.partialValue
        }
        try Task.checkCancellation()
        let sha256 = hasher.finalize().map { String(format: "%02x", $0) }.joined()
        guard expectedByteCount.map({ byteCount == $0 }) ?? true,
              expectedSHA256.map({ sha256 == $0 }) ?? true else {
            throw HanlinHostServiceError.invalidRequest("The stream does not match the original source fingerprint.")
        }
        try file.synchronize()
        // Resolve again under the original policy, then compare the open directory to
        // a fresh no-symlink traversal. A replaced owner/path cannot choose a new target.
        let currentURL = try await physicalURL(for: virtualPath, area: area, scope: context.storageScope, context: context)
        guard currentURL == url else { throw HanlinHostServiceError.pathOutOfScope(virtualPath) }
        try await validateAuthority()
        try Task.checkCancellation()
        let currentDirectory = try openPublicationDirectory(fileURL: currentURL, virtualPath: virtualPath,
            create: false, strictBase: scopedAgent)
        defer { _ = Darwin.close(currentDirectory) }
        try requireSameFile(directory, currentDirectory, path: virtualPath)
        var staged = stat(), named = stat()
        guard Darwin.fstat(descriptor, &staged) == 0,
              temporaryName.withCString({ Darwin.fstatat(directory, $0, &named, AT_SYMLINK_NOFOLLOW) }) == 0,
              staged.st_dev == named.st_dev, staged.st_ino == named.st_ino,
              (named.st_mode & S_IFMT) == S_IFREG else {
            throw HanlinHostServiceError.pathOutOfScope(virtualPath)
        }
        try Task.checkCancellation()
        let leaf = url.lastPathComponent
        let published = temporaryName.withCString { source in
            leaf.withCString { target in Darwin.linkat(directory, source, directory, target, 0) }
        }
        guard published == 0 else { throw posixError() }
        // Atomic link publication is the effect boundary. Do not throw below it.
        _ = temporaryName.withCString { Darwin.unlinkat(directory, $0, 0) }
        let durable = Darwin.fsync(directory) == 0
        return .init(byteCount: byteCount, sha256: sha256, publicationDurable: durable)
    }

    /// Opens the already-authorized base, then each relative directory by descriptor.
    /// Only the original base may resolve normal OS aliases; virtual components never
    /// follow symlinks, including dangling links and paths replaced during a write.
    nonisolated private static func openPublicationDirectory(fileURL: URL, virtualPath: String,
                                                              create: Bool, strictBase: Bool) throws -> Int32 {
        let parts = virtualPath.utf8.split(separator: 0x2F, omittingEmptySubsequences: true)
            .map { String(decoding: $0, as: UTF8.self) }
        guard !parts.isEmpty else { throw HanlinHostServiceError.pathOutOfScope(virtualPath) }
        var base = fileURL
        for _ in parts { base.deleteLastPathComponent() }
        // Scoped agent bases already have a canonical OS root from physicalURL.
        // Walk every ancestor without following links so a namespace swap cannot
        // be hidden by resolvingSymlinksInPath. Legacy bases retain their OS aliases.
        let canonicalBase = strictBase ? base.standardizedFileURL : base.standardizedFileURL.resolvingSymlinksInPath()
        var descriptor = Darwin.open("/", O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard descriptor >= 0 else { throw posixError() }
        do {
            for part in canonicalBase.pathComponents.dropFirst() {
                let child = part.withCString { Darwin.openat(descriptor, $0, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC) }
                guard child >= 0 else { throw posixError() }
                _ = Darwin.close(descriptor); descriptor = child
            }
            for part in parts.dropLast() {
                if create {
                    let result = part.withCString { Darwin.mkdirat(descriptor, $0, mode_t(0o700)) }
                    guard result == 0 || errno == EEXIST else { throw posixError() }
                }
                let child = part.withCString { Darwin.openat(descriptor, $0, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC) }
                guard child >= 0 else { throw posixError() }
                _ = Darwin.close(descriptor); descriptor = child
            }
            return descriptor
        } catch {
            _ = Darwin.close(descriptor)
            throw error
        }
    }

    nonisolated private static func requireSameFile(_ first: Int32, _ second: Int32, path: String) throws {
        var a = stat(), b = stat()
        guard Darwin.fstat(first, &a) == 0, Darwin.fstat(second, &b) == 0,
              a.st_dev == b.st_dev, a.st_ino == b.st_ino,
              (a.st_mode & S_IFMT) == S_IFDIR, (b.st_mode & S_IFMT) == S_IFDIR else {
            throw HanlinHostServiceError.pathOutOfScope(path)
        }
    }

    nonisolated private static func posixError() -> NSError {
        NSError(domain: NSPOSIXErrorDomain, code: Int(errno))
    }


    /// Opens a native importer URL while its security-scoped grant is held for the
    /// entire transfer. Only the existing stream writer publishes destination bytes.
    #if compiler(>=6.2)
    @concurrent
    #endif
    nonisolated static func importFile(
        _ source: URL, virtualPath: String, area: HanlinMiniAppDataArea,
        context: HanlinHostCallContext,
        admitSourceByteCount: @escaping @Sendable (Int) async throws -> Void = { _ in },
        validateAuthority: @escaping @Sendable () async throws -> Void = {}
    ) async throws -> HanlinFilePublicationReceipt {
        guard source.isFileURL else { throw HanlinHostServiceError.invalidRequest("Choose a local document URL.") }
        try await validateAuthority()
        try Task.checkCancellation()
        let scoped = source.startAccessingSecurityScopedResource()
        defer { if scoped { source.stopAccessingSecurityScopedResource() } }
        let handle = try coordinatedReadHandle(source)
        defer { try? handle.close() }
        let stamp = try SourceStamp(handle: handle)
        guard stamp.byteCount >= 0, let count = Int(exactly: stamp.byteCount) else {
            throw HanlinHostServiceError.invalidRequest("The selected document is too large for this platform.")
        }
        // The original registry reserves caller-selected physical budgets against the
        // opened coordinated source, before copying any bytes. No product quota here.
        try await admitSourceByteCount(count)
        try await validateAuthority()
        let chunks = try readStream(handle: handle, byteCount: count, chunkSize: 65_536,
            requireUnchangedSource: true, validateAuthority: validateAuthority)
        return try await writeStream(chunks, virtualPath: virtualPath, area: area,
            context: context, expectedByteCount: count, validateAuthority: validateAuthority)
    }

    /// The original store and native importer share one pull-driven file reader.
    /// On successful construction it owns the handle until completion/cancellation.
    nonisolated static func readStream(
        handle: FileHandle, byteCount: Int, chunkSize: Int,
        requireUnchangedSource: Bool = false,
        validateAuthority: @escaping @Sendable () async throws -> Void = {}
    ) throws -> AsyncThrowingStream<Data, Error> {
        guard byteCount >= 0, chunkSize > 0 else { throw HanlinHostServiceError.invalidRequest("Invalid stream range.") }
        let reader = try FileStreamReader(handle: handle, byteCount: byteCount,
            chunkSize: chunkSize, requireUnchangedSource: requireUnchangedSource)
        return AsyncThrowingStream(unfolding: {
            do {
                try await validateAuthority()
                try Task.checkCancellation()
                let bytes = try await reader.next()
                try await validateAuthority()
                return bytes
            } catch {
                reader.close()
                throw error
            }
        })
    }

    /// A descriptor-held original file snapshot. It is internal resource state,
    /// never a serializable grant reconstructed from a reference or model input.
    struct ReadSnapshot: Sendable {
        let url: URL
        let handle: FileHandle
        fileprivate let virtualPath: String
        fileprivate let area: HanlinMiniAppDataArea
        fileprivate let context: HanlinHostCallContext
        fileprivate let stamp: SourceStamp
    }

    #if compiler(>=6.2)
    @concurrent
    #endif
    nonisolated static func openReadSnapshot(
        virtualPath: String, area: HanlinMiniAppDataArea, context: HanlinHostCallContext,
        expectedByteCount: Int, expectedSHA256: String,
        validateAuthority: @escaping @Sendable () async throws -> Void = {}
    ) async throws -> ReadSnapshot {
        guard expectedByteCount >= 0 else { throw HanlinHostServiceError.invalidRequest("Invalid file length.") }
        try await HanlinHostServicesBroker.shared.requireCapability("files", context: context)
        try await validateAuthority()
        try Task.checkCancellation()
        let url = try await physicalURL(for: virtualPath, area: area, scope: context.storageScope, context: context)
        let handle = try openReadHandle(url: url, virtualPath: virtualPath, context: context)
        do {
            let stamp = try SourceStamp(handle: handle)
            guard stamp.byteCount == Int64(expectedByteCount) else {
                throw HanlinHostServiceError.invalidRequest("Attachment length changed after registration.")
            }
            var hasher = SHA256(), count = 0
            while let bytes = try handle.read(upToCount: 65_536), !bytes.isEmpty {
                try Task.checkCancellation()
                try await validateAuthority()
                let next = count.addingReportingOverflow(bytes.count)
                guard !next.overflow, next.partialValue <= expectedByteCount else {
                    throw HanlinHostServiceError.invalidRequest("Attachment changed while reading.")
                }
                count = next.partialValue; hasher.update(data: bytes)
            }
            guard count == expectedByteCount,
                  hasher.finalize().map({ String(format: "%02x", $0) }).joined() == expectedSHA256,
                  try SourceStamp(handle: handle) == stamp else {
                throw HanlinHostServiceError.invalidRequest("Attachment fingerprint changed after registration.")
            }
            try handle.seek(toOffset: 0)
            let snapshot = ReadSnapshot(url: url, handle: handle, virtualPath: virtualPath,
                area: area, context: context, stamp: stamp)
            try await requireReadSnapshotCurrent(snapshot)
            try await validateAuthority()
            try Task.checkCancellation()
            return snapshot
        } catch { try? handle.close(); throw error }
    }

    #if compiler(>=6.2)
    @concurrent
    #endif
    nonisolated static func requireReadSnapshotCurrent(_ snapshot: ReadSnapshot) async throws {
        let url = try await physicalURL(for: snapshot.virtualPath, area: snapshot.area,
            scope: snapshot.context.storageScope, context: snapshot.context)
        guard url == snapshot.url, try SourceStamp(handle: snapshot.handle) == snapshot.stamp else {
            throw HanlinHostServiceError.pathOutOfScope(snapshot.virtualPath)
        }
        let current = try openReadHandle(url: url, virtualPath: snapshot.virtualPath, context: snapshot.context)
        defer { try? current.close() }
        guard try SourceStamp(handle: current) == snapshot.stamp else {
            throw HanlinHostServiceError.pathOutOfScope(snapshot.virtualPath)
        }
    }

    nonisolated private static func openReadHandle(url: URL, virtualPath: String,
                                                   context: HanlinHostCallContext) throws -> FileHandle {
        let strictBase: Bool
        if case .agent = context.storageScope { strictBase = context.agentWorkspace != nil }
        else { strictBase = false }
        let directory = try openPublicationDirectory(fileURL: url, virtualPath: virtualPath,
            create: false, strictBase: strictBase)
        defer { _ = Darwin.close(directory) }
        let descriptor = url.lastPathComponent.withCString {
            Darwin.openat(directory, $0, O_RDONLY | O_NOFOLLOW | O_CLOEXEC)
        }
        guard descriptor >= 0 else { throw posixError() }
        let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        do { _ = try SourceStamp(handle: handle); return handle }
        catch { try? handle.close(); throw error }
    }

    /// Resource cleanup stays inside the original directory policy and never follows
    /// a replacement symlink. This takes the original stored path, not user input.
    #if compiler(>=6.2)
    @concurrent
    #endif
    nonisolated static func removeOwnedFile(virtualPath: String, area: HanlinMiniAppDataArea,
                                           context: HanlinHostCallContext) async throws {
        try await HanlinHostServicesBroker.shared.requireCapability("files", context: context)
        let url = try await physicalURL(for: virtualPath, area: area, scope: context.storageScope, context: context)
        let strictBase: Bool
        if case .agent = context.storageScope { strictBase = context.agentWorkspace != nil }
        else { strictBase = false }
        let directory: Int32
        do { directory = try openPublicationDirectory(fileURL: url, virtualPath: virtualPath, create: false, strictBase: strictBase) }
        catch let error as NSError where error.domain == NSPOSIXErrorDomain && error.code == Int(ENOENT) { return }
        defer { _ = Darwin.close(directory) }
        var named = stat()
        let status = url.lastPathComponent.withCString { Darwin.fstatat(directory, $0, &named, AT_SYMLINK_NOFOLLOW) }
        if status != 0, errno == ENOENT { return }
        guard status == 0 else { throw posixError() }
        guard (named.st_mode & S_IFMT) == S_IFREG else { throw HanlinHostServiceError.pathOutOfScope(virtualPath) }
        let removed = url.lastPathComponent.withCString { Darwin.unlinkat(directory, $0, 0) }
        guard removed == 0 || errno == ENOENT else { throw posixError() }
    }

    fileprivate struct SourceStamp: Equatable, Sendable {
        let device: Int64
        let inode: UInt64
        let byteCount: Int64
        let modifiedSeconds: Int64
        let modifiedNanoseconds: Int64
        let changedSeconds: Int64
        let changedNanoseconds: Int64
        init(handle: FileHandle) throws {
            var value = stat()
            guard Darwin.fstat(handle.fileDescriptor, &value) == 0 else { throw posixError() }
            guard (value.st_mode & S_IFMT) == S_IFREG else {
                throw HanlinHostServiceError.invalidRequest("Choose a regular file.")
            }
            device = Int64(value.st_dev); inode = UInt64(value.st_ino); byteCount = Int64(value.st_size)
            modifiedSeconds = Int64(value.st_mtimespec.tv_sec); modifiedNanoseconds = Int64(value.st_mtimespec.tv_nsec)
            changedSeconds = Int64(value.st_ctimespec.tv_sec); changedNanoseconds = Int64(value.st_ctimespec.tv_nsec)
        }
    }

    private final class CoordinatedRead: @unchecked Sendable {
        private let lock = NSLock()
        private var result: Result<FileHandle, Error>?
        func set(_ value: Result<FileHandle, Error>) { lock.withLock { result = value } }
        func take() throws -> FileHandle {
            try lock.withLock {
                guard let result else { throw HanlinHostServiceError.invalidRequest("The document provider supplied no readable file.") }
                return try result.get()
            }
        }
    }

    nonisolated private static func coordinatedReadHandle(_ source: URL) throws -> FileHandle {
        let captured = CoordinatedRead()
        var coordinationError: NSError?
        NSFileCoordinator().coordinate(readingItemAt: source, options: .withoutChanges, error: &coordinationError) { url in
            captured.set(Result {
                let descriptor = url.path.withCString { Darwin.open($0, O_RDONLY | O_NOFOLLOW | O_CLOEXEC) }
                guard descriptor >= 0 else { throw posixError() }
                let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
                _ = try SourceStamp(handle: handle)
                return handle
            })
        }
        if let coordinationError { throw coordinationError }
        return try captured.take()
    }

    private final class FileStreamReader: @unchecked Sendable {
        private let handle: FileHandle
        private let lock = NSLock()
        private let chunkSize: Int
        private let originalStamp: SourceStamp?
        private var remaining: Int
        private var closed = false
        init(handle: FileHandle, byteCount: Int, chunkSize: Int, requireUnchangedSource: Bool) throws {
            self.handle = handle; remaining = byteCount; self.chunkSize = chunkSize
            originalStamp = requireUnchangedSource ? try SourceStamp(handle: handle) : nil
        }
        deinit { try? handle.close() }
        #if compiler(>=6.2)
        @concurrent
        #endif
        func next() async throws -> Data? { try readNext() }
        private func readNext() throws -> Data? {
            try lock.withLock {
                guard !closed else { return nil }
                guard remaining > 0 else {
                    if let originalStamp, try SourceStamp(handle: handle) != originalStamp {
                        throw HanlinHostServiceError.invalidRequest("The selected document changed during import.")
                    }
                    try handle.close(); closed = true
                    return nil
                }
                guard let bytes = try handle.read(upToCount: min(chunkSize, remaining)), !bytes.isEmpty else {
                    throw HanlinHostServiceError.invalidRequest("The selected source ended before its declared length.")
                }
                remaining -= bytes.count
                return bytes
            }
        }
        func close() {
            lock.withLock {
                guard !closed else { return }
                try? handle.close(); closed = true
            }
        }
    }

    // MARK: - Path Validation

    /// Validate that a virtual path is safe (no traversal, no symlinks).
    /// Throws `HanlinHostServiceError.pathOutOfScope` if the path is invalid.
    static func validatePath(_ path: String) throws {
        guard !path.isEmpty else {
            throw HanlinHostServiceError.pathOutOfScope("empty path")
        }

        // Reject path traversal
        let components = path.utf8.split(separator: 0x2F, omittingEmptySubsequences: true)
            .map { String(decoding: $0, as: UTF8.self) }
        for component in components {
            if component == ".." || component == "." {
                throw HanlinHostServiceError.pathOutOfScope(path)
            }
        }

        // Reject absolute paths
        if path.utf8.first == 0x2F || path.utf8.first == 0x5C {
            throw HanlinHostServiceError.pathOutOfScope(path)
        }

        // Reject null bytes
        if path.contains("\0") {
            throw HanlinHostServiceError.pathOutOfScope(path)
        }
    }

    // MARK: - Physical URL Resolution

    /// Get the physical URL for a virtual path in a given storage scope.
    static func physicalURL(
        for virtualPath: String,
        area: HanlinMiniAppDataArea,
        scope: HanlinHostStorageScope,
        context: HanlinHostCallContext? = nil
    ) async throws -> URL {
        try validatePath(virtualPath)

        let fm = FileManager.default
        let appSupport = try fm.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )

        let baseDirectory: URL
        switch scope {
        case .app(let appID):
            let dataStore = await MainActor.run {
                HanlinMiniAppHost.shared.dataStore
            }
            let container = try await dataStore.prepareContainer(for: appID)
            baseDirectory = switch area {
            case .data: container.data
            case .documents: container.documents
            case .state: container.state
            case .cache: container.cache
            }

        case .package(let packageID):
            let areaName = area.rawValue.capitalized
            baseDirectory = appSupport
                .appending(path: "HanlinPackages", directoryHint: .isDirectory)
                .appending(path: packageID.rawValue, directoryHint: .isDirectory)
                .appending(path: areaName, directoryHint: .isDirectory)
            try fm.createDirectory(at: baseDirectory, withIntermediateDirectories: true)

        case .agent:
            let areaName = area.rawValue.capitalized
            if let owner = context?.agentWorkspace {
                let storageRoot = owner.isTemporary ? fm.temporaryDirectory : appSupport
                let root = storageRoot.standardizedFileURL.resolvingSymlinksInPath()
                let scoped = root.appending(path: "HanlinAgent/Scoped", directoryHint: .isDirectory)
                    .appending(path: owner.storageIdentifier, directoryHint: .isDirectory)
                    .appending(path: areaName, directoryHint: .isDirectory)
                // Inspect the namespace directories before creating anything through them.
                try rejectSymbolicLinks(from: root, to: scoped)
                try fm.createDirectory(at: scoped, withIntermediateDirectories: true)
                try rejectSymbolicLinks(from: root, to: scoped)
                baseDirectory = scoped
            } else {
                // Legacy callers retain their original policy. A scoped caller never
                // probes or falls back into these unscoped historical files.
                baseDirectory = appSupport
                    .appending(path: "HanlinAgent", directoryHint: .isDirectory)
                    .appending(path: areaName, directoryHint: .isDirectory)
                try fm.createDirectory(at: baseDirectory, withIntermediateDirectories: true)
            }

        case .shared:
            if let context {
                try await HanlinHostServicesBroker.shared.requireCapability("shared-data", context: context)
            }
            let areaName = area.rawValue.capitalized
            baseDirectory = appSupport
                .appending(path: "HanlinShared", directoryHint: .isDirectory)
                .appending(path: areaName, directoryHint: .isDirectory)
            try fm.createDirectory(at: baseDirectory, withIntermediateDirectories: true)

        case .system:
            let areaName = area.rawValue.capitalized
            baseDirectory = appSupport
                .appending(path: "HanlinSystem", directoryHint: .isDirectory)
                .appending(path: areaName, directoryHint: .isDirectory)
            try fm.createDirectory(at: baseDirectory, withIntermediateDirectories: true)
        }

        let resolved = baseDirectory.appending(
            path: virtualPath,
            directoryHint: .notDirectory
        ).standardizedFileURL

        let basePath = baseDirectory.standardizedFileURL.path(percentEncoded: false)
        let resolvedPath = resolved.path(percentEncoded: false)
        let basePrefix = basePath.hasSuffix("/") ? basePath : basePath + "/"
        guard resolvedPath.utf8.elementsEqual(basePath.utf8)
                || resolvedPath.utf8.starts(with: basePrefix.utf8) else {
            throw HanlinHostServiceError.pathOutOfScope(virtualPath)
        }

        var candidate = baseDirectory.standardizedFileURL
        for component in virtualPath.utf8.split(separator: 0x2F, omittingEmptySubsequences: true) {
            candidate.append(path: String(decoding: component, as: UTF8.self))
            guard fm.fileExists(atPath: candidate.path(percentEncoded: false)) else { continue }
            let values = try candidate.resourceValues(forKeys: [.isSymbolicLinkKey])
            if values.isSymbolicLink == true {
                throw HanlinHostServiceError.pathOutOfScope(virtualPath)
            }
        }

        return resolved
    }

    private static func rejectSymbolicLinks(from root: URL, to candidate: URL) throws {
        let rootParts = root.standardizedFileURL.pathComponents
        let parts = candidate.standardizedFileURL.pathComponents
        guard parts.starts(with: rootParts) else { throw HanlinHostServiceError.pathOutOfScope(candidate.path) }
        var current = root
        for part in parts.dropFirst(rootParts.count) {
            current.append(path: part)
            // Query attributes even for a dangling symlink; fileExists follows it.
            if let attributes = try? FileManager.default.attributesOfItem(atPath: current.path),
               attributes[.type] as? FileAttributeType == .typeSymbolicLink {
                throw HanlinHostServiceError.pathOutOfScope(candidate.path)
            }
        }
    }

    /// Backward-compatible helper for appID scope.
    static func physicalURL(
        for virtualPath: String,
        area: HanlinMiniAppDataArea,
        appID: HanlinAppID
    ) async throws -> URL {
        try await physicalURL(for: virtualPath, area: area, scope: .app(appID))
    }
}
