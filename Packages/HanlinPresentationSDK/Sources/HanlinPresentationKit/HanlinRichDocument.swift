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
    public var plainText: String
    public var snapshot: MessagePresentationSnapshot

    public init(source: String, snapshot: MessagePresentationSnapshot, plainText: String = "") {
        schemaVersion = Self.currentSchemaVersion
        self.source = source
        self.plainText = plainText
        self.snapshot = snapshot
    }

    public var identity: PresentationMessageIdentity { snapshot.identity }
    public var parts: [MessageRichPart] {
        OpenUIInlineParts.split(source, identity: identity,
            catalogs: snapshot.profile.catalogs.map(\.reference), isStreaming: false)
    }

    public enum ValidationError: Error, Equatable, Sendable, LocalizedError {
        case unsupportedVersion(Int), sourceTooLarge, stateTooLarge, documentTooLarge
        case tooManyParts, identityMismatch, unavailableCatalog
        public var errorDescription: String? {
            switch self {
            case .unsupportedVersion: "This content requires a newer version of the app."
            case .sourceTooLarge, .stateTooLarge, .documentTooLarge, .tooManyParts:
                "This content is too large to save. Your original content has been kept."
            case .identityMismatch: "This content belongs to another item."
            case .unavailableCatalog: "The component catalog for this content is unavailable."
            }
        }
    }

    public func validate(expectedIdentity: PresentationMessageIdentity? = nil) throws {
        guard schemaVersion == Self.currentSchemaVersion else {
            throw ValidationError.unsupportedVersion(schemaVersion)
        }
        guard source.utf8.count <= Self.maximumSourceBytes,
              plainText.utf8.count <= Self.maximumSourceBytes else { throw ValidationError.sourceTooLarge }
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
        guard try JSONEncoder().encode(snapshot.values).count <= Self.maximumStateBytes else {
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
