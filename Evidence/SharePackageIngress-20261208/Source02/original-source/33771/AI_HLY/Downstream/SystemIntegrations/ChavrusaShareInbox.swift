import HanlinExtensionContracts
import HanlinLocalization
import Foundation
import CoreFoundation
import CryptoKit
import Darwin
import UniformTypeIdentifiers
import ZIPFoundation
import Observation
import HanlinScriptStore
import HanlinScriptExtensions
import HanlinPlatformContracts

struct ChavrusaSharedItem: Codable, Identifiable, Sendable {
    let id: UUID
    let createdAt: Date
    let text: String?
    let url: URL?
    let fileName: String?
}

/// A verified copy prepared by the original Share Inbox implementation.
/// Preparing a draft never sends a message or consumes its source batch.
public struct HanlinSharedDraft: Sendable {
    public let text: String
    public let files: [URL]
    let stagingDirectory: URL?
}

typealias ChavrusaSharedDraft = HanlinSharedDraft

enum ChavrusaShareDraftError: LocalizedError, Sendable {
    case fileLimit, incompleteBatch
    nonisolated var errorDescription: String? {
        switch self {
        case .fileLimit:
            return String(localized: "A draft can include up to five files. Remove an attachment before adding this batch.", bundle: HanlinLocalization.bundle)
        case .incompleteBatch:
            return String(localized: "This batch contains an item that could not be shared. The original items were kept.", bundle: HanlinLocalization.bundle)
        }
    }
}

