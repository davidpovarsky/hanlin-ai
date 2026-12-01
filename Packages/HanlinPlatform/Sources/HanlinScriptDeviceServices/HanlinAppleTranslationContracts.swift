import Foundation

public enum HanlinTranslationOperation: String, Codable, CaseIterable, Sendable {
    case supportedLanguages = "supported_languages"
    case languagePairStatus = "language_pair_status"
    case textLanguageStatus = "text_language_status"
    case sessionReadiness = "session_readiness"
    case translateText = "translate_text"
    case translateBatch = "translate_batch"
    case prepareLanguages = "prepare_languages"

    public var usesSession: Bool {
        [.sessionReadiness, .translateText, .translateBatch, .prepareLanguages].contains(self)
    }
    public var requestKeys: Set<String> {
        let pair = ["sourceLanguage", "targetLanguage", "preferredStrategy"]
        let keys: [String]
        switch self {
        case .supportedLanguages: keys = ["preferredStrategy"]
        case .languagePairStatus: keys = pair
        case .textLanguageStatus: keys = ["text", "targetLanguage", "preferredStrategy"]
        case .sessionReadiness, .prepareLanguages: keys = pair + ["mode"]
        case .translateText: keys = pair + ["mode", "text", "spans", "clientIdentifier"]
        case .translateBatch: keys = pair + ["mode", "items"]
        }
        return Set(keys + ["operation"])
    }
}
public enum HanlinTranslationMode: String, Codable, CaseIterable, Sendable { case installed, interactive }
public enum HanlinTranslationStrategy: String, Codable, CaseIterable, Sendable { case lowLatency, highFidelity }
public enum HanlinTranslationInlineIntent: String, Codable, CaseIterable, Sendable {
    case emphasized, stronglyEmphasized, code, strikethrough, softBreak, lineBreak, inlineHTML, blockHTML
}

/// UTF-16 offsets identify exactly the source/target substring. Each supplied
/// property is applied in input order; overlapping inline intents are combined.
public struct HanlinAppleTranslationSpan: Codable, Sendable, Equatable {
    public var utf16Location: Int
    public var utf16Length: Int
    public var inlineIntents: [HanlinTranslationInlineIntent]?
    public var link: String?
    public var skipsTranslation: Bool?

    public init(utf16Location: Int, utf16Length: Int, inlineIntents: [HanlinTranslationInlineIntent]? = nil,
                link: String? = nil, skipsTranslation: Bool? = nil) {
        self.utf16Location = utf16Location; self.utf16Length = utf16Length
        self.inlineIntents = inlineIntents; self.link = link; self.skipsTranslation = skipsTranslation
    }

    public func range(in text: String) throws -> Range<String.Index> {
        let units = Array(text.utf16)
        guard utf16Location >= 0, utf16Length > 0, utf16Location <= units.count,
              utf16Length <= units.count - utf16Location else { throw HanlinTranslationRequest.invalid("invalid_utf16_range") }
        let end = utf16Location + utf16Length
        func splitsScalar(_ offset: Int) -> Bool {
            offset > 0 && offset < units.count &&
            (0xD800...0xDBFF).contains(units[offset - 1]) && (0xDC00...0xDFFF).contains(units[offset])
        }
        guard !splitsScalar(utf16Location), !splitsScalar(end) else { throw HanlinTranslationRequest.invalid("utf16_range_splits_unicode_scalar") }
        return String.Index(utf16Offset: utf16Location, in: text)..<String.Index(utf16Offset: end, in: text)
    }

    func validate(in text: String) throws {
        _ = try range(in: text)
        guard inlineIntents != nil || link != nil || skipsTranslation != nil else {
            throw HanlinTranslationRequest.invalid("empty_span_attributes")
        }
        if let inlineIntents, Set(inlineIntents).count != inlineIntents.count {
            throw HanlinTranslationRequest.invalid("duplicate_inline_intent")
        }
        if let link, link.isEmpty || URL(string: link) == nil { throw HanlinTranslationRequest.invalid("invalid_span_link") }
    }
}

public struct HanlinAppleTranslationInput: Codable, Sendable, Equatable {
    public var text: String
    public var clientIdentifier: String?
    public var spans: [HanlinAppleTranslationSpan]?
    public init(text: String, clientIdentifier: String? = nil, spans: [HanlinAppleTranslationSpan]? = nil) {
        self.text = text; self.clientIdentifier = clientIdentifier; self.spans = spans
    }
    func validate() throws {
        guard !text.isEmpty else { throw HanlinTranslationRequest.invalid("empty_text") }
        for span in spans ?? [] { try span.validate(in: text) }
    }
}

public struct HanlinTranslationRequest: Codable, Sendable {
    public var operation: HanlinTranslationOperation
    public var sourceLanguage: String?
    public var targetLanguage: String?
    public var preferredStrategy: HanlinTranslationStrategy?
    public var mode: HanlinTranslationMode?
    public var text: String?
    public var spans: [HanlinAppleTranslationSpan]?
    public var clientIdentifier: String?
    public var items: [HanlinAppleTranslationInput]?

    public init(operation: HanlinTranslationOperation) { self.operation = operation }
    public var effectiveMode: HanlinTranslationMode { mode ?? (operation == .prepareLanguages ? .interactive : .installed) }

