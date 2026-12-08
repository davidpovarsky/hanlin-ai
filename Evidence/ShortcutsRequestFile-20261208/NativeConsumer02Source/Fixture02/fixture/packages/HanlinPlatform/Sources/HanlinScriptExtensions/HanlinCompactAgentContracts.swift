import HanlinExtensionContracts
// HanlinCompactAgentContracts.swift
// HanlinScriptExtensions
//
// Extension-safe agent configuration, persistence, and compact streaming client.
// Reuses the shared HanlinChatCore production engine for model execution.

import CryptoKit
import Foundation
@_exported import HanlinChatCore

// MARK: - Message Model Typealias

public typealias HanlinCompactChatMessage = HanlinChatMessage

// MARK: - Configuration Model

public struct HanlinCompactAgentConfiguration: Codable, Hashable, Sendable {
    public let endpoint: URL
    public let apiKey: String
    public let credentialReference: String?
    public let modelID: String
    public let company: String?
    public let displayName: String?
    public let systemPrompt: String?
    public let apiType: String?
    public let temperature: Double
    public let topP: Double
    public let maxTokens: Int
    public let supportsReasoning: Bool
    public let supportReasoningChange: Bool
    public let thinkingLength: Int
    public let supportsToolUse: Bool
    public let promptCachePolicy: HanlinPromptCachePolicy?
    public let updatedAt: Date

    public init(
        endpoint: URL,
        apiKey: String,
        credentialReference: String? = nil,
        modelID: String,
        company: String? = nil,
        displayName: String? = nil,
        systemPrompt: String? = nil,
        apiType: String? = "OpenAI",
        temperature: Double = HanlinChatGenerationDefaults.temperature,
        topP: Double = HanlinChatGenerationDefaults.topP,
        maxTokens: Int = HanlinChatGenerationDefaults.maxTokens,
        supportsReasoning: Bool = false,
        supportReasoningChange: Bool = false,
        thinkingLength: Int = HanlinChatGenerationDefaults.thinkingLength,
        supportsToolUse: Bool = false,
        promptCachePolicy: HanlinPromptCachePolicy? = nil,
        updatedAt: Date = .now
    ) {
        self.endpoint = endpoint
        self.apiKey = credentialReference == nil ? apiKey : ""
        self.credentialReference = credentialReference
        self.modelID = modelID
        self.company = company
        self.displayName = displayName
        self.systemPrompt = systemPrompt
        self.apiType = apiType
        self.temperature = temperature
        self.topP = topP
        self.maxTokens = maxTokens > 0 ? maxTokens : HanlinChatGenerationDefaults.maxTokens
        self.supportsReasoning = supportsReasoning
        self.supportReasoningChange = supportReasoningChange
        self.thinkingLength = thinkingLength
        self.supportsToolUse = supportsToolUse
        self.promptCachePolicy = promptCachePolicy
        self.updatedAt = updatedAt
    }

    public var chatModelConfiguration: HanlinChatModelConfiguration {
        // The legacy API never emits an opaque handle as a provider secret.
        configuration(resolvedAPIKey: credentialReference == nil ? apiKey : "")
    }

    public func resolvedChatModelConfiguration(
        using resolver: (@Sendable (String) throws -> String)?
    ) throws -> HanlinChatModelConfiguration {
        guard let credentialReference else { return chatModelConfiguration }
        guard let resolver else { throw HanlinCompactAgentError.notConfigured }
        let secret = try resolver(credentialReference)
        guard !secret.isEmpty else { throw HanlinCompactAgentError.notConfigured }
        return configuration(resolvedAPIKey: secret)
    }

