import Foundation
import FoundationModels
import CoreAILanguageModels
import HanlinAgentCore
import HanlinChatCore

/// Optional 27-only runtime. Apple owns parsing, tokenization and inference;
/// the original Hanlin provider bridge and engine retain tools and conversation state.
@available(iOS 27.0, macOS 27.0, *)
extension HanlinCoreAIProvider {
    public static func makeEngine(
        configuration: HanlinChatModelConfiguration,
        progressHandler: (@Sendable (Double) -> Void)? = nil
    ) async throws -> HanlinAISDKAgentEngine {
        HanlinAISDKAgentEngine(candidate: try await makeCandidate(configuration: configuration,
            progressHandler: progressHandler))
    }

    /// Loads once through the original resource/identity/capability gates. Factory failures
    /// remain terminal; only an actual provider acquisition may authorize the explicit fallback.
    public static func makeCandidate(
        configuration: HanlinChatModelConfiguration,
        progressHandler: (@Sendable (Double) -> Void)? = nil
    ) async throws -> HanlinAISDKModelCandidate {
        try Task.checkCancellation()
        guard isCoreAI(configuration), !configuration.baseModelID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              configuration.baseModelID != HanlinAppleOnDeviceProvider.modelID, configuration.supportsTextGen,
              HanlinAISDKProviderFactory.descriptor(for: configuration).kind == .appleOnDevice,
              configuration.endpoint.isFileURL else {
            throw HanlinCoreAIProviderError.invalidConfiguration
        }
        // This native bridge exposes text and validated tool calls. It does not
        // advertise reasoning/vision output merely because a bundle can generate it.
        guard !configuration.supportsReasoning, configuration.reasoningEffort == nil else {
            throw HanlinCoreAIProviderError.unsupportedCapability("reasoning output")
        }
        guard configuration.topP == HanlinChatGenerationDefaults.topP else {
            throw HanlinCoreAIProviderError.unsupportedCapability("topP")
        }
        let resources = try resourcesDirectory(for: configuration.endpoint)
        progressHandler?(0)
        let bundle = try LanguageModelBundle(at: resources)
        for path in Array(bundle.modelBundle.assets.values) + Array(bundle.modelBundle.auxiliaryAssets.values) {
            _ = try resourceURL(for: path, in: resources)
        }
        _ = try resourceURL(for: "tokenizer", in: resources)
        // Use the upstream framework's validity checks rather than a file-size heuristic.
        try bundle.modelBundle.validateModelAssets()
        guard bundle.hasEmbeddedTokenizer else {
            throw HanlinCoreAIProviderError.missingEmbeddedTokenizer
        }
        let selected = configuration.endpoint.standardizedFileURL.resolvingSymlinksInPath()
        if selected != resources {
            let main = try resourceURL(for: bundle.modelAssetPath, in: resources)
            guard selected == main else {
                throw HanlinCoreAIProviderError.missingResources("Select the bundle or its main language-model asset.")
            }
        }
        try Task.checkCancellation()
        progressHandler?(0.25)
        let model = try await CoreAILanguageModel(resourcesAt: resources, mode: .eager)
        try Task.checkCancellation()
        if configuration.supportsToolUse && !model.capabilities.contains(.toolCalling) {
            throw HanlinCoreAIProviderError.unsupportedCapability("tool calling")
        }
        let adapter = HanlinAppleLanguageModel(
            localModel: model, modelID: configuration.baseModelID
        )
        let candidate = HanlinAISDKModelCandidate(configuration: configuration, model: .v3(adapter),
            descriptor: HanlinAISDKProviderFactory.descriptor(for: configuration))
        progressHandler?(1)
        return candidate
    }

}
