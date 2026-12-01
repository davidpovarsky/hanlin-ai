import Foundation

/// A durable, host-owned document composed by the original Hanlin presentation
/// runtime. The source uses the existing mixed Markdown/OpenUI contract; there
/// is no second component schema, interpreter, database, or action authority.
public struct HanlinRichDocument: Codable, Hashable, Sendable {
    public static let currentSchemaVersion = 1
    public static let maximumSourceBytes = 65_536
    public static let maximumStateBytes = 65_536
    public static let maximumDocumentBytes = 131_072
    public static let maximumParts = 128

    public let schemaVersion: Int
    public var source: String
    /// Human-readable equivalent for search, notifications and unavailable views.
    /// Hosts retain their existing legacy description beside the optional document.
    public var plainText: String {
        // Explicit host/author edits establish a fresh human summary. Only the
        // SDK's state projection records an appended generated-value boundary.
        didSet { plainTextBaseBytes = nil }
    }
    public private(set) var plainTextBaseBytes: Int? = nil
    public var snapshot: MessagePresentationSnapshot

    // Presentation provenance is deliberately transient. A host may retain this
    // value across SwiftUI updates while its durable JSON contract stays exactly
    // the same. Exact encoded equality also detects host mutations of a copy.
    private struct PresentationEmission: Sendable {
        let origin: UUID
        let sequence: UInt64
        let encodedValue: String
    }
    private var presentationEmission: PresentationEmission?

