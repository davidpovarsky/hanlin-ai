import CoreFoundation
import Foundation
import UniformTypeIdentifiers
#if os(macOS)
import Security
#endif

final class HanlinScriptingPackageFileSystem: @unchecked Sendable {
    private struct BookmarkRegistry: Codable {
        var entries: [String: Data]
    }

    private struct ResolvedPath {
        let url: URL
        let root: URL
        let readOnly: Bool
    }

    private struct ExternalRoot {
        let url: URL
        let scopeURL: URL
        let isDirectory: Bool
        let ownsSecurityScope: Bool
        let readOnly: Bool
    }

#if os(macOS)
    // This is a host bookmark policy, not an effective-Sandbox detector.
    // App Sandbox hosts keep explicit security scopes. A macOS host without
    // that declared entitlement stores only the file location: this never
    // restores OS grants lost on exit, including grants inherited by a helper.
    // Existing URL grants, path checks and OS access still govern every use.
    // Unknown entitlement state remains scoped and never falls back on failure.
    private static let usesAppScopedBookmarks: Bool = {
        guard let task = SecTaskCreateFromSelf(nil) else { return true }
        var error: Unmanaged<CFError>?
        let entitlement = SecTaskCopyValueForEntitlement(
            task, "com.apple.security.app-sandbox" as CFString, &error
        )
        if let error {
            _ = error.takeRetainedValue()
            return true
        }
        guard let entitlement else { return false }
        guard CFGetTypeID(entitlement) == CFBooleanGetTypeID() else { return true }
        return CFEqual(entitlement, kCFBooleanTrue)
    }()
#endif

    private static var bookmarkCreationOptions: URL.BookmarkCreationOptions {
#if os(macOS)
        usesAppScopedBookmarks ? [.withSecurityScope] : []
#elseif targetEnvironment(macCatalyst)
        [.withSecurityScope]
#else
        []
#endif
    }

    private static var bookmarkResolutionOptions: URL.BookmarkResolutionOptions {
#if os(macOS)
        usesAppScopedBookmarks ? [.withSecurityScope, .withoutUI] : [.withoutUI]
#elseif targetEnvironment(macCatalyst)
        [.withSecurityScope, .withoutUI]
#else
        [.withoutUI]
#endif
    }

    private let lock = NSLock()
    private let fileManager = FileManager()
    private let documentsRoot: URL
    private let appGroupRoot: URL
    private let temporaryRoot: URL
    private let scriptsRoot: URL
    private let bookmarksURL: URL
    private let allowed: Bool
    private let resourceLimits: HanlinScriptingFileResourceLimits
    private var externalRoots: [ExternalRoot] = []
    private var bookmarks: [String: Data]

    init(
        installedPackageID: String,
        allowed: Bool,
        runtimeRoot: URL?,
        packageSourceDirectory: URL?,
        resourceLimits: HanlinScriptingFileResourceLimits = .init()
    ) throws {
        try resourceLimits.validate()
        self.resourceLimits = resourceLimits
        let baseRoot: URL
        if let runtimeRoot {
            baseRoot = runtimeRoot
        } else {
            guard let applicationSupport = fileManager.urls(
                for: .applicationSupportDirectory,
                in: .userDomainMask
            ).first else {
                throw HanlinScriptingNativeError(
                    name: "Error",
                    code: "filesystem_unavailable",
                    message: "The package filesystem is unavailable."
                )
            }
            baseRoot = applicationSupport
                .appending(path: "Hanlin/ScriptingPlatform/RuntimeData", directoryHint: .isDirectory)
                .appending(path: installedPackageID, directoryHint: .isDirectory)
        }
        documentsRoot = baseRoot.appending(path: "Documents", directoryHint: .isDirectory)
        appGroupRoot = baseRoot.appending(path: "AppGroupDocuments", directoryHint: .isDirectory)
        temporaryRoot = baseRoot.appending(path: "Temporary", directoryHint: .isDirectory)
        scriptsRoot = packageSourceDirectory ?? baseRoot.appending(path: "Scripts", directoryHint: .isDirectory)
        bookmarksURL = baseRoot.appending(path: "FileBookmarks.json", directoryHint: .notDirectory)
        self.allowed = allowed
        if fileManager.fileExists(atPath: bookmarksURL.path(percentEncoded: false)) {
            do {
                bookmarks = try JSONDecoder().decode(
                    BookmarkRegistry.self,
                    from: Data(contentsOf: bookmarksURL, options: .mappedIfSafe)
                ).entries
            } catch {
                throw HanlinScriptingNativeError(
                    name: "Error",
                    code: "bookmark_registry_invalid",
                    message: "The package file bookmark registry is invalid."
                )
            }
        } else {
            bookmarks = [:]
        }
        try fileManager.createDirectory(at: documentsRoot, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: appGroupRoot, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: temporaryRoot, withIntermediateDirectories: true)
        if packageSourceDirectory == nil {
            try fileManager.createDirectory(at: scriptsRoot, withIntermediateDirectories: true)
        }
    }

