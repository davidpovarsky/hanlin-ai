import CryptoKit
import Darwin
import Foundation
import HanlinPlatformContracts
import HanlinScriptStore

extension HanlinSharedMiniAppRequest {
    /// Classifies only the supplied immutable inbox batch. Ordinary sharing does
    /// not initialize the execution store, and admission never queues an action.
    public static func fromCommittedBatch(
        _ batch: HanlinShareBatch,
        inbox: HanlinShareInboxStore,
        store: @autoclosure () throws -> HanlinScriptExtensionStore,
        now: Date = .now,
        limits: HanlinValueLimits = .canonical
    ) throws -> Self? {
        try Task.checkCancellation()
        let retained = try inbox.batch(batch.id)
        guard retained == batch else { throw HanlinShareInboxError.invalidBatch }

        var selected: Data?
        for item in retained.items {
            try Task.checkCancellation()
            let declaredRequest = item.name?.lowercased().hasSuffix(".hanlin-share.json") == true
            let bytes: Data
            switch item.content {
            case .text:
                guard let text = item.text else { throw HanlinShareInboxError.invalidBatch }
                guard text.utf8.count <= limits.maximumPayloadBytes else {
                    if hasLiteralMarker(in: text) {
                        throw oversizedRequest(measured: text.utf8.count, limits: limits)
                    }
                    continue
                }
                bytes = Data(text.utf8)
            case .file:
                guard let count = item.bytes, count >= 0 else { throw HanlinShareInboxError.invalidBatch }
                guard count <= Int64(limits.maximumPayloadBytes) else {
                    // The produced request filename identifies an oversized
                    // request without loading it. Large ordinary files remain
                    // in the original sharing route and are not parsed here.
                    if declaredRequest {
                        throw oversizedRequest(measured: Int(clamping: count), limits: limits)
                    }
                    continue
                }
                bytes = try readOwnedFile(item, batchID: retained.id, inbox: inbox,
                                          maximumBytes: limits.maximumPayloadBytes)
            case .url, .rejected:
                continue
            }

            let marked: Bool
            do {
                let json = try HanlinJSONValue.decodeCanonicalJSON(bytes, limits: limits)
                if case .object(let object) = json {
                    marked = object["format"] == .string(formatMarker)
                } else {
                    marked = false
                }
            } catch {
                // A malformed explicitly named request or literal format marker
                // must not fall through into the ordinary success UI.
                if declaredRequest || String(data: bytes, encoding: .utf8).map({ hasLiteralMarker(in: $0) }) == true {
                    throw error
                }
                continue
            }
            guard marked else {
                // The SDK filename explicitly declares a request. A file using
                // that name cannot silently downgrade to ordinary sharing.
                if declaredRequest { throw HanlinSharedMiniAppRequestError.invalidRequest }
                continue
            }
            guard selected == nil else { throw HanlinSharedMiniAppRequestError.multipleRequests }
            selected = bytes
        }
        guard let selected else { return nil }
        // Evaluate the execution-store factory only after classification found
        // exactly one candidate. A missing MiniApp setup cannot break sharing.
        return try decode(selected, store: store(), now: now, limits: limits)
    }

    private static func hasLiteralMarker(in text: String) -> Bool {
        let expression = "\"format\"\\s*:\\s*\"" + NSRegularExpression.escapedPattern(for: formatMarker) + "\""
        return text.range(of: expression, options: .regularExpression) != nil
    }

    private static func oversizedRequest(measured: Int, limits: HanlinValueLimits) -> HanlinContractError {
        .sizeLimitExceeded(kind: "Share request bytes", measured: measured,
                           maximum: limits.maximumPayloadBytes, path: "")
    }

    private static func readOwnedFile(
        _ item: HanlinShareItem,
        batchID: UUID,
        inbox: HanlinShareInboxStore,
        maximumBytes: Int
    ) throws -> Data {
        let url = try inbox.ownedFile(batchID: batchID, itemID: item.id)
        // Recheck the bytes actually read after ownedFile verification, so a
        // replaced file cannot enter through a second unverified URL read.
        let descriptor = Darwin.open(url.path, O_RDONLY | O_NOFOLLOW | O_CLOEXEC | O_NONBLOCK)
        guard descriptor >= 0 else { throw HanlinShareInboxError.invalidFile }
        let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        defer { try? handle.close() }
        var info = stat()
        guard fstat(descriptor, &info) == 0,
              info.st_mode & mode_t(S_IFMT) == mode_t(S_IFREG), info.st_nlink == 1,
              info.st_size >= 0, info.st_size == item.bytes else {
            throw HanlinShareInboxError.invalidFile
        }
        guard info.st_size <= Int64(maximumBytes) else {
            throw oversizedRequest(measured: Int(clamping: info.st_size),
                                   limits: HanlinValueLimits(maximumPayloadBytes: maximumBytes))
        }
        var data = Data()
        data.reserveCapacity(Int(info.st_size))
        while true {
            try Task.checkCancellation()
            let remaining = maximumBytes - data.count
            let readCount = remaining == Int.max ? 65_536 : min(65_536, remaining + 1)
            guard let chunk = try handle.read(upToCount: readCount), !chunk.isEmpty else { break }
            guard chunk.count <= remaining else {
                throw oversizedRequest(measured: data.count + chunk.count,
                                       limits: HanlinValueLimits(maximumPayloadBytes: maximumBytes))
            }
            data.append(chunk)
        }
        let hash = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        guard Int64(data.count) == item.bytes, hash == item.sha256 else {
            throw HanlinShareInboxError.integrityMismatch
        }
        return data
    }
}