    private enum CodingKeys: String, CodingKey {
        case schemaVersion, source, plainText, plainTextBaseBytes, snapshot
    }

    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.schemaVersion == rhs.schemaVersion && lhs.source == rhs.source
            && lhs.plainText == rhs.plainText && lhs.plainTextBaseBytes == rhs.plainTextBaseBytes
            && lhs.snapshot == rhs.snapshot
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(schemaVersion); hasher.combine(source); hasher.combine(plainText)
        hasher.combine(plainTextBaseBytes); hasher.combine(snapshot)
    }

    package mutating func recordPresentationEmission(origin: UUID, sequence: UInt64, encodedValue: String) {
        presentationEmission = .init(origin: origin, sequence: sequence, encodedValue: encodedValue)
    }

    package func isUnchangedPresentationEmission(origin: UUID, through sequence: UInt64,
                                                encodedValue: String) -> Bool {
        guard let emission = presentationEmission else { return false }
        return emission.origin == origin && emission.sequence <= sequence && emission.encodedValue == encodedValue
    }

    public init(source: String, snapshot: MessagePresentationSnapshot, plainText: String = "") {
        schemaVersion = Self.currentSchemaVersion
        self.source = source
        self.plainText = plainText
        self.snapshot = snapshot
    }

    public var identity: PresentationMessageIdentity { snapshot.identity }
    public var plainTextBase: String {
        guard let count = plainTextBaseBytes, count >= 0 else { return plainText }
        return String(bytes: plainText.utf8.prefix(count), encoding: .utf8) ?? plainText
    }
    public var parts: [MessageRichPart] {
        OpenUIInlineParts.split(source, identity: identity,
            catalogs: snapshot.profile.catalogs.map(\.reference), isStreaming: false)
    }

    public enum ValidationError: Error, Equatable, Sendable, LocalizedError {
        case unsupportedVersion(Int), sourceTooLarge, stateTooLarge, documentTooLarge
        case tooManyParts, identityMismatch, unavailableCatalog, invalidFallback
        public var errorDescription: String? {
            switch self {
            case .unsupportedVersion: "This content requires a newer version of the app."
            case .sourceTooLarge, .stateTooLarge, .documentTooLarge, .tooManyParts:
                "This content is too large to save. Your original content has been kept."
            case .identityMismatch: "This content belongs to another item."
            case .unavailableCatalog: "The component catalog for this content is unavailable."
            case .invalidFallback: "The text summary for this content could not be read."
            }
        }
    }

    public func validate(expectedIdentity: PresentationMessageIdentity? = nil) throws {
        guard schemaVersion == Self.currentSchemaVersion else {
            throw ValidationError.unsupportedVersion(schemaVersion)
        }
        guard source.utf8.count <= Self.maximumSourceBytes,
              plainText.utf8.count <= Self.maximumSourceBytes else { throw ValidationError.sourceTooLarge }
        if let count = plainTextBaseBytes {
            guard count >= 0, count <= plainText.utf8.count,
                  String(bytes: plainText.utf8.prefix(count), encoding: .utf8) != nil else {
                throw ValidationError.invalidFallback
            }
        }
        guard identity.appID == snapshot.profile.appID,
              !identity.appID.isEmpty,
              expectedIdentity == nil || expectedIdentity == identity else { throw ValidationError.identityMismatch }
        guard !snapshot.profile.catalogs.isEmpty,
              !snapshot.profile.renderTargets.isEmpty,
              Set(snapshot.profile.profile.catalogIDs) == Set(snapshot.profile.catalogs.map(\.reference)) else {
            throw ValidationError.unavailableCatalog
        }
        let parts = parts
        guard parts.count <= Self.maximumParts else { throw ValidationError.tooManyParts }
        for part in parts {
            if case .openUI(_, let target) = part.payload,
               !snapshot.profile.renderTargets.contains(target) { throw ValidationError.unavailableCatalog }
        }
        struct StateBudget: Encodable { let values: [String: PresentationValue]; let expandedActivityIDs: Set<String> }
        guard try JSONEncoder().encode(StateBudget(values: snapshot.values,
            expandedActivityIDs: snapshot.expandedActivityIDs)).count <= Self.maximumStateBytes else {
            throw ValidationError.stateTooLarge
        }
    }

    /// The caller keeps the original JSON when this throws, including future
    /// schemas. Decoding never repairs, truncates, rebinds, or discards content.
    public static func decodeJSON(_ json: String,
                                  expectedIdentity: PresentationMessageIdentity? = nil) throws -> Self {
        guard json.utf8.count <= maximumDocumentBytes else { throw ValidationError.documentTooLarge }
        let data = Data(json.utf8)
        // Read the version before decoding the current schema's remaining fields.
        // A future format need not have the current snapshot or source keys.
        struct Version: Decodable { let schemaVersion: Int }
        let version = try JSONDecoder().decode(Version.self, from: data).schemaVersion
        guard version == currentSchemaVersion else { throw ValidationError.unsupportedVersion(version) }
        let document = try JSONDecoder().decode(Self.self, from: data)
        try document.validate(expectedIdentity: expectedIdentity)
        return document
    }

    public func encodedJSON() throws -> String {
        try validate()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let data = try encoder.encode(self)
        guard data.count <= Self.maximumDocumentBytes else { throw ValidationError.documentTooLarge }
        return String(decoding: data, as: UTF8.self)
    }

    /// Duplication/recurrence carries the content and independently persisted
    /// field values, while actions receive the new item's immutable identity.
    public func reidentified(to identity: PresentationMessageIdentity) throws -> Self {
        try validate()
        guard identity.appID == self.identity.appID else { throw ValidationError.identityMismatch }
        var copy = self
        copy.snapshot = .init(identity: identity, profile: snapshot.profile, values: snapshot.values,
            expandedActivityIDs: snapshot.expandedActivityIDs, activityDisclosure: snapshot.activityDisclosure)
        return copy
    }

    /// Persists original interaction state and a bounded, human-readable fallback.
    /// It projects typed field values, not source code or a second renderer tree.
    /// The original summary remains a prefix; only the current-value suffix is
    /// replaced, including after JSON reopening. Source and state are never cut.
    public func updatingSnapshot(_ snapshot: MessagePresentationSnapshot) throws -> Self {
        try validate()
        guard snapshot.identity == identity else { throw ValidationError.identityMismatch }
        var next = self
        next.snapshot = snapshot
        let base = plainTextBase
        next.plainText = base
        next.plainTextBaseBytes = base.utf8.count
        try next.validate()
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let baseSize = try encoder.encode(next).count
        if baseSize > Self.maximumDocumentBytes {
            // The optional boundary must not make an otherwise valid full
            // document impossible to save at its exact transport boundary.
            next.plainTextBaseBytes = nil
            _ = try next.encodedJSON()
            return next
        }
        var rawRemaining = Self.maximumSourceBytes - base.utf8.count
        var jsonRemaining = Self.maximumDocumentBytes - baseSize
        var text = base
        var seen = Set<String>()
        for fragment in Self.humanValues(snapshot.values).prefix(256) {
            guard !fragment.isEmpty, seen.insert(fragment).inserted, !base.contains(fragment) else { continue }
            let separator = text.isEmpty ? "" : "\n"
            let fitted = Self.fittingText(fragment,
                rawBytes: rawRemaining - separator.utf8.count,
                jsonBytes: jsonRemaining - (separator.isEmpty ? 0 : 2))
            guard !fitted.isEmpty else { break }
            let addition = separator + fitted
            text += addition
            rawRemaining -= addition.utf8.count
            jsonRemaining -= (try encoder.encode(addition).count) - 2
            if fitted != fragment { break }
        }
        next.plainText = text
        next.plainTextBaseBytes = base.utf8.count
        _ = try next.encodedJSON()
        return next
    }

    private static func humanValues(_ values: [String: PresentationValue]) -> [String] {
        func human(_ value: PresentationValue, depth: Int = 0) -> String {
            guard depth < 12 else { return "" }
            switch value {
            case .string(let text): return text.trimmingCharacters(in: .whitespacesAndNewlines)
            case .number:
                return (try? String(decoding: JSONEncoder().encode(value), as: UTF8.self)) ?? ""
            case .bool, .null: return ""
            case .array(let items):
                return items.prefix(256).map { human($0, depth: depth + 1) }.filter { !$0.isEmpty }.joined(separator: " · ")
            case .object(let object):
                if object["componentType"] != nil, let value = object["value"] { return human(value, depth: depth + 1) }
                if let date = object["__hanlinOpenUIDate"]?.string { return date }
                return object.keys.sorted().filter { $0 != "id" && $0 != "componentType" && !$0.hasPrefix("__hanlin") }
                    .prefix(256).compactMap { object[$0] }.map { human($0, depth: depth + 1) }
                    .filter { !$0.isEmpty }.joined(separator: " · ")
            }
        }
        return values.keys.sorted().prefix(256).compactMap { values[$0] }.map { human($0) }
    }

    private static func fittingText(_ value: String, rawBytes: Int, jsonBytes: Int) -> String {
        guard rawBytes > 0, jsonBytes > 0 else { return "" }
        let encoder = JSONEncoder(); encoder.outputFormatting = [.withoutEscapingSlashes]
        let encoded = ((try? encoder.encode(value).count) ?? Int.max) - 2
        if value.utf8.count <= rawBytes && encoded <= jsonBytes { return value }
        guard rawBytes >= 3, jsonBytes >= 3 else { return "" }
        var result = "", rawCount = 0, jsonCount = 0
        for scalar in value.unicodeScalars {
            let raw = String(scalar).utf8.count
            let json: Int
            switch scalar.value {
            case 8, 9, 10, 12, 13, 34, 92: json = 2
            case 0..<32: json = 6
            default: json = raw
            }
            guard rawCount + raw + 3 <= rawBytes, jsonCount + json + 3 <= jsonBytes else { break }
            result.unicodeScalars.append(scalar); rawCount += raw; jsonCount += json
        }
        return result + "…"
    }
}

/// A host supplies only the actions it implements for the current task/reminder.
/// A saved button is presentation, never authorization to perform the operation.
public struct HanlinRichDocumentAction: Identifiable, Codable, Hashable, Sendable {
    public let id: String
    public let title: String
    public init(id: String, title: String) { self.id = id; self.title = title }
}

public extension PresentationAction {
    var richDocumentActionID: String? {
        guard name == "action",
              let event = parameters["event"]?.object,
              event["type"]?.string == "continue_conversation" else { return nil }
        return event["params"]?.object?["context"]?.object?["hanlinDocumentAction"]?.string
    }

    var richDocumentURL: URL? {
        guard name == "action", let event = parameters["event"]?.object,
              event["type"]?.string == "open_url",
              let value = event["params"]?.object?["url"]?.string else { return nil }
        return URL(string: value)
    }
}
