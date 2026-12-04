import Foundation
import HanlinAgentCore
import HanlinChatCore
import HanlinHostContracts
import SwiftData

/// An original catalog selection prepared for an existing host-owned AgentSession.
/// It contains no second conversation controller, transcript or tool dispatcher.
/// Provider secrets remain inside the original shared engine and credential store.
@MainActor
public struct HanlinApplicationHostModel {
    public let model: HanlinApplicationModel
    public let reference: HanlinModelReference
    public let engine: HanlinAISDKAgentEngine
    /// Original preset instructions; nil for an ordinary model.
    public let systemPrompt: String?
}

public extension HanlinApplicationContext {
    /// The supplied host check must bind the actual presentation/account/Space.
    /// It is called before preparation, after suspension and before every HTTP
    /// attempt through the original transport, including retries and tool turns.
    /// Catalog scope does not grant native document or host-tool authority.
    func prepareModelForHost(
        _ id: UUID,
        requireCurrentHost: @escaping @MainActor @Sendable () throws -> Void
    ) async throws -> HanlinApplicationHostModel {
        try Task.checkCancellation()
        try requireCurrentHost()
        let admission = try HanlinApplicationHostModelAdmission(
            context: modelContainer.mainContext, id: id, requireCurrentHost: requireCurrentHost)
        return try await admission.prepare()
    }
}

/// Uses the same original rows, protected credential resolver, default generation
/// policy and shared provider factory as the application. No catalog is copied.
@MainActor
final class HanlinApplicationHostModelAdmission {
    private struct ModelState: Equatable {
        let id: UUID
        let persistentID: PersistentIdentifier
        let name: Data?
        let company: Data?
        let identity: Data?
        let displayName: Data?
        let characterDesign: Data?
        let capabilities: HanlinApplicationModelCapabilities
        let promptCachePolicy: HanlinPromptCachePolicy?
        @MainActor init(_ row: AllModels) {
            id = row.id; persistentID = row.persistentModelID
            name = row.name.map { Data($0.utf8) }
            company = row.company.map { Data($0.utf8) }
            identity = row.identity.map { Data($0.utf8) }
            displayName = row.displayName.map { Data($0.utf8) }
            characterDesign = row.characterDesign.map { Data($0.utf8) }
            capabilities = .init(row); promptCachePolicy = row.promptCachePolicy
        }
    }

    private struct ProviderState: Equatable {
        let persistentID: PersistentIdentifier
        let company: Data?
        let endpoint: Data?
        let storedCredential: Data?
        let api: Data
        init(_ row: APIKeys) {
            persistentID = row.persistentModelID
            company = row.company.map { Data($0.utf8) }
            endpoint = row.requestURL.map { Data($0.utf8) }
            storedCredential = row.key.map { Data($0.utf8) }
            api = Data(row.apiType.rawValue.utf8)
        }
    }

    private let context: ModelContext
    private let id: UUID
    private let requireCurrentHost: @MainActor @Sendable () throws -> Void
    private let capturedModel: ModelState
    private let capturedProvider: ProviderState?
    private let credential: String?
    let originalModel: HanlinApplicationModel
    let isNative: Bool
    let isLocal: Bool
    let isCoreAI: Bool
    private let localFile: HanlinLocalModelFileIdentity?

    init(context: ModelContext, id: UUID,
         requireCurrentHost: @escaping @MainActor @Sendable () throws -> Void) throws {
        self.context = context; self.id = id; self.requireCurrentHost = requireCurrentHost
        let access = HanlinApplicationModelAccess(context: context)
        let row = try access.model(id)
        try access.requireSelectable(row)
        // These are the original model and agent-preset catalog identities.
        // Local inference receives no host tools and has no remote fallback.
        guard row.supportsTextGen,
              row.identity == nil || row.identity == "model" || row.identity == "agent" else {
            throw HanlinHostError.unsupportedProviderCapability
        }
        originalModel = .init(row)
        capturedModel = .init(row)
        isNative = HanlinAppleModelCatalogAdapter.isNative(row)
        isLocal = row.company?.uppercased() == "LOCAL"
        isCoreAI = HanlinCoreAIModelCatalogAdapter.isNative(row)
        if isNative || isCoreAI {
            capturedProvider = nil; credential = nil; localFile = nil
        } else {
            let provider = try access.provider(row.company ?? "")
            guard !provider.isHidden else { throw HanlinHostError.denied }
            capturedProvider = .init(provider)
            if isLocal {
                credential = nil
                localFile = try Self.localModelFile(row)
            } else {
                guard let value = try HanlinAppProviderCredentials.shared.resolve(provider),
                      !value.isEmpty else { throw HanlinHostError.denied }
                credential = value; localFile = nil
            }
        }
    }

