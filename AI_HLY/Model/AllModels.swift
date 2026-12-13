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
    /// Original-context transaction bookkeeping only; never a second persistent store.
    @Transient private var agentProfileWriteState: AgentProfileWriteState? = nil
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
        guard let data = catalogMetadataJSON?.data(using: .utf8),
              let metadata = try? JSONDecoder().decode(ProviderModelCatalogMetadata.self, from: data),
              metadata.applies(toModelName: name, providerName: company) else { return nil }
        return metadata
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
        let baseName = restoreBaseModelName(from: name ?? "")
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
        (try? agentVersionHistory().snapshots) ?? []
    }

    /// Runtime/history consumers that need correctness use this throwing accessor.
    /// The original optional column also accepts the legacy array-only history.
    func agentVersionHistory() throws -> HanlinAgentProfileHistory {
        guard let current = try agentProfileSnapshot() else { throw HanlinAgentProfileError.identityMismatch }
        guard let raw = agentProfileHistoryJSON else { return .init() }
        return try .imported(from: Data(raw.utf8), profileID: id, currentRevision: current.revision)
    }

    @MainActor
    func setAgentProfile(_ requestedProfile: HanlinAgentProfile, in hostContext: ModelContext? = nil,
                         source: HanlinAgentAuthoringSource? = nil) throws {
        try writeAgentProfile(requestedProfile, in: hostContext, source: source)
    }

    @MainActor
    private func writeAgentProfile(_ requestedProfile: HanlinAgentProfile, in hostContext: ModelContext?,
                                   consumingDraft: HanlinAgentProfileDraft? = nil,
                                   source: HanlinAgentAuthoringSource? = nil, restoredFromRevision: Int? = nil) throws {
        guard identity == "agent", requestedProfile.id == id else { throw HanlinAgentProfileError.identityMismatch }
        guard !isDeleted else { throw HanlinHostError.staleContext }
        if let hostContext, let modelContext, hostContext !== modelContext { throw HanlinHostError.staleContext }
        let current = agentProfileJSON == nil && (modelContext == nil || isOriginalPendingInsert)
            ? nil : try agentProfileSnapshot()
        if let current, requestedProfile.revision != current.revision { throw HanlinAgentProfileError.revisionConflict }
        var history = try agentProfileHistoryJSON.map {
            try HanlinAgentProfileHistory.imported(from: Data($0.utf8), profileID: id,
                currentRevision: current?.revision ?? requestedProfile.revision)
        } ?? .init()
        let baseline = try requireOriginalProfileVersion(current: current, history: history)
        if let consumingDraft {
            guard history.draft == consumingDraft, consumingDraft.baseProfileRevision == current?.revision else {
                throw HanlinAgentProfileError.revisionConflict
            }
            history.draft = nil
        }
        let profile = try HanlinWorkflowProtectedInputs.protectProfile(requestedProfile, in: hostContext ?? modelContext)
        try HanlinAgentProfileExecutionValidation.validate(profile)
        var updated = profile
        history.snapshots = try history.snapshots.map { try HanlinWorkflowProtectedInputs.protectProfile($0, in: hostContext ?? modelContext) }
        if var draft = history.draft {
            draft.profile = try HanlinWorkflowProtectedInputs.protectProfile(draft.profile, in: hostContext ?? modelContext)
            history.draft = draft
        }
        let authoringSource = source ?? consumingDraft?.source
        if let current, current != profile || restoredFromRevision != nil || authoringSource != nil {
            guard current.revision < Int.max else { throw HanlinAgentProfileError.invalid("Agent revision cannot be advanced.") }
            if !history.snapshots.contains(where: { $0.revision == current.revision }) {
                history.snapshots.append(try HanlinWorkflowProtectedInputs.protectProfile(current, in: hostContext ?? modelContext))
            }
            updated.revision = current.revision + 1
        }
        history.recordSavedVersion(updated, source: authoringSource, restoredFromRevision: restoredFromRevision)
        try history.advanceRevision()
        try history.validate(profileID: id, currentRevision: updated.revision)
        // Encode everything before changing the original model, preserving atomic ModelContext save.
        let encoded = String(decoding: try updated.exportedData(), as: UTF8.self)
        let encodedHistory = String(decoding: try history.encoded(), as: UTF8.self)
        let baseModels = try (hostContext ?? modelContext)?.fetch(FetchDescriptor<AllModels>())
            .filter { $0.identity == "model" && !$0.isDeleted && $0.company == updated.model.provider
                && restoreBaseModelName(from: $0.name ?? "") == updated.model.modelID } ?? []
        guard baseModels.count <= 1 else { throw HanlinAgentProfileError.invalid("The configured base model is ambiguous.") }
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
        if let base = baseModels.first {
            price = base.price; supportsSearch = base.supportsSearch; supportsTextGen = base.supportsTextGen
            supportsMultimodal = base.supportsMultimodal; supportsReasoning = base.supportsReasoning
            supportReasoningChange = base.supportReasoningChange; supportsImageGen = base.supportsImageGen
            supportsVoiceGen = base.supportsVoiceGen; supportsToolUse = base.supportsToolUse
        }
        agentProfileWriteState = baseline.map { .init(baseline: $0, stagedProfile: updated, stagedHistory: history) }
    }

    @MainActor
    func restoreAgentProfile(revision: Int) throws {
        guard let current = try agentProfileSnapshot() else { throw HanlinAgentProfileError.identityMismatch }
        if current.revision == revision { return }
        var historical = try agentVersionHistory().profile(revision: revision, current: current)
        historical.revision = current.revision
        try writeAgentProfile(historical, in: modelContext, restoredFromRevision: revision)
    }

    private struct AgentProfileWriteBaseline {
        let contextID: ObjectIdentifier
        let profile: HanlinAgentProfile?
        let history: HanlinAgentProfileHistory
    }
    private struct AgentProfileWriteState {
        let baseline: AgentProfileWriteBaseline
        let stagedProfile: HanlinAgentProfile
        let stagedHistory: HanlinAgentProfileHistory
    }

    private var isOriginalPendingInsert: Bool {
        modelContext?.insertedModelsArray.contains { ($0 as? AllModels) === self } == true
    }

    /// Fresh original-row CAS also protects metadata-only edits from stale contexts.
    /// An unsaved insert requires this exact instance in SwiftData's pending insert
    /// set. Repeated local edits retain their verified committed baseline until save;
    /// an external edit/delete never becomes a new insert or a new baseline.
    private func requireOriginalProfileVersion(current: HanlinAgentProfile?, history: HanlinAgentProfileHistory) throws -> AgentProfileWriteBaseline? {
        guard let context = modelContext else { return nil }
        guard !isDeleted, !context.deletedModelsArray.contains(where: { ($0 as? AllModels) === self }) else {
            throw HanlinHostError.staleContext
        }
        let reader = ModelContext(context.container)
        reader.autosaveEnabled = false
        let identifier = id
        let originals = try reader.fetch(FetchDescriptor<AllModels>(predicate: #Predicate { $0.id == identifier }))
        let pending = context.insertedModelsArray.compactMap { $0 as? AllModels }.filter { $0.id == id }
        if !pending.isEmpty {
            guard pending.count == 1, pending[0] === self, originals.isEmpty else { throw HanlinHostError.storeConflict }
            return .init(contextID: ObjectIdentifier(context), profile: nil, history: .init())
        }
        guard originals.count == 1 else { throw HanlinHostError.storeConflict }
        let persistedProfile = try originals[0].agentProfileSnapshot()
        let persistedHistory = try originals[0].agentVersionHistory()
        if persistedProfile == current, persistedHistory == history {
            return .init(contextID: ObjectIdentifier(context), profile: persistedProfile, history: persistedHistory)
        }
        guard let staged = agentProfileWriteState, staged.baseline.contextID == ObjectIdentifier(context),
              staged.stagedProfile == current, staged.stagedHistory == history,
              staged.baseline.profile == persistedProfile, staged.baseline.history == persistedHistory else {
            throw HanlinHostError.storeConflict
        }
        return staged.baseline
    }

    /// Metadata/drafts are serialized in the existing history field and do not edit
    /// the active profile. The caller owns the original ModelContext save/rollback.
    @MainActor
    func updateAgentVersionHistory(expectedRevision: UInt64,
                                   _ mutate: (inout HanlinAgentProfileHistory, HanlinAgentProfile) throws -> Void) throws {
        guard let current = try agentProfileSnapshot() else { throw HanlinAgentProfileError.identityMismatch }
        var history = try agentVersionHistory()
        guard history.revision == expectedRevision else { throw HanlinAgentProfileError.revisionConflict }
        let baseline = try requireOriginalProfileVersion(current: current, history: history)
        let originalSnapshots = history.snapshots
        try mutate(&history, current)
        guard history.snapshots == originalSnapshots else {
            throw HanlinAgentProfileError.invalid("Saved configuration snapshots are immutable.")
        }
        if var draft = history.draft {
            draft.profile = try HanlinWorkflowProtectedInputs.protectProfile(draft.profile, in: modelContext)
            history.draft = draft
        }
        try history.advanceRevision()
        try history.validate(profileID: id, currentRevision: current.revision)
        let encoded = String(decoding: try history.encoded(), as: UTF8.self)
        agentProfileHistoryJSON = encoded
        agentProfileWriteState = baseline.map { .init(baseline: $0, stagedProfile: current, stagedHistory: history) }
    }

    @MainActor
    func commitAgentProfileDraft(expectedHistoryRevision: UInt64, expectedDraftRevision: UInt64) throws {
        let history = try agentVersionHistory()
        guard history.revision == expectedHistoryRevision, let draft = history.draft,
              draft.revision == expectedDraftRevision else { throw HanlinAgentProfileError.revisionConflict }
        try writeAgentProfile(draft.profile, in: modelContext, consumingDraft: draft)
    }

    /// Applies a reviewed generation with one original-row mutation. An existing draft
    /// can only be consumed against the exact draft and history the editor observed.
    @MainActor
    func applyGeneratedAgentProfile(_ profile: HanlinAgentProfile, source: HanlinAgentAuthoringSource?,
                                    expectedHistoryRevision: UInt64, expectedDraftRevision: UInt64?) throws {
        let history = try agentVersionHistory()
        guard history.revision == expectedHistoryRevision,
              history.draft?.revision == expectedDraftRevision else { throw HanlinAgentProfileError.revisionConflict }
        try writeAgentProfile(profile, in: modelContext, consumingDraft: history.draft, source: source)
    }

    /// Transaction rollback for exactly the fields this original writer owns.
    /// SDK callers never roll back unrelated pending host edits in ModelContext.
    struct AgentProfileStorageSnapshot {
        private let writeState: AgentProfileWriteState?
        let profile: String?, history: String?, name: String?, company: String?, displayName: String?
        let icon: String?, summary: String?, instructions: String?, knowledge: String?
        let price: Int16
        let search: Bool, text: Bool, multimodal: Bool, reasoning: Bool, reasoningChange: Bool
        let image: Bool, voice: Bool, tools: Bool
        init(_ row: AllModels) {
            writeState = row.agentProfileWriteState
            profile = row.agentProfileJSON; history = row.agentProfileHistoryJSON
            name = row.name; company = row.company; displayName = row.displayName
            icon = row.icon; summary = row.briefDescription; instructions = row.characterDesign
            knowledge = row.relatedKnowledge; price = row.price
            search = row.supportsSearch; text = row.supportsTextGen; multimodal = row.supportsMultimodal
            reasoning = row.supportsReasoning; reasoningChange = row.supportReasoningChange
            image = row.supportsImageGen; voice = row.supportsVoiceGen; tools = row.supportsToolUse
        }
        func restore(_ row: AllModels) {
            row.agentProfileWriteState = writeState
            row.agentProfileJSON = profile; row.agentProfileHistoryJSON = history
            row.name = name; row.company = company; row.displayName = displayName
            row.icon = icon; row.briefDescription = summary; row.characterDesign = instructions
            row.relatedKnowledge = knowledge; row.price = price
            row.supportsSearch = search; row.supportsTextGen = text; row.supportsMultimodal = multimodal
            row.supportsReasoning = reasoning; row.supportReasoningChange = reasoningChange
            row.supportsImageGen = image; row.supportsVoiceGen = voice; row.supportsToolUse = tools
        }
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
