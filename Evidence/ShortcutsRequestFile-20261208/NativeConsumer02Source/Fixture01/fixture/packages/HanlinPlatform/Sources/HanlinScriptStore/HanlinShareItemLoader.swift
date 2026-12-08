import Foundation
import UniformTypeIdentifiers

public enum HanlinShareItemLoader {

    /// Snapshots each extension item's body and attachment membership before
    /// loading providers. The caller still owns atomic commit and cancellation.
    @MainActor
    public static func load(_ extensionItems: [NSExtensionItem], store: HanlinShareInboxStore,
                            batchID: UUID) async throws -> [HanlinShareItem] {
        try Task.checkCancellation()
        let inputs = extensionItems.map {
            (body: $0.attributedContentText?.string, providers: $0.attachments ?? [])
        }
        var items: [HanlinShareItem] = []
        for input in inputs {
            try Task.checkCancellation()
            var attachments: [HanlinShareItem] = []
            for provider in input.providers {
                attachments.append(try await load(
                    provider, store: store, batchID: batchID, ordinal: attachments.count
                ))
            }
            // A body may repeat a plain-text attachment. Preserve distinct
            // bytes, typed URLs, failures and repeated items in other inputs.
            if let body = input.body, !body.isEmpty,
               !attachments.contains(where: {
                   $0.content == .text && $0.text?.utf8.elementsEqual(body.utf8) == true
               }) {
                items.append(.text(body, ordinal: items.count, typeIdentifier: UTType.plainText.identifier))
            }
            for attachment in attachments {
                items.append(.init(
                    id: attachment.id, ordinal: items.count, content: attachment.content,
                    typeIdentifier: attachment.typeIdentifier, name: attachment.name,
                    text: attachment.text, file: attachment.file, bytes: attachment.bytes,
                    sha256: attachment.sha256, failure: attachment.failure
                ))
            }
        }
        try Task.checkCancellation()
        return items
    }

    /// Waits for the same owned snapshot while making cancellation independent
    /// of whether the item provider invokes its completion after Progress.cancel().
    @MainActor
    public static func load(_ provider: NSItemProvider, store: HanlinShareInboxStore,
                            batchID: UUID, ordinal: Int) async throws -> HanlinShareItem {
        let pending = HanlinShareItemLoadContinuation()
        let item = try await withTaskCancellationHandler {
            try Task.checkCancellation()
            return try await withCheckedThrowingContinuation { continuation in
                guard pending.begin(continuation) else { return }
                let progress = load(
                    provider, store: store, batchID: batchID, ordinal: ordinal,
                    checkingCancellation: { try pending.checkCancellation() }
                ) { pending.complete($0) }
                pending.install(progress)
            }
        } onCancel: {
            pending.cancel()
        }
        try Task.checkCancellation()
        return item
    }

    /// Completion receives an owned snapshot, never an NSItemProvider URL.
    /// The copy must finish before the provider callback returns.
    @discardableResult
    public static func load(_ provider: NSItemProvider, store: HanlinShareInboxStore,
                            batchID: UUID, ordinal: Int,
                            completion: @escaping @Sendable (HanlinShareItem) -> Void) -> Progress? {
        load(provider, store: store, batchID: batchID, ordinal: ordinal,
             checkingCancellation: {}, completion: completion)
    }

