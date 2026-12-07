import CryptoKit
import Darwin
import Foundation

/// Immutable ingress, before any installed action has been selected or executed.
public struct HanlinShareBatch: Codable, Identifiable, Sendable, Equatable {
    public let schemaVersion: Int
    public let id: UUID
    public let createdAt: Date
    public let items: [HanlinShareItem]
}

public struct HanlinShareItem: Codable, Identifiable, Sendable, Equatable {
    public enum Content: String, Codable, Sendable { case text, url, file, rejected }
    public enum Failure: String, Codable, Sendable { case unsupportedType, providerFailed, copyFailed }
    public let id: UUID
    public let ordinal: Int
    public let content: Content
    public let typeIdentifier: String
    public let name: String?
    public let text: String?
    public let file: String?
    public let bytes: Int64?
    public let sha256: String?
    public let failure: Failure?

    public static func text(_ value: String, ordinal: Int, typeIdentifier: String, isURL: Bool = false) -> Self {
        .init(id: UUID(), ordinal: ordinal, content: isURL ? .url : .text, typeIdentifier: typeIdentifier,
              name: nil, text: value, file: nil, bytes: nil, sha256: nil, failure: nil)
    }

    public static func rejected(ordinal: Int, typeIdentifier: String, failure: Failure) -> Self {
        .init(id: UUID(), ordinal: ordinal, content: .rejected, typeIdentifier: typeIdentifier,
              name: nil, text: nil, file: nil, bytes: nil, sha256: nil, failure: failure)
    }
}

public enum HanlinShareInboxError: Error, Sendable, Equatable {
    case invalidPath, invalidBatch, invalidFile, integrityMismatch, retryInProgress
}

/// The existing ScriptStore product owns ingress files; no runtime is linked or
/// launched by this store. Each extension instance has its own private staging
/// directory and publishes the complete batch with one same-volume rename.
public struct HanlinShareInboxStore: Sendable {
    public let directory: URL

    public init(container: URL) throws {
        try Self.requireDirectory(container)
        directory = container.appending(path: "ShareInbox", directoryHint: .isDirectory)
        try Self.createDirectory(directory)
        try Self.createDirectory(directory.appending(path: "Staging", directoryHint: .isDirectory))
        try Self.createDirectory(directory.appending(path: "Batches", directoryHint: .isDirectory))
        for name in ["RemovedBatches", "RemovedLegacyItems", "Retries"] {
            try Self.createDirectory(directory.appending(path: name, directoryHint: .isDirectory))
        }
    }