actor ChavrusaShareInbox {
    static let shared = ChavrusaShareInbox()

    private var groupID: String? {
        HanlinApplicationProcessRuntime.shared.systemIntegrations.shareAppGroupIdentifier
    }
    private let fileName = "share-inbox.json"

    func batch(_ id: UUID) throws -> HanlinShareBatch {
        try ownedStore().batch(id)
    }

    func actionPayload(_ command: HanlinScriptResumeCommand) throws -> HanlinValue {
        try HanlinShareInvocation.payload(for: command, inbox: ownedStore())
    }

    /// Prepare a whole batch before the main actor changes the original Composer.
    /// Source batches stay immutable; cancellation removes only this operation's copy.
    func prepareDraft(batchID: UUID, availableFileSlots: Int) throws -> ChavrusaSharedDraft {
        try Task.checkCancellation()
        let store = try ownedStore()
        let batch = try store.batch(batchID)
        guard !batch.items.contains(where: { $0.content == .rejected }) else {
            throw ChavrusaShareDraftError.incompleteBatch
        }
        let attachments = batch.items.filter { $0.content == .file }
        guard attachments.count <= max(0, min(5, availableFileSlots)) else {
            throw ChavrusaShareDraftError.fileLimit
        }
        let text = batch.items.compactMap { item in
            item.content == .text || item.content == .url ? item.text : nil
        }.joined(separator: "\n\n")
        var staging: URL?
        var files: [URL] = []
        var complete = false
        defer {
            if !complete, let staging { try? FileManager.default.removeItem(at: staging) }
        }
        if !attachments.isEmpty {
            // Original ChatMessages stores attachment URLs; keep accepted copies
            // in application support so a sent message survives temporary-file eviction.
            let support = try FileManager.default.url(for: .applicationSupportDirectory,
                in: .userDomainMask, appropriateFor: nil, create: true)
            let parent = support.appending(path: "SharedChatAttachments", directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700])
            let values = try parent.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            guard values.isDirectory == true, values.isSymbolicLink != true else {
                throw HanlinShareInboxError.invalidPath
            }
            let directory = parent.appending(path: UUID().uuidString, directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false,
                attributes: [.posixPermissions: 0o700, .protectionKey: FileProtectionType.completeUntilFirstUserAuthentication])
            staging = directory
            for item in attachments {
                try Task.checkCancellation()
                let source = try store.ownedFile(batchID: batchID, itemID: item.id)
                let itemDirectory = directory.appending(path: item.id.uuidString, directoryHint: .isDirectory)
                try FileManager.default.createDirectory(at: itemDirectory, withIntermediateDirectories: false,
                    attributes: [.posixPermissions: 0o700])
                var name = (item.name ?? "").replacingOccurrences(of: "\\", with: "/")
                    .components(separatedBy: "/").last ?? ""
                name = String(name.unicodeScalars.filter { !CharacterSet.controlCharacters.contains($0) }
                    .map(String.init).joined().prefix(180))
                if name.isEmpty || name == "." || name == ".." { name = "shared-file" }
                if (name as NSString).pathExtension.isEmpty,
                   let suffix = UTType(item.typeIdentifier)?.preferredFilenameExtension {
                    name += "." + suffix
                }
                let destination = itemDirectory.appending(path: name)
                try copyVerifiedFile(source, item: item, to: destination)
                files.append(destination)
            }
        }
        try Task.checkCancellation()
        complete = true
        return ChavrusaSharedDraft(text: text, files: files, stagingDirectory: staging)
    }

    func discardPreparedDraft(_ draft: ChavrusaSharedDraft) {
        if let directory = draft.stagingDirectory {
            try? FileManager.default.removeItem(at: directory)
        }
    }

    private func copyVerifiedFile(_ source: URL, item: HanlinShareItem, to destination: URL) throws {
        // Reopen without following links, and verify the bytes actually copied.
        // The store's earlier verification alone cannot protect a subsequent copy.
        let inputFD = open(source.path, O_RDONLY | O_NOFOLLOW | O_CLOEXEC)
        guard inputFD >= 0 else { throw HanlinShareInboxError.invalidFile }
        let input = FileHandle(fileDescriptor: inputFD, closeOnDealloc: true)
        defer { try? input.close() }
        var info = stat()
        guard fstat(inputFD, &info) == 0, info.st_mode & mode_t(S_IFMT) == mode_t(S_IFREG),
              info.st_nlink == 1, info.st_size == item.bytes else { throw HanlinShareInboxError.invalidFile }
        let outputFD = open(destination.path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard outputFD >= 0 else { throw HanlinShareInboxError.invalidFile }
        let output = FileHandle(fileDescriptor: outputFD, closeOnDealloc: true)
        defer { try? output.close() }
        try FileManager.default.setAttributes(
            [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication], ofItemAtPath: destination.path)
        var hash = SHA256(), count: Int64 = 0
        while let bytes = try input.read(upToCount: 1024 * 1024), !bytes.isEmpty {
            try Task.checkCancellation()
            count += Int64(bytes.count)
            guard count <= (item.bytes ?? -1) else { throw HanlinShareInboxError.integrityMismatch }
            hash.update(data: bytes)
            try output.write(contentsOf: bytes)
        }
        guard count == item.bytes,
              hash.finalize().map({ String(format: "%02x", $0) }).joined() == item.sha256 else {
            throw HanlinShareInboxError.integrityMismatch
        }
        try output.synchronize()
    }

#if (DEBUG || HANLIN_TESTING) && targetEnvironment(simulator)
    /// Test input only: real original App Group/store APIs; not an OS share-sheet claim.
    func seedDraftAcceptanceIfRequested(_ nonce: UUID) throws {
        let environment = ProcessInfo.processInfo.environment
        guard ["com.itorah.chavrusachat", "com.itorah.hanlinminiapps"].contains(Bundle.main.bundleIdentifier ?? ""),
              environment["HANLIN_AGENT_RUNTIME_UI_ACCEPTANCE"] == "1",
              environment["HANLIN_PHASE2_STORE_ID"] == nonce.uuidString else { return }
        let marker = "SHARE_DRAFT_" + nonce.uuidString
        let store = try ownedStore()
        // Remember the original input batch across relaunch, including after
        // removal from the visible inbox. A UI fixture must never recreate data
        // that the real user-facing removal flow has already hidden.
        let seedKey = "HanlinShareAcceptanceBatch." + nonce.uuidString
        if let savedID = UserDefaults.standard.string(forKey: seedKey) {
            guard let id = UUID(uuidString: savedID),
                  try store.batch(id).items.contains(where: { $0.text == marker }) else {
                throw HanlinShareInboxError.invalidBatch
            }
            return
        }
        if let existing = try store.scan().batches.first(where: { $0.items.contains(where: { $0.text == marker }) }) {
            UserDefaults.standard.set(existing.id.uuidString, forKey: seedKey)
            return
        }
        let id = try store.begin()
        let source = FileManager.default.temporaryDirectory.appending(path: "share-source-" + nonce.uuidString + ".txt")
        defer { try? FileManager.default.removeItem(at: source); try? store.abort(id) }
        try Data(("SHARED_FILE_" + nonce.uuidString).utf8).write(to: source)
        let file = try store.copyFile(source, batchID: id, ordinal: 2,
            typeIdentifier: UTType.plainText.identifier, suggestedName: "shared-note.txt")
        _ = try store.commit(id, items: [
            .text(marker, ordinal: 0, typeIdentifier: UTType.plainText.identifier),
            .text("https://example.org/hanlin-share?case=" + nonce.uuidString,
                  ordinal: 1, typeIdentifier: UTType.url.identifier, isURL: true), file
        ])
        UserDefaults.standard.set(id.uuidString, forKey: seedKey)
    }
#endif

    private func ownedStore() throws -> HanlinShareInboxStore {
        guard let groupID, !groupID.isEmpty, let container = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: groupID
        ) else { throw HanlinShareInboxError.invalidPath }
        return try HanlinShareInboxStore(container: HanlinExtensionHostConfiguration.load().storageContainer(in: container, createIfNeeded: true))
    }

    func pendingItems() throws -> [ChavrusaSharedItem] {
        guard let groupID, !groupID.isEmpty, let container = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: groupID
        ) else { return [] }
        let url = container.appending(path: fileName)
        guard FileManager.default.fileExists(atPath: url.path) else { return [] }
        let items = try JSONDecoder().decode([ChavrusaSharedItem].self, from: Data(contentsOf: url))
        let store = try ownedStore()
        return try items.filter { try !store.isLegacyItemRemoved($0.id) }
    }

    func removeBatchFromInbox(_ id: UUID) throws {
        try ownedStore().removeFromInbox(id)
    }

    func removeLegacyItemFromInbox(_ id: UUID) throws {
        guard try pendingItems().contains(where: { $0.id == id }) else { return }
        try ownedStore().removeLegacyItemFromInbox(id)
    }

    func retryBatch(_ id: UUID) throws -> HanlinShareBatch {
        try ownedStore().retryBatch(id)
    }

    func pendingBatches() throws -> (batches: [HanlinShareBatch], rejected: [UUID?]) {
        guard let groupID, !groupID.isEmpty, let container = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: groupID
        ) else { throw HanlinShareInboxError.invalidPath }
        return try HanlinShareInboxStore(container: HanlinExtensionHostConfiguration.load().storageContainer(in: container, createIfNeeded: true)).scan()
    }

    func ownedFile(batchID: UUID, itemID: UUID) throws -> URL {
        guard let groupID, !groupID.isEmpty, let container = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: groupID
        ) else { throw HanlinShareInboxError.invalidPath }
        return try HanlinShareInboxStore(container: HanlinExtensionHostConfiguration.load().storageContainer(in: container, createIfNeeded: true)).ownedFile(batchID: batchID, itemID: itemID)
    }
}


