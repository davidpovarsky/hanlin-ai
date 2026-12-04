import Foundation
import SwiftData
import HanlinAgentCore
import HanlinChatCore
#if canImport(HanlinCoreAI)
import HanlinCoreAI
#endif

/// CoreAI rows and their complete exports live in the original model catalog and
/// LocalModels directory. The model's immutable UUID identifies its resource folder.
enum HanlinCoreAIModelCatalogAdapter {
    static let company = "COREAI"
    private static let namePrefix = "coreai-"

    static func isNative(_ model: AllModels) -> Bool {
        model.company?.uppercased() == company
    }

    static func configuration(
        for model: AllModels,
        temperature: Double = HanlinChatGenerationDefaults.temperature,
        topP: Double = HanlinChatGenerationDefaults.topP,
        maxTokens: Int = HanlinChatGenerationDefaults.maxTokens,
        reasoningEffort: String? = nil,
        supportsToolUse: Bool? = nil
    ) throws -> HanlinChatModelConfiguration {
        let identity = try resourceIdentity(for: model)
        let resources = try HanlinCoreAIProvider.resourcesDirectory(for: resourceURL(identity))
        return .init(modelID: model.name ?? "", baseModelID: name(for: identity),
            displayName: model.displayName, company: model.company, apiType: HanlinCoreAIProvider.apiType,
            endpoint: resources, apiKey: "", temperature: temperature, topP: topP,
            maxTokens: maxTokens, reasoningEffort: reasoningEffort,
            supportsToolUse: supportsToolUse ?? model.supportsToolUse)
    }

    /// Imports a complete original Apple export, not an isolated weights file.
    /// The UI supplies a folder security scope and owns selection/presentation.
    /// Validation and specialization finish before publishing a catalog row.
    @discardableResult
    @MainActor
    static func importAndRegister(
        from selection: URL,
        displayName: String? = nil,
        supportsToolUse: Bool = false,
        in context: ModelContext,
        progressHandler: (@Sendable (Double) -> Void)? = nil
    ) async throws -> AllModels {
        try Task.checkCancellation()
        let scoped = selection.startAccessingSecurityScopedResource()
        defer { if scoped { selection.stopAccessingSecurityScopedResource() } }
        let identity = UUID()
        let destination = resourceURL(identity)
        let staging = destination.deletingLastPathComponent()
            .appending(path: ".incoming-\(identity.uuidString.lowercased())", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(),
            withIntermediateDirectories: true)

        var published = false
        var committed = false
        defer {
            try? FileManager.default.removeItem(at: staging)
            if published && !committed { try? FileManager.default.removeItem(at: destination) }
        }

        // Join the copy before cleanup even on cancellation; a detached writer
        // must never outlive deletion of its own unpublished staging directory.
        let copy = Task.detached(priority: .utility) {
            let source = try HanlinCoreAIProvider.resourcesDirectory(for: selection)
            try Task.checkCancellation()
            try FileManager.default.copyItem(at: source, to: staging)
            try Task.checkCancellation()
        }
        try await withTaskCancellationHandler {
            try await copy.value
        } onCancel: {
            copy.cancel()
        }
        try Task.checkCancellation()
        let configuration = HanlinCoreAIProvider.configuration(modelID: name(for: identity),
            resourcesURL: staging, supportsToolUse: supportsToolUse)
        _ = try await makeEngine(configuration: configuration,
            progressHandler: progressHandler)
        try Task.checkCancellation()

        let models = try context.fetch(FetchDescriptor<AllModels>())
        guard !models.contains(where: { $0.id == identity || $0.name == name(for: identity) }) else {
            throw HanlinAISDKError.invalidConversation("The Core AI model identity already exists.")
        }
        let position: Int
        if models.isEmpty {
            position = 0
        } else if let maximum = models.compactMap(\.position).max(), maximum < Int.max {
            position = maximum + 1
        } else {
            throw HanlinAISDKError.invalidConversation("Cannot append a local model without changing the catalog order.")
        }

        let requestedName = displayName?.trimmingCharacters(in: .whitespacesAndNewlines)
        let row = AllModels(id: identity, name: name(for: identity),
            displayName: requestedName?.isEmpty == false ? requestedName : selection.deletingPathExtension().lastPathComponent,
            position: position, company: company, supportsToolUse: supportsToolUse,
            systemProvision: false, icon: "cpu")
        // Atomic rename and the original context save form a short commit boundary.
        // A failed save removes only this new row and its own newly published files.
        try FileManager.default.moveItem(at: staging, to: destination)
        published = true
        try Task.checkCancellation()
        context.insert(row)
        do {
            try context.save()
        } catch {
            context.delete(row)
            throw error
        }
        committed = true
        return row
    }

    static var runtimeAvailable: Bool {
        #if canImport(HanlinCoreAI)
        if #available(iOS 27.0, macOS 27.0, *) { return true }
        #endif
        return false
    }

    static func makeEngine(configuration: HanlinChatModelConfiguration,
        progressHandler: (@Sendable (Double) -> Void)? = nil
    ) async throws -> HanlinAISDKAgentEngine {
        HanlinAISDKAgentEngine(candidate: try await makeCandidate(configuration: configuration,
            progressHandler: progressHandler))
    }

    static func makeCandidate(configuration: HanlinChatModelConfiguration,
        progressHandler: (@Sendable (Double) -> Void)? = nil
    ) async throws -> HanlinAISDKModelCandidate {
        #if canImport(HanlinCoreAI)
        if #available(iOS 27.0, macOS 27.0, *) {
            return try await HanlinCoreAIProvider.makeCandidate(configuration: configuration,
                progressHandler: progressHandler)
        }
        #endif
        throw HanlinCoreAIProviderError.frameworkUnavailable
    }

    static func resourceURL(_ identity: UUID) -> URL {
        getModelDirectory().appending(path: "CoreAI", directoryHint: .isDirectory)
            .appending(path: identity.uuidString.lowercased(), directoryHint: .isDirectory)
    }

    private static func name(for identity: UUID) -> String {
        namePrefix + identity.uuidString.lowercased()
    }

    private static func resourceIdentity(for model: AllModels) throws -> UUID {
        let base = restoreBaseModelName(from: model.name ?? "")
        guard isNative(model), ["model", "agent"].contains(model.identity ?? ""),
              base.hasPrefix(namePrefix),
              let identity = UUID(uuidString: String(base.dropFirst(namePrefix.count))),
              base == name(for: identity),
              model.identity != "model" || identity == model.id,
              model.supportsTextGen, !model.supportsMultimodal,
              !model.supportsReasoning, !model.supportsImageGen,
              !model.supportsVoiceGen, !model.supportsSearch else {
            throw HanlinAISDKError.invalidConversation("The Core AI model catalog entry is invalid.")
        }
        return identity
    }
}