    private static func load(_ provider: NSItemProvider, store: HanlinShareInboxStore,
                             batchID: UUID, ordinal: Int,
                             checkingCancellation: @escaping @Sendable () throws -> Void,
                             completion: @escaping @Sendable (HanlinShareItem) -> Void) -> Progress? {
        let fileType = provider.registeredTypeIdentifiers.first {
            guard let type = UTType($0) else { return false }
            return type.conforms(to: .data) && !type.conforms(to: .text) && !type.conforms(to: .url)
        }
        if let fileType {
            let name = provider.suggestedName
            return provider.loadFileRepresentation(forTypeIdentifier: fileType) { url, error in
                guard error == nil, let url else {
                    completion(.rejected(ordinal: ordinal, typeIdentifier: fileType, failure: .providerFailed)); return
                }
                copy(url, store: store, batchID: batchID, ordinal: ordinal, type: fileType, name: name,
                     checkingCancellation: checkingCancellation, completion: completion)
            }
        }
        if provider.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
            let name = provider.suggestedName
            return provider.loadObject(ofClass: URL.self) { url, error in
                guard error == nil, let url else {
                    completion(.rejected(ordinal: ordinal, typeIdentifier: UTType.url.identifier, failure: .providerFailed)); return
                }
                if url.isFileURL {
                    copy(url, store: store, batchID: batchID, ordinal: ordinal, type: UTType.fileURL.identifier, name: name,
                         checkingCancellation: checkingCancellation, completion: completion)
                } else {
                    completion(.text(url.absoluteString, ordinal: ordinal, typeIdentifier: UTType.url.identifier, isURL: true))
                }
            }
        }
        if provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) {
            return provider.loadObject(ofClass: String.self) { text, error in
                guard error == nil, let text else {
                    completion(.rejected(ordinal: ordinal, typeIdentifier: UTType.plainText.identifier, failure: .providerFailed)); return
                }
                completion(.text(text, ordinal: ordinal, typeIdentifier: UTType.plainText.identifier))
            }
        }
        // Preserve the existing URL and plain-text priorities. Textual documents
        // offered only as files retain their bytes through the original copy.
        let textFileType = provider.registeredTypeIdentifiers.first {
            guard let type = UTType($0) else { return false }
            return type.conforms(to: .data) && type.conforms(to: .text)
                && !type.conforms(to: .plainText) && !type.conforms(to: .url)
        }
        if let textFileType {
            let name = provider.suggestedName
            return provider.loadFileRepresentation(forTypeIdentifier: textFileType) { url, error in
                guard error == nil, let url else {
                    completion(.rejected(ordinal: ordinal, typeIdentifier: textFileType, failure: .providerFailed)); return
                }
                copy(url, store: store, batchID: batchID, ordinal: ordinal, type: textFileType, name: name,
                     checkingCancellation: checkingCancellation, completion: completion)
            }
        }
        completion(.rejected(ordinal: ordinal, typeIdentifier: provider.registeredTypeIdentifiers.first ?? "unknown", failure: .unsupportedType))
        return nil
    }

    private static func copy(_ url: URL, store: HanlinShareInboxStore, batchID: UUID,
                             ordinal: Int, type: String, name: String?,
                             checkingCancellation: @Sendable () throws -> Void,
                             completion: @Sendable (HanlinShareItem) -> Void) {
        do {
            completion(try store.copyFile(
                url, batchID: batchID, ordinal: ordinal, typeIdentifier: type,
                suggestedName: name, checkingCancellation: checkingCancellation
            ))
        } catch {
            completion(.rejected(ordinal: ordinal, typeIdentifier: type, failure: .copyFailed))
        }
    }
}


/// NSItemProvider may finish synchronously, after cancellation, or more than
/// once. The lock protects only ownership; resume/cancel never call out under it.
final class HanlinShareItemLoadContinuation: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<HanlinShareItem, Error>?
    private var outcome: Result<HanlinShareItem, Error>?
    private var progress: Progress?
    private var wasCancelled = false

    func begin(_ continuation: CheckedContinuation<HanlinShareItem, Error>) -> Bool {
        let terminal = lock.withLock { () -> Result<HanlinShareItem, Error>? in
            if let outcome { return outcome }
            self.continuation = continuation
            return nil
        }
        if let terminal {
            continuation.resume(with: terminal)
            return false
        }
        return true
    }

    func install(_ progress: Progress?) {
        let cancel = lock.withLock {
            if outcome == nil { self.progress = progress }
            return wasCancelled
        }
        if cancel { progress?.cancel() }
    }

    func complete(_ item: HanlinShareItem) {
        resolve(.success(item), cancelled: false)
    }

    func cancel() {
        resolve(.failure(CancellationError()), cancelled: true)
    }

    /// Provider callbacks may already be copying when their awaiting task ends.
    func checkCancellation() throws {
        if lock.withLock({ wasCancelled }) { throw CancellationError() }
    }

    private func resolve(_ result: Result<HanlinShareItem, Error>, cancelled: Bool) {
        let owned = lock.withLock { () -> (CheckedContinuation<HanlinShareItem, Error>?, Progress?) in
            guard outcome == nil else { return (nil, nil) }
            outcome = result
            wasCancelled = cancelled
            let owned = (continuation, cancelled ? progress : nil)
            continuation = nil
            progress = nil
            return owned
        }
        owned.1?.cancel()
        owned.0?.resume(with: result)
    }
}
