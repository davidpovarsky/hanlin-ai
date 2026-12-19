import Foundation

/// Fork through the selected user, assistant or tool message (inclusive). No UI-supplied transcript or target ID.
public struct HanlinConversationForkRequest: Codable, Hashable, Sendable {
    /// Legacy presentation rows have no execution role. Their shared carrier is
    /// the exporter's existing system envelope, never a selectable boundary.
    public static func isDisplayRole(_ role: String?) -> Bool {
        role == "search" || role == "error" || role == "information"
    }

    public let namespace: HanlinConversationNamespace
    public let sourceID: UUID
    public let sourceRevision: UInt64
    /// Retain the original Codable key for durable receipts and existing clients.
    public let userMessageID: UUID
    public var messageID: UUID { userMessageID }
    public let requestID: UUID

    public init(namespace: HanlinConversationNamespace, sourceID: UUID, sourceRevision: UInt64,
                messageID: UUID, requestID: UUID) {
        self.init(namespace: namespace, sourceID: sourceID, sourceRevision: sourceRevision,
                  userMessageID: messageID, requestID: requestID)
    }

    public init(namespace: HanlinConversationNamespace, sourceID: UUID, sourceRevision: UInt64,
                userMessageID: UUID, requestID: UUID) {
        self.namespace = namespace
        self.sourceID = sourceID
        self.sourceRevision = sourceRevision
        self.userMessageID = userMessageID
        self.requestID = requestID
    }

    /// Inside the transaction, after checking live access, look up (namespace, requestID)
    /// before checking the current revision. A committed retry survives later source edits.
    public func replay(_ receipt: HanlinConversationForkReceipt,
                       in scope: HanlinConversationNamespace) throws -> UUID {
        guard namespace == scope, receipt.request.namespace == scope else {
            throw HanlinConversationForkError.wrongNamespace
        }
        guard receipt.request == self, receipt.targetID != sourceID else {
            throw HanlinConversationForkError.requestConflict
        }
        return receipt.targetID
    }

    /// For hosts that share a space across conversations.
    public func prepare(in scope: HanlinConversationNamespace, source: HanlinSharedConversationSummary,
                        history: [HanlinSharedConversationMessage]) throws -> HanlinConversationForkPlan {
        try project(in: scope, source: source, history: history) { _ in scope }
    }

    /// For hosts whose space is the conversation UUID. Resolve from trusted host state
    /// inside the transaction, never from a caller-selected destination or a source grant.
    public func prepare(in scope: HanlinConversationNamespace, source: HanlinSharedConversationSummary,
                        history: [HanlinSharedConversationMessage],
                        resolveTargetNamespace: (UUID) throws -> HanlinConversationNamespace) throws -> HanlinConversationForkPlan {
        guard scope.space == sourceID.uuidString else { throw HanlinConversationForkError.wrongNamespace }
        return try project(in: scope, source: source, history: history) { targetID in
            let target = try resolveTargetNamespace(targetID)
            let expected = try HanlinConversationNamespace(app: scope.app, account: scope.account,
                workspace: scope.workspace, space: targetID.uuidString)
            guard target == expected else { throw HanlinConversationForkError.wrongNamespace }
            return target
        }
    }

    /// Only on a receipt miss. Supply the canonical ordered history from the same transaction.
    /// This pure projection neither acquires attachment ownership nor authorizes a write.
    private func project(in scope: HanlinConversationNamespace, source: HanlinSharedConversationSummary,
                         history: [HanlinSharedConversationMessage],
                         destination: (UUID) throws -> HanlinConversationNamespace) throws -> HanlinConversationForkPlan {
        guard scope == namespace, source.origin == scope else { throw HanlinConversationForkError.wrongNamespace }
        guard source.conversationID == sourceID, source.revision == sourceRevision else {
            throw HanlinConversationForkError.staleSource
        }
        guard history.count == source.messageCount, Set(history.map(\.id)).count == history.count else {
            throw HanlinConversationForkError.invalidHistory
        }
        guard history.allSatisfy({ $0.namespace == scope }) else { throw HanlinConversationForkError.wrongNamespace }
        guard let index = history.firstIndex(where: { $0.id == messageID }) else {
            throw HanlinConversationForkError.invalidUserMessage
        }
        switch history[index].role {
        case .user, .assistant, .tool: break
        case .system: throw HanlinConversationForkError.invalidUserMessage
        }

        let prefix = history[...index]
        let targetID = UUID()
        let targetNamespace = try destination(targetID)
        var ownership: [UUID: UUID] = [:]
        let messages = try prefix.map { message in
            let display = try Self.displayPayload(for: message)
            let attachments = message.attachments.map { original in
                let id = UUID()
                ownership[id] = original.id
                return HanlinSharedAttachment(id: id, sha256: original.sha256, byteCount: original.byteCount,
                    fileName: original.fileName, mediaType: original.mediaType)
            }
            // Tool history is display-only. Never transfer execution references, opaque
            // legacy state, model attempts, pending calls, grants or run records.
            return HanlinSharedConversationMessage(id: UUID(), namespace: targetNamespace, role: message.role,
                createdAt: message.createdAt, text: message.text, reasoning: message.reasoning,
                model: message.model, attachments: attachments, citations: message.citations,
                legacyPayload: display, legacyMediaType: display == nil ? nil : message.legacyMediaType)
        }
        return HanlinConversationForkPlan(receipt: .init(request: self, targetID: targetID), targetNamespace: targetNamespace,
            messages: messages, sourceAttachmentByTargetID: ownership)
    }

