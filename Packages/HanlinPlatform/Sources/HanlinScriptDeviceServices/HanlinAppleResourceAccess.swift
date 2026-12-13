import Foundation

/// A value or file already authorized by the host. This type is not a grant;
/// adapters resolve caller/profile and artifact scope before creating it.
public enum HanlinAppleResourceInput: Sendable {
    case data(Data)
    case fileURL(URL)
}

/// A call-local immutable input snapshot. The owning operation calls cleanup
/// after native parsing/encoding finishes, including cancellation and failure.
struct HanlinAppleResourceSnapshot {
    let input: HanlinAppleResourceInput
    private let temporaryURL: URL?
    #if canImport(Darwin)
    private let lifetime: HanlinAppleResourceSnapshotLifetime?
    #endif

    init(data: Data) {
        input = .data(data); temporaryURL = nil
        #if canImport(Darwin)
        lifetime = nil
        #endif
    }

    init(temporaryURL: URL) {
        input = .fileURL(temporaryURL); self.temporaryURL = temporaryURL
        #if canImport(Darwin)
        lifetime = HanlinAppleResourceSnapshotLifetime(file: temporaryURL)
        #endif
    }

    func cleanup() {
        #if canImport(Darwin)
        lifetime?.cleanup()
        #else
        if let temporaryURL { try? FileManager.default.removeItem(at: temporaryURL) }
        #endif
    }
}

/// Shared coordinated read primitive, not another file service or grant store.
/// File snapshots stay on disk so PDF/ImageIO can parse large inputs lazily.
enum HanlinAppleResourceAccess {
    /// File-only Apple analyzers reuse the same authorized snapshot. Values
    /// become a call-owned temporary file; original URLs retain coordinated IO.
    static func fileSnapshot(_ input: HanlinAppleResourceInput,
                             maximumByteCount: Int? = nil,
                             checkCancellation: () throws -> Void = {}) throws -> HanlinAppleResourceSnapshot {
        let value = try snapshot(input, maximumByteCount: maximumByteCount, checkCancellation: checkCancellation)
        switch value.input {
        case .fileURL: return value
        case .data(let data):
            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent("hanlin-apple-snapshot-" + UUID().uuidString)
            return try dataFileSnapshot(data, to: url, checkCancellation: checkCancellation)
        }
    }

    /// Internal so failure tests can use an owned destination without searching
    /// the shared temporary directory for fileSnapshot()'s random filename.
    static func dataFileSnapshot(_ data: Data, to url: URL,
                                 checkCancellation: () throws -> Void) throws -> HanlinAppleResourceSnapshot {
        let value: HanlinAppleResourceSnapshot
        do {
            try checkCancellation()
            try data.write(to: url, options: .atomic)
            // Capture the successfully written file before caller cancellation
            // can move or replace its path. Reuse the original cleanup lifetime.
            value = .init(temporaryURL: url)
        } catch {
            // Preserve the original pre-write and write-failure behavior.
            try? FileManager.default.removeItem(at: url)
            throw error
        }
        do {
            try checkCancellation()
            return value
        } catch {
            value.cleanup()
            throw error
        }
    }

