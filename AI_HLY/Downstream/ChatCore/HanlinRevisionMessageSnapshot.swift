import Foundation

/// Complete stored values, never derived URLs, model references or execution handles.
/// Keeping the original bytes avoids re-compressing images or rewriting attachment IDs.
struct HanlinRevisionMessageSnapshot: Codable {
    let capabilityAttachmentsData: Data?
    let quoteAttachmentsData: Data?
    let presentationSnapshotData: Data?
    let modelFinishReason: String?
    let id: UUID
    let role: String?
    let text: String?
    let translatedText: String?
    let images: Data?
    let images_text: String?
    let reasoning: String?
    let reasoningTime: String?
    let reasoningExpanded: Bool?
    let toolContent: String?
    let toolName: String?
    let toolContentExpanded: Bool?
    let forkDisplayOnly: Bool?
    let forkDocumentsData: Data?
    let documents: [String]?
    let document_text: String?
    let resources: [Resource]?
    let searchEngine: String?
    let promptUse: [PromptCard]?
    let locationsInfo: [Location]?
    let routeInfoData: Data?
    let mailMessageData: Data?
    let events: [EventItem]?
    let htmlContent: String?
    let healthData: [HealthData]?
    let codeBlockData: [CodeBlock]?
    let knowledgeCard: [KnowledgeCard]?
    let nativeUIBlocksJSON: String?
    let agentRunJSON: String?
    let audioData: Data?
    let audioExpanded: Bool?
    let showCanvas: Bool?
    let modelName: String?
    let modelDisplayName: String?
    let groupID: UUID
    let timestamp: Date

    @MainActor
    init(_ row: ChatMessages) {
        capabilityAttachmentsData = row.capabilityAttachmentsData
        quoteAttachmentsData = row.quoteAttachmentsData
        presentationSnapshotData = row.presentationSnapshotData
        modelFinishReason = row.modelFinishReason
        id = row.id
        role = row.role
        text = row.text
        translatedText = row.translatedText
        images = row.images
        images_text = row.images_text
        reasoning = row.reasoning
        reasoningTime = row.reasoningTime
        reasoningExpanded = row.reasoningExpanded
        toolContent = row.toolContent
        toolName = row.toolName
        toolContentExpanded = row.toolContentExpanded
        forkDisplayOnly = row.forkDisplayOnly
        forkDocumentsData = row.forkDocumentsData
        documents = row.documents
        document_text = row.document_text
        resources = row.resources
        searchEngine = row.searchEngine
        promptUse = row.promptUse
        locationsInfo = row.locationsInfo
        routeInfoData = row.routeInfoData
        mailMessageData = row.mailMessageData
        events = row.events
        htmlContent = row.htmlContent
        healthData = row.healthData
        codeBlockData = row.codeBlockData
        knowledgeCard = row.knowledgeCard
        nativeUIBlocksJSON = row.nativeUIBlocksJSON
        agentRunJSON = row.agentRunJSON
        audioData = row.audioData
        audioExpanded = row.audioExpanded
        showCanvas = row.showCanvas
        modelName = row.modelName
        modelDisplayName = row.modelDisplayName
        groupID = row.groupID
        timestamp = row.timestamp
    }

    @MainActor
    func materialize() -> ChatMessages {
        let row = ChatMessages(id: id)
        row.capabilityAttachmentsData = capabilityAttachmentsData
        row.quoteAttachmentsData = quoteAttachmentsData
        row.presentationSnapshotData = presentationSnapshotData
        row.modelFinishReason = modelFinishReason
        row.role = role
        row.text = text
        row.translatedText = translatedText
        row.images = images
        row.images_text = images_text
        row.reasoning = reasoning
        row.reasoningTime = reasoningTime
        row.reasoningExpanded = reasoningExpanded
        row.toolContent = toolContent
        row.toolName = toolName
        row.toolContentExpanded = toolContentExpanded
        row.forkDisplayOnly = forkDisplayOnly
        row.forkDocumentsData = forkDocumentsData
        row.documents = documents
        row.document_text = document_text
        row.resources = resources
        row.searchEngine = searchEngine
        row.promptUse = promptUse
        row.locationsInfo = locationsInfo
        row.routeInfoData = routeInfoData
        row.mailMessageData = mailMessageData
        row.events = events
        row.htmlContent = htmlContent
        row.healthData = healthData
        row.codeBlockData = codeBlockData
        row.knowledgeCard = knowledgeCard
        row.nativeUIBlocksJSON = nativeUIBlocksJSON
        row.agentRunJSON = agentRunJSON
        row.audioData = audioData
        row.audioExpanded = audioExpanded
        row.showCanvas = showCanvas
        row.modelName = modelName
        row.modelDisplayName = modelDisplayName
        row.groupID = groupID
        row.timestamp = timestamp
        return row
    }
}