    /// The public host API and its admission tests use this single preparation path.
    /// Native factories retain their own asset validation and execution lifetime.
    func prepare() async throws -> HanlinApplicationHostModel {
        try requireCurrent()
        let model = originalModel
        let configuration = try configuration()
        let engine: HanlinAISDKAgentEngine
        if isLocal {
            let backend = HanlinApplicationLocalTextBackend(modelURL: configuration.endpoint,
                supportsReasoning: configuration.supportsReasoning, requireCurrent: { [self] in
                    try self.requireCurrent()
                })
            engine = try HanlinLocalTextProvider.makeEngine(configuration: configuration, backend: backend,
                requireCurrent: { [self] in try self.requireCurrent() })
        } else if isNative {
            engine = try HanlinAppleOnDeviceProvider.makeEngine(configuration: configuration)
        } else if isCoreAI {
            engine = try await HanlinCoreAIModelCatalogAdapter.makeEngine(configuration: configuration)
        } else {
            let requestAdmission: HanlinChatRequestAdmission = { [self] _ in
                try await self.requireCurrent()
            }
            let fetch = await HanlinChatEngine().makeAISDKFetch(requestAdmission: requestAdmission)
            try Task.checkCancellation()
            try requireCurrent()
            engine = try HanlinAISDKAgentEngine(configuration: configuration, fetch: fetch)
        }
        try Task.checkCancellation()
        try requireCurrent()
        return .init(model: model,
            reference: .init(provider: model.provider,
                             modelID: configuration.baseModelID),
            engine: engine, systemPrompt: try personalityPrompt())
    }

    func requireCurrent() throws {
        try Task.checkCancellation()
        try requireCurrentHost()
        try verify(context)
        // Observe durable rows too: a different context must not leave cached
        // metadata authorizing an obsolete provider/credential generation.
        let reader = ModelContext(context.container)
        reader.autosaveEnabled = false
        try verify(reader)
        try requireCurrentHost()
    }

    private func verify(_ reader: ModelContext) throws {
        let access = HanlinApplicationModelAccess(context: reader)
        let row = try access.model(id)
        try access.requireSelectable(row)
        guard !row.isDeleted, row.supportsTextGen, ModelState(row) == capturedModel else {
            throw HanlinHostError.staleContext
        }
        if let capturedProvider {
            let provider = try access.provider(row.company ?? "")
            guard !provider.isDeleted, !provider.isHidden, ProviderState(provider) == capturedProvider else {
                throw HanlinHostError.staleContext
            }
            if isLocal {
                guard let localFile, try Self.localModelFile(row) == localFile else {
                    throw HanlinHostError.staleContext
                }
            } else {
                guard let credential, try HanlinAppProviderCredentials.shared.matches(credential, for: provider) else {
                    throw HanlinHostError.staleContext
                }
            }
        } else if isCoreAI {
            // requireSelectable above checks the actual optional runtime and the
            // original export boundary. A provider-shaped row cannot supply it.
            guard HanlinCoreAIModelCatalogAdapter.isNative(row),
                  HanlinCoreAIModelCatalogAdapter.runtimeAvailable else { throw HanlinHostError.staleContext }
        } else {
            guard isNative, HanlinAppleModelCatalogAdapter.isNative(row),
                  HanlinAppleModelCatalogAdapter.isAvailable else { throw HanlinHostError.staleContext }
        }
    }

    private static func localModelFile(_ row: AllModels) throws -> HanlinLocalModelFileIdentity {
        let base = restoreBaseModelName(from: row.name ?? "")
        guard !base.isEmpty, !base.contains("/"), !base.contains("\\"),
              let path = getLocalModelPath(for: base) else {
            throw HanlinApplicationModelConfigurationError.modelUnavailable(row.id)
        }
        return try .init(url: URL(fileURLWithPath: path))
    }