    static func snapshot(_ input: HanlinAppleResourceInput, preservingFileExtension: Bool = false,
                         maximumByteCount: Int? = nil,
                         checkCancellation: () throws -> Void = {}) throws -> HanlinAppleResourceSnapshot {
        try checkCancellation()
        if let maximumByteCount, maximumByteCount < 0 {
            throw HanlinAppleDeviceServiceError.invalidRequest("apple_resource_invalid_byte_limit")
        }
        switch input {
        case .data(let data):
            if let maximumByteCount, data.count > maximumByteCount {
                throw HanlinAppleDeviceServiceError.invalidRequest("apple_resource_byte_limit_exceeded")
            }
            return .init(data: data)
        case .fileURL(let url):
            guard url.isFileURL else {
                throw HanlinAppleDeviceServiceError.invalidRequest("apple_resource_requires_authorized_file_url")
            }
            #if canImport(Darwin)
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            // File-based PhotoKit imports inspect the suffix even with an explicit UTI.
            // Keep the random private name and only a bounded alphanumeric extension.
            let suffix = url.pathExtension
            let keepSuffix = preservingFileExtension && (1...16).contains(suffix.utf8.count)
                && suffix.utf8.allSatisfy { (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) }
            let destination = FileManager.default.temporaryDirectory
                .appendingPathComponent("hanlin-apple-snapshot-" + UUID().uuidString + (keepSuffix ? "." + suffix : ""))
            var coordinationError: NSError?
            var copyResult: Result<Void, Error>?
            var ownsDestination = false
            NSFileCoordinator(filePresenter: nil).coordinate(readingItemAt: url, options: .withoutChanges,
                                                              error: &coordinationError) { resolvedURL in
                copyResult = Result {
                    try checkCancellation()
                    let source = resolvedURL.resolvingSymlinksInPath()
                    let values = try source.resourceValues(forKeys: [.isRegularFileKey])
                    guard values.isRegularFile == true else {
                        throw HanlinAppleDeviceServiceError.invalidRequest("apple_resource_requires_regular_file")
                    }
                    if let maximumByteCount {
                        try copyBoundedFile(source, to: destination, maximumByteCount: maximumByteCount,
                            checkCancellation: checkCancellation)
                        ownsDestination = true
                    } else {
                        // Preserve the existing unbounded copy path for callers
                        // whose original native contract has no byte budget.
                        ownsDestination = true
                        try FileManager.default.copyItem(at: source, to: destination)
                    }
                    try checkCancellation()
                }
            }
            do {
                if let coordinationError { throw coordinationError }
                guard let copyResult else {
                    throw HanlinAppleDeviceServiceError.invalidRequest("apple_resource_snapshot_unavailable")
                }
                try copyResult.get()
                try checkCancellation()
                return .init(temporaryURL: destination)
            } catch {
                if ownsDestination { try? FileManager.default.removeItem(at: destination) }
                throw error
            }
            #else
            throw HanlinAppleDeviceServiceError.invalidRequest("coordinated_file_access_unavailable")
            #endif
        }
    }

    #if canImport(Darwin)
    /// Hard-bounded copying stays inside the original file coordinator. The
    /// opened source descriptor, not cached URL metadata, controls admission.
    // Internal so failure tests can use an owned destination without scanning
    // the shared temporary directory for snapshot()'s random filename.
    static func copyBoundedFile(_ source: URL, to destination: URL,
        maximumByteCount: Int, checkCancellation: () throws -> Void) throws {
        let sourceFD = source.withUnsafeFileSystemRepresentation { path -> Int32 in
            guard let path else { errno = EINVAL; return -1 }
            return open(path, O_RDONLY | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK)
        }
        guard sourceFD >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        let reader = FileHandle(fileDescriptor: sourceFD, closeOnDealloc: true)
        defer { try? reader.close() }
        var attributes = stat()
        guard fstat(sourceFD, &attributes) == 0 else {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
        guard (attributes.st_mode & S_IFMT) == S_IFREG, attributes.st_size >= 0 else {
            throw HanlinAppleDeviceServiceError.invalidRequest("apple_resource_requires_regular_file")
        }
        guard attributes.st_size <= Int64(maximumByteCount) else {
            throw HanlinAppleDeviceServiceError.invalidRequest("apple_resource_byte_limit_exceeded")
        }

        let destinationFD = destination.withUnsafeFileSystemRepresentation { path -> Int32 in
            guard let path else { errno = EINVAL; return -1 }
            return open(path, O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC, mode_t(S_IRUSR | S_IWUSR))
        }
        guard destinationFD >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        let writer = FileHandle(fileDescriptor: destinationFD, closeOnDealloc: true)
        // Keep the exclusive file open through cleanup even if the final
        // FileHandle.close() throws after releasing its descriptor.
        let retainedFD = fcntl(destinationFD, F_DUPFD_CLOEXEC, 0)
        let retainedError = errno
        var completed = false
        defer {
            if !completed {
                let ownedFD = retainedFD >= 0 ? retainedFD : destinationFD
                var original = stat()
                if fstat(ownedFD, &original) == 0 {
                    destination.withUnsafeFileSystemRepresentation { path in
                        var current = stat()
                        guard let path, lstat(path, &current) == 0,
                              (current.st_mode & S_IFMT) == S_IFREG,
                              current.st_dev == original.st_dev,
                              current.st_ino == original.st_ino else { return }
                        // Preserve observed replacements without recursively
                        // deleting a directory. A concurrent rename after this
                        // identity check still cannot be made atomic with unlink.
                        _ = unlink(path)
                    }
                }
            }
            if retainedFD >= 0 { _ = close(retainedFD) }
            try? writer.close()
        }
        guard retainedFD >= 0 else {
            throw POSIXError(POSIXErrorCode(rawValue: retainedError) ?? .EIO)
        }
        var copied = 0
        while true {
            try checkCancellation()
            let remaining = maximumByteCount - copied
            // Read one lookahead byte at the limit to detect an uncoordinated
            // growing source. Never write that byte or allocate above 64 KiB.
            let readCount = remaining < 65_536 ? remaining + 1 : 65_536
            let chunk = try reader.read(upToCount: readCount) ?? Data()
            if chunk.isEmpty { break }
            guard chunk.count <= remaining else {
                throw HanlinAppleDeviceServiceError.invalidRequest("apple_resource_byte_limit_exceeded")
            }
            try writer.write(contentsOf: chunk)
            copied += chunk.count
        }
        try checkCancellation()
        try writer.close()
        completed = true
    }
    #endif

}


#if canImport(Darwin)
import Darwin
import Synchronization

/// Call-owned staging for a newly authorized output. The host still owns the
/// destination grant and artifact registration. This primitive never replaces
/// an existing item and does not publish an incomplete native export.
struct HanlinAppleResourceOutput {
    let directory: URL
    let destinationURL: URL?
    private let lifetime: HanlinAppleResourceOutputLifetime