/// Open In and the Share extension use the same owned ingress batch store.
/// The archive's original filename extension is reconstructed from metadata,
/// never from the opaque UUID used as the stored file's name.
struct HanlinOwnedPackageImport: Identifiable, Sendable {
    let id: UUID
    let batchID: UUID
    let archive: URL
    let stagingDirectory: URL
}

enum HanlinSharedPackageAdmission {
    static let packageType = "com.hanlin.scripting-package"
    static let extensions: Set<String> = ["scripting", "hanlinnativescript", "hanlinexpo", "zip"]

    static func suffix(name: String?, type: String) -> String? {
        let ext = ((name ?? "") as NSString).pathExtension.lowercased()
        if extensions.contains(ext) { return ext }
        // Some providers omit the filename extension. Do not guess a runtime
        // from MIME alone: script.json remains the canonical authority.
        if type == packageType { return "scripting" }
        if UTType(type)?.conforms(to: .zip) == true { return "zip" }
        return nil
    }

    /// Keep ordinary ZIP imports typed as ZIP. A file-open event is not
    /// proof that the sender supplied a MiniApp, even if the OS chose us.
    static func typeIdentifier(forOpenedURL url: URL) -> String? {
        guard url.isFileURL, extensions.contains(url.pathExtension.lowercased()) else { return nil }
        return url.pathExtension.lowercased() == "zip" ? UTType.zip.identifier : packageType
    }

    static func isCandidate(_ item: HanlinShareItem) -> Bool {
        item.content == .file && suffix(name: item.name, type: item.typeIdentifier) != nil
    }

