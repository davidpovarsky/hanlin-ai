//
//  ChatRecords.swift
//  AI_HLY
//
//  Created by 哆啦好多梦 on 9/2/25.
//
//

import Foundation
import HanlinChatCore
import SwiftData
import SwiftUI

public struct CanvasData: Codable, Hashable, Sendable {
    public var title: String = ""       // 画布标题
    public var content: String = ""     // 画布文字
    public var type: String = ""        // 画布类型
    public var saved: Bool = false      // 是否已经保存
    public var id: UUID? = nil          // 画布知识编号
    public var history: [String]? = []
    public var index: Int? = 0
}

/// Says that a host's old chat was imported once. It outlives the chat itself:
/// a receipt without its chat means the reader deleted it, by any route.
@Model
class HostedImportReceipt {
    var ownerDigest: Data = Data()
    var conversationID: UUID = UUID()
    var importedAt: Date = Date()

    init(ownerDigest: Data, conversationID: UUID) {
        self.ownerDigest = ownerDigest
        self.conversationID = conversationID
    }
}

@Model
class ChatRecords {
    var capabilityDraftData: Data? = nil
    /// See `quotationDraft`. Optional for lightweight migration.
    var quotationDraftData: Data? = nil
    /// A new agent remains an editable draft on its original authoring conversation until explicitly saved.
    var agentCreationDraftData: Data? = nil
    /// Conversation-specific versioned presentation. Nil keeps the original default.
    var presentationAssignmentData: Data? = nil
    var id: UUID? = UUID()
    @Attribute(.spotlight)
    var name: String?
    var type: String?
    var infoDescription: String?
    var lastEdited: Date = Date()
    var isPinned: Bool = false
    /// Stops delayed automatic metadata from replacing an explicit user choice.
    var metadataWasManuallyEdited: Bool = false
    var icon: String?                 // 存储图标名称
    var color: String?                // 颜色的名称
    var input: String? = ""           // 正在输入
    // Remember the last composer even after its mount leaves the registry.
    @Transient var hostedDraftOwnerID: UUID? = nil
    var useModel: Int? = -1           // Legacy catalog index, retained for existing stores.
    /// Stable original model identity. Nil preserves the legacy selection until its next write.
    var selectedModelID: UUID? = nil
    var temperature: Double = -999    // 采样温度参数（默认 不设置）
    var topP: Double = -999           // 累积概率参数（默认 不设置）
    var maxTokens: Int = HanlinChatGenerationDefaults.maxTokens
    var maxMessagesNum: Int = 20      // 消息数量参数，默认为 20
    var systemMessage: String? = ""   // 系统消息
    var useSystemMessage: Bool = true
    var canvas: CanvasData? = nil     // 画布信息
    /// Canonical SDK metadata/parts in this existing conversation row. Nil preserves legacy rows.
    var agentSDKRecordData: Data? = nil
    /// Only editor-hosted rows are scoped, to the host's namespace. A legacy nil
    /// never authorizes adoption of an existing row by an embedding application.
    var hostedScopeDigest: Data? = nil
    /// The host keeps the model's history of this chat in its own store.
    var hostedHistoryIsExternal: Bool = false
    /// Independent child transcripts share this original row without becoming user conversations.
    var agentChildSDKRecordsData: Data? = nil
    /// Temporary child runs survive a turn while this original conversation is alive, without disk storage.
    @Transient var agentTransientChildSDKRecordsData: Data? = nil
    @Transient var agentTransientWorkflowSecrets: [String: Data] = [:]
    /// Clearing history revokes even children that have not made their first CAS write.
    var agentChildStorageGeneration: UUID? = nil
    @Relationship(deleteRule: .cascade)
    var messages: [ChatMessages]?
    
    // 初始化方法
    public init(
        id: UUID? = UUID(),
        name: String?,
        type: String?,
        description: String? = nil,
        lastEdited: Date = Date(),
        isPinned: Bool = false,
        icon: String = "bubble.left.circle",
        color: String = "hlBlue",
        input: String? = "",            // 正在输入
        useModel: Int? = -1,            // 正在使用的模型
        temperature: Double = -999,     // 采样温度参数（默认 不设置）
        topP: Double = -999,            // 累积概率参数（默认 不设置）
        maxTokens: Int = HanlinChatGenerationDefaults.maxTokens,
        maxMessagesNum: Int = 20,       // 消息数量参数，默认为 20
        systemMessage: String? = "",
        useSystemMessage: Bool = true,
        canvas: CanvasData? = nil,
        messages: [ChatMessages]? = nil,
    ) {
        self.id = id
        self.name = name
        self.type = type
        self.infoDescription = description
        self.lastEdited = lastEdited
        self.isPinned = isPinned
        self.icon = icon
        self.color = color
        self.input = input
        self.useModel = useModel
        self.temperature = temperature
        self.topP = topP
        self.maxTokens = maxTokens
        self.maxMessagesNum = maxMessagesNum
        self.systemMessage = systemMessage
        self.useSystemMessage = useSystemMessage
        self.canvas = canvas
        self.messages = messages
    }
}
