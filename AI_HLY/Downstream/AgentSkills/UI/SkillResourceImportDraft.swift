import Foundation
import CryptoKit

/// A private review of bytes selected by the user. SkillStore still owns path
/// normalization, permissions, package validation and the actual transaction.
enum SkillResourceImportDraft {
    typealias Request = SkillResourceDraft.Request

    struct PickerTicket: Identifiable, Equatable, Sendable {
        let id: UUID
        let requestID: UUID

        init(request: Request, id: UUID = UUID()) {
            self.id = id
            requestID = request.id
        }

        nonisolated func isCurrent(for request: Request, active: Self?) -> Bool {
            requestID == request.id && active == self
        }
    }

    enum Kind: String, Equatable, Sendable { case file, directory }

    struct Fingerprint: Equatable, Sendable {
        let kind: Kind
        let byteCount: Int64
        let entryCount: Int
        let sha256: Data
    }

    /// Strong ownership extends through every pending worker and the synchronous
    /// Store copy. There is intentionally no public early-cleanup operation.
    final class Selection: Sendable {
        let id: UUID
        let name: String
        let payloadURL: URL
        let fingerprint: Fingerprint
        private let ownedDirectory: URL

        fileprivate init(name: String, payloadURL: URL,
                         fingerprint: Fingerprint, ownedDirectory: URL) {
            id = UUID()
            self.name = name
            self.payloadURL = payloadURL
            self.fingerprint = fingerprint
            self.ownedDirectory = ownedDirectory
        }

        deinit {
            // Only this private nonce directory is owned by the selection.
            try? FileManager.default.removeItem(at: ownedDirectory)
        }
    }

    struct Review: Sendable {
        let requestID: UUID
        let source: SkillResourceDraft.SourceIdentity
        let selectionID: UUID
        let selectionFingerprint: Fingerprint
        let enteredPath: String
        let normalizedPath: String
        let destination: Fingerprint?

        var replacesExisting: Bool { destination != nil }

        nonisolated func matches(request: Request, selection: Selection, enteredPath: String) -> Bool {
            requestID == request.id && source == request.source
                && selectionID == selection.id && selectionFingerprint == selection.fingerprint
                && self.enteredPath.utf8.elementsEqual(enteredPath.utf8)
        }
    }

    enum Failure: Error, Equatable, Sendable {
        case unsupportedNode
        case changedSelection
        case changedDestination
        case invalidReview
        case unreadableResource
        case sizeOverflow
    }

    /// Security-scoped access belongs to this capture, including the complete
    /// copy. Cancellation retires its result; Foundation's copy is not claimed
    /// to be interruptible. A failed/cancelled worker removes only its own tree.
    nonisolated static func capture(_ selectedURL: URL) async throws -> Selection {
        let worker = Task.detached(priority: .userInitiated) {
            try Task.checkCancellation()
            let accessed = selectedURL.startAccessingSecurityScopedResource()
            defer { if accessed { selectedURL.stopAccessingSecurityScopedResource() } }
            try rejectUnsupportedNodes(at: selectedURL)
            let manager = FileManager.default
            let directory = manager.temporaryDirectory
                .appendingPathComponent("hanlin-skill-resource-" + UUID().uuidString, isDirectory: true)
            try manager.createDirectory(at: directory, withIntermediateDirectories: false,
                                        attributes: [.posixPermissions: 0o700])
            var transferred = false
            defer { if !transferred { try? manager.removeItem(at: directory) } }
            let payload = directory.appendingPathComponent("payload")
            try Task.checkCancellation()
            try manager.copyItem(at: selectedURL, to: payload)
            try Task.checkCancellation()
            let captured = try fingerprint(at: payload)
            try Task.checkCancellation()
            let selection = Selection(name: selectedURL.lastPathComponent, payloadURL: payload,
                                      fingerprint: captured, ownedDirectory: directory)
            transferred = true
            return selection
        }
        return try await withTaskCancellationHandler {
            let selection = try await worker.value
            try Task.checkCancellation()
            return selection
        } onCancel: {
            worker.cancel()
        }
    }