    public static func decode(_ json: String) throws -> Self {
        let data = Data(json.utf8)
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let name = object["operation"] as? String, let operation = HanlinTranslationOperation(rawValue: name) else {
            throw invalid("operation_required")
        }
        try validateObject(object, allowed: operation.requestKeys)
        let spanKeys: Set<String> = ["utf16Location", "utf16Length", "inlineIntents", "link", "skipsTranslation"]
        if let spans = object["spans"] as? [[String: Any]] {
            for span in spans { try validateObject(span, allowed: spanKeys) }
        }
        if let items = object["items"] as? [[String: Any]] {
            for item in items {
                try validateObject(item, allowed: ["text", "clientIdentifier", "spans"])
                if let spans = item["spans"] as? [[String: Any]] {
                    for span in spans { try validateObject(span, allowed: spanKeys) }
                }
            }
        }
        let request = try JSONDecoder().decode(Self.self, from: data)
        try request.validate()
        return request
    }

    public func validate() throws {
        let object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(self)) as? [String: Any] ?? [:]
        guard Set(object.keys).isSubset(of: operation.requestKeys) else { throw Self.invalid("unexpected_operation_parameter") }
        for value in [sourceLanguage, targetLanguage].compactMap({ $0 }) {
            guard !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  value.unicodeScalars.allSatisfy({ CharacterSet.alphanumerics.contains($0) || $0 == "-" || $0 == "_" }) else {
                throw Self.invalid("invalid_language_identifier")
            }
        }
        if operation == .languagePairStatus || (operation.usesSession && effectiveMode == .installed) {
            guard sourceLanguage != nil else { throw Self.invalid("source_language_required_for_installed_session") }
        }
        if operation == .prepareLanguages, effectiveMode != .interactive {
            throw Self.invalid("language_preparation_requires_interactive_session")
        }
        if operation == .textLanguageStatus || operation == .translateText {
            guard let text, !text.isEmpty else { throw Self.invalid("text_required") }
            if operation == .translateText {
                try HanlinAppleTranslationInput(text: text, clientIdentifier: clientIdentifier, spans: spans).validate()
            }
        }
        if operation == .translateBatch {
            guard let items, !items.isEmpty else { throw Self.invalid("nonempty_items_required") }
            for item in items { try item.validate() }
        }
    }

    static func invalid(_ reason: String) -> HanlinAppleDeviceServiceError { .invalidRequest("translation_" + reason) }
    private static func validateObject(_ object: [String: Any], allowed: Set<String>) throws {
        guard Set(object.keys).isSubset(of: allowed) else { throw invalid("unexpected_operation_parameter") }
        guard !object.values.contains(where: { $0 is NSNull }) else { throw invalid("explicit_null_parameter") }
    }
}

public struct HanlinAppleTranslationLanguage: Codable, Sendable, Equatable {
    public var identifier: String
    public var localizedName: String?
}
public struct HanlinAppleTranslationResponse: Codable, Sendable, Equatable {
    public var requestIndex: Int
    public var clientIdentifier: String?
    public var sourceLanguage: String
    public var targetLanguage: String
    public var sourceText: String
    public var targetText: String
    public var sourceSpans: [HanlinAppleTranslationSpan]
    public var targetSpans: [HanlinAppleTranslationSpan]
}
public struct HanlinAppleTranslationProgress: Codable, Sendable {
    public var stage: String
    public var completedUnitCount: Int?
    public var totalUnitCount: Int?
    public var response: HanlinAppleTranslationResponse?
    public init(stage: String, completedUnitCount: Int? = nil, totalUnitCount: Int? = nil,
                response: HanlinAppleTranslationResponse? = nil) {
        self.stage = stage; self.completedUnitCount = completedUnitCount
        self.totalUnitCount = totalUnitCount; self.response = response
    }
}
public struct HanlinAppleTranslationFailure: Codable, Sendable, Equatable {
    public var code: String
    public var description: String
}
public struct HanlinTranslationResult: Codable, Sendable {
    public var completionStatus: String = "completed"
    public var failure: HanlinAppleTranslationFailure?
    public var operation: HanlinTranslationOperation
    public var mode: HanlinTranslationMode?
    /// Native preferred strategy; Apple may fall back internally. This is not
    /// evidence that a particular model actually generated the response.
    public var preferredStrategy: HanlinTranslationStrategy?
    public var sourceLanguage: String?
    public var targetLanguage: String?
    public var supportedLanguages: [HanlinAppleTranslationLanguage]?
    public var languageAvailability: String?
    public var canRequestDownloads: Bool?
    public var isReady: Bool?
    public var completedUnitCount: Int?
    public var totalUnitCount: Int?
    public var responses: [HanlinAppleTranslationResponse] = []
    public var warnings: [String] = []
    public init(operation: HanlinTranslationOperation) { self.operation = operation }
}

public enum HanlinAppleTranslationError: Error, LocalizedError, Sendable {
    case interactiveSessionRequired
    case unexpectedSession
    case sessionConfigurationMismatch(String)
    case requiresSystemVersion(String)
    case frameworkUnavailable
    case incompleteNativeBatch
    case invalidNativeCorrelation
    case nativeFailure(code: String, description: String)

    public var errorDescription: String? {
        switch self {
        case .interactiveSessionRequired: "translation_interactive_session_required: Supply the actual TranslationSession from an authorized SwiftUI translationTask."
        case .unexpectedSession: "translation_unexpected_session: An injected UI session requires mode:interactive and a session operation."
        case .sessionConfigurationMismatch(let field): "translation_session_configuration_mismatch: \(field)"
        case .requiresSystemVersion(let feature): "translation_system_version_required: \(feature) requires iOS/macOS26.4 or later."
        case .frameworkUnavailable: "translation_framework_unavailable"
        case .incompleteNativeBatch: "translation_incomplete_native_batch"
        case .invalidNativeCorrelation: "translation_invalid_native_response_correlation"
        case .nativeFailure(let code, let description): "translation_\(code): \(description)"
        }
    }
}
