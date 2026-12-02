import Foundation

public enum HanlinSharedConversationSort: String, Codable, Hashable, Sendable {
    case recent, oldest, title
}

public enum HanlinSharedMessageRole: String, Codable, Hashable, Sendable {
    case user, assistant, system, tool
}

/// Opaque continuation token. A store binds it to the exact account, filters and sort.
public struct HanlinSharedConversationCursor: Codable, Hashable, Sendable {
    public let position: Data
    public init(position: Data) { self.position = position }
}

public struct HanlinSharedConversationQuery: Codable, Hashable, Sendable {
    public let originApp: String?
    public let memberApp: String?
    public let search: String
    public let sort: HanlinSharedConversationSort
    public let limit: Int
    public let cursor: HanlinSharedConversationCursor?
    public init(originApp: String? = nil, memberApp: String? = nil, search: String = "",
                sort: HanlinSharedConversationSort = .recent, limit: Int = 50,
                cursor: HanlinSharedConversationCursor? = nil) {
        self.originApp = originApp; self.memberApp = memberApp; self.search = search
        self.sort = sort; self.limit = limit; self.cursor = cursor
    }
}

public struct HanlinSharedConversationMembership: Codable, Hashable, Sendable {
    public enum State: String, Codable, Hashable, Sendable { case active, removed, revoked }
    public let namespace: HanlinConversationNamespace
    public let joinedAt: Date
    public let state: State
    public var isActive: Bool { state == .active }
    /// Membership belongs to a host/account/workspace, independently of execution Space/scene.
    public func matchesHost(_ other: HanlinConversationNamespace) -> Bool {
        namespace.app.utf8.elementsEqual(other.app.utf8) &&
        namespace.account.utf8.elementsEqual(other.account.utf8) &&
        namespace.workspace.utf8.elementsEqual(other.workspace.utf8)
    }
    public init(namespace: HanlinConversationNamespace, joinedAt: Date, state: State = .active) {
        self.namespace = namespace; self.joinedAt = joinedAt; self.state = state
    }
}

public struct HanlinSharedConversationSummary: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID { conversationID }
    public let conversationID: UUID
    public let origin: HanlinConversationNamespace
    public let title: String
    public let createdAt: Date
    public let updatedAt: Date
    public let revision: UInt64
    public let messageCount: Int
    public let memberships: [HanlinSharedConversationMembership]
    public init(conversationID: UUID, origin: HanlinConversationNamespace, title: String,
                createdAt: Date, updatedAt: Date, revision: UInt64, messageCount: Int,
                memberships: [HanlinSharedConversationMembership]) {
        self.conversationID = conversationID; self.origin = origin; self.title = title
        self.createdAt = createdAt; self.updatedAt = updatedAt; self.revision = revision
        self.messageCount = messageCount; self.memberships = memberships
    }
}

public struct HanlinSharedConversationPage: Codable, Hashable, Sendable {
    public let conversations: [HanlinSharedConversationSummary]
    public let nextCursor: HanlinSharedConversationCursor?
    public init(conversations: [HanlinSharedConversationSummary], nextCursor: HanlinSharedConversationCursor?) {
        self.conversations = conversations; self.nextCursor = nextCursor
    }
}

/// The blob is content addressed and stored separately from the message projection.
/// No filesystem URL or credential is carried by this value.
public struct HanlinSharedAttachment: Codable, Hashable, Sendable, Identifiable {
    public let id: UUID
    public let sha256: String
    public let byteCount: Int
    public let fileName: String
    public let mediaType: String
    public init(id: UUID, sha256: String, byteCount: Int, fileName: String, mediaType: String) {
        self.id = id; self.sha256 = sha256; self.byteCount = byteCount
        self.fileName = fileName; self.mediaType = mediaType
    }
}

/// Historical source links are display data. The host must validate a route before opening it.
public struct HanlinSharedCitation: Codable, Hashable, Sendable {
    public let title: String
    public let reference: String
    public let sourceApp: String?
    public init(title: String, reference: String, sourceApp: String? = nil) {
        self.title = title; self.reference = reference; self.sourceApp = sourceApp
    }
}

/// Refers to an entry in the original namespace's canonical execution subrecord.
/// It neither rewrites that entry's context nor restores an execution grant.
public struct HanlinSharedExecutionReference: Codable, Hashable, Sendable {
    public let runID: UUID
    public let sequence: UInt64
    public init(runID: UUID, sequence: UInt64) { self.runID = runID; self.sequence = sequence }
}

