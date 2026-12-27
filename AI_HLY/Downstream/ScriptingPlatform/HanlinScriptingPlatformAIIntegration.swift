import Foundation
import HanlinScriptExtensions
import HanlinScriptingApplicationRuntime
import SwiftData

/// AI-target composition. MiniApps compiles the runtime without this file or
/// its model, default-policy and credential dependencies.
@MainActor
final class HanlinScriptingPlatformAIIntegration: HanlinPreparedCompactPublisher {
    private let modelContext: ModelContext
    private let compactConfigStore: HanlinCompactAgentConfigStore?

    private let readReference: HanlinCredentialProbe.Read?

    init(modelContext: ModelContext, compactConfigStore: HanlinCompactAgentConfigStore? = nil,
         readReference: HanlinCredentialProbe.Read? = nil) {
        self.readReference = readReference
        self.modelContext = modelContext
        self.compactConfigStore = compactConfigStore
    }

    var assistantServiceFactory: HanlinMiniAppAssistantServiceFactory? {
        let resolver = HanlinMiniAppAssistantModelResolver(context: modelContext)
        return { host in
            HanlinMiniAppAssistantAIService(context: host,
                makeStream: { request, lease in try await resolver.stream(request, host: host, lease: lease) },
                listModels: { try await resolver.models() })
        }
    }

    func loadAssistant(
        _ request: HanlinScriptingAssistantRequest
    ) async throws -> AsyncThrowingStream<HanlinScriptingAssistantChunk, Error> {
        try await HanlinScriptingAssistantProviderAdapter(context: modelContext).load(request)
    }

    /// The explicit editor save still verifies and publishes synchronously.
    func publishCompactAgentConfig() throws {
        try commit(keys: candidates(in: modelContext).filter { $0.preservesCredentialSelection }, in: modelContext)
    }

    func publishCompactAgentConfig(ifCurrent: @MainActor () -> Bool) async throws {
        let interval = HanlinOpeningMetrics.begin("CompactPublication")
        defer { interval.end() }
        while ifCurrent() {
            let probe = try committedProbe()
            let result = try await probe.resolve(read: readReference)
            guard ifCurrent() else { return }
            // Never pair an editor's pending URL with a previously committed handle.
            let reader = committedReader()
            let keys = try candidates(in: reader)
            guard probe == HanlinCredentialProbe(keys, in: reader) else { continue }
            try commit(keys: keys.filter { result.presence(of: $0, in: reader).preservesSelection }, in: reader)
            return
        }
    }

    private func committedReader() -> ModelContext {
        let reader = ModelContext(modelContext.container)
        reader.autosaveEnabled = false
        return reader
    }

    private func committedProbe() throws -> HanlinCredentialProbe {
        let reader = committedReader()
        return HanlinCredentialProbe(try candidates(in: reader), in: reader)
    }

    private func candidates(in reader: ModelContext) throws -> [APIKeys] {
        try reader.fetch(FetchDescriptor<APIKeys>()).filter { key in
            guard !key.isDeleted, let company = key.company, !company.isEmpty,
                  company.uppercased() != "LOCAL", let url = key.requestURL,
                  !url.isEmpty, URL(string: url) != nil, let stored = key.storedCredential,
                  !stored.isEmpty, stored.uppercased() != "LOCAL" else { return false }
            return true
        }
    }

    private func commit(keys validKeys: [APIKeys], in reader: ModelContext) throws {
        let models = try reader.fetch(FetchDescriptor<AllModels>())
        var keyByCompany: [String: APIKeys] = [:]
        for key in validKeys {
            let company = key.company ?? ""
            if let existing = keyByCompany[company] {
                if existing.isHidden && !key.isHidden {
                    keyByCompany[company] = key
                }
            } else {
                keyByCompany[company] = key
            }
        }

        let eligibleModels = models.filter { model in
            guard !model.isHidden,
                  model.supportsTextGen,
                  let name = model.name, !name.isEmpty,
                  let company = model.company,
                  company.uppercased() != "LOCAL",
                  keyByCompany[company] != nil else {
                return false
            }
            return true
        }

        guard let selectedModel = HanlinDefaultChatPolicy.defaultModel(in: eligibleModels),
              let selectedKey = keyByCompany[selectedModel.company ?? ""],
              let apiKey = selectedKey.key,
              let endpointStr = selectedKey.requestURL,
              let endpoint = URL(string: endpointStr) else {
            let store = try compactConfigStore ?? HanlinCompactAgentConfigStore()
            try store.clear()
            return
        }

        let config = HanlinCompactAgentConfiguration(
            endpoint: endpoint,
            // Legacy records retain compatibility until explicitly saved.
            // A secured record exports only its handle, never the resolved secret.
            apiKey: HanlinKeychainCredentialStore.isReference(apiKey) ? "" : apiKey,
            credentialReference: HanlinKeychainCredentialStore.isReference(apiKey) ? apiKey : nil,
            modelID: selectedModel.name ?? "gpt-4o-mini",
            company: selectedKey.company,
            displayName: selectedModel.displayName ?? selectedModel.name,
            systemPrompt: "You are Hanlin, an intelligent AI assistant. Provide concise, helpful answers directly relating to the user's selected text and query.",
            apiType: selectedKey.apiType.rawValue,
            temperature: HanlinDefaultChatPolicy.temperature,
            topP: HanlinDefaultChatPolicy.topP,
            maxTokens: HanlinDefaultChatPolicy.maxTokens,
            supportsReasoning: selectedModel.supportsReasoning && !selectedModel.supportReasoningChange,
            supportReasoningChange: selectedModel.supportReasoningChange,
            thinkingLength: HanlinDefaultChatPolicy.thinkingLength,
            supportsToolUse: false,
            promptCachePolicy: selectedModel.promptCachePolicy,
            updatedAt: .now
        )
        let store = try compactConfigStore ?? HanlinCompactAgentConfigStore()
        try store.save(config)
    }
}

extension HanlinScriptingPlatform {
    /// Preserve existing AI callers while keeping ModelContext out of runtime.
    func configure(modelContext: ModelContext) {
        configure(applicationServices: HanlinScriptingPlatformAIIntegration(modelContext: modelContext))
    }
}
