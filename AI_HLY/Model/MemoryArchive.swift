//
//  MemoryArchive.swift
//  AI_Hanlin
//
//  Created by 哆啦好多梦 on 18/3/25.
//

import Foundation
import HanlinHostContracts
import SwiftData

@Model
class MemoryArchive {
    var id: UUID = UUID()
    var content: String? = nil
    var timestamp: Date = Date()
    /// Nil preserves originless legacy notes; scoped notes never fall back to global reads.
    var agentScope: String? = nil
    var agentProfileID: UUID? = nil
    var originConversationID: UUID? = nil
    var originNamespaceJSON: String? = nil

    public init(
        id: UUID = UUID(),
        content: String? = nil,
        timestamp: Date = Date()
    ) {
        self.id = id
        self.content = content
        self.timestamp = timestamp
    }
}


extension MemoryArchive {
    func bindOrigin(namespace: HanlinConversationNamespace, conversationID: UUID,
                    profile: HanlinAgentProfile) throws {
        originNamespaceJSON = String(decoding: try JSONEncoder().encode(namespace), as: UTF8.self)
        originConversationID = conversationID
        agentProfileID = profile.id
        agentScope = profile.memoryScope.rawValue
    }

    func isVisible(namespace: HanlinConversationNamespace, conversationID: UUID,
                   profile: HanlinAgentProfile?) -> Bool {
        guard let profile else { return agentScope == nil }
        if profile.memoryScope == .off { return false }
        if agentScope == nil { return profile.memoryScope == .shared }
        guard let raw = originNamespaceJSON,
              let original = try? JSONDecoder().decode(HanlinConversationNamespace.self, from: Data(raw.utf8)),
              original.app.utf8.elementsEqual(namespace.app.utf8),
              original.account.utf8.elementsEqual(namespace.account.utf8),
              original.workspace.utf8.elementsEqual(namespace.workspace.utf8) else { return false }
        switch profile.memoryScope {
        case .conversation:
            return agentScope == HanlinAgentMemoryScope.conversation.rawValue
                && original == namespace && originConversationID == conversationID && agentProfileID == profile.id
        case .agent:
            return agentScope == HanlinAgentMemoryScope.agent.rawValue && agentProfileID == profile.id
        case .shared: return agentScope == HanlinAgentMemoryScope.shared.rawValue
        case .off: return false
        }
    }
}