    /// The original caller resolves the source, normalized path, safe URL and
    /// metadata aliases. The potentially large byte reads stay off the UI actor.
    nonisolated static func inspect(request: Request, selection: Selection, enteredPath: String,
                                    target: SkillResourceDraft.Target, safeURL: URL?) async throws -> Review {
        try requireTarget(request: request, target: target)
        let worker = Task.detached(priority: .userInitiated) {
            try Task.checkCancellation()
            // Capturing selection strongly keeps its private tree alive.
            guard try fingerprint(at: selection.payloadURL) == selection.fingerprint else {
                throw Failure.changedSelection
            }
            let destination = try destinationFingerprint(target: target, safeURL: safeURL)
            try Task.checkCancellation()
            return Review(requestID: request.id, source: request.source, selectionID: selection.id,
                          selectionFingerprint: selection.fingerprint, enteredPath: enteredPath,
                          normalizedPath: target.path, destination: destination)
        }
        return try await withTaskCancellationHandler {
            let review = try await worker.value
            try Task.checkCancellation()
            return review
        } onCancel: {
            worker.cancel()
        }
    }

    /// Same-process comparison only. The caller freshly resolves the ORIGINAL
    /// target, calls this, then immediately invokes original addResourceFile with
    /// no await. SkillStore retains its own cross-process transaction authority.
    nonisolated static func requireCommit(_ review: Review, request: Request, selection: Selection,
                                         target: SkillResourceDraft.Target, safeURL: URL?) throws {
        try requireTarget(request: request, target: target)
        guard review.matches(request: request, selection: selection, enteredPath: review.enteredPath),
              review.normalizedPath.utf8.elementsEqual(target.path.utf8) else {
            throw Failure.invalidReview
        }
        guard try fingerprint(at: selection.payloadURL) == review.selectionFingerprint else {
            throw Failure.changedSelection
        }
        guard try destinationFingerprint(target: target, safeURL: safeURL) == review.destination else {
            throw Failure.changedDestination
        }
    }

    nonisolated static func requireTarget(request: Request, target: SkillResourceDraft.Target) throws {
        guard request.path == nil else { throw Failure.invalidReview }
        try SkillResourceDraft.requireSource(request.source, current: target.source)
        guard !target.isMetadata else { throw SkillResourceDraft.Failure.packageMetadata }
        guard !target.path.isEmpty else { throw SkillResourceDraft.Failure.invalidPath }
    }

    nonisolated static func destinationFingerprint(target: SkillResourceDraft.Target,
                                                   safeURL: URL?) throws -> Fingerprint? {
        if target.exists {
            guard let safeURL else { throw Failure.unreadableResource }
            return try fingerprint(at: safeURL)
        }
        guard safeURL == nil else { throw Failure.changedDestination }
        return nil
    }

    nonisolated static func isPickerCancellation(_ error: any Error) -> Bool {
        let cocoa = error as NSError
        return cocoa.domain == NSCocoaErrorDomain && cocoa.code == NSUserCancelledError
    }