    var publicDirectories: [String: Any] {
        [
            "documentsDirectory": "/documents",
            "appGroupDocumentsDirectory": "/app-group",
            "temporaryDirectory": "/temporary",
            "scriptsDirectory": "/scripts",
            "isiCloudEnabled": false,
            "isWebDAVAvailable": false,
        ]
    }

    func grantExternalURLs(_ urls: [URL], readOnly: Bool = true) throws -> [String] {
        lock.lock()
        defer { lock.unlock() }
        guard allowed, urls.count <= 128 else {
            throw HanlinScriptingNativeError(
                name: "Error", code: "permission_denied",
                message: "External file access is unavailable."
            )
        }
        return try urls.map { rawURL in
            let selectedURL = rawURL.standardizedFileURL
            guard selectedURL.isFileURL else { throw invalid("The selected URL is not a file URL.") }
            guard selectedURL.path(percentEncoded: false).utf8.count <= 8_192 else { throw invalid("The selected file path is too large.") }
            guard fileManager.fileExists(atPath: selectedURL.path(percentEncoded: false)) else {
                throw invalid("The selected file or directory no longer exists.")
            }
            let values = try selectedURL.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            guard values.isSymbolicLink != true else {
                throw invalid("Selected symbolic links are unavailable.")
            }
            let url = selectedURL.resolvingSymlinksInPath()
            if let index = externalRoots.firstIndex(where: { $0.url == url }) {
                if externalRoots[index].readOnly && !readOnly {
                    let existing = externalRoots[index]
                    externalRoots[index] = .init(
                        url: existing.url,
                        scopeURL: existing.scopeURL,
                        isDirectory: existing.isDirectory,
                        ownsSecurityScope: existing.ownsSecurityScope,
                        readOnly: false
                    )
                }
            } else {
                externalRoots.append(.init(
                    url: url,
                    scopeURL: selectedURL,
                    isDirectory: values.isDirectory == true,
                    ownsSecurityScope: selectedURL.startAccessingSecurityScopedResource(),
                    readOnly: readOnly
                ))
            }
            return selectedURL.path(percentEncoded: false)
        }
    }

    func stopAccessingExternalURLs() {
        lock.lock()
        defer { lock.unlock() }
        for root in externalRoots where root.ownsSecurityScope {
            root.scopeURL.stopAccessingSecurityScopedResource()
        }
        externalRoots.removeAll()
    }

    func containsBookmark(named name: String) -> Bool {
        lock.withLock { bookmarks[name] != nil }
    }

    func addBookmark(path: String, name: String?) throws -> String? {
        try lock.withLock { try addBookmarkLocked(path: path, name: name) }
    }