/// Stable user/assistant identity and original display content. Unsupported source payloads
/// remain inert opaque bytes with a readable text fallback; no replay executor exists here.
public struct HanlinSharedConversationMessage: Codable, Hashable, Sendable, Identifiable {
    public let id: UUID
    public let namespace: HanlinConversationNamespace
    public let role: HanlinSharedMessageRole
    public let createdAt: Date
    public let text: String
    public let reasoning: String
    public let model: HanlinModelReference?
    public let attachments: [HanlinSharedAttachment]
    public let citations: [HanlinSharedCitation]
    public let executionReferences: [HanlinSharedExecutionReference]
    public let legacyPayload: Data?
    public let legacyMediaType: String?
    public init(id: UUID, namespace: HanlinConversationNamespace, role: HanlinSharedMessageRole,
                createdAt: Date, text: String, reasoning: String = "", model: HanlinModelReference? = nil,
                attachments: [HanlinSharedAttachment] = [], citations: [HanlinSharedCitation] = [],
                executionReferences: [HanlinSharedExecutionReference] = [],
                legacyPayload: Data? = nil, legacyMediaType: String? = nil) {
        self.id = id; self.namespace = namespace; self.role = role; self.createdAt = createdAt
        self.text = text; self.reasoning = reasoning; self.model = model; self.attachments = attachments
        self.citations = citations; self.executionReferences = executionReferences
        self.legacyPayload = legacyPayload; self.legacyMediaType = legacyMediaType
    }
}

public struct HanlinSharedMessagePage: Codable, Hashable, Sendable {
    public let messages: [HanlinSharedConversationMessage]
    public let nextCursor: Int64?
    public let conversationRevision: UInt64
    public init(messages: [HanlinSharedConversationMessage], nextCursor: Int64?, conversationRevision: UInt64) {
        self.messages = messages; self.nextCursor = nextCursor; self.conversationRevision = conversationRevision
    }
}

/// Versioned immutable migration input. The original source remains retained until the host
/// verifies readback and explicitly switches its legacy projection to read-only.
public struct HanlinSharedConversationMigration: Codable, Hashable, Sendable {
    public static let currentVersion = 1
    public let version: Int
    public let migrationID: String
    public let sourceFingerprint: String
    public let conversationID: UUID
    public let origin: HanlinConversationNamespace
    public let title: String
    public let createdAt: Date
    public let updatedAt: Date
    public let messages: [HanlinSharedConversationMessage]
    public let executionRecords: [HanlinConversationRecord]
    /// Exact legacy child snapshots; read-only and never a live child-store grant.
    public let historicalChildRecords: [HanlinConversationRecord]
    public let legacyPayload: Data?
    public init(version: Int = Self.currentVersion, migrationID: String, sourceFingerprint: String,
                conversationID: UUID, origin: HanlinConversationNamespace, title: String,
                createdAt: Date, updatedAt: Date, messages: [HanlinSharedConversationMessage],
                executionRecords: [HanlinConversationRecord] = [],
                historicalChildRecords: [HanlinConversationRecord] = [], legacyPayload: Data? = nil) {
        self.version = version; self.migrationID = migrationID; self.sourceFingerprint = sourceFingerprint
        self.conversationID = conversationID; self.origin = origin; self.title = title
        self.createdAt = createdAt; self.updatedAt = updatedAt
        self.messages = messages; self.executionRecords = executionRecords
        self.historicalChildRecords = historicalChildRecords
        self.legacyPayload = legacyPayload
    }
}

public struct HanlinSharedConversationMigrationReceipt: Codable, Hashable, Sendable {
    public enum State: String, Codable, Hashable, Sendable { case applied, rolledBack }
    public let migrationID: String
    public let sourceFingerprint: String
    public let conversationID: UUID
    public let contentSHA256: String
    public let messageCount: Int
    public let executionRecordCount: Int
    public let appliedRevision: UInt64
    public let state: State
    public init(migrationID: String, sourceFingerprint: String, conversationID: UUID,
                contentSHA256: String, messageCount: Int, executionRecordCount: Int,
                appliedRevision: UInt64, state: State) {
        self.migrationID = migrationID; self.sourceFingerprint = sourceFingerprint
        self.conversationID = conversationID; self.contentSHA256 = contentSHA256
        self.messageCount = messageCount; self.executionRecordCount = executionRecordCount
        self.appliedRevision = appliedRevision; self.state = state
    }
}