    /// A deterministic private byte/tree witness, not a package index. Names are
    /// framed by their UTF-8 length and sorted by exact bytes; hidden entries and
    /// empty directories count. File content is streamed using the original
    /// Store's 1 MiB read size, with no invented file/count/depth limit.
    nonisolated static func fingerprint(at root: URL) throws -> Fingerprint {
        let manager = FileManager.default
        var pending: [(url: URL, path: String)] = [(root, "")]
        var hash = SHA256()
        hash.update(data: Data("HanlinSkillResourceReview/1".utf8))
        var byteCount: Int64 = 0
        var entryCount = 0
        var rootKind: Kind?
        while let item = pending.popLast() {
            try Task.checkCancellation()
            let attributes = try manager.attributesOfItem(atPath: item.url.path)
            let kind = try supportedKind(attributes)
            if rootKind == nil { rootKind = kind }
            let (nextCount, countOverflow) = entryCount.addingReportingOverflow(1)
            guard !countOverflow else { throw Failure.sizeOverflow }
            entryCount = nextCount
            hash.update(data: Data([kind == .file ? 1 : 2]))
            frame(Data(item.path.utf8), into: &hash)
            if kind == .directory {
                let children = try manager.contentsOfDirectory(at: item.url, includingPropertiesForKeys: nil,
                                                               options: [])
                    .sorted { $0.lastPathComponent.utf8.lexicographicallyPrecedes($1.lastPathComponent.utf8) }
                for child in children.reversed() {
                    let path = item.path.isEmpty ? child.lastPathComponent : item.path + "/" + child.lastPathComponent
                    pending.append((child, path))
                }
            } else {
                let input = try FileHandle(forReadingFrom: item.url)
                defer { try? input.close() }
                var fileHash = SHA256()
                var fileBytes: Int64 = 0
                while true {
                    try Task.checkCancellation()
                    let bytes = try input.read(upToCount: 1_048_576) ?? Data()
                    if bytes.isEmpty { break }
                    let (nextBytes, overflow) = fileBytes.addingReportingOverflow(Int64(bytes.count))
                    guard !overflow else { throw Failure.sizeOverflow }
                    fileBytes = nextBytes
                    fileHash.update(data: bytes)
                }
                let after = try manager.attributesOfItem(atPath: item.url.path)
                guard try supportedKind(after) == .file,
                      (attributes[.size] as? NSNumber)?.int64Value == fileBytes,
                      (after[.size] as? NSNumber)?.int64Value == fileBytes,
                      sameFileIdentity(attributes, after) else { throw Failure.changedSelection }
                let (nextBytes, overflow) = byteCount.addingReportingOverflow(fileBytes)
                guard !overflow else { throw Failure.sizeOverflow }
                byteCount = nextBytes
                frame(Data(String(fileBytes).utf8), into: &hash)
                frame(Data(fileHash.finalize()), into: &hash)
            }
        }
        guard let rootKind else { throw Failure.unreadableResource }
        return .init(kind: rootKind, byteCount: byteCount, entryCount: entryCount, sha256: Data(hash.finalize()))
    }

    private nonisolated static func rejectUnsupportedNodes(at root: URL) throws {
        var pending = [root]
        let manager = FileManager.default
        while let url = pending.popLast() {
            try Task.checkCancellation()
            let kind = try supportedKind(manager.attributesOfItem(atPath: url.path))
            if kind == .directory {
                pending.append(contentsOf: try manager.contentsOfDirectory(at: url,
                    includingPropertiesForKeys: nil, options: []))
            }
        }
    }

    private nonisolated static func supportedKind(_ attributes: [FileAttributeKey: Any]) throws -> Kind {
        switch attributes[.type] as? FileAttributeType {
        case .typeRegular: return .file
        case .typeDirectory: return .directory
        default: throw Failure.unsupportedNode
        }
    }

    private nonisolated static func sameFileIdentity(_ first: [FileAttributeKey: Any],
                                                     _ second: [FileAttributeKey: Any]) -> Bool {
        guard let firstDevice = first[.systemNumber] as? NSNumber,
              let secondDevice = second[.systemNumber] as? NSNumber,
              let firstFile = first[.systemFileNumber] as? NSNumber,
              let secondFile = second[.systemFileNumber] as? NSNumber else { return false }
        return firstDevice == secondDevice && firstFile == secondFile
            && (first[.modificationDate] as? Date) == (second[.modificationDate] as? Date)
    }

    private nonisolated static func frame(_ data: Data, into hash: inout SHA256) {
        var count = UInt64(data.count).bigEndian
        withUnsafeBytes(of: &count) { hash.update(data: Data($0)) }
        hash.update(data: data)
    }
}