    private func configuration(resolvedAPIKey: String) -> HanlinChatModelConfiguration {
        HanlinChatModelConfiguration(
            modelID: modelID,
            displayName: displayName,
            company: company,
            apiType: apiType,
            endpoint: endpoint,
            apiKey: resolvedAPIKey,
            temperature: temperature,
            topP: topP,
            maxTokens: maxTokens,
            supportsReasoning: supportsReasoning,
            supportReasoningChange: supportReasoningChange,
            thinkingLength: thinkingLength,
            supportsToolUse: supportsToolUse,
            systemPrompt: systemPrompt,
            promptCachePolicy: promptCachePolicy,
            updatedAt: updatedAt
        )
    }

    private enum CodingKeys: String, CodingKey {
        case endpoint, apiKey, credentialReference, modelID, company, displayName, systemPrompt, apiType
        case temperature, topP, maxTokens, supportsReasoning, supportReasoningChange
        case thinkingLength, supportsToolUse, promptCachePolicy, updatedAt
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        endpoint = try container.decode(URL.self, forKey: .endpoint)
        credentialReference = try container.decodeIfPresent(String.self, forKey: .credentialReference)
        let legacyAPIKey = try container.decode(String.self, forKey: .apiKey)
        apiKey = credentialReference == nil ? legacyAPIKey : ""
        modelID = try container.decode(String.self, forKey: .modelID)
        company = try container.decodeIfPresent(String.self, forKey: .company)
        displayName = try container.decodeIfPresent(String.self, forKey: .displayName)
        systemPrompt = try container.decodeIfPresent(String.self, forKey: .systemPrompt)
        apiType = try container.decodeIfPresent(String.self, forKey: .apiType)
        temperature = try container.decodeIfPresent(Double.self, forKey: .temperature) ?? HanlinChatGenerationDefaults.temperature
        topP = try container.decodeIfPresent(Double.self, forKey: .topP) ?? HanlinChatGenerationDefaults.topP
        let decodedMaxTokens = try container.decodeIfPresent(Int.self, forKey: .maxTokens)
            ?? HanlinChatGenerationDefaults.maxTokens
        maxTokens = decodedMaxTokens > 0 ? decodedMaxTokens : HanlinChatGenerationDefaults.maxTokens
        supportsReasoning = try container.decodeIfPresent(Bool.self, forKey: .supportsReasoning) ?? false
        supportReasoningChange = try container.decodeIfPresent(Bool.self, forKey: .supportReasoningChange) ?? false
        thinkingLength = try container.decodeIfPresent(Int.self, forKey: .thinkingLength) ?? 0
        supportsToolUse = try container.decodeIfPresent(Bool.self, forKey: .supportsToolUse) ?? false
        promptCachePolicy = try container.decodeIfPresent(HanlinPromptCachePolicy.self, forKey: .promptCachePolicy)
        updatedAt = try container.decodeIfPresent(Date.self, forKey: .updatedAt) ?? .now
    }
}

// MARK: - Configuration Store

public struct HanlinCompactAgentConfigStore: Sendable {
    public static let appGroupIdentifier = HanlinExtensionHostConfiguration.hanlinAppGroupIdentifier
    private let fileURL: URL

    public init() throws {
        try self.init(appGroupIdentifier: HanlinExtensionHostConfiguration.load().requireAppGroupIdentifier())
    }

    public init(appGroupIdentifier: String) throws {
        guard let container = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: appGroupIdentifier
        ) else {
            throw HanlinCompactAgentError.appGroupUnavailable
        }
        let dir = container.appending(path: "ScriptingExtensions", directoryHint: .isDirectory)
        fileURL = dir.appending(path: "compact-agent-config.json", directoryHint: .notDirectory)
    }

    public init(customURL: URL) {
        self.fileURL = customURL
    }

    public func save(_ config: HanlinCompactAgentConfiguration) throws {
        let dir = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let data = try encoder.encode(config)
        try data.write(to: fileURL, options: [.atomic, .completeFileProtection])
    }

    public func clear() throws {
        let path = fileURL.path(percentEncoded: false)
        if FileManager.default.fileExists(atPath: path) {
            try FileManager.default.removeItem(at: fileURL)
        }
    }

    public func load() throws -> HanlinCompactAgentConfiguration? {
        guard FileManager.default.fileExists(atPath: fileURL.path(percentEncoded: false)) else {
            return nil
        }
        let data = try Data(contentsOf: fileURL, options: .mappedIfSafe)
        guard !data.isEmpty else { return nil }
        let decoder = JSONDecoder()
        let config = try decoder.decode(HanlinCompactAgentConfiguration.self, from: data)
        guard (!config.apiKey.isEmpty || !(config.credentialReference?.isEmpty ?? true)), !config.modelID.isEmpty else {
            return nil
        }
        return config
    }
}

