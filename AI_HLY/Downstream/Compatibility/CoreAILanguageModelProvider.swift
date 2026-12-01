import Foundation
import HanlinAgentCore
import HanlinChatCore

/// Errors specific to Core AI on-device model execution.
public enum CoreAIModelError: LocalizedError, Sendable {
    case modelNotFound(String)
    case unsupportedModelFormat(String)
    case specializationFailed(String)
    case unavailable(String)
    case blockedDependency(String)
    case blockedInputModelFixture(String)
    case cancelled

    public var errorDescription: String? {
        switch self {
        case .modelNotFound(let path):
            return "Core AI model file not found at: \(path)"
        case .unsupportedModelFormat(let format):
            return "Unsupported model format: \(format). Expected .aimodel package."
        case .specializationFailed(let reason):
            return "Core AI model specialization failed: \(reason)"
        case .unavailable(let reason):
            return "Core AI runtime unavailable: \(reason)"
        case .blockedDependency(let reason):
            return "Core AI dependency blocked: \(reason)"
        case .blockedInputModelFixture(let reason):
            return "Core AI input model fixture unavailable: \(reason)"
        case .cancelled:
            return "Core AI generation was cancelled."
        }
    }
}

/// Descriptor for loaded Core AI on-device models.
public struct CoreAIModelDescriptor: Sendable, Identifiable {
    public var id: String { modelPath.path }
    public let modelPath: URL
    public let modelName: String
    public let format: String
    public let isSpecialized: Bool

    public init(modelPath: URL, modelName: String, format: String = "aimodel", isSpecialized: Bool = false) {
        self.modelPath = modelPath
        self.modelName = modelName
        self.format = format
        self.isSpecialized = isSpecialized
    }
}

/// Backend execution protocol for Core AI on-device model generation.
public protocol CoreAIModelSessionBackend: Sendable {
    func generate(
        descriptor: CoreAIModelDescriptor,
        prompt: String,
        onDelta: @escaping @Sendable (String) -> Bool
    ) async throws
}

/// Provider adapter for Apple Core AI (.aimodel) runtime.
/// The compatibility API delegates to the same SDK provider and agent engine used
/// by the app. It retains at most one loaded engine; active calls own their handle.
@MainActor
public final class CoreAILanguageModelProvider: Sendable {
    public static let shared = CoreAILanguageModelProvider()

    /// Optional injected backend for testing or customized dispatch.
    public var backend: (any CoreAIModelSessionBackend)?
    private var loaded: (path: URL, engine: HanlinAISDKAgentEngine)?

    public init() {}

    public func loadAndSpecialize(
        modelURL: URL,
        progressHandler: (@Sendable (Double) -> Void)? = nil
    ) async throws -> CoreAIModelDescriptor {
        var isDirectory: ObjCBool = false
        guard modelURL.isFileURL,
              FileManager.default.fileExists(atPath: modelURL.path, isDirectory: &isDirectory) else {
            throw CoreAIModelError.modelNotFound(modelURL.path)
        }
        let format = modelURL.pathExtension.lowercased()
        guard isDirectory.boolValue || ["aimodel", "aimodelc"].contains(format) else {
            throw CoreAIModelError.unsupportedModelFormat(format)
        }
        if !isDirectory.boolValue {
            let attributes = try FileManager.default.attributesOfItem(atPath: modelURL.path)
            guard ((attributes[.size] as? NSNumber)?.int64Value ?? 0) > 0 else {
                throw CoreAIModelError.specializationFailed("The selected model asset is empty.")
            }
        }
        let selected = modelURL.standardizedFileURL.resolvingSymlinksInPath()
        do {
            let engine = try await makeEngine(at: selected, progressHandler: progressHandler)
            try Task.checkCancellation()
            loaded = (selected, engine)
            return .init(modelPath: selected,
                modelName: selected.deletingPathExtension().lastPathComponent,
                format: ["aimodel", "aimodelc"].contains(format) ? format : "aimodel",
                isSpecialized: true)
        } catch is CancellationError {
            throw CoreAIModelError.cancelled
        } catch let error as HanlinCoreAIProviderError {
            if case .frameworkUnavailable = error {
                throw CoreAIModelError.unavailable(error.localizedDescription)
            }
            throw CoreAIModelError.specializationFailed(error.localizedDescription)
        } catch {
            throw CoreAIModelError.specializationFailed(error.localizedDescription)
        }
    }

    public func generate(
        descriptor: CoreAIModelDescriptor,
        prompt: String,
        onDelta: @escaping @Sendable (String) -> Bool
    ) async throws {
        guard descriptor.isSpecialized else {
            throw CoreAIModelError.specializationFailed("Model must be specialized before generation.")
        }
        guard !prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw CoreAIModelError.specializationFailed("Prompt cannot be empty.")
        }
        try Task.checkCancellation()

        if let backend {
            try await backend.generate(descriptor: descriptor, prompt: prompt, onDelta: onDelta)
            return
        }

        let path = descriptor.modelPath.standardizedFileURL.resolvingSymlinksInPath()
        let engine: HanlinAISDKAgentEngine
        if let loaded, loaded.path == path {
            engine = loaded.engine
        } else {
            engine = try await makeEngine(at: path)
            loaded = (path, engine)
        }
        let generation = Task {
            let stream = try await engine.stream(messages: [.init(role: .user, text: prompt)],
                baseSystemPrompt: nil, tools: [],
                prepareStep: { HanlinAISDKStepPreparation(activeToolAliases: []) })
            for try await event in stream {
                try Task.checkCancellation()
                switch event {
                case .textDelta(let delta):
                    if !onDelta(delta) {
                        // Cancelling the consumer reaches the original engine stopper
                        // and native executor. The compatibility callback treats stop
                        // as a successful, intentionally shortened generation.
                        withUnsafeCurrentTask { $0?.cancel() }
                        return
                    }
                case .cancelled:
                    throw CancellationError()
                default:
                    break
                }
            }
            try Task.checkCancellation()
        }
        do {
            try await withTaskCancellationHandler {
                try await generation.value
                try Task.checkCancellation()
            } onCancel: {
                generation.cancel()
            }
        } catch is CancellationError {
            throw CoreAIModelError.cancelled
        }
    }

    /// Releases the idle compatibility handle. In-flight generation retains its
    /// own engine until its normal completion or caller cancellation.
    public func unload() { loaded = nil }

    private func makeEngine(at selection: URL,
        progressHandler: (@Sendable (Double) -> Void)? = nil
    ) async throws -> HanlinAISDKAgentEngine {
        let resources = try HanlinCoreAIProvider.resourcesDirectory(for: selection)
        let configuration = HanlinCoreAIProvider.configuration(
            modelID: "coreai/\(resources.lastPathComponent)", resourcesURL: selection)
        return try await HanlinCoreAIModelCatalogAdapter.makeEngine(configuration: configuration,
            progressHandler: progressHandler)
    }
}
