import Testing
import Foundation
import SwiftData
import HanlinAgentCore
import HanlinChatCore
import HanlinHostContracts
@testable import AI_Hanlin

private final class MockFoundationBackend: AppleFoundationModelSessionBackend, @unchecked Sendable {
    let chunks: [String]
    let delayNanoseconds: UInt64

    init(chunks: [String] = ["Hello", " world", "!"], delayNanoseconds: UInt64 = 0) {
        self.chunks = chunks
        self.delayNanoseconds = delayNanoseconds
    }

    func generate(
        prompt: String,
        images: [Data],
        onDelta: @escaping @Sendable (String) -> Bool
    ) async throws {
        for chunk in chunks {
            if delayNanoseconds > 0 {
                try await Task.sleep(nanoseconds: delayNanoseconds)
            }
            try Task.checkCancellation()
            let shouldContinue = onDelta(chunk)
            if !shouldContinue { break }
        }
    }
}

@Suite("Apple Local Model Providers Contract Tests")
struct AppleLocalProvidersTests {

    @Test("AppleFoundationModelCapability reports typed state without crashing")
    func testCapabilityDetection() {
        let capability = AppleFoundationModelCapability.current()
        #expect(!capability.modelIdentifier.isEmpty)
        if !capability.isAvailable {
            #expect(capability.unavailabilityReason != nil)
        }
    }

    @Test("AppleFoundationModelsProvider throws typed unavailable on non-compatible host")
    func testFoundationModelProviderUnavailable() async {
        let provider = await AppleFoundationModelsProvider.shared
        AppleFoundationModelCapability.overrideCapability = AppleFoundationModelCapability(
            isAvailable: false,
            supportsMultimodal: false,
            modelIdentifier: "apple.system.language-model",
            unavailabilityReason: "Test simulated unavailable state"
        )
        defer { AppleFoundationModelCapability.overrideCapability = nil }

        do {
            try await provider.generate(prompt: "Hello") { _ in true }
            Issue.record("Expected unavailable error")
        } catch let error as AppleFoundationModelError {
            switch error {
            case .unavailable(let reason):
                #expect(!reason.isEmpty)
            default:
                Issue.record("Unexpected error: \(error)")
            }
        } catch {
            Issue.record("Unexpected non-Apple error: \(error)")
        }
    }