// MARK: - Errors

public enum HanlinCompactAgentError: LocalizedError, Sendable {
    case appGroupUnavailable
    case notConfigured
    case invalidRequest
    case networkFailure(String)
    case serverError(statusCode: Int, message: String)
    case cancelled

    public static let unconfigured: HanlinCompactAgentError = .notConfigured

    public var errorDescription: String? {
        switch self {
        case .appGroupUnavailable:
            return "Shared App Group container is unavailable."
        case .notConfigured:
            return "No active AI model is configured. Please configure an API key in ChavrusaChat."
        case .invalidRequest:
            return "Unable to encode the chat request."
        case let .networkFailure(msg):
            return "Network connection failed: \(msg)"
        case let .serverError(code, msg):
            return "AI service returned HTTP \(code): \(msg)"
        case .cancelled:
            return "Request was cancelled."
        }
    }
}

// MARK: - Compact Streaming Agent Client (Facade over HanlinChatEngine)

/// One invocation of the original compact chat engine. The events have one
/// consumer; use a separate invocation for a separate conversation turn.
public struct HanlinCompactAgentRun: Sendable {
    public let id: UUID
    public let events: AsyncThrowingStream<HanlinChatStreamEvent, Error>
    private let producer: Task<Void, Never>

    init(id: UUID, events: AsyncThrowingStream<HanlinChatStreamEvent, Error>,
         producer: Task<Void, Never>) {
        self.id = id
        self.events = events
        self.producer = producer
    }

    /// Cancels only this invocation, including the original stream's transport.
    public func cancel() {
        producer.cancel()
    }

    /// Cancels and joins this facade's producer. Native transport cancellation
    /// remains owned by the original engine; this does not assert an OS deadline.
    public func cancelAndWait() async {
        producer.cancel()
        await producer.value
    }
}

