import AppIntents
import Foundation
import HanlinPlatformContracts

public struct HanlinAskModelEntity: AppEntity {
    public static let typeDisplayRepresentation = TypeDisplayRepresentation(
        name: LocalizedStringResource("Hanlin Model or Agent", table: "HanlinAppIntents"))
    public static let defaultQuery = HanlinAskModelQuery()
    public let id: UUID
    public let name: String
    public let provider: String
    public var displayRepresentation: DisplayRepresentation { .init(title: "\(name)", subtitle: "\(provider)") }

    @MainActor
    init(_ model: HanlinApplicationModel) {
        id = model.id; name = model.displayName; provider = model.provider
    }
}

public struct HanlinAskModelQuery: EntityStringQuery {
    public init() {}
    public func entities(for identifiers: [UUID]) async throws -> [HanlinAskModelEntity] {
        try await MainActor.run {
            let models = try HanlinAskConversation.models()
            return identifiers.compactMap { id in models.first(where: { $0.id == id }).map(HanlinAskModelEntity.init) }
        }
    }
    public func suggestedEntities() async throws -> [HanlinAskModelEntity] {
        try await MainActor.run { try HanlinAskConversation.models().map(HanlinAskModelEntity.init) }
    }
    public func entities(matching string: String) async throws -> [HanlinAskModelEntity] {
        try await suggestedEntities().filter {
            $0.name.localizedCaseInsensitiveContains(string) || $0.provider.localizedCaseInsensitiveContains(string)
        }
    }
}

public struct HanlinAskCapabilityEntity: AppEntity {
    public static let typeDisplayRepresentation = TypeDisplayRepresentation(
        name: LocalizedStringResource("Hanlin Capability", table: "HanlinAppIntents"))
    public static let defaultQuery = HanlinAskCapabilityQuery()
    public let id: String
    public let name: String
    /// The exact original reference survives Shortcut serialization, including
    /// revision. Re-querying a display name does not grant a new capability.
    public let reference: HanlinCapabilityReference
    public var displayRepresentation: DisplayRepresentation { .init(title: "\(name)") }

    init(_ descriptor: HanlinComposerCapabilityDescriptor) {
        id = Self.selectionID(descriptor.reference); name = descriptor.title; reference = descriptor.reference
    }

    static func selectionID(_ reference: HanlinCapabilityReference) -> String {
        reference.id + (reference.revision.map { "\($0.utf8.count):\($0)" } ?? "-1:")
    }
}

public struct HanlinAskCapabilityQuery: EntityStringQuery {
    public init() {}
    public func entities(for identifiers: [String]) async throws -> [HanlinAskCapabilityEntity] {
        await MainActor.run {
            let catalog = HanlinAskConversation.capabilities()
            return identifiers.compactMap { id in catalog.first(where: { HanlinAskCapabilityEntity.selectionID($0.reference) == id }).map(HanlinAskCapabilityEntity.init) }
        }
    }
    public func suggestedEntities() async throws -> [HanlinAskCapabilityEntity] {
        await MainActor.run { HanlinAskConversation.capabilities().map(HanlinAskCapabilityEntity.init) }
    }
    public func entities(matching string: String) async throws -> [HanlinAskCapabilityEntity] {
        try await suggestedEntities().filter { $0.name.localizedCaseInsensitiveContains(string) }
    }
}

public enum HanlinAskResponseMode: String, AppEnum {
    case returnOnly, showResponse
    public static let typeDisplayRepresentation = TypeDisplayRepresentation(
        name: LocalizedStringResource("Hanlin Response Mode", table: "HanlinAppIntents"))
    public static let caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .returnOnly: .init(title: LocalizedStringResource("Return Only", table: "HanlinAppIntents")),
        .showResponse: .init(title: LocalizedStringResource("Show Response", table: "HanlinAppIntents"))
    ]
}

public enum HanlinAskConversationStorage: String, AppEnum, Codable, Sendable {
    case saved, temporary
    public static let typeDisplayRepresentation = TypeDisplayRepresentation(
        name: LocalizedStringResource("Conversation Storage", table: "HanlinAppIntents"))
    public static let caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .saved: .init(title: LocalizedStringResource("Saved Conversation", table: "HanlinAppIntents")),
        .temporary: .init(title: LocalizedStringResource("Temporary Conversation", table: "HanlinAppIntents"))
    ]
}

public enum HanlinAskToolMode: String, AppEnum {
    case off, appDefaults, selectedOnly
    public static let typeDisplayRepresentation = TypeDisplayRepresentation(
        name: LocalizedStringResource("Tool Mode", table: "HanlinAppIntents"))
    public static let caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .off: .init(title: LocalizedStringResource("Off", table: "HanlinAppIntents")),
        .appDefaults: .init(title: LocalizedStringResource("App Defaults", table: "HanlinAppIntents")),
        .selectedOnly: .init(title: LocalizedStringResource("Selected Only", table: "HanlinAppIntents"))
    ]
}

/// TransientAppEntity lets Shortcuts read typed properties without creating a
/// second result database. JSON preserves the versioned machine-readable value.
public struct HanlinAskResponseEntity: TransientAppEntity {
    public static let typeDisplayRepresentation = TypeDisplayRepresentation(
        name: LocalizedStringResource("Hanlin Response", table: "HanlinAppIntents"))

    @Property(title: LocalizedStringResource("Response", table: "HanlinAppIntents"))
    public var response: String
    @Property(title: LocalizedStringResource("Conversation ID", table: "HanlinAppIntents"))
    public var conversationID: String
    @Property(title: LocalizedStringResource("Status", table: "HanlinAppIntents"))
    public var status: String
    @Property(title: LocalizedStringResource("Model ID", table: "HanlinAppIntents"))
    public var modelID: String
    @Property(title: LocalizedStringResource("Model Record ID", table: "HanlinAppIntents"))
    public var modelRecordID: String
    @Property(title: LocalizedStringResource("Schema Version", table: "HanlinAppIntents"))
    public var schemaVersion: Int
    @Property(title: LocalizedStringResource("Response JSON", table: "HanlinAppIntents"))
    public var responseJSON: String
    @Property(title: LocalizedStringResource("Conversation Storage", table: "HanlinAppIntents"))
    public var conversationStorage: HanlinAskConversationStorage

    public var displayRepresentation: DisplayRepresentation { .init(title: "\(response)") }

    public init() {
        response = ""; conversationID = ""; status = ""; modelID = ""
        modelRecordID = ""; schemaVersion = 1; responseJSON = ""
        conversationStorage = .saved
    }

    init(_ result: HanlinAskResultEnvelope) throws {
        self.init()
        response = result.response
        conversationID = result.conversationID.uuidString
        status = result.status.rawValue
        modelID = result.modelID
        modelRecordID = result.modelRecordID.uuidString
        schemaVersion = result.schemaVersion
        responseJSON = String(decoding: try result.jsonData(), as: UTF8.self)
        conversationStorage = result.conversationStorage ?? .saved
    }
}