    func stageExportFiles(_ files: [(name: String, data: Data)]) throws -> (directory: URL, urls: [URL]) {
        try lock.withLock {
            guard allowed else { throw permissionDenied() }
            guard !files.isEmpty else {
                throw invalid("DocumentPicker export requires at least one file.")
            }
            let totalBytes = files.reduce(0) { $0 + $1.data.count }
            try resourceLimits.validateRead(totalBytes)
            let directory = temporaryRoot
                .appending(path: ".exports", directoryHint: .isDirectory)
                .appending(path: UUID().uuidString.lowercased(), directoryHint: .isDirectory)
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
            do {
                var usedNames: Set<String> = []
                let urls = try files.map { file in
                    guard let name = validFileName(file.name), usedNames.insert(name).inserted else {
                        throw invalid("Every exported file requires a unique safe name.")
                    }
                    let url = directory.appending(path: name, directoryHint: .notDirectory)
                    try checkQuota(replacing: url, withByteCount: file.data.count)
                    try file.data.write(to: url, options: .atomic)
                    return url
                }
                return (directory, urls)
            } catch {
                try? fileManager.removeItem(at: directory)
                throw error
            }
        }
    }

    func removeStagedExports(at directory: URL) {
        lock.withLock {
            let exportsRoot = temporaryRoot.appending(path: ".exports", directoryHint: .isDirectory)
                .standardizedFileURL
            let candidate = directory.standardizedFileURL
            let prefix = exportsRoot.path(percentEncoded: false) + "/"
            guard candidate.path(percentEncoded: false).hasPrefix(prefix) else { return }
            try? fileManager.removeItem(at: candidate)
        }
    }

    func previewURL(for path: String) throws -> URL {
        lock.lock()
        defer { lock.unlock() }
        let decoded = path.removingPercentEncoding ?? path
        return try resolve(decoded, requireExisting: true).url
    }