    public func begin() throws -> UUID {
        let id = UUID()
        let staging = try stagingDirectory(id)
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: false, attributes: Self.protection)
        let descriptor = try Self.openStagingDirectory(staging)
        defer { close(descriptor) }
        try Self.createDirectory(staging.appending(path: "Files", directoryHint: .isDirectory))
        try Self.writeStagingOwnership(id, at: staging, descriptor: descriptor)
        return id
    }

    /// Call *inside* NSItemProvider's file-representation completion handler.
    /// Neither this URL nor the provider's temporary URL is saved in metadata.
    public func copyFile(_ source: URL, batchID: UUID, ordinal: Int, typeIdentifier: String,
                         suggestedName: String? = nil) throws -> HanlinShareItem {
        try copyFile(source, batchID: batchID, ordinal: ordinal, typeIdentifier: typeIdentifier,
                     suggestedName: suggestedName, checkingCancellation: {})
    }

    /// The asynchronous provider loader supplies its original request lifetime.
    /// Synchronous callers retain the same public API and copy behavior.
    func copyFile(_ source: URL, batchID: UUID, ordinal: Int, typeIdentifier: String,
                  suggestedName: String?, checkingCancellation: @Sendable () throws -> Void) throws -> HanlinShareItem {
        try checkingCancellation()
        guard source.isFileURL else { throw HanlinShareInboxError.invalidFile }
        let staging = try stagingDirectory(batchID)
        try Self.requireDirectory(staging)
        let files = staging.appending(path: "Files", directoryHint: .isDirectory)
        try Self.requireDirectory(files)
        let id = UUID()
        let destination = files.appending(path: id.uuidString.lowercased())
        let scoped = source.startAccessingSecurityScopedResource()
        defer { if scoped { source.stopAccessingSecurityScopedResource() } }
        let inputFD = open(source.path, O_RDONLY | O_NOFOLLOW | O_CLOEXEC)
        guard inputFD >= 0 else { throw HanlinShareInboxError.invalidFile }
        let input = FileHandle(fileDescriptor: inputFD, closeOnDealloc: true)
        defer { try? input.close() }
        var info = stat()
        guard fstat(inputFD, &info) == 0, info.st_mode & mode_t(S_IFMT) == mode_t(S_IFREG) else {
            throw HanlinShareInboxError.invalidFile
        }
        let outputFD = open(destination.path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard outputFD >= 0 else { throw HanlinShareInboxError.invalidFile }
        let output = FileHandle(fileDescriptor: outputFD, closeOnDealloc: true)
        var complete = false
        defer {
            try? output.close()
            if !complete { try? FileManager.default.removeItem(at: destination) }
        }
        if !Self.protection.isEmpty { try FileManager.default.setAttributes(Self.protection, ofItemAtPath: destination.path) }
        var hash = SHA256(), count: Int64 = 0
        while true {
            try checkingCancellation()
            guard let data = try input.read(upToCount: 1024 * 1024), !data.isEmpty else { break }
            try checkingCancellation()
            try output.write(contentsOf: data)
            hash.update(data: data)
            count += Int64(data.count)
        }
        try checkingCancellation()
        try output.synchronize()
        try checkingCancellation()
        complete = true
        return .init(id: id, ordinal: ordinal, content: .file, typeIdentifier: typeIdentifier,
                     name: suggestedName ?? source.lastPathComponent, text: nil,
                     file: id.uuidString.lowercased(), bytes: count,
                     sha256: hash.finalize().map { String(format: "%02x", $0) }.joined(), failure: nil)
    }

    public func commit(_ id: UUID, items: [HanlinShareItem], createdAt: Date = .now) throws -> HanlinShareBatch {
        let staging = try stagingDirectory(id)
        try Self.requireDirectory(staging)
        let batch = HanlinShareBatch(schemaVersion: 1, id: id, createdAt: createdAt, items: items)
        try validate(batch, at: staging, verifyFiles: true)
        let metadata = staging.appending(path: "batch.json")
        try JSONEncoder().encode(batch).write(to: metadata, options: .atomic)
        if !Self.protection.isEmpty { try FileManager.default.setAttributes(Self.protection, ofItemAtPath: metadata.path) }
        let destination = try batchDirectory(id)
        try FileManager.default.moveItem(at: staging, to: destination)
        return batch
    }

    /// A reopened store may abort the original staging directory. Legacy or
    /// unbound staging is preserved; the current path is never adopted as proof.
    public func abort(_ id: UUID) throws {
        let staging = try stagingDirectory(id)
        try Self.requireDirectory(staging)
        let descriptor = try Self.openStagingDirectory(staging)
        defer { close(descriptor) }
        let receipt = try Self.readStagingOwnership(id, at: staging, descriptor: descriptor)
        let current = try Self.requireCurrentStagingDirectory(staging, descriptor: descriptor)
        guard receipt == StagingOwnershipReceipt(batchID: id, identity: current) else {
            throw HanlinShareInboxError.invalidPath
        }
        // This action-time check cannot lock the pathname against substitution
        // after the check. Keep the original directory FD alive through removal.
        try FileManager.default.removeItem(at: staging)
    }

    /// A malformed batch is reported separately; it cannot starve healthy ingress.
    /// Original staging, historical share-inbox.json and rejected batches stay put.
    public func scan() throws -> (batches: [HanlinShareBatch], rejected: [UUID?]) {
        let batches = directory.appending(path: "Batches", directoryHint: .isDirectory)
        try Self.requireDirectory(batches)
        var accepted: [HanlinShareBatch] = [], rejected: [UUID?] = []
        for child in try FileManager.default.contentsOfDirectory(at: batches, includingPropertiesForKeys: nil) {
            guard let id = UUID(uuidString: child.lastPathComponent), child.lastPathComponent == id.uuidString.lowercased() else {
                rejected.append(nil); continue
            }
            do {
                try Self.requireDirectory(child)
                let metadata = child.appending(path: "batch.json")
                let batch = try JSONDecoder().decode(HanlinShareBatch.self, from: Self.readRegularFile(metadata))
                guard batch.id == id else { throw HanlinShareInboxError.invalidBatch }
                try validate(batch, at: child, verifyFiles: false)
                if try !isRemoved(id, legacy: false) { accepted.append(batch) }
            } catch { rejected.append(id) }
        }
        return (accepted.sorted { $0.createdAt < $1.createdAt }, rejected)
    }

    public func ownedFile(batchID: UUID, itemID: UUID) throws -> URL {
        let root = try batchDirectory(batchID)
        let batch = try self.batch(batchID)
        guard let item = batch.items.first(where: { $0.id == itemID && $0.content == .file }) else {
            throw HanlinShareInboxError.invalidFile
        }
        return try verify(item, at: root)
    }

    public func batch(_ id: UUID) throws -> HanlinShareBatch {
        let root = try batchDirectory(id)
        try Self.requireDirectory(root)
        let batch = try JSONDecoder().decode(HanlinShareBatch.self, from: Self.readRegularFile(root.appending(path: "batch.json")))
        guard batch.id == id else { throw HanlinShareInboxError.invalidBatch }
        try validate(batch, at: root, verifyFiles: false)
        return batch
    }

    /// Remove only this record from the visible inbox. Immutable ingress remains
    /// readable by an already queued invocation, an open preview or a draft copy.
    /// In particular, this never unlinks a source file or rewrites legacy JSON.
    public func removeFromInbox(_ id: UUID) throws {
        _ = try batch(id)
        try markRemoved(id, legacy: false)
    }

    public func restoreToInbox(_ id: UUID) throws {
        _ = try batch(id)
        try restoreRecord(id, legacy: false)
    }

    public func removeLegacyItemFromInbox(_ id: UUID) throws {
        try markRemoved(id, legacy: true)
    }

    public func isLegacyItemRemoved(_ id: UUID) throws -> Bool {
        try isRemoved(id, legacy: true)
    }

    public func restoreLegacyItemToInbox(_ id: UUID) throws {
        try restoreRecord(id, legacy: true)
    }

    /// An explicit retry gets a fresh immutable batch and thus a fresh queue ID.
    /// Concurrent windows/processes and repeated taps reuse the same successor;
    /// a later retry belongs to that successor, never to the completed command.
    /// The caller must first verify the original receipt permits an explicit retry.
    public func retryBatch(_ id: UUID) throws -> HanlinShareBatch {
        let retries = directory.appending(path: "Retries", directoryHint: .isDirectory)
        try Self.requireDirectory(directory)
        try Self.requireDirectory(retries)
        let lockURL = retries.appending(path: id.uuidString.lowercased() + ".lock")
        let descriptor = open(lockURL.path, O_RDWR | O_CREAT | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard descriptor >= 0 else { throw HanlinShareInboxError.invalidFile }
        defer { close(descriptor) }
        var info = stat()
        guard fstat(descriptor, &info) == 0, info.st_mode & mode_t(S_IFMT) == mode_t(S_IFREG),
              info.st_nlink == 1 else { throw HanlinShareInboxError.invalidFile }
        guard flock(descriptor, LOCK_EX | LOCK_NB) == 0 else { throw HanlinShareInboxError.retryInProgress }
        defer { flock(descriptor, LOCK_UN) }

        let recordURL = retries.appending(path: id.uuidString.lowercased() + ".json")
        if FileManager.default.fileExists(atPath: recordURL.path) {
            let record = try JSONDecoder().decode(RetryRecord.self, from: Self.readRegularFile(recordURL))
            guard record.originalID == id, record.batchID != id else { throw HanlinShareInboxError.invalidBatch }
            return try batch(record.batchID)
        }
        let original = try batch(id)
        guard !original.items.contains(where: { $0.content == .rejected }) else {
            throw HanlinShareInboxError.invalidBatch
        }
        let nextID = try begin()
        defer { try? abort(nextID) }
        let items = try original.items.map { item -> HanlinShareItem in
            switch item.content {
            case .text, .url:
                return .text(item.text ?? "", ordinal: item.ordinal,
                             typeIdentifier: item.typeIdentifier, isURL: item.content == .url)
            case .file:
                let source = try ownedFile(batchID: id, itemID: item.id)
                let copy = try copyFile(source, batchID: nextID, ordinal: item.ordinal,
                                       typeIdentifier: item.typeIdentifier, suggestedName: item.name)
                guard copy.bytes == item.bytes, copy.sha256 == item.sha256 else {
                    throw HanlinShareInboxError.integrityMismatch
                }
                return copy
            case .rejected:
                throw HanlinShareInboxError.invalidBatch
            }
        }
        let next = try commit(nextID, items: items)
        try Self.writeRecord(RetryRecord(originalID: id, batchID: next.id), to: recordURL)
        return next
    }

    private static let stagingOwnershipName = ".hanlin-staging-ownership-v1.json"
    private static let maximumStagingOwnershipBytes = 4096

    private struct StagingOwnershipReceipt: Codable, Equatable {
        let schemaVersion: Int
        let batchID: UUID
        let device: Int64
        let inode: UInt64
        let birthSeconds: Int64
        let birthNanoseconds: Int64

        init(batchID: UUID, identity: stat) {
            schemaVersion = 1
            self.batchID = batchID
            device = Int64(identity.st_dev)
            inode = UInt64(identity.st_ino)
            birthSeconds = Int64(identity.st_birthtimespec.tv_sec)
            birthNanoseconds = Int64(identity.st_birthtimespec.tv_nsec)
        }
    }

    private static func openStagingDirectory(_ url: URL) throws -> Int32 {
        let descriptor = open(url.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard descriptor >= 0 else { throw HanlinShareInboxError.invalidPath }
        do {
            _ = try requireCurrentStagingDirectory(url, descriptor: descriptor)
            return descriptor
        } catch {
            close(descriptor)
            throw error
        }
    }

    private static func requireCurrentStagingDirectory(_ url: URL, descriptor: Int32) throws -> stat {
        var retained = stat(), current = stat()
        guard url.isFileURL, fstat(descriptor, &retained) == 0,
              lstat(url.path, &current) == 0,
              retained.st_mode & mode_t(S_IFMT) == mode_t(S_IFDIR),
              current.st_mode & mode_t(S_IFMT) == mode_t(S_IFDIR),
              retained.st_dev == current.st_dev, retained.st_ino == current.st_ino,
              retained.st_birthtimespec.tv_sec == current.st_birthtimespec.tv_sec,
              retained.st_birthtimespec.tv_nsec == current.st_birthtimespec.tv_nsec else {
            throw HanlinShareInboxError.invalidPath
        }
        return retained
    }

    private static func stagingOwnershipData(_ receipt: StagingOwnershipReceipt) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(receipt)
    }

    private static func requireCurrentStagingReceipt(_ url: URL, descriptor: Int32) throws -> stat {
        var retained = stat(), current = stat()
        guard fstat(descriptor, &retained) == 0, lstat(url.path, &current) == 0,
              retained.st_mode & mode_t(S_IFMT) == mode_t(S_IFREG),
              current.st_mode & mode_t(S_IFMT) == mode_t(S_IFREG),
              retained.st_nlink == 1, current.st_nlink == 1,
              retained.st_dev == current.st_dev, retained.st_ino == current.st_ino else {
            throw HanlinShareInboxError.invalidFile
        }
        return retained
    }

    private static func writeStagingOwnership(_ id: UUID, at staging: URL, descriptor: Int32) throws {
        let identity = try requireCurrentStagingDirectory(staging, descriptor: descriptor)
        let receipt = StagingOwnershipReceipt(batchID: id, identity: identity)
        let data = try stagingOwnershipData(receipt)
        guard data.count <= maximumStagingOwnershipBytes else { throw HanlinShareInboxError.invalidFile }
        let receiptURL = staging.appending(path: stagingOwnershipName)
        let receiptFD = openat(descriptor, stagingOwnershipName,
            O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard receiptFD >= 0 else { throw HanlinShareInboxError.invalidFile }
        let handle = FileHandle(fileDescriptor: receiptFD, closeOnDealloc: true)
        defer { try? handle.close() }
        _ = try requireCurrentStagingReceipt(receiptURL, descriptor: receiptFD)
        try handle.write(contentsOf: data)
        if !protection.isEmpty {
            _ = try requireCurrentStagingDirectory(staging, descriptor: descriptor)
            _ = try requireCurrentStagingReceipt(receiptURL, descriptor: receiptFD)
            try FileManager.default.setAttributes(protection, ofItemAtPath: receiptURL.path)
        }
        try handle.synchronize()
        let written = try requireCurrentStagingReceipt(receiptURL, descriptor: receiptFD)
        let current = try requireCurrentStagingDirectory(staging, descriptor: descriptor)
        guard written.st_size == Int64(data.count),
              receipt == StagingOwnershipReceipt(batchID: id, identity: current) else {
            throw HanlinShareInboxError.invalidPath
        }
    }

    private static func readStagingOwnership(_ id: UUID, at staging: URL,
                                             descriptor: Int32) throws -> StagingOwnershipReceipt {
        let identity = try requireCurrentStagingDirectory(staging, descriptor: descriptor)
        let receiptURL = staging.appending(path: stagingOwnershipName)
        // Nonblocking open prevents a substituted FIFO from waiting before the
        // regular-file check. A symlink or a shared hard link is never a receipt.
        let receiptFD = openat(descriptor, stagingOwnershipName, O_RDONLY | O_NONBLOCK | O_NOFOLLOW | O_CLOEXEC)
        guard receiptFD >= 0 else { throw HanlinShareInboxError.invalidFile }
        let handle = FileHandle(fileDescriptor: receiptFD, closeOnDealloc: true)
        defer { try? handle.close() }
        let before = try requireCurrentStagingReceipt(receiptURL, descriptor: receiptFD)
        guard before.st_size > 0, before.st_size <= Int64(maximumStagingOwnershipBytes),
              let data = try handle.read(upToCount: maximumStagingOwnershipBytes + 1),
              Int64(data.count) == before.st_size,
              (try handle.read(upToCount: 1) ?? Data()).isEmpty else {
            throw HanlinShareInboxError.invalidFile
        }
        let after = try requireCurrentStagingReceipt(receiptURL, descriptor: receiptFD)
        guard before.st_size == after.st_size,
              before.st_mtimespec.tv_sec == after.st_mtimespec.tv_sec,
              before.st_mtimespec.tv_nsec == after.st_mtimespec.tv_nsec,
              before.st_ctimespec.tv_sec == after.st_ctimespec.tv_sec,
              before.st_ctimespec.tv_nsec == after.st_ctimespec.tv_nsec else {
            throw HanlinShareInboxError.invalidFile
        }
        let receipt: StagingOwnershipReceipt
        do { receipt = try JSONDecoder().decode(StagingOwnershipReceipt.self, from: data) }
        catch { throw HanlinShareInboxError.invalidBatch }
        // This private schema has one canonical encoding. Reject extra or
        // duplicate keys, alternate types/spellings and unsupported versions.
        guard receipt.schemaVersion == 1, receipt.batchID == id,
              data == (try stagingOwnershipData(receipt)) else {
            throw HanlinShareInboxError.invalidBatch
        }
        guard receipt == StagingOwnershipReceipt(batchID: id, identity: identity) else {
            throw HanlinShareInboxError.invalidPath
        }
        return receipt
    }

    private struct RetryRecord: Codable {
        let originalID: UUID
        let batchID: UUID
    }

    private struct RemovalRecord: Codable {
        let id: UUID
    }

    private func removalURL(_ id: UUID, legacy: Bool) throws -> URL {
        try Self.requireDirectory(directory)
        let parent = directory.appending(path: legacy ? "RemovedLegacyItems" : "RemovedBatches", directoryHint: .isDirectory)
        try Self.requireDirectory(parent)
        return parent.appending(path: id.uuidString.lowercased() + ".json")
    }

    private func isRemoved(_ id: UUID, legacy: Bool) throws -> Bool {
        let url = try removalURL(id, legacy: legacy)
        guard FileManager.default.fileExists(atPath: url.path) else { return false }
        let record = try JSONDecoder().decode(RemovalRecord.self, from: Self.readRegularFile(url))
        guard record.id == id else { throw HanlinShareInboxError.invalidBatch }
        return true
    }

    private func markRemoved(_ id: UUID, legacy: Bool) throws {
        if try isRemoved(id, legacy: legacy) { return }
        try Self.writeRecord(RemovalRecord(id: id), to: removalURL(id, legacy: legacy))
    }

    private func restoreRecord(_ id: UUID, legacy: Bool) throws {
        guard try isRemoved(id, legacy: legacy) else { return }
        try FileManager.default.removeItem(at: removalURL(id, legacy: legacy))
    }

    private static func writeRecord<T: Encodable>(_ record: T, to url: URL) throws {
        try JSONEncoder().encode(record).write(to: url, options: .atomic)
        if !protection.isEmpty { try FileManager.default.setAttributes(protection, ofItemAtPath: url.path) }
    }

    private func validate(_ batch: HanlinShareBatch, at root: URL, verifyFiles: Bool) throws {
        guard batch.schemaVersion == 1, !batch.items.isEmpty,
              batch.createdAt.timeIntervalSince1970.isFinite,
              Set(batch.items.map(\.id)).count == batch.items.count,
              batch.items.map(\.ordinal) == Array(0..<batch.items.count) else { throw HanlinShareInboxError.invalidBatch }
        for item in batch.items {
            guard !item.typeIdentifier.isEmpty else { throw HanlinShareInboxError.invalidBatch }
            switch item.content {
            case .file:
                guard item.file == item.id.uuidString.lowercased(), let bytes = item.bytes, bytes >= 0,
                      let sha = item.sha256, sha.count == 64, sha.allSatisfy({ $0.isHexDigit }),
                      item.text == nil, item.failure == nil else { throw HanlinShareInboxError.invalidBatch }
                if verifyFiles { _ = try verify(item, at: root) }
            case .text, .url:
                guard item.text != nil, item.file == nil, item.bytes == nil, item.sha256 == nil, item.failure == nil else {
                    throw HanlinShareInboxError.invalidBatch
                }
            case .rejected:
                guard item.failure != nil, item.text == nil, item.file == nil, item.bytes == nil, item.sha256 == nil else {
                    throw HanlinShareInboxError.invalidBatch
                }
            }
        }
    }

    private func verify(_ item: HanlinShareItem, at root: URL) throws -> URL {
        let files = root.appending(path: "Files", directoryHint: .isDirectory)
        try Self.requireDirectory(files)
        guard item.file == item.id.uuidString.lowercased() else { throw HanlinShareInboxError.invalidFile }
        let url = files.appending(path: item.id.uuidString.lowercased())
        let fd = open(url.path, O_RDONLY | O_NOFOLLOW | O_CLOEXEC)
        guard fd >= 0 else { throw HanlinShareInboxError.invalidFile }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        defer { try? handle.close() }
        var info = stat()
        guard fstat(fd, &info) == 0, info.st_mode & mode_t(S_IFMT) == mode_t(S_IFREG), info.st_nlink == 1 else {
            throw HanlinShareInboxError.invalidFile
        }
        var hash = SHA256(), bytes: Int64 = 0
        while let data = try handle.read(upToCount: 1024 * 1024), !data.isEmpty {
            hash.update(data: data); bytes += Int64(data.count)
        }
        guard bytes == item.bytes, hash.finalize().map({ String(format: "%02x", $0) }).joined() == item.sha256 else {
            throw HanlinShareInboxError.integrityMismatch
        }
        return url
    }

    private func stagingDirectory(_ id: UUID) throws -> URL { try child("Staging", id) }
    private func batchDirectory(_ id: UUID) throws -> URL { try child("Batches", id) }
    private func child(_ parent: String, _ id: UUID) throws -> URL {
        try Self.requireDirectory(directory)
        let base = directory.appending(path: parent, directoryHint: .isDirectory)
        try Self.requireDirectory(base)
        return base.appending(path: id.uuidString.lowercased(), directoryHint: .isDirectory)
    }

    private static var protection: [FileAttributeKey: Any] {
        #if os(iOS)
        [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication]
        #else
        [:]
        #endif
    }

    private static func createDirectory(_ url: URL) throws {
        do {
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false, attributes: protection)
        } catch let error as NSError where error.domain == NSCocoaErrorDomain && error.code == CocoaError.fileWriteFileExists.rawValue {
            // Reopen/concurrent initialization is expected. Only the exact
            // already-exists error is tolerated, followed by the same no-link
            // real-directory check; other filesystem failures still propagate.
        }
        try requireDirectory(url)
    }

    private static func requireDirectory(_ url: URL) throws {
        guard url.isFileURL else { throw HanlinShareInboxError.invalidPath }
        let values = try url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        guard values.isDirectory == true, values.isSymbolicLink != true else { throw HanlinShareInboxError.invalidPath }
    }

    private static func readRegularFile(_ url: URL) throws -> Data {
        let fd = open(url.path, O_RDONLY | O_NOFOLLOW | O_CLOEXEC)
        guard fd >= 0 else { throw HanlinShareInboxError.invalidFile }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        defer { try? handle.close() }
        var info = stat()
        guard fstat(fd, &info) == 0, info.st_mode & mode_t(S_IFMT) == mode_t(S_IFREG), info.st_nlink == 1 else {
            throw HanlinShareInboxError.invalidFile
        }
        return try handle.readToEnd() ?? Data()
    }
}