    func personalityPrompt(language: String = Locale.preferredLanguages.first ?? "zh-Hans") throws -> String? {
        try requireCurrent()
        let row = try HanlinApplicationModelAccess(context: context).model(id)
        guard row.identity == "agent" else { return nil }
        return HanlinModelPersonality.section(modelDisplayName: row.displayName ?? "Unknown",
            identity: row.identity, characterDesign: row.characterDesign, language: language)
    }

    func configuration() throws -> HanlinChatModelConfiguration {
        try requireCurrent()
        let access = HanlinApplicationModelAccess(context: context)
        let row = try access.model(id)
        if isLocal {
            guard let localFile else { throw HanlinHostError.staleContext }
            return .init(modelID: row.name ?? "", baseModelID: restoreBaseModelName(from: row.name ?? ""),
                displayName: row.displayName, company: row.company, apiType: "local-llm",
                endpoint: localFile.url, apiKey: "",
                temperature: HanlinDefaultChatPolicy.temperature, topP: HanlinDefaultChatPolicy.topP,
                maxTokens: HanlinDefaultChatPolicy.maxTokens,
                supportsReasoning: row.supportsReasoning, supportsToolUse: false,
                supportsTextGen: row.supportsTextGen)
        }
        if isNative {
            return try HanlinAppleModelCatalogAdapter.configuration(for: row,
                temperature: HanlinDefaultChatPolicy.temperature, topP: HanlinDefaultChatPolicy.topP,
                maxTokens: HanlinDefaultChatPolicy.maxTokens)
        }
        if isCoreAI {
            return try HanlinCoreAIModelCatalogAdapter.configuration(for: row,
                temperature: HanlinDefaultChatPolicy.temperature, topP: HanlinDefaultChatPolicy.topP,
                maxTokens: HanlinDefaultChatPolicy.maxTokens)
        }
        let provider = try access.provider(row.company ?? "")
        guard let credential, let raw = provider.requestURL, let endpoint = URL(string: raw),
              ["http", "https"].contains(endpoint.scheme?.lowercased() ?? ""),
              endpoint.host != nil else { throw HanlinHostError.invalidArguments }
        return .init(modelID: row.name ?? "", baseModelID: restoreBaseModelName(from: row.name ?? ""),
            displayName: row.displayName, company: row.company, apiType: provider.apiType.rawValue,
            endpoint: endpoint, apiKey: credential,
            temperature: HanlinDefaultChatPolicy.temperature, topP: HanlinDefaultChatPolicy.topP,
            maxTokens: HanlinDefaultChatPolicy.maxTokens,
            supportsReasoning: row.supportsReasoning && !row.supportReasoningChange,
            supportReasoningChange: row.supportReasoningChange,
            thinkingLength: HanlinDefaultChatPolicy.thinkingLength,
            supportsToolUse: row.agentCapabilities.supportsNativeToolCalling,
            supportsTextGen: row.supportsTextGen, promptCachePolicy: row.promptCachePolicy)
    }
}



/// A current file-generation check, not a GGUF content/ABI acceptance receipt.
/// The real local driver still opens the original installed model itself.
struct HanlinLocalModelFileIdentity: Equatable {
    let url: URL
    private let pathBytes: Data
    private let device: UInt64
    private let inode: UInt64
    private let size: UInt64
    private let modified: Date
    private let created: Date

    init(url: URL) throws {
        let values = try FileManager.default.attributesOfItem(atPath: url.path)
        guard values[.type] as? FileAttributeType == .typeRegular,
              let device = values[.systemNumber] as? NSNumber,
              let inode = values[.systemFileNumber] as? NSNumber,
              let size = values[.size] as? NSNumber, size.uint64Value > 0,
              let modified = values[.modificationDate] as? Date,
              let created = values[.creationDate] as? Date else { throw HanlinHostError.staleContext }
        self.url = url; pathBytes = Data(url.path.utf8)
        self.device = device.uint64Value; self.inode = inode.uint64Value
        self.size = size.uint64Value; self.modified = modified; self.created = created
    }
}