    func databaseURL(for path: String) throws -> URL {
        lock.lock()
        defer { lock.unlock() }
        guard allowed else {
            throw HanlinScriptingNativeError(
                name: "Error", code: "permission_denied",
                message: "The files capability is not granted."
            )
        }
        let target = try resolve(path, requireExisting: false)
        guard !target.readOnly else {
            throw HanlinScriptingNativeError(
                name: "Error", code: "read_only",
                message: "A SQLite database cannot be opened in the scripts directory."
            )
        }
        try fileManager.createDirectory(
            at: target.url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        return target.url
    }

    func perform(operation: String, payload: [String: Any]) throws -> Any {
        lock.lock()
        defer { lock.unlock() }
        guard allowed else {
            throw HanlinScriptingNativeError(
                name: "Error",
                code: "permission_denied",
                message: "The files capability is not granted."
            )
        }
        switch operation {
        case "file.addBookmark":
            guard let path = payload["path"] as? String else { throw invalid("A bookmark path is required.") }
            return try addBookmarkLocked(path: path, name: payload["name"] as? String) ?? NSNull()
        case "file.removeBookmark":
            guard let name = bookmarkName(payload["name"]) else { return false }
            let removedURL = resolvedBookmarkURL(named: name)
            guard bookmarks.removeValue(forKey: name) != nil else { return false }
            externalRoots.removeAll { root in
                guard root.url.path(percentEncoded: false) == removedURL?.path(percentEncoded: false) else {
                    return false
                }
                if root.ownsSecurityScope { root.scopeURL.stopAccessingSecurityScopedResource() }
                return true
            }
            try persistBookmarks()
            return true
        case "file.bookmarkExists":
            guard let name = bookmarkName(payload["name"]) else { return false }
            return try resolveBookmark(named: name) != nil
        case "file.allBookmarks":
            return try Array(bookmarks.keys).sorted().compactMap { name -> [String: String]? in
                guard let url = try resolveBookmark(named: name) else { return nil }
                return ["name": name, "path": url.path(percentEncoded: false)]
            }
        case "file.bookmarkedPath":
            guard let name = bookmarkName(payload["name"]),
                  let url = try resolveBookmark(named: name) else { return NSNull() }
            return url.path(percentEncoded: false)
        case "file.createDirectory":
            let target = try writable(payload, "path")
            let recursive = payload["recursive"] as? Bool ?? false
            try fileManager.createDirectory(
                at: target.url,
                withIntermediateDirectories: recursive
            )
            return NSNull()
        case "file.readDirectory":
            let target = try readable(payload, "path")
            let recursive = payload["recursive"] as? Bool ?? false
            return try directoryContents(at: target.url, recursive: recursive)
        case "file.exists":
            return fileManager.fileExists(atPath: try resolved(payload, "path").url.path(percentEncoded: false))
        case "file.isFile":
            return try fileType(payload) == .typeRegular
        case "file.isDirectory":
            return try fileType(payload) == .typeDirectory
        case "file.isLink":
            return try fileType(payload, followsLinks: false) == .typeSymbolicLink
        case "file.readData":
            let data = try readData(payload)
            return data.base64EncodedString()
        case "file.writeData":
            let target = try writable(payload, "path")
            guard let base64 = payload["base64"] as? String,
                  let data = Data(base64Encoded: base64) else {
                throw invalid("The file data is invalid.")
            }
            try resourceLimits.validateRead(data.count)
            try checkQuota(replacing: target.url, withByteCount: data.count)
            try data.write(to: target.url, options: .atomic)
            return NSNull()
        case "file.appendData":
            let target = try writable(payload, "path")
            guard let base64 = payload["base64"] as? String,
                  let data = Data(base64Encoded: base64) else {
                throw invalid("The file data is invalid.")
            }
            try resourceLimits.validateRead(data.count)
            try fileManager.createDirectory(
                at: target.url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            let previous = fileManager.fileExists(atPath: target.url.path(percentEncoded: false))
                ? try Data(contentsOf: target.url, options: .mappedIfSafe) : Data()
            try resourceLimits.validateRead(previous.count + data.count)
            try checkQuota(replacing: target.url, withByteCount: previous.count + data.count)
            var combined = previous
            combined.append(data)
            try combined.write(to: target.url, options: .atomic)
            return NSNull()
        case "file.stat":
            return try stat(payload)
        case "file.remove":
            let target = try writable(payload, "path")
            try fileManager.removeItem(at: target.url)
            return NSNull()
        case "file.copy":
            let source = try readable(payload, "path")
            let destination = try writable(payload, "newPath")
            if resourceLimits.maximumStorageBytes != nil {
                try checkQuota(replacing: destination.url, withByteCount: try recursiveSize(source.url))
            }
            try fileManager.copyItem(at: source.url, to: destination.url)
            return NSNull()
        case "file.rename":
            let source = try writable(payload, "path")
            let destination = try writable(payload, "newPath")
            if resourceLimits.maximumStorageBytes != nil {
                try checkQuota(replacing: destination.url, withByteCount: try recursiveSize(source.url), removing: source.url)
            }
            try fileManager.moveItem(at: source.url, to: destination.url)
            return NSNull()
        case "file.mimeType":
            let target = try readable(payload, "path")
            return UTType(filenameExtension: target.url.pathExtension)?.preferredMIMEType
                ?? "application/octet-stream"
        default:
            throw HanlinScriptingNativeError(
                name: "Error",
                code: "unsupported_operation",
                message: "The requested filesystem operation is unavailable."
            )
        }
    }

    private func readData(_ payload: [String: Any]) throws -> Data {
        let target = try readable(payload, "path")
        if resourceLimits.maximumReadBytes != nil {
            let attributes = try fileManager.attributesOfItem(atPath: target.url.path(percentEncoded: false))
            try resourceLimits.validateRead((attributes[.size] as? NSNumber)?.intValue ?? 0)
        }
        return try Data(contentsOf: target.url, options: .mappedIfSafe)
    }

    private func addBookmarkLocked(path: String, name: String?) throws -> String? {
        guard allowed else { throw permissionDenied() }
        let target = try resolve(path, requireExisting: true)
        let requestedName = name ?? target.url.lastPathComponent
        guard let validName = bookmarkName(requestedName), bookmarks[validName] == nil else { return nil }
        let data = try target.url.bookmarkData(
            options: Self.bookmarkCreationOptions,
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        )
        bookmarks[validName] = data
        do {
            try persistBookmarks()
            return validName
        } catch {
            bookmarks.removeValue(forKey: validName)
            throw error
        }
    }

    private func resolveBookmark(named name: String) throws -> URL? {
        guard let data = bookmarks[name] else { return nil }
        var stale = false
        let selectedURL: URL
        do {
            selectedURL = try URL(
                resolvingBookmarkData: data,
                options: Self.bookmarkResolutionOptions,
                relativeTo: nil,
                bookmarkDataIsStale: &stale
            ).standardizedFileURL
            guard selectedURL.isFileURL,
                  fileManager.fileExists(atPath: selectedURL.path(percentEncoded: false)) else {
                throw invalid("The bookmarked file or directory is no longer available.")
            }
        } catch {
            bookmarks.removeValue(forKey: name)
            try persistBookmarks()
            return nil
        }
        let values = try selectedURL.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        guard values.isSymbolicLink != true else {
            bookmarks.removeValue(forKey: name)
            try persistBookmarks()
            return nil
        }
        if stale {
            bookmarks[name] = try selectedURL.bookmarkData(
                options: Self.bookmarkCreationOptions,
                includingResourceValuesForKeys: nil,
                relativeTo: nil
            )
            try persistBookmarks()
        }
        let resolvedURL = selectedURL.resolvingSymlinksInPath()
        if !externalRoots.contains(where: { $0.url == resolvedURL }) {
            externalRoots.append(.init(
                url: resolvedURL,
                scopeURL: selectedURL,
                isDirectory: values.isDirectory == true,
                ownsSecurityScope: selectedURL.startAccessingSecurityScopedResource(),
                readOnly: false
            ))
        }
        return selectedURL
    }

    private func resolvedBookmarkURL(named name: String) -> URL? {
        guard let data = bookmarks[name] else { return nil }
        var stale = false
        return try? URL(
            resolvingBookmarkData: data,
            options: Self.bookmarkResolutionOptions,
            relativeTo: nil,
            bookmarkDataIsStale: &stale
        ).standardizedFileURL.resolvingSymlinksInPath()
    }

    private func persistBookmarks() throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        try encoder.encode(BookmarkRegistry(entries: bookmarks)).write(to: bookmarksURL, options: .atomic)
    }

    private func bookmarkName(_ value: Any?) -> String? {
        guard let value = value as? String,
              !value.isEmpty, value.utf8.count <= 512,
              !value.contains("/"), !value.contains("\\"), !value.contains("\0"),
              value != ".", value != ".." else { return nil }
        return value
    }

    private func validFileName(_ value: String) -> String? {
        bookmarkName(value)
    }

    private func permissionDenied() -> HanlinScriptingNativeError {
        .init(name: "Error", code: "permission_denied", message: "The files capability is not granted.")
    }

    private func directoryContents(at url: URL, recursive: Bool) throws -> [String] {
        if !recursive {
            return try fileManager.contentsOfDirectory(atPath: url.path(percentEncoded: false)).sorted()
        }
        guard let enumerator = fileManager.enumerator(
            at: url,
            includingPropertiesForKeys: [.isSymbolicLinkKey],
            options: [.skipsHiddenFiles]
        ) else { return [] }
        var result: [String] = []
        for case let item as URL in enumerator {
            let values = try item.resourceValues(forKeys: [.isSymbolicLinkKey])
            if values.isSymbolicLink == true { enumerator.skipDescendants() }
            let itemPath = item.path(percentEncoded: false)
            let rootPath = url.path(percentEncoded: false)
            result.append(String(itemPath.dropFirst(rootPath.count + 1)))
        }
        return result.sorted()
    }

    private func stat(_ payload: [String: Any]) throws -> [String: Any] {
        let target = try readable(payload, "path")
        let attributes = try fileManager.attributesOfItem(atPath: target.url.path(percentEncoded: false))
        let type = attributes[.type] as? FileAttributeType
        return [
            "creationDate": milliseconds(attributes[.creationDate] as? Date),
            "modificationDate": milliseconds(attributes[.modificationDate] as? Date),
            "type": typeName(type),
            "size": (attributes[.size] as? NSNumber)?.int64Value ?? 0,
        ]
    }

    private func fileType(
        _ payload: [String: Any],
        followsLinks: Bool = true
    ) throws -> FileAttributeType? {
        guard let path = payload["path"] as? String else {
            throw invalid("A file path is required.")
        }
        let target = try resolve(
            path,
            requireExisting: false,
            followFinalSymbolicLink: followsLinks
        )
        guard fileManager.fileExists(atPath: target.url.path(percentEncoded: false)) else { return nil }
        return try fileManager.attributesOfItem(atPath: target.url.path(percentEncoded: false))[.type] as? FileAttributeType
    }

    private func checkQuota(replacing target: URL, withByteCount byteCount: Int, removing source: URL? = nil) throws {
        guard let maximumBytes = resourceLimits.maximumStorageBytes else { return }
        guard isManagedFile(target) else { return }
        let existing = try recursiveSize(target)
        var total = 0
        for root in [documentsRoot, appGroupRoot, temporaryRoot] {
            total = try addingBytes(total, recursiveSize(root))
        }
        total -= existing
        if let source, source != target, isManagedFile(source) { total -= try recursiveSize(source) }
        total = try addingBytes(total, byteCount)
        guard total <= maximumBytes else { throw quota() }
    }

    private func isManagedFile(_ url: URL) -> Bool {
        let checked = url.standardizedFileURL.resolvingSymlinksInPath()
        return [documentsRoot, appGroupRoot, temporaryRoot].contains { root in
            let resolved = root.standardizedFileURL.resolvingSymlinksInPath()
            let rootPath = resolved.path(percentEncoded: false)
            let prefix = rootPath.hasSuffix("/") ? rootPath : rootPath + "/"
            return checked == resolved || checked.path(percentEncoded: false).hasPrefix(prefix)
        }
    }

    private func addingBytes(_ first: Int, _ second: Int) throws -> Int {
        let result = first.addingReportingOverflow(second)
        guard !result.overflow else { throw quota() }
        return result.partialValue
    }

    private func recursiveSize(_ url: URL) throws -> Int {
        guard fileManager.fileExists(atPath: url.path(percentEncoded: false)) else { return 0 }
        let attributes = try fileManager.attributesOfItem(atPath: url.path(percentEncoded: false))
        guard attributes[.type] as? FileAttributeType == .typeDirectory else {
            return (attributes[.size] as? NSNumber)?.intValue ?? 0
        }
        guard let enumerator = fileManager.enumerator(
            at: url,
            includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey, .isSymbolicLinkKey],
            options: []
        ) else { return 0 }
        var total = 0
        for case let item as URL in enumerator {
            let values = try item.resourceValues(forKeys: [
                .isRegularFileKey,
                .fileSizeKey,
                .isSymbolicLinkKey,
            ])
            if values.isSymbolicLink == true { enumerator.skipDescendants() }
            if values.isRegularFile == true { total = try addingBytes(total, values.fileSize ?? 0) }
        }
        return total
    }

