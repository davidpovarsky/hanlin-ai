import AISDKProvider
import AISDKProviderUtils
import Foundation
import HanlinPlatformContracts
import SwiftAISDK

/// Resolved material for the original engine, not another engine or execution scope.
/// Each candidate owns its credentials, provider dialect, cache configuration and native drain.
public struct HanlinAISDKModelCandidate: Sendable {
    let configuration: HanlinChatModelConfiguration
    let resolvedProvider: HanlinAISDKResolvedProvider
    let resolvesProviderFromConfiguration: Bool
    let providerDrain: (@Sendable () async -> Void)?

    public var descriptor: HanlinAISDKProviderDescriptor { resolvedProvider.descriptor }
    public var baseModelID: String { configuration.baseModelID }
    /// Saved provider identity for resolver admission; a shared wire dialect is not provider identity.
    public var providerIdentifier: String? { configuration.company }

    public init(configuration: HanlinChatModelConfiguration, fetch: FetchFunction? = nil) throws {
        self.configuration = configuration
        self.resolvedProvider = try HanlinAISDKProviderFactory.resolve(configuration: configuration,
            fetch: fetch ?? HanlinAISDKProviderFactory.makeFetch(sessionConfiguration: .ephemeral))
        self.resolvesProviderFromConfiguration = true
        self.providerDrain = nil
    }

    public init(configuration: HanlinChatModelConfiguration, model: LanguageModel,
                descriptor: HanlinAISDKProviderDescriptor? = nil,
                providerOptions: ProviderOptions? = nil,
                providerDrain: (@Sendable () async -> Void)? = nil) {
        self.configuration = configuration
        self.resolvedProvider = HanlinAISDKResolvedProvider(model: model,
            descriptor: descriptor ?? HanlinAISDKProviderFactory.descriptor(for: configuration),
            providerOptions: providerOptions)
        self.resolvesProviderFromConfiguration = false
        self.providerDrain = providerDrain
    }

    init(configuration: HanlinChatModelConfiguration, resolvedProvider: HanlinAISDKResolvedProvider,
         resolvesProviderFromConfiguration: Bool, providerDrain: (@Sendable () async -> Void)?) {
        self.configuration = configuration
        self.resolvedProvider = resolvedProvider
        self.resolvesProviderFromConfiguration = resolvesProviderFromConfiguration
        self.providerDrain = providerDrain
    }

    func validate(_ requirements: HanlinAISDKFallbackRequirements) throws {
        guard configuration.supportsTextGen else {
            throw HanlinChatError.invalidRequest("The selected fallback cannot generate text.")
        }
        guard requirements.toolAliases.isEmpty || configuration.supportsToolUse else {
            throw HanlinChatError.invalidRequest("The selected fallback cannot use this run's tools.")
        }
        if descriptor.kind == .appleOnDevice || descriptor.kind == .localLLM {
            guard !requirements.hasImageInput else { throw HanlinAISDKError.nativeUnsupportedContent }
            // The original file-backed LocalText driver accepts topP. Apple and CoreAI
            // use the appleOnDevice bridge, which does not support that control.
            guard (descriptor.kind == .localLLM || requirements.topP == nil),
                  requirements.responseSchema == nil else {
                throw HanlinChatError.invalidRequest("The selected native fallback does not support this response or generation contract.")
            }
        }
        if let channel = requirements.structuredPartChannel {
            guard descriptor.structuredPartChannel == channel
                    || (channel == HanlinChatStructuredPart.channel && HanlinNativeStructuredResponse.supports(descriptor)) else {
                throw HanlinNativeStructuredResponseError.unsupportedProviderOrModel
            }
        }
        if let effort = requirements.reasoningEffort, !effort.isEmpty {
            guard configuration.supportsReasoning,
                  [.openAI, .openAIResponses, .openAICompatible].contains(descriptor.kind) else {
                throw HanlinChatError.invalidRequest("The selected fallback cannot preserve the requested reasoning effort.")
            }
        }
        if configuration.apiType?.lowercased() == "openai-chatgpt-plan" {
            guard requirements.temperature == nil, requirements.topP == nil,
                  requirements.maxOutputTokens == nil else {
                throw HanlinChatError.invalidRequest("ChatGPT Plan cannot preserve this run's generation overrides.")
            }
        }
    }
}

public struct HanlinAISDKFallbackRequirements: Sendable {
    public let hasImageInput: Bool
    public let toolAliases: [String]
    public let structuredPartChannel: String?
    public let responseSchema: Data?
    public let temperature: Double?
    public let topP: Double?
    public let maxOutputTokens: Int?
    public let reasoningEffort: String?
}

public struct HanlinAISDKFallbackRequest: Sendable {
    public let failedCandidateID: UUID
    public let failure: HanlinProviderAcquisitionFailure
    public let requirements: HanlinAISDKFallbackRequirements
}

/// Resolves only the explicitly selected saved fallback and revalidates the original run's authority.
public typealias HanlinAISDKFallbackResolver = @MainActor @Sendable
    (HanlinAISDKFallbackRequest) async throws -> HanlinAISDKModelCandidate

/// Durable admission belongs here, on the producer. Consumer observation must not repeat the CAS.
public typealias HanlinAISDKModelAttemptObserver = @MainActor @Sendable
    (HanlinModelAttemptEvent) async throws -> Void

/// Native providers opt in narrowly for an availability failure thrown by their actual doStream.
public protocol HanlinAISDKAcquisitionAvailabilityError: Error, Sendable {
    var isModelUnavailableForAcquisition: Bool { get }
}

/// Classifies only original acquisition errors, never model output, observer errors or error text.
enum HanlinProviderAcquisitionFailureClassifier {
    static func classify(_ error: any Error) -> HanlinProviderAcquisitionFailure? {
        classify(error, depth: 0)
    }

    private static func classify(_ error: any Error, depth: Int) -> HanlinProviderAcquisitionFailure? {
        guard depth < 16, !(error is CancellationError) else { return nil }
        if let retry = error as? RetryError {
            guard retry.reason != .abort, !retry.errors.isEmpty else { return nil }
            var last: HanlinProviderAcquisitionFailure?
            for cause in retry.errors {
                guard let failure = classify(cause, depth: depth + 1) else { return nil }
                last = failure
            }
            return last
        }
        if let call = error as? APICallError {
            guard call.isRetryable else { return nil }
            // The pinned SDK wraps these three fetch errors with nil HTTP status.
            // A missing status alone is never evidence of a network failure.
            if call.statusCode == nil {
                guard let network = call.cause as? URLError,
                      [.cannotConnectToHost, .notConnectedToInternet, .networkConnectionLost].contains(network.code) else {
                    return nil
                }
                return .init(kind: .networkUnavailable)
            }
            guard let status = call.statusCode, [408, 429, 500, 502, 503, 504].contains(status) else { return nil }
            if let cause = call.cause, classify(cause, depth: depth + 1) == nil { return nil }
            return .init(kind: status == 429 ? .rateLimited :
                (status == 408 || status == 504 ? .requestTimedOut : .serviceUnavailable), httpStatus: status)
        }
        if let network = error as? URLError {
            switch network.code {
            case .timedOut: return .init(kind: .requestTimedOut)
            case .cannotConnectToHost, .notConnectedToInternet, .networkConnectionLost,
                 .cannotFindHost, .dnsLookupFailed: return .init(kind: .networkUnavailable)
            default: return nil
            }
        }
        if let native = error as? any HanlinAISDKAcquisitionAvailabilityError,
           native.isModelUnavailableForAcquisition { return .init(kind: .nativeUnavailable) }
        return nil
    }
}