    @Test("AppleFoundationModelsProvider rejects images when model does not support multimodal")
    func testFoundationModelProviderRejectsImagesWhenNonMultimodal() async {
        let provider = await AppleFoundationModelsProvider.shared
        AppleFoundationModelCapability.overrideCapability = AppleFoundationModelCapability(
            isAvailable: true,
            supportsMultimodal: false,
            modelIdentifier: "apple.system.language-model",
            unavailabilityReason: nil
        )
        defer { AppleFoundationModelCapability.overrideCapability = nil }

        let dummyImageData = Data([0xFF, 0xD8, 0xFF, 0xE0])
        do {
            try await provider.generate(prompt: "Describe this", images: [dummyImageData]) { _ in true }
            Issue.record("Expected unsupportedModality error")
        } catch let error as AppleFoundationModelError {
            switch error {
            case .unsupportedModality(let message):
                #expect(!message.isEmpty)
            default:
                Issue.record("Unexpected error: \(error)")
            }
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
    }

    @Test("AppleFoundationModelsProvider streams tokens in order via injected backend")
    func testFoundationModelProviderStreamingViaBackend() async throws {
        let provider = await AppleFoundationModelsProvider.shared
        AppleFoundationModelCapability.overrideCapability = AppleFoundationModelCapability(
            isAvailable: true,
            supportsMultimodal: false,
            modelIdentifier: "apple.system.language-model",
            unavailabilityReason: nil
        )
        let mockBackend = MockFoundationBackend(chunks: ["Swift", " ", "Apple", " ", "Intelligence"])
        await MainActor.run {
            provider.backend = mockBackend
        }
        defer {
            AppleFoundationModelCapability.overrideCapability = nil
            Task { @MainActor in provider.backend = nil }
        }

        final class Accumulator: @unchecked Sendable {
            var items: [String] = []
            func append(_ item: String) { items.append(item) }
        }
        let acc = Accumulator()
        try await provider.generate(prompt: "Tell me about Swift") { delta in
            acc.append(delta)
            return true
        }

        #expect(acc.items == ["Swift", " ", "Apple", " ", "Intelligence"])
        #expect(acc.items.joined() == "Swift Apple Intelligence")
    }

    @Test("CoreAI provider rejects non-existent model file")
    func testCoreAINonExistentFile() async {
        let provider = await CoreAILanguageModelProvider.shared
        let bogusURL = URL(fileURLWithPath: "/nonexistent/test.aimodel")
        do {
            _ = try await provider.loadAndSpecialize(modelURL: bogusURL)
            Issue.record("Expected modelNotFound error")
        } catch let error as CoreAIModelError {
            switch error {
            case .modelNotFound:
                #expect(true)
            default:
                Issue.record("Unexpected error: \(error)")
            }
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
    }

    @Test("CoreAI provider rejects invalid file format")
    func testCoreAIInvalidFormat() async throws {
        let provider = await CoreAILanguageModelProvider.shared
        let tempDir = FileManager.default.temporaryDirectory
        let wrongFile = tempDir.appending(path: "test_\(UUID().uuidString).txt")
        try "dummy".write(to: wrongFile, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: wrongFile) }

        do {
            _ = try await provider.loadAndSpecialize(modelURL: wrongFile)
            Issue.record("Expected unsupportedModelFormat error")
        } catch let error as CoreAIModelError {
            switch error {
            case .unsupportedModelFormat(let ext):
                #expect(ext == "txt")
            default:
                Issue.record("Unexpected error: \(error)")
            }
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
    }

    @Test("CoreAI provider rejects empty model file container")
    func testCoreAIEmptyModelFileRejected() async throws {
        let provider = await CoreAILanguageModelProvider.shared
        let tempDir = FileManager.default.temporaryDirectory
        let emptyModel = tempDir.appending(path: "empty_\(UUID().uuidString).aimodel")
        try Data().write(to: emptyModel)
        defer { try? FileManager.default.removeItem(at: emptyModel) }

        do {
            _ = try await provider.loadAndSpecialize(modelURL: emptyModel)
            Issue.record("Expected specializationFailed error for empty asset")
        } catch let error as CoreAIModelError {
            switch error {
            case .specializationFailed:
                #expect(true)
            default:
                Issue.record("Unexpected error: \(error)")
            }
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
    }

    @Test("CoreAI provider rejects nonempty weights without their original export metadata")
    func testCoreAIIncompleteBundleRejected() async throws {
        let provider = await CoreAILanguageModelProvider.shared
        let tempDir = FileManager.default.temporaryDirectory
        let validModel = tempDir.appending(path: "incomplete_\(UUID().uuidString).aimodel")
        try Data("mock-coreai-weights".utf8).write(to: validModel)
        defer { try? FileManager.default.removeItem(at: validModel) }

        do {
            _ = try await provider.loadAndSpecialize(modelURL: validModel)
            Issue.record("An isolated weights file must not be treated as a valid model bundle.")
        } catch let error as CoreAIModelError {
            switch error {
            case .specializationFailed(let reason):
                #expect(reason.contains("metadata.json"))
            default:
                Issue.record("Unexpected error: \(error)")
            }
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
    }
}

@Suite("Core AI original app catalog", .serialized)
@MainActor
struct HanlinCoreAIModelCatalogTests {
    @Test("CoreAI rows cannot advertise unsupported structured and incremental argument output")
    func capabilityProjectionIsAccurate() {
        let local = AllModels(name: "coreai-fixture", displayName: "Local", position: 0,
            company: "COREAI", supportsToolUse: true)
        #expect(local.agentCapabilities.supportsNativeToolCalling)
        #expect(!local.agentCapabilities.supportsStructuredOutput)
        #expect(!local.agentCapabilities.supportsStreamingToolArguments)
        let cloud = AllModels(name: "cloud", displayName: "Cloud", position: 1,
            company: "CONFORMANCE", supportsToolUse: true)
        #expect(cloud.agentCapabilities.supportsStructuredOutput)
        #expect(cloud.agentCapabilities.supportsStreamingToolArguments)
    }

    @Test("A malformed local row cannot become a remote image or text request")
    func malformedIdentityRemainsInLocalAdmission() throws {
        let row = AllModels(name: "../../unrelated", displayName: "Invalid", position: 0,
            company: "COREAI", supportsImageGen: true)
        #expect(HanlinCoreAIModelCatalogAdapter.isNative(row))
        #expect(APIManager.resolveModelExecutionRoute(company: row.company, modelName: row.name,
            supportsTextGen: false, supportsImageGen: true) == .remoteText)
        #expect(throws: HanlinAISDKError.self) {
            try HanlinCoreAIModelCatalogAdapter.configuration(for: row)
        }
    }

    @Test("SDK selection and enabling require imported CoreAI resources, never a remote provider row")
    func sdkReadinessRejectsMissingResources() throws {
        let container = try ProductionConformanceFixtures.makeContainer()
        let context = container.mainContext
        let id = UUID()
        let row = AllModels(id: id, name: "coreai-" + id.uuidString.lowercased(),
            displayName: "Missing local export", position: 0, company: "COREAI",
            systemProvision: false)
        context.insert(row)
        try context.save()
        try #require(!FileManager.default.fileExists(
            atPath: HanlinCoreAIModelCatalogAdapter.resourceURL(id).path))
        let access = HanlinApplicationModelAccess(context: context)
        #expect(throws: HanlinApplicationModelConfigurationError.modelUnavailable(id)) {
            try access.requireSelectable(row)
        }
        #expect(try context.fetchCount(FetchDescriptor<APIKeys>()) == 0)

        row.isHidden = true
        try context.save()
        #expect(throws: HanlinApplicationModelConfigurationError.modelUnavailable(id)) {
            try access.setModelEnabled(true, forModel: id)
        }
        #expect(row.isHidden)

        // A provider-shaped metadata row is not evidence of a local model import.
        context.insert(APIKeys(company: "COREAI", isHidden: false, from: .custom))
        try context.save()
        #expect(throws: HanlinApplicationModelConfigurationError.modelUnavailable(id)) {
            try access.setModelEnabled(true, forModel: id)
        }
        #expect(row.isHidden)
    }

    @Test("Every text optimization entry point rejects an unavailable CoreAI model before credentials",
        arguments: 0..<7)
    func textOptimizersKeepCoreAIAdmission(operation: Int) async throws {
        let container = try ProductionConformanceFixtures.makeContainer()
        let context = container.mainContext
        let id = UUID(), name = "coreai-" + id.uuidString.lowercased()
        context.insert(AllModels(id: id, name: name, displayName: "Unavailable local export",
            position: 0, company: "COREAI", systemProvision: false))
        context.insert(UserInfo(optimizationTextModel: name))
        try context.save()
        try #require(!FileManager.default.fileExists(
            atPath: HanlinCoreAIModelCatalogAdapter.resourceURL(id).path))
        let optimizer = SystemOptimizer(context: context)
        do {
            switch operation {
            case 0: _ = try await optimizer.optimizePrompt(inputPrompt: "Keep this local.")
            case 1: _ = try await optimizer.optimizeContent(inputContent: "Keep this local.")
            case 2: _ = try await optimizer.optimizeSearchQuestion(inputPrompt: "Local question", recentMessages: "")
            case 3: _ = try await optimizer.optimizeKnowledgeQuestion(inputPrompt: "Local question", recentMessages: "")
            case 4: _ = try await optimizer.optimizeImagePrompt(inputPrompt: "A blue cup", recentMessages: "")
            case 5: _ = try await optimizer.autoFillCharacterPrompt(inputName: "Local helper")
            default: _ = try await optimizer.translatePrompt(inputPrompt: "Blue")
            }
            Issue.record("An unavailable local optimization model was admitted.")
        } catch let error as HanlinApplicationModelConfigurationError {
            #expect(error == .modelUnavailable(id))
        }
        #expect(try context.fetchCount(FetchDescriptor<APIKeys>()) == 0)
    }

    @Test("CoreAI optimization cannot claim image input or turn cancellation into a provider fallback")
    func localOptimizationCapabilitiesAndCancellationStayExplicit() async throws {
        let container = try ProductionConformanceFixtures.makeContainer()
        let context = container.mainContext
        let id = UUID(), name = "coreai-" + id.uuidString.lowercased()
        context.insert(AllModels(id: id, name: name, displayName: "Local export",
            position: 0, company: "COREAI", systemProvision: false))
        context.insert(UserInfo(optimizationTextModel: name, optimizationVisualModel: name))
        try context.save()
        let optimizer = SystemOptimizer(context: context)
        do {
            _ = try optimizer.coreAIOptimizationConfiguration(isVisual: true, temperature: 0.5)
            Issue.record("A text-only local model claimed image input.")
        } catch HanlinCoreAIProviderError.unsupportedCapability(let capability) {
            #expect(capability == "image input")
        }
        let cancelled = Task { @MainActor in
            withUnsafeCurrentTask { $0?.cancel() }
            return try await optimizer.optimizePrompt(inputPrompt: "Cancelled local request")
        }
        do {
            _ = try await cancelled.value
            Issue.record("Cancellation was ignored before local optimization admission.")
        } catch is CancellationError { }
        #expect(try context.fetchCount(FetchDescriptor<APIKeys>()) == 0)
    }

    @Test("A failed import leaves original rows, source files and model-directory entries intact")
    func failedImportCannotPublishPartialModel() async throws {
        let source = FileManager.default.temporaryDirectory
            .appending(path: "IncompleteCoreAI-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        let weights = source.appending(path: "model.aimodel")
        try Data("not-a-complete-export".utf8).write(to: weights)
        defer { try? FileManager.default.removeItem(at: source) }
        let container = try ModelContainer(for: AllModels.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let context = container.mainContext
        let original = AllModels(name: "existing", displayName: "Existing", position: 7, company: "LOCAL")
        context.insert(original)
        try context.save()
        let parent = HanlinCoreAIModelCatalogAdapter.resourceURL(UUID()).deletingLastPathComponent()
        let before = Set((try? FileManager.default.contentsOfDirectory(atPath: parent.path)) ?? [])
        do {
            _ = try await HanlinCoreAIModelCatalogAdapter.importAndRegister(from: weights, in: context)
            Issue.record("An incomplete original export was published.")
        } catch HanlinCoreAIProviderError.missingResources { }
        let rows = try context.fetch(FetchDescriptor<AllModels>())
        #expect(rows.count == 1 && rows.first?.id == original.id)
        #expect(original.position == 7)
        #expect(FileManager.default.fileExists(atPath: weights.path))
        #expect(Set((try? FileManager.default.contentsOfDirectory(atPath: parent.path)) ?? []) == before)
    }

    @Test("Cancellation before import leaves the original catalog empty")
    func cancelledImportHasNoCatalogWrite() async throws {
        let container = try ModelContainer(for: AllModels.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let task = Task { @MainActor in
            withUnsafeCurrentTask { $0?.cancel() }
            _ = try await HanlinCoreAIModelCatalogAdapter.importAndRegister(
                from: URL(filePath: "/missing/model"), in: container.mainContext)
        }
        do {
            try await task.value
            Issue.record("Expected cancellation before importing.")
        } catch is CancellationError { }
        #expect(try container.mainContext.fetchCount(FetchDescriptor<AllModels>()) == 0)
    }
}

@Suite("Core AI original app real model acceptance", .serialized,
    .enabled(if: ProcessInfo.processInfo.environment["HANLIN_COREAI_MODEL_DIR"] != nil))
@MainActor
struct HanlinCoreAIOriginalAppTests {
    @Test("A real saved agent without tools persists its original profile and reuses CoreAI after callback stop",
        .timeLimit(.minutes(3)))
    func importedModelUsesPrimaryRouteAndCompatibilityWithoutHTTP() async throws {
        let source = URL(filePath: try #require(ProcessInfo.processInfo.environment["HANLIN_COREAI_MODEL_DIR"]))
        let container = try ProductionConformanceFixtures.makeContainer()
        let context = container.mainContext
        let row = try await HanlinCoreAIModelCatalogAdapter.importAndRegister(
            from: source, displayName: "Core AI acceptance", in: context)
        let resources = HanlinCoreAIModelCatalogAdapter.resourceURL(row.id)
        defer {
            context.delete(row)
            try? context.save()
            try? FileManager.default.removeItem(at: resources)
        }
        let baseName = try #require(row.name)
        let profile = HanlinAgentProfile(name: "Core AI saved agent",
            instructions: "Answer the request briefly.",
            model: .init(provider: "COREAI", modelID: baseName),
            defaultToolExposure: .disabled, freeAPIAccess: false,
            runtime: .init(maxSteps: 1, temperature: 0))
        let agent = try HanlinAgentEditorPersistence.makeRow(profile: profile, base: row,
            position: (row.position ?? 0) + 1, context: context)
        context.insert(agent)
        defer { context.delete(agent) }
        try context.save()
        #expect(agent.identity == "agent" && !agent.supportsToolUse)
        #expect(try agent.agentProfileSnapshot() == profile)
        let local = try HanlinCoreAIModelCatalogAdapter.configuration(for: row, temperature: 0, maxTokens: 32)
        #expect(local.endpoint == resources)
        #expect(try context.fetchCount(FetchDescriptor<APIKeys>()) == 0)
        let catalog = try context.fetch(FetchDescriptor<AllModels>(
            sortBy: [SortDescriptor(\AllModels.position, order: .forward)]))
        let created = try HanlinConversationCreation.create(in: context,
            title: "Core AI creation acceptance", modelID: row.id)
        let agentCreated = try HanlinConversationCreation.create(in: context,
            title: "Core AI agent creation acceptance", modelID: agent.id)
        defer { context.delete(created); context.delete(agentCreated) }
        #expect(catalog[try #require(created.useModel)].id == row.id)
        #expect(catalog[try #require(agentCreated.useModel)].id == agent.id)
        let access = HanlinApplicationModelAccess(context: context)
        try access.requireSelectable(row)
        try access.requireSelectable(agent)
        #expect(try access.selectModel(row.id, for: created).model.id == row.id)
        #expect(try access.selectedModel(for: created)?.id == row.id)
        #expect(try access.selectModel(agent.id, for: agentCreated).model.id == agent.id)
        #expect(try access.selectedModel(for: agentCreated)?.id == agent.id)
        _ = try access.setModelEnabled(false, forModel: row.id)
        #expect(row.isHidden)
        _ = try access.setModelEnabled(true, forModel: row.id)
        #expect(!row.isHidden)
        let optimizationPreference = UserInfo(optimizationTextModel: baseName)
        context.insert(optimizationPreference)
        defer { context.delete(optimizationPreference) }
        try context.save()
        let optimizer = SystemOptimizer(context: context)
        let optimization = try #require(try optimizer.coreAIOptimizationConfiguration(
            isVisual: false, temperature: 0.5))
        #expect(HanlinCoreAIProvider.isCoreAI(optimization))
        #expect(optimization.endpoint == resources && optimization.apiKey.isEmpty)
        #expect(optimization.modelID == baseName && !optimization.supportsToolUse)
        #expect(optimization.temperature == 0.5)
        #expect(try context.fetchCount(FetchDescriptor<APIKeys>()) == 0)
        ProductionConformanceURLProtocol.configure(responses: [
            ProductionConformanceFixtures.sseFinalAnswer("NETWORK_FALLBACK_MUST_NOT_RUN")
        ])
        let transport = URLSessionConfiguration.ephemeral
        transport.protocolClasses = [ProductionConformanceURLProtocol.self]
        let manager = APIManager(context: context,
            chatEngineFactory: { HanlinChatEngine(sessionConfiguration: transport) })
        let original = try OriginalConversationRequestFixture(context: context)
        let groupID = UUID(), runID = UUID(), modelName = try #require(agent.name)
        let request = try original.request(groupID: groupID, runID: runID)
        let stream = try await manager.sendStreamRequest(
            messages: [RequestMessage(role: "user", text: "Name one color.", modelName: modelName,
                modelDisplayName: agent.displayName ?? "")],
            modelName: modelName, groupID: groupID, runID: runID,
            ifSearch: false, ifKnowledge: false, ifToolUse: false,
            assistantToolScope: original.nativeOnlyScope, ifThink: false,
            ifAudio: false, ifPlanning: false, thinkingLength: 0, isObservation: false,
            temperature: 0, topP: 1, maxTokens: 32, canvasData: CanvasData(),
            selectedURLs: nil, selectedPromptsContent: nil, systemMessage: "",
            selectedImageSize: "1024x1024", imageReversePrompt: "", agentSDKRequest: request)
        var answer = ""
        for try await item in stream { answer += item.content ?? "" }
        #expect(!answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(!answer.contains("NETWORK_FALLBACK_MUST_NOT_RUN"))
        #expect(ProductionConformanceURLProtocol.allBodies().isEmpty)
        #expect(try #require(await manager.diagnosticsSnapshot()).agentEngineKind == "coreai_local")
        let persistedContext = ModelContext(container)
        let conversationID = request.conversationID
        let persistedConversation = try #require(persistedContext.fetch(
            FetchDescriptor<ChatRecords>(predicate: #Predicate { $0.id == conversationID })).first)
        let canonicalBytes = try #require(persistedConversation.agentSDKRecordData)
        let canonical = try JSONDecoder().decode(HanlinConversationRecord.self, from: canonicalBytes)
        try canonical.validate()
        #expect(canonical.conversationID == request.conversationID)
        #expect(canonical.agentProfileSnapshots?.count == 1)
        let savedProfile = try #require(canonical.agentProfileSnapshots?.values.first)
        #expect(savedProfile == profile)
        #expect(savedProfile.runtime.maxSteps == 1 && savedProfile.defaultToolExposure == .disabled)

        let compatibility = CoreAILanguageModelProvider()
        defer { compatibility.unload() }
        let descriptor = try await compatibility.loadAndSpecialize(modelURL: resources)
        #expect(descriptor.isSpecialized)
        let chunks = FirstChunkReceipt()
        try await compatibility.generate(descriptor: descriptor, prompt: "Count from one to one hundred.") {
            chunks.receive($0)
            return false
        }
        #expect(chunks.count == 1)
        // This proves bounded complete reuse of the same loaded engine. Physical
        // native executor drain needs separate instrumentation; callback return
        // alone is not a drain receipt.
        let resumedChunks = FirstChunkReceipt()
        let resumedAt = ContinuousClock.now
        let resumed = Task { @MainActor in
            try await compatibility.generate(descriptor: descriptor, prompt: "Name one color.") {
                resumedChunks.receive($0)
                return true
            }
        }
        let deadline = Task {
            try await Task.sleep(for: .seconds(30))
            resumed.cancel()
        }
        defer { deadline.cancel(); resumed.cancel() }
        try await withTaskCancellationHandler {
            try await resumed.value
        } onCancel: {
            resumed.cancel()
        }
        #expect(resumedAt.duration(to: .now) < .seconds(30))
        #expect(!resumedChunks.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(chunks.count == 1)
        #expect(ProductionConformanceURLProtocol.allBodies().isEmpty)
    }

    private final class FirstChunkReceipt: @unchecked Sendable {
        private let lock = NSLock()
        private var value = 0
        private var receivedText = ""
        var count: Int { lock.lock(); defer { lock.unlock() }; return value }
        var text: String { lock.lock(); defer { lock.unlock() }; return receivedText }
        func receive(_ text: String) {
            lock.lock(); defer { lock.unlock() }
            if !text.isEmpty { value += 1; receivedText += text }
        }
    }
}
