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
        try admission.requireCurrent()
        let model = admission.originalModel
        let configuration = try admission.configuration()
        let engine: HanlinAISDKAgentEngine
        if admission.isNative {
            engine = try HanlinAppleOnDeviceProvider.makeEngine(configuration: configuration)
        } else {
            let requestAdmission: HanlinChatRequestAdmission = { [admission] _ in
                try await admission.requireCurrent()
            }
            let fetch = await HanlinChatEngine().makeAISDKFetch(requestAdmission: requestAdmission)
            try Task.checkCancellation()
            try admission.requireCurrent()
            engine = try HanlinAISDKAgentEngine(configuration: configuration, fetch: fetch)
        }
        try Task.checkCancellation()
        try admission.requireCurrent()
        return .init(model: model,
            reference: .init(provider: HanlinAISDKProviderFactory.descriptor(for: configuration).kind.rawValue,
                             modelID: configuration.baseModelID),
            engine: engine)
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
        let capabilities: HanlinApplicationModelCapabilities
        let promptCachePolicy: HanlinPromptCachePolicy?
        init(_ row: AllModels) {
            id = row.id; persistentID = row.persistentModelID
            name = row.name.map { Data($0.utf8) }
            company = row.company.map { Data($0.utf8) }
            identity = row.identity.map { Data($0.utf8) }
            displayName = row.displayName.map { Data($0.utf8) }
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

    init(context: ModelContext, id: UUID,
         requireCurrentHost: @escaping @MainActor @Sendable () throws -> Void) throws {
        self.context = context; self.id = id; self.requireCurrentHost = requireCurrentHost
        let access = HanlinApplicationModelAccess(context: context)
        let row = try access.model(id)
        try access.requireSelectable(row)
        // The existing Session consumes a real shared model engine. The separate
        // application-local LLM and agent-preset owners are not impersonated.
        guard row.supportsTextGen, row.identity == nil || row.identity == "model",
              row.company?.uppercased() != "LOCAL" else {
            throw HanlinHostError.unsupportedProviderCapability
        }
        originalModel = .init(row)
        capturedModel = .init(row)
        isNative = HanlinAppleModelCatalogAdapter.isNative(row)
        if isNative {
            capturedProvider = nil; credential = nil
        } else {
            let provider = try access.provider(row.company ?? "")
            guard !provider.isHidden,
                  let value = try HanlinAppProviderCredentials.shared.resolve(provider),
                  !value.isEmpty else { throw HanlinHostError.denied }
            capturedProvider = .init(provider); credential = value
        }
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
        if let capturedProvider, let credential {
            let provider = try access.provider(row.company ?? "")
            guard !provider.isDeleted, !provider.isHidden, ProviderState(provider) == capturedProvider,
                  try HanlinAppProviderCredentials.shared.matches(credential, for: provider) else {
                throw HanlinHostError.staleContext
            }
        } else {
            guard isNative, HanlinAppleModelCatalogAdapter.isNative(row),
                  HanlinAppleModelCatalogAdapter.isAvailable else { throw HanlinHostError.staleContext }
        }
    }

    func configuration() throws -> HanlinChatModelConfiguration {
        try requireCurrent()
        let access = HanlinApplicationModelAccess(context: context)
        let row = try access.model(id)
        if isNative {
            return try HanlinAppleModelCatalogAdapter.configuration(for: row,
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

