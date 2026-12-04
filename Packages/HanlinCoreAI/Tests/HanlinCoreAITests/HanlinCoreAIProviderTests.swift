import Foundation
import HanlinChatCore
import Testing
import HanlinAgentCore
@testable import HanlinCoreAI

@Suite("Core AI local provider boundary")
struct HanlinCoreAIProviderTests {
    @Test("A local configuration preserves its model identity and cannot select HTTP")
    func localIdentityRequiresNativeInjection() throws {
        let config = HanlinCoreAIProvider.configuration(modelID: "coreai-test-model",
            resourcesURL: URL(filePath: "/models/example"), displayName: "Example",
            temperature: 0.2, maxTokens: 32)
        #expect(HanlinCoreAIProvider.isCoreAI(config))
        #expect(config.company == "COREAI")
        #expect(config.baseModelID == "coreai-test-model")
        #expect(config.endpoint.isFileURL)
        #expect(config.apiKey.isEmpty)
        #expect(config.temperature == 0.2)
        #expect(config.maxTokens == 32)
        #expect(!config.supportsToolUse)
        #expect(HanlinAISDKProviderFactory.descriptor(for: config).kind == .appleOnDevice)
        do {
            _ = try HanlinAISDKAgentEngine(configuration: config)
            Issue.record("The local model must never resolve a network provider.")
        } catch HanlinAISDKError.nativeProviderInjectionRequired { }
    }

    @Test("An isolated nonempty weights file is not a complete model export")
    func isolatedWeightsAreRejected() throws {
        let fixture = try BundleFixture()
        defer { fixture.remove() }
        let asset = fixture.root.appending(path: "model.aimodel")
        try Data("not-an-export".utf8).write(to: asset)
        do {
            _ = try HanlinCoreAIProvider.resourcesDirectory(for: asset)
            Issue.record("An export must include its original metadata and tokenizer.")
        } catch HanlinCoreAIProviderError.missingResources(let detail) {
            #expect(detail == "metadata.json")
        }
    }

    @Test("Both a resource folder and its asset resolve to the same folder")
    func resourceSelectionResolvesWithoutClaimingAssetValidity() throws {
        let fixture = try BundleFixture()
        defer { fixture.remove() }
        try Data("{}".utf8).write(to: fixture.root.appending(path: "metadata.json"))
        let asset = fixture.root.appending(path: "model.aimodel")
        try Data().write(to: asset)
        #expect(try HanlinCoreAIProvider.resourcesDirectory(for: fixture.root) == fixture.root)
        #expect(try HanlinCoreAIProvider.resourcesDirectory(for: asset) == fixture.root)
        // Only the original Apple parser/asset validator admits this for execution.
    }

    @Test("Metadata and nested tokenizer symlinks cannot extend the selected scope")
    func rejectsEscapingSymlinks() throws {
        let fixture = try BundleFixture()
        let outside = try BundleFixture()
        defer { fixture.remove(); outside.remove() }
        let outsideFile = outside.root.appending(path: "external.json")
        try Data("{}".utf8).write(to: outsideFile)
        let metadata = fixture.root.appending(path: "metadata.json")
        try FileManager.default.createSymbolicLink(at: metadata, withDestinationURL: outsideFile)
        #expect(throws: HanlinCoreAIProviderError.self) {
            try HanlinCoreAIProvider.resourcesDirectory(for: fixture.root)
        }
        try FileManager.default.removeItem(at: metadata)
        try Data("{}".utf8).write(to: metadata)
        let tokenizer = fixture.root.appending(path: "tokenizer", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: tokenizer, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: tokenizer.appending(path: "tokenizer.json"),
            withDestinationURL: outsideFile)
        #expect(throws: HanlinCoreAIProviderError.self) {
            try HanlinCoreAIProvider.resourcesDirectory(for: fixture.root)
        }
    }

    @Test("Nested resources and contained symlinks stay within the selected export")
    func nestedResourcesAndContainedSymlinksResolve() throws {
        let fixture = try BundleFixture()
        defer { fixture.remove() }
        try Data("{}".utf8).write(to: fixture.root.appending(path: "metadata.json"))
        let nested = fixture.root.appending(path: "tokenizer/מילון local", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)
        let vocabulary = nested.appending(path: "vocab.json")
        try Data("{}".utf8).write(to: vocabulary)
        try FileManager.default.createSymbolicLink(
            at: fixture.root.appending(path: "tokenizer/shared.json"), withDestinationURL: vocabulary)

        #expect(try HanlinCoreAIProvider.resourcesDirectory(for: fixture.root) == fixture.root)
        #expect(try HanlinCoreAIProvider.resourceURL(for: "tokenizer/shared.json", in: fixture.root)
            == vocabulary.standardizedFileURL.resolvingSymlinksInPath())
    }

    @Test("A sibling export with the same path prefix cannot extend the selected scope")
    func rejectsSiblingDirectorySymlink() throws {
        let fixture = try BundleFixture()
        let sibling = URL(filePath: fixture.root.path + "-other", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: sibling, withIntermediateDirectories: true)
        defer { fixture.remove(); try? FileManager.default.removeItem(at: sibling) }
        try Data("{}".utf8).write(to: fixture.root.appending(path: "metadata.json"))
        try Data("{}".utf8).write(to: sibling.appending(path: "tokenizer.json"))
        try FileManager.default.createSymbolicLink(
            at: fixture.root.appending(path: "tokenizer"), withDestinationURL: sibling)

        do {
            _ = try HanlinCoreAIProvider.resourcesDirectory(for: fixture.root)
            Issue.record("A sibling directory must not extend the selected resource scope.")
        } catch HanlinCoreAIProviderError.resourceOutsideBundle(let path) {
            #expect(path == "tokenizer")
        }
    }

    @Test("Metadata resource paths cannot escape, become URLs or select the root",
        arguments: ["../escape.aimodel", "/tmp/escape.aimodel", "https://example.com/model.aimodel", "."])
    func rejectsEscapingMetadataPath(_ path: String) throws {
        let fixture = try BundleFixture()
        defer { fixture.remove() }
        #expect(throws: HanlinCoreAIProviderError.self) {
            try HanlinCoreAIProvider.resourceURL(for: path, in: fixture.root)
        }
    }

    @Test("Reasoning and nondefault sampling fail before loading local assets")
    func unsupportedSettingsFailBeforeLoad() async throws {
        let base = HanlinCoreAIProvider.configuration(modelID: "coreai-settings",
            resourcesURL: URL(filePath: "/missing/model"))
        for (topP, effort) in [(0.4, Optional<String>.none), (HanlinChatGenerationDefaults.topP, "high")] {
            let config = HanlinChatModelConfiguration(modelID: base.modelID,
                company: base.company, apiType: base.apiType, endpoint: base.endpoint,
                apiKey: "", topP: topP, reasoningEffort: effort)
            do {
                _ = try await HanlinCoreAIProvider.makeEngine(configuration: config)
                Issue.record("Unsupported native settings were accepted.")
            } catch HanlinCoreAIProviderError.unsupportedCapability { }
        }
    }

    @Test("A cancelled load cannot enter specialization")
    func cancellationPrecedesLoading() async throws {
        let configuration = HanlinCoreAIProvider.configuration(modelID: "coreai-cancel",
            resourcesURL: URL(filePath: "/missing/model"))
        let cancelled = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await HanlinCoreAIProvider.makeEngine(configuration: configuration)
        }
        do {
            _ = try await cancelled.value
            Issue.record("Expected cancellation before asset loading.")
        } catch is CancellationError { }
    }

    private struct BundleFixture {
        let root: URL
        init() throws {
            let directory = FileManager.default.temporaryDirectory
                .appending(path: "HanlinCoreAI-\(UUID().uuidString)", directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            // Resolve after creation so URL identity includes the directory hint.
            root = directory.standardizedFileURL.resolvingSymlinksInPath()
        }
        func remove() { try? FileManager.default.removeItem(at: root) }
    }
}