public actor HanlinCompactAgentClient {
    private let suppliedConfiguration: HanlinCompactAgentConfiguration?
    private let configurationLoader: (@Sendable () throws -> HanlinCompactAgentConfiguration?)?
    private let credentialResolver: (@Sendable (String) throws -> String)?
    private let engine: HanlinChatEngine

    public init(configuration: HanlinCompactAgentConfiguration? = nil,
                credentialResolver: (@Sendable (String) throws -> String)? = nil) {
        self.suppliedConfiguration = configuration
        self.configurationLoader = nil
        self.credentialResolver = credentialResolver
        self.engine = HanlinChatEngine()
    }

    /// Read host-owned configuration on every request, retaining the original
    /// per-request credential resolution and the same shared chat engine.
    public init(configurationLoader: @escaping @Sendable () throws -> HanlinCompactAgentConfiguration?,
                credentialResolver: (@Sendable (String) throws -> String)? = nil) {
        self.suppliedConfiguration = nil
        self.configurationLoader = configurationLoader
        self.credentialResolver = credentialResolver
        self.engine = HanlinChatEngine()
    }

    /// Tests supply the original production engine with its normal URLSession
    /// configuration. No replacement parser, dispatcher or credential store.
    init(configurationLoader: @escaping @Sendable () throws -> HanlinCompactAgentConfiguration?,
         credentialResolver: (@Sendable (String) throws -> String)? = nil,
         engine: HanlinChatEngine) {
        self.suppliedConfiguration = nil
        self.configurationLoader = configurationLoader
        self.credentialResolver = credentialResolver
        self.engine = engine
    }

    /// Starts an independently cancellable producer and forwards the original
    /// structured events unchanged. This compact route still has no tool Host.
    public func start(
        messages: [HanlinCompactChatMessage],
        systemContext: String? = nil,
        cacheScope: HanlinPromptCacheScope? = nil,
        runID: UUID = UUID()
    ) throws -> HanlinCompactAgentRun {
        if Task.isCancelled { throw HanlinCompactAgentError.cancelled }
        let activeConfig: HanlinCompactAgentConfiguration
        if let config = suppliedConfiguration {
            activeConfig = config
        } else if let configurationLoader {
            guard let loaded = try configurationLoader() else { throw HanlinCompactAgentError.notConfigured }
            activeConfig = loaded
        } else if let loaded = try HanlinCompactAgentConfigStore().load() {
            activeConfig = loaded
        } else {
            throw HanlinCompactAgentError.notConfigured
        }

        // Resolve once for this turn, then release with the producer. Never
        // retain plaintext credentials across replacement or configuration reload.
        let chatConfig = try activeConfig.resolvedChatModelConfiguration(using: credentialResolver)
        if Task.isCancelled { throw HanlinCompactAgentError.cancelled }
        let (events, continuation) = AsyncThrowingStream<HanlinChatStreamEvent, Error>.makeStream()
        let producer = Task.detached(priority: .userInitiated) { [engine] in
            do {
                try Task.checkCancellation()
                let source = try await engine.stream(
                    messages: messages,
                    configuration: chatConfig,
                    systemContext: systemContext,
                    tools: nil,
                    cacheScope: cacheScope
                )
                for try await event in source {
                    try Task.checkCancellation()
                    continuation.yield(event)
                }
                try Task.checkCancellation()
                continuation.finish()
            } catch {
                continuation.finish(throwing: Self.normalizedError(error, cancelled: Task.isCancelled))
            }
        }
        continuation.onTermination = { @Sendable _ in producer.cancel() }
        return .init(id: runID, events: events, producer: producer)
    }

    /// Source-compatible text projection of one original structured invocation.
    public func stream(
        messages: [HanlinCompactChatMessage],
        systemContext: String? = nil,
        cacheScope: HanlinPromptCacheScope? = nil
    ) throws -> AsyncThrowingStream<String, Error> {
        let run = try start(messages: messages, systemContext: systemContext, cacheScope: cacheScope)
        let (text, continuation) = AsyncThrowingStream<String, Error>.makeStream()
        let projection = Task.detached(priority: .userInitiated) {
            do {
                for try await event in run.events {
                    try Task.checkCancellation()
                    if let content = event.content, !content.isEmpty {
                        continuation.yield(content)
                    }
                }
                try Task.checkCancellation()
                continuation.finish()
            } catch {
                continuation.finish(throwing: Self.normalizedError(error, cancelled: Task.isCancelled))
            }
        }
        continuation.onTermination = { @Sendable _ in
            run.cancel()
            projection.cancel()
        }
        return text
    }

    private nonisolated static func normalizedError(_ error: any Error, cancelled: Bool) -> any Error {
        if cancelled || error is CancellationError || (error as? URLError)?.code == .cancelled {
            return HanlinCompactAgentError.cancelled
        }
        if let error = error as? HanlinChatError {
            switch error {
            case .notConfigured: return HanlinCompactAgentError.notConfigured
            case .cancelled: return HanlinCompactAgentError.cancelled
            case .serverError(let status, let message):
                return HanlinCompactAgentError.serverError(statusCode: status, message: message)
            case .networkFailure(let message): return HanlinCompactAgentError.networkFailure(message)
            default: return error
            }
        }
        return error
    }
}