    static func isPackageArchive(_ url: URL) -> Bool {
        let archive: Archive
        do { archive = try Archive(url: url, accessMode: .read) }
        catch { return false }
        // This is discovery only, not validation or extraction. The original
        // package center checks the complete archive, paths, hashes and manifest.
        return archive.contains { entry in
            let parts = entry.path.split(separator: "/", omittingEmptySubsequences: false)
            return entry.type == .file && (parts.count == 1 || parts.count == 2)
                && parts.last == "script.json"
                && !parts.contains(".") && !parts.contains("..")
                && !parts.contains("")
        }
    }
}

extension ChavrusaShareInbox {
    /// The source scope is held by the caller from the OS callback through this
    /// coordinated read. The resulting batch is durable before we return.
    func stageOpenedPackage(_ source: URL, configuration: HanlinExtensionHostConfiguration) throws -> UUID {
        guard let typeIdentifier = HanlinSharedPackageAdmission.typeIdentifier(forOpenedURL: source),
              let group = FileManager.default.containerURL(
                forSecurityApplicationGroupIdentifier: try configuration.requireAppGroupIdentifier())
        else { throw HanlinShareInboxError.invalidFile }
        let store = try HanlinShareInboxStore(container: configuration.storageContainer(in: group, createIfNeeded: true))
        let batchID = try store.begin()
        var committed = false
        defer { if !committed { try? store.abort(batchID) } }
        let coordinator = NSFileCoordinator()
        var coordinationError: NSError?
        var copied: Result<HanlinShareItem, Error>?
        coordinator.coordinate(readingItemAt: source, options: .withoutChanges, error: &coordinationError) { url in
            copied = Result {
                try store.copyFile(url, batchID: batchID, ordinal: 0,
                    typeIdentifier: typeIdentifier,
                    suggestedName: source.lastPathComponent)
            }
        }
        if let coordinationError { throw coordinationError }
        guard let copied else { throw HanlinShareInboxError.invalidFile }
        let item = try copied.get()
        _ = try store.commit(batchID, items: [item])
        committed = true
        return item.id
    }

    func preparePackageImport(batchID: UUID, itemID: UUID) throws -> HanlinOwnedPackageImport? {
        let store = try ownedStore()
        let batch = try store.batch(batchID)
        guard let item = batch.items.first(where: { $0.id == itemID }),
              HanlinSharedPackageAdmission.isCandidate(item),
              let suffix = HanlinSharedPackageAdmission.suffix(name: item.name, type: item.typeIdentifier)
        else { return nil }
        let source = try store.ownedFile(batchID: batchID, itemID: itemID)
        if suffix == "zip", item.typeIdentifier != HanlinSharedPackageAdmission.packageType,
           !HanlinSharedPackageAdmission.isPackageArchive(source) {
            return nil
        }
        try Task.checkCancellation()
        let support = try FileManager.default.url(for: .applicationSupportDirectory,
            in: .userDomainMask, appropriateFor: nil, create: true)
        let parent = support.appending(path: "OwnedMiniAppImports", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700])
        let properties = try parent.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        guard properties.isDirectory == true, properties.isSymbolicLink != true else {
            throw HanlinShareInboxError.invalidPath
        }
        let directory = parent.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false,
            attributes: [.posixPermissions: 0o700, .protectionKey: FileProtectionType.completeUntilFirstUserAuthentication])
        var complete = false
        defer { if !complete { try? FileManager.default.removeItem(at: directory) } }
        var name = (item.name ?? "").replacingOccurrences(of: "\\", with: "/")
            .components(separatedBy: "/").last ?? ""
        name = String(name.unicodeScalars.filter { !CharacterSet.controlCharacters.contains($0) }
            .map(String.init).joined().prefix(160))
        if name.isEmpty || name == "." || name == ".." { name = "MiniApp" }
        if (name as NSString).pathExtension.lowercased() != suffix { name += "." + suffix }
        let destination = directory.appending(path: name)
        // Same secure byte-copy implementation used for original chat drafts.
        try copyVerifiedFile(source, item: item, to: destination)
        try Task.checkCancellation()
        complete = true
        return .init(id: item.id, batchID: batchID, archive: destination, stagingDirectory: directory)
    }

    func nextPackageImport(excluding handled: Set<UUID>) throws -> (selection: HanlinOwnedPackageImport?, failed: Set<UUID>) {
        var failed = Set<UUID>()
        for batch in try ownedStore().scan().batches {
            for item in batch.items where !handled.contains(item.id) && HanlinSharedPackageAdmission.isCandidate(item) {
                do {
                    if let candidate = try preparePackageImport(batchID: batch.id, itemID: item.id) {
                        return (candidate, failed)
                    }
                } catch is CancellationError { throw CancellationError() }
                catch { failed.insert(item.id) }
            }
        }
        return (nil, failed)
    }

    func discardPackageImport(_ selection: HanlinOwnedPackageImport) {
        // Only the operation's own named copy is disposable, never the batch.
        try? FileManager.default.removeItem(at: selection.stagingDirectory)
    }
}