    /// Rebuild only allowlisted display values from the locked canonical row.
    /// A source envelope is never copied wholesale, even on a second fork.
    private static func displayPayload(for message: HanlinSharedConversationMessage) throws -> Data? {
        guard message.legacyMediaType == "application/vnd.hanlin.legacy-message+json;version=1",
              let bytes = message.legacyPayload else { return nil }
        let decoder = JSONDecoder()
        guard let fields = try? decoder.decode([String: Data].self, from: bytes) else {
            // Opaque legacy rows keep canonical text. A malformed marked envelope
            // must never be downgraded to ordinary history.
            if let object = try? JSONSerialization.jsonObject(with: bytes) as? [String: Any],
               object["forkDisplayOnly"] != nil {
                throw HanlinConversationForkError.invalidHistory
            }
            return nil
        }
        guard message.role == .system else {
            guard fields["forkDisplayOnly"] == nil else { throw HanlinConversationForkError.invalidHistory }
            return nil
        }
        func read<T: Decodable>(_ key: String, _ type: T.Type) throws -> T {
            guard let data = fields[key] else { throw HanlinConversationForkError.invalidHistory }
            return try decoder.decode(type, from: data)
        }
        guard let role = try? read("role", String.self), isDisplayRole(role) else {
            guard fields["forkDisplayOnly"] == nil else { throw HanlinConversationForkError.invalidHistory }
            return nil
        }
        if fields["forkDisplayOnly"] != nil, try !read("forkDisplayOnly", Bool.self) {
            throw HanlinConversationForkError.invalidHistory
        }
        guard try read("text", String.self).utf8.elementsEqual(message.text.utf8),
              try read("reasoning", String.self).utf8.elementsEqual(message.reasoning.utf8),
              try read("timestamp", Date.self) == message.createdAt else {
            throw HanlinConversationForkError.invalidHistory
        }
        let encoder = JSONEncoder()
        return try encoder.encode([
            "role": encoder.encode(role), "text": encoder.encode(message.text),
            "reasoning": encoder.encode(message.reasoning), "timestamp": encoder.encode(message.createdAt),
            "searchEngine": encoder.encode(read("searchEngine", String?.self)),
            "forkDisplayOnly": encoder.encode(true)
        ])
    }
}

public enum HanlinConversationForkError: Error, Equatable, Sendable {
    case wrongNamespace, requestConflict, staleSource, invalidHistory, invalidUserMessage
}

public struct HanlinConversationForkReceipt: Codable, Hashable, Sendable {
    public let request: HanlinConversationForkRequest
    public let targetID: UUID
}

public struct HanlinConversationForkPlan: Sendable {
    public let receipt: HanlinConversationForkReceipt
    public let targetNamespace: HanlinConversationNamespace
    public let messages: [HanlinSharedConversationMessage]
    /// Each occurrence gets independent ownership, even when immutable blob bytes are shared.
    public let sourceAttachmentByTargetID: [UUID: UUID]
}

/// Optional capability. Never emulate it with a read followed by create/append.
/// In one serializable transaction check the live scope and authorization, replay an existing
/// receipt or prepare from locked source rows, and commit the new conversation, messages,
/// independent attachment references and unique (namespace, requestID) receipt together.
/// Resolve concurrent duplicates against the winning receipt. Never recreate a deleted target.
/// Stage and verify blobs before publication. On abort or crash reclaim only uncommitted
/// target resources, preserving source ownership. Return success only after durable commit.
/// Never schedule execution, reissue tools or borrow the source's write authority.
public protocol HanlinAtomicConversationForkStore: Sendable {
    func forkConversation(_ request: HanlinConversationForkRequest) async throws -> HanlinConversationForkReceipt
}
