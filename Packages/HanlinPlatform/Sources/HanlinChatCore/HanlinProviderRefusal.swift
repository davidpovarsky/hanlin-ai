import AISDKProvider
import Foundation

/// A provider's explicit refusal is not an empty successful answer or a retry signal.
/// The original text and raw finish reason remain separate from normalized SDK reasons.
public struct HanlinProviderRefusalError: LocalizedError, Sendable, Equatable {
    public let message: String
    public let providerFinishReason: String?

    public init(message: String, providerFinishReason: String? = nil) {
        self.message = message
        self.providerFinishReason = providerFinishReason
    }

    public var errorDescription: String? { message }
}

/// Shared observation of the first Chat Completions choice used by the original
/// direct parser and pinned SDK. No JSON coercion, Unicode normalization or trimming.
struct HanlinProviderRefusalState {
    private var fragments: [String] = []
    private(set) var hasRefusal = false
    private var finishReason: String?

    mutating func observe(fragment: String?, finishReason: String?) {
        // Null/missing/empty deltas can be placeholders in an otherwise normal stream.
        // Any nonempty text, including whitespace, is preserved exactly as refusal.
        if let fragment, !fragment.isEmpty {
            hasRefusal = true
            fragments.append(fragment)
        }
        if let finishReason { self.finishReason = finishReason }
    }

    mutating func observe(rawValue: JSONValue) {
        guard case .object(let root) = rawValue,
              case .array(let choices)? = root["choices"],
              case .object(let choice)? = choices.first else { return }
        let fragment: String?
        if case .object(let delta)? = choice["delta"],
           case .string(let text)? = delta["refusal"] {
            fragment = text
        } else {
            fragment = nil
        }
        let reason: String?
        if case .string(let value)? = choice["finish_reason"] {
            reason = value
        } else {
            reason = nil
        }
        observe(fragment: fragment, finishReason: reason)
    }

    /// Join only at a real terminal boundary, avoiding quadratic work per delta.
    var error: HanlinProviderRefusalError? {
        guard hasRefusal else { return nil }
        return HanlinProviderRefusalError(message: fragments.joined(), providerFinishReason: finishReason)
    }
}