/// One in-process reservation across all windows. Persistent reviewed markers
/// are per immutable item; ordinary shared documents and original bytes stay
/// available. Dismissed/failed packages can be retried explicitly from Inbox.
@MainActor
@Observable
final class HanlinPackageIngressCoordinator {
    static let shared = HanlinPackageIngressCoordinator()
    private(set) var revision = 0
    private(set) var active = false
    private(set) var failedItemCount = 0
    private var failedItems = Set<UUID>()
    private var openingURLs = Set<URL>()
    private let reviewedKey = "HanlinPackageIngress.reviewed.v1"

    private init() {
        // No payload, path, or trust decision crosses this notification.
        // It only wakes a rescan of the authenticated local App Group store.
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
            nil, { _, _, _, _, _ in
                Task { @MainActor in HanlinPackageIngressCoordinator.shared.signal() }
            }, "com.hanlin.miniapps.package-ingress" as CFString, nil, .deliverImmediately)
    }

    func signal() { revision += 1 }

    func stage(_ url: URL, configuration: HanlinExtensionHostConfiguration,
               completion: @escaping @MainActor (Error?) -> Void) {
        guard openingURLs.insert(url).inserted else { return }
        let scoped = url.startAccessingSecurityScopedResource()
        Task {
            defer {
                if scoped { url.stopAccessingSecurityScopedResource() }
                openingURLs.remove(url)
            }
            do {
                _ = try await ChavrusaShareInbox.shared.stageOpenedPackage(url, configuration: configuration)
                revision += 1
                completion(nil)
            } catch { completion(error) }
        }
    }

    private var reviewed: Set<UUID> {
        Set((UserDefaults.standard.stringArray(forKey: reviewedKey) ?? []).compactMap(UUID.init(uuidString:)))
    }

    func claimNext(platform: HanlinScriptingPlatform) async throws -> HanlinOwnedPackageImport? {
        guard !active, !platform.hasImportPresentation, !platform.isTransferringProductData,
              platform.activity != .installing, platform.activity != .importing else { return nil }
        active = true
        do {
            let scan = try await ChavrusaShareInbox.shared.nextPackageImport(excluding: reviewed.union(failedItems))
            failedItems.formUnion(scan.failed)
            failedItemCount = failedItems.count
            guard let selection = scan.selection else {
                active = false
                return nil
            }
            guard !Task.isCancelled, !platform.hasImportPresentation,
                  !platform.isTransferringProductData,
                  platform.activity != .installing, platform.activity != .importing else {
                await ChavrusaShareInbox.shared.discardPackageImport(selection)
                active = false
                return nil
            }
            return selection
        } catch {
            active = false
            throw error
        }
    }

    func claim(batchID: UUID, itemID: UUID, platform: HanlinScriptingPlatform) async throws -> HanlinOwnedPackageImport? {
        guard !active, !platform.hasImportPresentation, !platform.isTransferringProductData,
              platform.activity != .installing, platform.activity != .importing else { return nil }
        active = true
        do {
            guard let selection = try await ChavrusaShareInbox.shared.preparePackageImport(batchID: batchID, itemID: itemID) else {
                active = false
                return nil
            }
            guard !Task.isCancelled, !platform.hasImportPresentation,
                  !platform.isTransferringProductData,
                  platform.activity != .installing, platform.activity != .importing else {
                await ChavrusaShareInbox.shared.discardPackageImport(selection)
                active = false
                return nil
            }
            failedItems.remove(itemID)
            failedItemCount = failedItems.count
            return selection
        } catch {
            active = false
            throw error
        }
    }

    func finish(_ selection: HanlinOwnedPackageImport) {
        var completed = reviewed
        completed.insert(selection.id)
        UserDefaults.standard.set(completed.map(\.uuidString).sorted(), forKey: reviewedKey)
        Task {
            await ChavrusaShareInbox.shared.discardPackageImport(selection)
            active = false
            revision += 1
        }
    }
}
