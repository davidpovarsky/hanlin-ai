import Foundation

/// Fork through the selected user message (inclusive). No UI-supplied transcript or target ID.
public struct HanlinConversationForkRequest: Codable, Hashable, Sendable {
    public let namespace: HanlinConversationNamespace
    public let sourceID: UUID
    public let sourceRevision: UInt64
    public let userMessageID: UUID
    public let requestID: UUID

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

    /// Only on a receipt miss. Supply the canonical ordered history from the same transaction.
    /// This pure projection neither acquires attachment ownership nor authorizes a write.
    public func prepare(in scope: HanlinConversationNamespace, source: HanlinSharedConversationSummary,
                        history: [HanlinSharedConversationMessage]) throws -> HanlinConversationForkPlan {
        guard scope == namespace, source.origin == scope else { throw HanlinConversationForkError.wrongNamespace }
        guard source.conversationID == sourceID, source.revision == sourceRevision else {
            throw HanlinConversationForkError.staleSource
        }
        guard history.count == source.messageCount, Set(history.map(\.id)).count == history.count else {
            throw HanlinConversationForkError.invalidHistory
        }
        guard let index = history.firstIndex(where: { $0.id == userMessageID }),
              history[index].role == .user else { throw HanlinConversationForkError.invalidUserMessage }

        var ownership: [UUID: UUID] = [:]
        let messages = try history[...index].map { message in
            guard message.namespace == scope else { throw HanlinConversationForkError.wrongNamespace }
            let attachments = message.attachments.map { original in
                let id = UUID()
                ownership[id] = original.id
                return HanlinSharedAttachment(id: id, sha256: original.sha256, byteCount: original.byteCount,
                    fileName: original.fileName, mediaType: original.mediaType)
            }
            // Tool history is display-only. Never transfer execution references, opaque
            // legacy state, model attempts, pending calls, grants or run records.
            return HanlinSharedConversationMessage(id: UUID(), namespace: scope, role: message.role,
                createdAt: message.createdAt, text: message.text, reasoning: message.reasoning,
                model: message.model, attachments: attachments, citations: message.citations)
        }
        return HanlinConversationForkPlan(receipt: .init(request: self, targetID: UUID()),
            messages: messages, sourceAttachmentByTargetID: ownership)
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
