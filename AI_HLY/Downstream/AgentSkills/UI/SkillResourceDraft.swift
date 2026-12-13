import Foundation

/// A resource editor's retained input, not a second Skill store or path authority.
/// The caller supplies identities and paths resolved by the original SkillStore.
enum SkillResourceDraft {
    struct SourceIdentity: Equatable, Sendable {
        let skillID: String
        let directory: URL
        let isOverride: Bool
        let document: Data

        static func == (lhs: Self, rhs: Self) -> Bool {
            lhs.skillID.utf8.elementsEqual(rhs.skillID.utf8)
                && lhs.directory.absoluteString.utf8.elementsEqual(rhs.directory.absoluteString.utf8)
                && lhs.isOverride == rhs.isOverride && lhs.document == rhs.document
        }
    }

    struct Request: Identifiable, Sendable {
        let id: UUID
        let source: SourceIdentity
        /// Nil is an explicit create operation; an existing resource has an
        /// original normalized path and must first load successfully.
        let path: String?

        init(id: UUID = UUID(), source: SourceIdentity, path: String?) {
            self.id = id
            self.source = source
            self.path = path
        }
    }

    struct Loaded: Sendable {
        let requestID: UUID
        let source: SourceIdentity
        let path: String
        let bytes: Data
        let text: String

        init(request: Request, path: String, bytes: Data) throws {
            guard let requested = request.path, requested.utf8.elementsEqual(path.utf8) else {
                throw Failure.changedSource
            }
            let text = String(decoding: bytes, as: UTF8.self)
            guard Data(text.utf8) == bytes else { throw Failure.invalidUTF8 }
            self.requestID = request.id
            self.source = request.source
            self.path = path
            self.bytes = bytes
            self.text = text
        }
    }

    struct Target: Sendable {
        let source: SourceIdentity
        let path: String
        let exists: Bool
        let isMetadata: Bool
    }

    enum Failure: Error, Equatable, Sendable {
        case invalidPath
        case unavailableSource
        case invalidUTF8
        case changedSource
        case existingResource
        case packageMetadata
    }

    nonisolated static func requireSource(_ expected: SourceIdentity, current: SourceIdentity) throws {
        guard expected == current else { throw Failure.changedSource }
    }

    nonisolated static func requireLoaded(_ loaded: Loaded, for request: Request) throws {
        guard loaded.requestID == request.id, loaded.source == request.source,
              let path = request.path, loaded.path.utf8.elementsEqual(path.utf8) else {
            throw Failure.changedSource
        }
    }

    /// The caller freshly resolves the target and reads current bytes immediately
    /// before the original synchronous Store mutation. This is a same-process
    /// draft check, not a new cross-process compare-and-save transaction.
    nonisolated static func requireSave(request: Request, loaded: Loaded?,
                                       target: Target, currentBytes: Data?) throws {
        try requireSource(request.source, current: target.source)
        guard !target.isMetadata else { throw Failure.packageMetadata }
        if let path = request.path {
            guard path.utf8.elementsEqual(target.path.utf8), target.exists,
                  let loaded else { throw Failure.changedSource }
            try requireLoaded(loaded, for: request)
            guard let currentBytes else { throw Failure.unavailableSource }
            guard currentBytes == loaded.bytes else { throw Failure.changedSource }
        } else {
            guard !target.exists else { throw Failure.existingResource }
        }
    }

    /// A normalizer is deliberately absent: this consumes SkillStore's normalized
    /// path and optional safe URL. File identity also catches an existing symlink,
    /// hard-link or case alias of the original package metadata on this volume.
    nonisolated static func isPackageMetadata(normalizedPath: String,
                                             safeURL: URL?, directory: URL) throws -> Bool {
        let names = ["SKILL.md", "hanlin.json"]
        if names.contains(where: { normalizedPath.utf8.elementsEqual($0.utf8) }) { return true }
        guard let safeURL else { return false }
        let candidate = safeURL.standardizedFileURL.resolvingSymlinksInPath()
        let manager = FileManager.default
        let candidateAttributes = try manager.attributesOfItem(atPath: candidate.path)
        for name in names {
            let metadata = directory.appendingPathComponent(name).standardizedFileURL.resolvingSymlinksInPath()
            if candidate.path.utf8.elementsEqual(metadata.path.utf8) { return true }
            guard manager.fileExists(atPath: metadata.path) else { continue }
            let attributes = try manager.attributesOfItem(atPath: metadata.path)
            guard let candidateDevice = candidateAttributes[.systemNumber] as? NSNumber,
                  let candidateFile = candidateAttributes[.systemFileNumber] as? NSNumber,
                  let metadataDevice = attributes[.systemNumber] as? NSNumber,
                  let metadataFile = attributes[.systemFileNumber] as? NSNumber else {
                throw Failure.unavailableSource
            }
            if candidateDevice == metadataDevice && candidateFile == metadataFile { return true }
        }
        return false
    }

    /// Reading and lossless decoding can be substantial, so keep both off the UI
    /// actor. Cancellation retires the result; it does not promise that Foundation
    /// aborts an already-running filesystem read.
    nonisolated static func readAuthorizedText(request: Request, path: String,
                                              url: URL) async throws -> Loaded {
        let worker = Task.detached(priority: .userInitiated) {
            try Task.checkCancellation()
            let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
            guard attributes[.type] as? FileAttributeType == .typeRegular else {
                throw Failure.unavailableSource
            }
            let bytes = try Data(contentsOf: url)
            try Task.checkCancellation()
            let loaded = try Loaded(request: request, path: path, bytes: bytes)
            try Task.checkCancellation()
            return loaded
        }
        return try await withTaskCancellationHandler {
            let loaded = try await worker.value
            try Task.checkCancellation()
            return loaded
        } onCancel: {
            worker.cancel()
        }
    }
}