/// Opt in only with an admitted, licensed export. The native evidence packet must
/// record HANLIN_COREAI_MODEL_DIR, source/export hashes and the actual test result.
/// An ordinary fixture-free CI run is not Core AI inference acceptance.
@Suite("Core AI real local model acceptance",
    .enabled(if: ProcessInfo.processInfo.environment["HANLIN_COREAI_MODEL_DIR"] != nil))
struct HanlinCoreAIRealModelTests {
    @Test("The real shared engine streams, stops and can generate again", .timeLimit(.minutes(2)))
    func licensedFixtureStreamsCancelsAndResumes() async throws {
        let path = try #require(ProcessInfo.processInfo.environment["HANLIN_COREAI_MODEL_DIR"])
        let configuration = HanlinCoreAIProvider.configuration(modelID: "coreai-licensed-acceptance",
            resourcesURL: URL(filePath: path), temperature: 0, maxTokens: 128)
        let engine = try await HanlinCoreAIProvider.makeEngine(configuration: configuration)
        #expect(await engine.providerDescriptor.kind == .appleOnDevice)

        let first = try await collect(engine, prompt: "Reply with a short greeting in English.")
        #expect(!first.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(first.finished)
        #expect(first.chunks > 0)

        let observation = CancellationObservation()
        let cancellation = Task {
            let stream = try await engine.stream(
                messages: [.init(role: .user, text: "Count from one to one hundred, writing each number on its own line.")],
                baseSystemPrompt: nil, tools: [],
                prepareStep: { HanlinAISDKStepPreparation(activeToolAliases: []) })
            var receivedText = false
            var terminalAfterCancellation = false
            for try await event in stream {
                if case .textDelta(let text) = event, !text.isEmpty {
                    receivedText = true
                    await observation.recordText()
                    withUnsafeCurrentTask { $0?.cancel() }
                }
                if receivedText, case .finished = event { terminalAfterCancellation = true }
            }
            #expect(receivedText)
            #expect(!terminalAfterCancellation)
            try Task.checkCancellation()
        }
        do {
            try await cancellation.value
            Issue.record("A cancelled real generation must not report successful completion.")
        } catch is CancellationError { }
        let cancelledAt = try #require(await observation.cancelledAt)
        #expect(cancelledAt.duration(to: .now) < .seconds(5))

        let resumed = try await collect(engine, prompt: "Name one color.")
        #expect(resumed.finished)
        #expect(!resumed.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        print("COREAI_REAL_ACCEPTANCE chunks=\(first.chunks) cancelled=true resumedChunks=\(resumed.chunks)")
    }

    private actor CancellationObservation {
        private(set) var cancelledAt: ContinuousClock.Instant?
        func recordText() { if cancelledAt == nil { cancelledAt = .now } }
    }

    private func collect(_ engine: HanlinAISDKAgentEngine, prompt: String) async throws
        -> (text: String, chunks: Int, finished: Bool) {
        let stream = try await engine.stream(messages: [.init(role: .user, text: prompt)],
            baseSystemPrompt: nil, tools: [],
            prepareStep: { HanlinAISDKStepPreparation(activeToolAliases: []) })
        var text = ""
        var chunks = 0
        var finished = false
        for try await event in stream {
            switch event {
            case .textDelta(let delta): text += delta; chunks += 1
            case .finished: finished = true
            case .cancelled: throw CancellationError()
            default: break
            }
        }
        return (text, chunks, finished)
    }
}
