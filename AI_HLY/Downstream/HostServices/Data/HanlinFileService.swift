import Foundation
import HanlinPlatformContracts
import HanlinMiniAppCore

/// Additional file service utilities for Mini App engines.
/// The primary file operations are on `HanlinHostServicesBroker`; this
/// provides path validation and physical URL resolution helpers.
enum HanlinFileService {

    // MARK: - Path Validation

    /// Validate that a virtual path is safe (no traversal, no symlinks).
    /// Throws `HanlinHostServiceError.pathOutOfScope` if the path is invalid.
    static func validatePath(_ path: String) throws {
        guard !path.isEmpty else {
            throw HanlinHostServiceError.pathOutOfScope("empty path")
        }

        // Reject path traversal
        let components = path.split(separator: "/", omittingEmptySubsequences: true)
        for component in components {
            if component == ".." || component == "." {
                throw HanlinHostServiceError.pathOutOfScope(path)
            }
        }

        // Reject absolute paths
        if path.hasPrefix("/") || path.hasPrefix("\\") {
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
        guard resolvedPath == basePath || resolvedPath.hasPrefix(basePrefix) else {
            throw HanlinHostServiceError.pathOutOfScope(virtualPath)
        }

        var candidate = baseDirectory.standardizedFileURL
        for component in virtualPath.split(separator: "/", omittingEmptySubsequences: true) {
            candidate.append(path: String(component))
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
