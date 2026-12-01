import HanlinLocalization
//
//  AllModels.swift
//  AI_HLY
//
//  Created by 哆啦好多梦 on 10/2/25.
//

import Foundation
import HanlinChatCore
import HanlinHostContracts
import HanlinAgentCore
import SwiftData

@Model
class AllModels {
    var agentProfileJSON: String? = nil
    var agentProfileHistoryJSON: String? = nil
    /// Durable trigger receipts in the original agent row, never a second queue database.
    var agentTriggerQueueJSON: String? = nil
    var catalogMetadataJSON: String? = nil
    /// Optional original SwiftData column; existing model rows keep automatic caching.
    var promptCachePolicyJSON: String? = nil
    var id = UUID()
    var name: String?
    var displayName: String?
    var identity: String? = "model"
    var position: Int?
    var company: String?
    var price: Int16 = 0
    var isHidden: Bool = false
    var supportsSearch: Bool = false
    var supportsTextGen: Bool = true
    var supportsMultimodal: Bool = false
    var supportsReasoning: Bool = false
    var supportReasoningChange: Bool = false
    var supportsImageGen: Bool = false
    var supportsVoiceGen: Bool = false
    var supportsToolUse: Bool = false
    var systemProvision: Bool = true
    var icon: String? = ""
    var briefDescription: String? = ""
    var characterDesign: String? = ""
    var relatedKnowledge: String? = ""
    
    // 初始化方法
    public init(
        id: UUID = UUID(),
        name: String?,
        displayName: String?,
        identity: String? = "model",
        position: Int?,
        company: String?,
        price: Int16 = 0,
        isHidden: Bool = false,
        supportsSearch: Bool = false,
        supportsTextGen: Bool = true,
        supportsMultimodal: Bool = false,
        supportsReasoning: Bool = false,
        supportReasoningChange: Bool = false,
        supportsImageGen: Bool = false,
        supportsVoiceGen: Bool = false,
        supportsToolUse: Bool = false,
        systemProvision: Bool = true,
        icon: String? = "",
        briefDescription: String? = "",
        characterDesign: String? = "",
        relatedKnowledge: String? = ""
    ) {
        self.id = id
        self.name = name
        self.displayName = displayName
        self.identity = identity
        self.position = position
        self.company = company
        self.price = price
        self.isHidden = isHidden
        self.supportsSearch = supportsSearch
        self.supportsTextGen = supportsTextGen
        self.supportsMultimodal = supportsMultimodal
        self.supportsReasoning = supportsReasoning
        self.supportReasoningChange = supportReasoningChange
        self.supportsImageGen = supportsImageGen
        self.supportsVoiceGen = supportsVoiceGen
        self.supportsToolUse = supportsToolUse
        self.systemProvision = systemProvision
        self.icon = icon
        self.briefDescription = briefDescription
        self.characterDesign = characterDesign
        self.relatedKnowledge = relatedKnowledge
    }
}

extension AllModels {
    var promptCachePolicy: HanlinPromptCachePolicy? {
        guard let data = promptCachePolicyJSON?.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(HanlinPromptCachePolicy.self, from: data)
    }

    /// Model preferences must never persist another conversation's cache resource
    /// or comparison response. Those belong to explicitly scoped requests.
    func setPromptCachePolicy(_ policy: HanlinPromptCachePolicy?) throws {
        promptCachePolicyJSON = try HanlinModelPromptCachePreferences.encode(policy)
    }

    var presentationName: String {
        HanlinModelDisplayName.resolve(displayName: displayName, modelName: name)
    }

    var catalogMetadata: ProviderModelCatalogMetadata? {
        guard let data = catalogMetadataJSON?.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(ProviderModelCatalogMetadata.self, from: data)
    }
    var catalogPriceTier: Int16 {
        guard company?.uppercased() == "OPENROUTER" else { return price }
        guard let metadata = catalogMetadata, metadata.isFresh else { return -1 }
        switch metadata.priceStatus { case .free: return 0; case .paid: return 4; case .unknown: return -1 }
    }
    var hasVerifiedImageOutput: Bool {
        guard company?.uppercased() == "OPENROUTER" else { return supportsImageGen }
        return supportsImageGen && (catalogMetadata.map { $0.isFresh && $0.hasImageOutput } ?? false)
    }
    var catalogPriceDescription: String? {
        guard company?.uppercased() == "OPENROUTER" else { return nil }
        guard let metadata = catalogMetadata, metadata.isFresh else { return String(localized: "Price unknown", bundle: HanlinLocalization.bundle) }
        switch metadata.priceStatus {
        case .free: return String(localized: "Free", bundle: HanlinLocalization.bundle)
        case .paid: return metadata.rateDescription
        case .unknown: return String(localized: "Price unknown", bundle: HanlinLocalization.bundle)
        }
    }
}

extension AllModels {
    /// UI projection only. Runtime callers use agentProfileSnapshot() so corrupt or newer
    /// persisted profiles cannot silently fall back to broader legacy capabilities.
    var agentProfile: HanlinAgentProfile? {
        try? agentProfileSnapshot()
    }

    func agentProfileSnapshot() throws -> HanlinAgentProfile? {
        guard identity == "agent" else { return nil }
        if let agentProfileJSON {
            let profile = try HanlinAgentProfile.imported(from: Data(agentProfileJSON.utf8))
            guard profile.id == id else { throw HanlinAgentProfileError.identityMismatch }
            return profile
        }
        let baseName = (name ?? "").components(separatedBy: "_agent_").first ?? ""
        let references = (relatedKnowledge ?? "").split(separator: "\n").map(String.init)
        let migrated = HanlinAgentProfile(id: id, name: displayName ?? name ?? "Agent",
            icon: icon ?? "", summary: briefDescription ?? "", instructions: characterDesign ?? "",
            model: .init(provider: company ?? "", modelID: baseName), knowledgeReferences: references)
        try migrated.validate()
        return migrated
    }

