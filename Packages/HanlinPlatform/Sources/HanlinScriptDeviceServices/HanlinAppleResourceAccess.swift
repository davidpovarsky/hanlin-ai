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

    init(data: Data) { input = .data(data); temporaryURL = nil }
    init(temporaryURL: URL) { input = .fileURL(temporaryURL); self.temporaryURL = temporaryURL }

    func cleanup() {
        if let temporaryURL { try? FileManager.default.removeItem(at: temporaryURL) }
    }
}

/// Shared coordinated read primitive, not another file service or grant store.
/// File snapshots stay on disk so PDF/ImageIO can parse large inputs lazily.
enum HanlinAppleResourceAccess {
    /// File-only Apple analyzers reuse the same authorized snapshot. Values
    /// become a call-owned temporary file; original URLs retain coordinated IO.
    static func fileSnapshot(_ input: HanlinAppleResourceInput,
                             checkCancellation: () throws -> Void = {}) throws -> HanlinAppleResourceSnapshot {
        let value = try snapshot(input, checkCancellation: checkCancellation)
        switch value.input {
        case .fileURL: return value
        case .data(let data):
            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent("hanlin-apple-snapshot-" + UUID().uuidString)
            do {
                try checkCancellation()
                try data.write(to: url, options: .atomic)
                try checkCancellation()
                return .init(temporaryURL: url)
            } catch {
                try? FileManager.default.removeItem(at: url)
                throw error
            }
        }
    }

    static func snapshot(_ input: HanlinAppleResourceInput, preservingFileExtension: Bool = false,
                         checkCancellation: () throws -> Void = {}) throws -> HanlinAppleResourceSnapshot {
        try checkCancellation()
        switch input {
        case .data(let data): return .init(data: data)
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
            NSFileCoordinator(filePresenter: nil).coordinate(readingItemAt: url, options: .withoutChanges,
                                                              error: &coordinationError) { resolvedURL in
                copyResult = Result {
                    try checkCancellation()
                    let source = resolvedURL.resolvingSymlinksInPath()
                    let values = try source.resourceValues(forKeys: [.isRegularFileKey])
                    guard values.isRegularFile == true else {
                        throw HanlinAppleDeviceServiceError.invalidRequest("apple_resource_requires_regular_file")
                    }
                    try FileManager.default.copyItem(at: source, to: destination)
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
                try? FileManager.default.removeItem(at: destination)
                throw error
            }
            #else
            throw HanlinAppleDeviceServiceError.invalidRequest("coordinated_file_access_unavailable")
            #endif
        }
    }
}


#if canImport(Darwin)
import Darwin

/// Call-owned staging for a newly authorized output. The host still owns the
/// destination grant and artifact registration. This primitive never replaces
/// an existing item and does not publish an incomplete native export.
struct HanlinAppleResourceOutput {
    let directory: URL
    let destinationURL: URL?
    private let scopeURL: URL?
    private let scopeStarted: Bool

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
        do {
            if let newFileURL { try Self.requireAbsent(newFileURL) }
            guard try parent.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true else {
                throw HanlinAppleDeviceServiceError.invalidRequest("apple_output_parent_directory_required")
            }
            try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: false,
                                                   attributes: [.posixPermissions: 0o700])
        } catch {
            if scoped { newFileURL?.stopAccessingSecurityScopedResource() }
            throw error
        }
        directory = staging; destinationURL = newFileURL
        scopeURL = newFileURL; scopeStarted = scoped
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

    func cleanup() {
        try? FileManager.default.removeItem(at: directory)
        if scopeStarted { scopeURL?.stopAccessingSecurityScopedResource() }
    }

    private static func requireAbsent(_ url: URL) throws {
        // attributesOfItem observes dangling symlinks, which fileExists alone
        // follows. Native RENAME_EXCL remains the final race-free authority.
        if FileManager.default.fileExists(atPath: url.path) ||
            (try? FileManager.default.attributesOfItem(atPath: url.path)) != nil {
            throw CocoaError(.fileWriteFileExists)
        }
    }
}
#endif