    init(newFileURL: URL?) throws {
        if let newFileURL {
            guard newFileURL.isFileURL, !newFileURL.hasDirectoryPath,
                  !newFileURL.lastPathComponent.isEmpty else {
                throw HanlinAppleDeviceServiceError.invalidRequest("apple_output_requires_new_file_url")
            }
        }
        let scoped = newFileURL?.startAccessingSecurityScopedResource() ?? false
        let parent = newFileURL?.deletingLastPathComponent() ?? FileManager.default.temporaryDirectory
        let staging = parent.appendingPathComponent(".hanlin-apple-output-" + UUID().uuidString, isDirectory: true)
        let lifetime: HanlinAppleResourceOutputLifetime
        do {
            if let newFileURL { try Self.requireAbsent(newFileURL) }
            guard try parent.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true else {
                throw HanlinAppleDeviceServiceError.invalidRequest("apple_output_parent_directory_required")
            }
            try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: false,
                                                   attributes: [.posixPermissions: 0o700])
            lifetime = try HanlinAppleResourceOutputLifetime(directory: staging,
                scopeURL: scoped ? newFileURL : nil)
        } catch {
            if scoped { newFileURL?.stopAccessingSecurityScopedResource() }
            throw error
        }
        directory = staging; destinationURL = newFileURL
        self.lifetime = lifetime
    }

    func fileURL(extension suffix: String?) -> URL {
        let value = directory.appendingPathComponent("export")
        return suffix.map { value.appendingPathExtension($0) } ?? value
    }

    /// The last cancellation boundary occurs before the exclusive native
    /// rename. Once rename succeeds, its acknowledgment must survive a late
    /// cancellation. A concurrent creator receives EEXIST, never an overwrite.
    func commit(_ stagedURL: URL, checkCancellation: () throws -> Void) throws {
        guard let destinationURL else {
            throw HanlinAppleDeviceServiceError.invalidRequest("apple_output_file_destination_required")
        }
        var coordinationError: NSError?
        var outcome: Result<Void, Error>?
        NSFileCoordinator(filePresenter: nil).coordinate(writingItemAt: destinationURL, options: [],
                                                         error: &coordinationError) { resolvedURL in
            outcome = Result {
                try checkCancellation()
                try Self.requireAbsent(resolvedURL)
                let status = stagedURL.withUnsafeFileSystemRepresentation { source in
                    resolvedURL.withUnsafeFileSystemRepresentation { destination -> Int32 in
                        guard let source, let destination else { errno = EINVAL; return -1 }
                        return renameatx_np(AT_FDCWD, source, AT_FDCWD, destination, UInt32(RENAME_EXCL))
                    }
                }
                guard status == 0 else {
                    throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
                }
            }
        }
        // A successful commit is authoritative even if coordination reports a
        // later observer error; reporting cancellation would lose a real write.
        if let outcome {
            switch outcome {
            case .success: return
            case .failure(let error): throw error
            }
        }
        if let coordinationError { throw coordinationError }
        throw HanlinAppleDeviceServiceError.invalidRequest("apple_output_coordination_unavailable")
    }

    func cleanup() { lifetime.cleanup() }

