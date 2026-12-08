import AppIntents
import Foundation
import HanlinPlatformContracts
import UniformTypeIdentifiers

/// The shared Shortcuts wire contract for direct actions, snippets and durable
/// receipt lookup. Native bytes stay files; structured values use the original
/// lossless JSON codec and the established Run MiniApp Action filenames.
public enum HanlinShortcutResultFile {
    public nonisolated static func make(_ value: HanlinValue) throws -> IntentFile {
        let result: IntentFile
        switch value {
        case .data(let bytes):
            result = IntentFile(data: bytes, filename: "MiniApp Result", type: .data)
        case .string(let text):
            result = IntentFile(data: Data(text.utf8), filename: "MiniApp Result.txt", type: .plainText)
        default:
            // Keep the existing Run MiniApp Action wire contract: ordinary JSON
            // preserves Int64/booleans/null; unsupported nested binary fails.
            result = IntentFile(data: try HanlinShortcutValueCodec.encodeJSON(value),
                                filename: "MiniApp Result.json", type: .json)
        }
        return result
    }
}

/// A read-only projection of the canonical invocation receipt. The store owns
/// validation, namespace isolation and the atomic record; there is no "latest"
/// lookup, second receipt store, acknowledgement or action execution here.
enum HanlinInvocationResultFile {
    static func invocationID(from value: String) throws -> UUID {
        guard let id = UUID(uuidString: value) else {
            throw HanlinGetInvocationResultError.invalidInvocation
        }
        return id
    }

    static func read(_ invocationID: UUID, from store: HanlinScriptExtensionStore) throws -> IntentFile {
        try Task.checkCancellation()
        guard let receipt = try store.receipt(for: invocationID) else {
            throw HanlinGetInvocationResultError.missing
        }
        guard receipt.invocationID == invocationID else {
            throw HanlinInvocationQueueError.invalidEnvelope
        }
        let value: HanlinValue
        switch receipt.status {
        case .succeeded:
            // cancellationRequested is not a terminal outcome. The original
            // executor may have completed its actual work despite the request.
            value = receipt.value ?? .null
        case .queued, .running:
            throw HanlinGetInvocationResultError.notFinished
        case .cancelled:
            throw CancellationError()
        default:
            throw HanlinGetInvocationResultError.unsuccessful(receipt.status)
        }

        let result = try HanlinShortcutResultFile.make(value)
        try Task.checkCancellation()
        return result
    }
}

enum HanlinGetInvocationResultError: LocalizedError, Equatable {
    case invalidInvocation
    case missing
    case notFinished
    case unsuccessful(HanlinInvocationReceipt.Status)

    var errorDescription: String? {
        switch self {
        case .invalidInvocation:
            String(localized: "Enter the invocation identifier returned by the MiniApp action.", table: "HanlinAppIntents")
        case .missing:
            String(localized: "This MiniApp invocation could not be found in this app.", table: "HanlinAppIntents")
        case .notFinished:
            String(localized: "This MiniApp action has not finished yet. Get its result after it finishes.", table: "HanlinAppIntents")
        case .unsuccessful(let status):
            String(localized: "The MiniApp action did not complete successfully (\(status.rawValue)).", table: "HanlinAppIntents")
        }
    }
}