    /// Migration uses optional columns in the original SwiftData model. No parallel agent store.
    func persistAgentProfileMigration() throws {
        guard agentProfileJSON == nil, let profile = try agentProfileSnapshot() else { return }
        agentProfileJSON = String(decoding: try profile.exportedData(), as: UTF8.self)
    }

    var agentProfileHistory: [HanlinAgentProfile] {
        guard let data = agentProfileHistoryJSON?.data(using: .utf8) else { return [] }
        return (try? JSONDecoder().decode([HanlinAgentProfile].self, from: data)) ?? []
    }

    func setAgentProfile(_ requestedProfile: HanlinAgentProfile, in hostContext: ModelContext? = nil) throws {
        guard identity == "agent", requestedProfile.id == id else { throw HanlinAgentProfileError.identityMismatch }
        if let hostContext, let modelContext, hostContext !== modelContext { throw HanlinHostError.staleContext }
        let profile = try HanlinWorkflowProtectedInputs.protectProfile(requestedProfile, in: hostContext ?? modelContext)
        try HanlinAgentProfileExecutionValidation.validate(profile)
        let current = agentProfileJSON == nil && modelContext == nil ? nil : try agentProfileSnapshot()
        if let current, profile.revision != current.revision { throw HanlinAgentProfileError.revisionConflict }
        var updated = profile
        var history: [HanlinAgentProfile] = []
        if let raw = agentProfileHistoryJSON {
            history = try JSONDecoder().decode([HanlinAgentProfile].self, from: Data(raw.utf8))
                .map { try HanlinWorkflowProtectedInputs.protectProfile($0, in: hostContext ?? modelContext) }
        }
        if let current, current != profile {
            guard current.revision < Int.max else { throw HanlinAgentProfileError.invalid("Agent revision cannot be advanced.") }
            if !history.contains(where: { $0.revision == current.revision }) {
                history.append(try HanlinWorkflowProtectedInputs.protectProfile(current, in: hostContext ?? modelContext))
            }
            updated.revision = current.revision + 1
        }
        // Encode everything before changing the original model, preserving atomic ModelContext save.
        let encoded = String(decoding: try updated.exportedData(), as: UTF8.self)
        let encodedHistory = String(decoding: try JSONEncoder().encode(history), as: UTF8.self)
        let existingBase = (name ?? "").components(separatedBy: "_agent_").first ?? ""
        if existingBase != updated.model.modelID || name == nil {
            name = updated.model.modelID + "_agent_" + id.uuidString
        }
        company = updated.model.provider
        displayName = updated.name
        icon = updated.icon
        briefDescription = updated.summary
        characterDesign = updated.instructions
        relatedKnowledge = updated.knowledgeReferences.joined(separator: "\n")
        agentProfileJSON = encoded
        agentProfileHistoryJSON = encodedHistory
    }

    func restoreAgentProfile(revision: Int) throws {
        guard let current = try agentProfileSnapshot() else { throw HanlinAgentProfileError.identityMismatch }
        if current.revision == revision { return }
        guard var historical = agentProfileHistory.first(where: { $0.revision == revision }) else {
            throw HanlinAgentProfileError.missingRevision(revision)
        }
        historical.revision = current.revision
        try setAgentProfile(historical)
    }
}

extension AllModels {
    func agentTriggerQueue() throws -> HanlinAgentTriggerQueue {
        guard identity == "agent", !isDeleted else { throw HanlinHostError.staleContext }
        guard let raw = agentTriggerQueueJSON else { return .init() }
        let queue = try JSONDecoder().decode(HanlinAgentTriggerQueue.self, from: Data(raw.utf8))
        guard queue.schemaVersion == 1, Set(queue.deliveries.map(\.id)).count == queue.deliveries.count,
              queue.deliveries.allSatisfy({ $0.ownerProfileID == id && !$0.eventIDs.isEmpty }) else {
            throw HanlinHostError.invalidRecord
        }
        return queue
    }

    /// The existing ModelContext serializes this original row; a fresh reader rejects
    /// obsolete durable revisions from another context before dispatch.
    func saveAgentTriggerQueue(_ value: HanlinAgentTriggerQueue, replacing expected: String?,
                               in context: ModelContext) throws {
        guard modelContext === context, !isDeleted, identity == "agent",
              agentTriggerQueueJSON == expected else { throw HanlinHostError.storeConflict }
        let current = try agentTriggerQueue()
        guard value.schemaVersion == 1, value.revision == current.revision,
              value.deliveries.allSatisfy({ $0.ownerProfileID == id }),
              current.revision < UInt64.max else { throw HanlinHostError.storeConflict }
        let reader = ModelContext(context.container)
        reader.autosaveEnabled = false
        let identifier = id
        let originals = try reader.fetch(FetchDescriptor<AllModels>(predicate: #Predicate { $0.id == identifier }))
        guard originals.count == 1, originals[0].agentTriggerQueueJSON == expected else {
            throw HanlinHostError.storeConflict
        }
        var next = value
        next.revision += 1
        let encoded = String(decoding: try JSONEncoder().encode(next), as: UTF8.self)
        agentTriggerQueueJSON = encoded
        do { try context.save() }
        catch {
            if agentTriggerQueueJSON == encoded { agentTriggerQueueJSON = expected }
            throw error
        }
    }
}