    private func readable(_ payload: [String: Any], _ key: String) throws -> ResolvedPath {
        let value = try resolved(payload, key)
        guard fileManager.fileExists(atPath: value.url.path(percentEncoded: false)) else {
            throw HanlinScriptingNativeError(
                name: "Error",
                code: "not_found",
                message: "The file or directory does not exist."
            )
        }
        return value
    }

    private func writable(_ payload: [String: Any], _ key: String) throws -> ResolvedPath {
        let value = try resolved(payload, key, requireExisting: false)
        guard !value.readOnly else {
            throw HanlinScriptingNativeError(
                name: "Error",
                code: "read_only",
                message: "The scripts directory is read-only."
            )
        }
        return value
    }

    private func resolved(
        _ payload: [String: Any],
        _ key: String,
        requireExisting: Bool = true
    ) throws -> ResolvedPath {
        guard let path = payload[key] as? String else { throw invalid("A file path is required.") }
        return try resolve(path, requireExisting: requireExisting)
    }

    private func resolve(
        _ path: String,
        requireExisting: Bool,
        followFinalSymbolicLink: Bool = true
    ) throws -> ResolvedPath {
        guard !path.isEmpty, path.utf8.count <= 8_192,
              !path.contains("\\"), !path.contains("\0") else {
            throw invalid("The file path is invalid.")
        }
        let mapping: (root: URL, relative: String, readOnly: Bool)
        if path == "/documents" || path.hasPrefix("/documents/") {
            mapping = (documentsRoot, String(path.dropFirst("/documents".count)), false)
        } else if path == "/app-group" || path.hasPrefix("/app-group/") {
            mapping = (appGroupRoot, String(path.dropFirst("/app-group".count)), false)
        } else if path == "/temporary" || path.hasPrefix("/temporary/") {
            mapping = (temporaryRoot, String(path.dropFirst("/temporary".count)), false)
        } else if path == "/scripts" || path.hasPrefix("/scripts/") {
            mapping = (scriptsRoot, String(path.dropFirst("/scripts".count)), true)
        } else if !path.hasPrefix("/") {
            mapping = (documentsRoot, path, false)
        } else {
            let candidate = URL(filePath: path).standardizedFileURL.resolvingSymlinksInPath()
            guard let external = externalRoots.first(where: { root in
                if root.isDirectory {
                    let rootPath = root.url.path(percentEncoded: false)
                    let prefix = rootPath.hasSuffix("/") ? rootPath : rootPath + "/"
                    return candidate == root.url || candidate.path(percentEncoded: false).hasPrefix(prefix)
                }
                return candidate == root.url
            }) else {
                throw invalid("The file path is outside the package filesystem.")
            }
            return .init(url: candidate, root: external.url, readOnly: external.readOnly)
        }
        let components = mapping.relative.split(separator: "/", omittingEmptySubsequences: true)
        guard !components.contains(".."), !components.contains(".") else {
            throw invalid("The file path contains traversal components.")
        }
        let candidate = components.reduce(mapping.root) {
            $0.appending(path: String($1), directoryHint: .inferFromPath)
        }.standardizedFileURL
        let candidateExists = fileManager.fileExists(atPath: candidate.path(percentEncoded: false))
        let checkedURL = if followFinalSymbolicLink && (requireExisting || candidateExists) {
            candidate.resolvingSymlinksInPath()
        } else {
            candidate.deletingLastPathComponent().resolvingSymlinksInPath()
                .appending(path: candidate.lastPathComponent, directoryHint: .inferFromPath)
        }
        let root = mapping.root.standardizedFileURL.resolvingSymlinksInPath()
        let decodedRootPath = root.path(percentEncoded: false)
        let rootPath = decodedRootPath.hasSuffix("/") ? decodedRootPath : decodedRootPath + "/"
        guard checkedURL == root || checkedURL.path(percentEncoded: false).hasPrefix(rootPath) else {
            throw invalid("The file path escapes its package root.")
        }
        return ResolvedPath(url: checkedURL, root: root, readOnly: mapping.readOnly)
    }

    private func milliseconds(_ date: Date?) -> Double {
        (date?.timeIntervalSince1970 ?? 0) * 1_000
    }

    private func typeName(_ type: FileAttributeType?) -> String {
        switch type {
        case .typeRegular: "file"
        case .typeDirectory: "directory"
        case .typeSymbolicLink: "link"
        case .typeSocket: "unixDomainSock"
        default: "notFound"
        }
    }

    private func invalid(_ message: String) -> HanlinScriptingNativeError {
        .init(name: "Error", code: "invalid_path", message: message)
    }

    private func quota() -> HanlinScriptingNativeError {
        .init(name: "Error", code: "quota_exceeded", message: "Package file bytes exceed the explicit resource budget.")
    }
}