    private static func requireAbsent(_ url: URL) throws {
        // attributesOfItem observes dangling symlinks, which fileExists alone
        // follows. Native RENAME_EXCL remains the final race-free authority.
        if FileManager.default.fileExists(atPath: url.path) ||
            (try? FileManager.default.attributesOfItem(atPath: url.path)) != nil {
            throw CocoaError(.fileWriteFileExists)
        }
    }
}

/// One cleanup and security-scope lifetime shared by all output value copies.
/// The retained descriptor keeps the captured inode alive until this lifetime
/// is consumed. Cleanup checks the current path; it is not a rename lock.
private nonisolated final class HanlinAppleResourceOutputLifetime: Sendable {
    let directory: URL
    private let descriptor: Mutex<Int32?>
    private let scopeURL: URL?

    init(directory: URL, scopeURL: URL?) throws {
        var named = stat()
        guard lstat(directory.path, &named) == 0,
              named.st_mode & mode_t(S_IFMT) == mode_t(S_IFDIR) else {
            throw CocoaError(.fileReadNoPermission)
        }
        let opened = open(directory.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard opened >= 0 else { throw CocoaError(.fileReadNoPermission) }
        var original = stat()
        guard fstat(opened, &original) == 0,
              original.st_mode & mode_t(S_IFMT) == mode_t(S_IFDIR),
              original.st_dev == named.st_dev, original.st_ino == named.st_ino else {
            close(opened)
            throw CocoaError(.fileReadNoPermission)
        }
        self.directory = directory
        descriptor = Mutex(opened)
        self.scopeURL = scopeURL
    }

    func cleanup() {
        descriptor.withLock { current in
            guard let opened = current else { return }
            // A missing or replaced path also consumes this cleanup. Returning
            // the original later must not revive an already finished output.
            defer {
                current = nil
                close(opened)
                scopeURL?.stopAccessingSecurityScopedResource()
            }
            var original = stat(), named = stat()
            guard fstat(opened, &original) == 0,
                  lstat(directory.path, &named) == 0,
                  named.st_mode & mode_t(S_IFMT) == mode_t(S_IFDIR),
                  original.st_dev == named.st_dev, original.st_ino == named.st_ino else { return }
            try? FileManager.default.removeItem(at: directory)
        }
    }

    deinit {
        descriptor.withLock { current in
            if let opened = current {
                close(opened)
                current = nil
                scopeURL?.stopAccessingSecurityScopedResource()
            }
        }
        // Keep the original explicit-cleanup policy: releasing a value never
        // deletes files. Only the retained descriptor and scope are released.
    }
}
#endif

#if canImport(Darwin)
/// All copies share one explicit cleanup of the captured temporary file.
/// Keeping its descriptor open prevents inode reuse before cleanup. This
/// validates ownership at action time; it does not lock concurrent renames.
private nonisolated final class HanlinAppleResourceSnapshotLifetime: Sendable {
    private let file: URL
    private let descriptor: Mutex<Int32?>

    init?(file: URL) {
        var named = stat()
        guard file.isFileURL, lstat(file.path, &named) == 0,
              named.st_mode & mode_t(S_IFMT) == mode_t(S_IFREG) else { return nil }
        let opened = open(file.path, O_RDONLY | O_NOFOLLOW | O_CLOEXEC | O_NONBLOCK)
        guard opened >= 0 else { return nil }
        var original = stat()
        guard fstat(opened, &original) == 0,
              original.st_mode & mode_t(S_IFMT) == mode_t(S_IFREG),
              original.st_dev == named.st_dev, original.st_ino == named.st_ino else {
            close(opened)
            return nil
        }
        self.file = file
        descriptor = Mutex(opened)
    }

    func cleanup() {
        descriptor.withLock { current in
            guard let opened = current else { return }
            // Missing and replaced paths consume the same one-use claim. A
            // later copy cannot acquire authority over a future file here.
            defer {
                current = nil
                close(opened)
            }
            var original = stat(), named = stat()
            guard fstat(opened, &original) == 0,
                  lstat(file.path, &named) == 0,
                  named.st_mode & mode_t(S_IFMT) == mode_t(S_IFREG),
                  original.st_dev == named.st_dev, original.st_ino == named.st_ino else { return }
            // File-only removal cannot recursively delete a replacement directory.
            _ = unlink(file.path)
        }
    }

    deinit {
        descriptor.withLock { current in
            if let opened = current {
                close(opened)
                current = nil
            }
        }
        // Releasing the value keeps the existing explicit-cleanup policy.
    }
}
#endif
