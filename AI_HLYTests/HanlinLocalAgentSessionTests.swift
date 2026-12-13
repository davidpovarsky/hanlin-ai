import Foundation
import HanlinAgentCore
import HanlinChatCore
import HanlinHostContracts
import HanlinPlatformContracts
import SwiftData
import Testing
@testable import AI_Hanlin

/// Exercises the original App owner, Session, SwiftData record and LocalText backend.
/// Only the already-supported LocalLLMStreamDriver is controlled. The owned nonempty
/// file proves file-generation admission, never GGUF validity or live inference.
@MainActor
private final class LocalAgentFixtureSignal {
    private var signalled = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    func wait() async {
        if signalled { return }
        await withCheckedContinuation { waiters.append($0) }
    }

    func signal() {
        signalled = true
        let pending = waiters
        waiters.removeAll()
        for waiter in pending { waiter.resume() }
    }
}

@MainActor
private final class LocalAgentHeldDriver {
    let entered = LocalAgentFixtureSignal()
    let stopped = LocalAgentFixtureSignal()
    private var callback: (@Sendable (String?) -> Void)?
    private var releaseContinuation: CheckedContinuation<Void, Never>?
    private var releaseRequested = false
    private(set) var stopCount = 0
    private(set) var returned = false
    private(set) var emergencyCleanupFired = false

    func makeDriver() -> LocalLLMStreamDriver {
        .init(setUpdate: { [self] in callback = $0 }, respond: { [self] _ in
            callback?("Visible before Stop")
            await withCheckedContinuation { continuation in
                if releaseRequested { continuation.resume() }
                else { releaseContinuation = continuation }
                entered.signal()
            }
            // A real uncooperative driver may emit after Stop. The original
            // admission/projection must reject this token before persistence.
            callback?("Cancelled leak token")
            callback?(nil)
            returned = true
        }, stop: { [self] in
            stopCount += 1
            stopped.signal()
        })
    }

    func release() {
        releaseRequested = true
        releaseContinuation?.resume()
        releaseContinuation = nil
    }

    func emergencyCleanup() {
        emergencyCleanupFired = true
        release()
        entered.signal()
        stopped.signal()
    }
}

@MainActor
private final class LocalAgentApplicationFixture {
    let container: ModelContainer
    let baseModel: AllModels
    let selectedAgent: AllModels
    let profile: HanlinAgentProfile
    let owner = HanlinAppAgentSessionOwner()
    let conversation: OriginalConversationRequestFixture
    let modelFileURL: URL
    private(set) var transportCreations = 0
    var context: ModelContext { container.mainContext }

    lazy var manager = APIManager(context: context, chatEngineFactory: { [unowned self] in
        transportCreations += 1
        return HanlinChatEngine()
    }, agentSessionOwner: owner, userInitiated: false, expectedAgentProfile: profile)

    init() throws {
        container = try ModelContainer(for: HanlinApplicationContext.schema,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let modelName = "final02-local-session-" + UUID().uuidString.lowercased()
        let agentID = UUID()
        baseModel = AllModels(name: modelName, displayName: "Owned LOCAL base fixture",
            position: 0, company: "LOCAL", supportsToolUse: false, systemProvision: false)
        selectedAgent = AllModels(id: agentID, name: modelName + "_agent_" + agentID.uuidString,
            displayName: "Owned LOCAL agent fixture", identity: "agent", position: 1,
            company: "LOCAL", supportsToolUse: false, systemProvision: false)
        let provider = APIKeys(name: "Owned LOCAL provider fixture", company: "LOCAL",
            requestURL: "", isHidden: false, autoProbeCapabilities: false)
        var configured = HanlinAgentProfile(id: agentID, revision: 1,
            name: "Original LOCAL agent", model: .init(provider: "LOCAL", modelID: modelName))
        configured.instructions = "Preserve the original LOCAL conversation and exact run."
        configured.defaultToolExposure = .disabled
        configured.memoryScope = .off
        configured.runtime.maxSteps = 1
        configured.runtime.temperature = 0
        container.mainContext.insert(provider)
        container.mainContext.insert(baseModel)
        container.mainContext.insert(selectedAgent)
        container.mainContext.insert(UserInfo())
        try selectedAgent.setAgentProfile(configured, in: container.mainContext)
        try container.mainContext.save()
        profile = try #require(try selectedAgent.agentProfileSnapshot())
        conversation = try OriginalConversationRequestFixture(context: container.mainContext)
        modelFileURL = getModelDirectory().appendingPathComponent(modelName + ".gguf")
        try Data("OWNED_DRIVER_FIXTURE_NOT_A_MODEL".utf8).write(to: modelFileURL, options: .atomic)
    }

    func begin(_ prompt: String) async throws
        -> (AsyncThrowingStream<StreamData, Error>, HanlinAppAgentSessionOwner.Request) {
        let groupID = UUID()
        let runID = UUID()
        let request = try conversation.request(groupID: groupID, runID: runID)
        let stream = try await manager.sendStreamRequest(
            messages: [RequestMessage(role: "user", text: prompt,
                modelName: try #require(selectedAgent.name),
                modelDisplayName: try #require(selectedAgent.displayName))],
            modelName: try #require(selectedAgent.name), modelRecordID: selectedAgent.id,
            groupID: groupID, runID: runID,
            ifSearch: false, ifKnowledge: false, ifToolUse: false,
            assistantToolScope: conversation.nativeOnlyScope,
            ifThink: false, ifAudio: false, ifPlanning: false, thinkingLength: 0,
            isObservation: false, temperature: 0.63, topP: 0.25, maxTokens: 79,
            canvasData: CanvasData(), selectedURLs: nil, selectedPromptsContent: nil,
            systemMessage: "Original LOCAL system", selectedImageSize: "1024x1024",
            imageReversePrompt: "", agentSDKRequest: request)
        return (stream, request)
    }

    func record(_ request: HanlinAppAgentSessionOwner.Request) throws -> HanlinConversationRecord {
        let reader = ModelContext(container)
        reader.autosaveEnabled = false
        let id = request.conversationID
        let rows = try reader.fetch(FetchDescriptor<ChatRecords>(predicate: #Predicate { $0.id == id }))
        let row = try #require(rows.first)
        #expect(rows.count == 1)
        let record = try JSONDecoder().decode(HanlinConversationRecord.self,
            from: #require(row.agentSDKRecordData))
        try record.validate()
        #expect(record.conversationID == request.conversationID)
        #expect(record.model == profile.model)
        return record
    }

    func removeOwnedFile() { try? FileManager.default.removeItem(at: modelFileURL) }
}

@Suite(.serialized)
@MainActor
struct HanlinLocalAgentSessionTests {
    private func withFixture(_ operation: (LocalAgentApplicationFixture) async throws -> Void) async throws {
        let fixture = try LocalAgentApplicationFixture()
        defer {
            fixture.manager.localLLMDriverOverride = nil
            fixture.removeOwnedFile()
        }
        do {
            try await operation(fixture)
        } catch {
            fixture.manager.cancelCurrentRequest()
            try? await fixture.owner.invalidateAndDrain()
            throw error
        }
        fixture.manager.cancelCurrentRequest()
        try await fixture.owner.invalidateAndDrain()
    }

    @Test(.timeLimit(.minutes(1)), arguments: [false, true])
    func originalBackendPreservesExplicitZeroAndOmittedSamplingControls(explicitZero: Bool) async throws {
        var callback: (@Sendable (String?) -> Void)?
        var factoryCalls = 0
        var admissions = 0
        var capturedPath: String?
        var capturedSystem: String?
        var capturedHistory: [String] = []
        var capturedInput: String?
        var capturedTemperature: Float?
        var capturedTopP: Float?
        var capturedMaxTokens: Int32?
        let modelURL = URL(filePath: "/controlled-driver-fixture.gguf")
        let backend = HanlinApplicationLocalTextBackend(modelURL: modelURL, supportsReasoning: false,
            requireCurrent: { admissions += 1 },
            driverFactory: { path, system, history, topP, temperature, maxTokens in
                factoryCalls += 1
                capturedPath = path
                capturedSystem = system
                capturedHistory = history.map { $0.content }
                capturedTemperature = temperature
                capturedTopP = topP
                capturedMaxTokens = maxTokens
                return LocalLLMStreamDriver(setUpdate: { callback = $0 }, respond: { prompt in
                    capturedInput = prompt
                    callback?("שלום from the original App backend")
                    callback?(nil)
                }, stop: {})
            })
        let configuration = HanlinChatModelConfiguration(modelID: "controlled-local",
            company: "LOCAL", apiType: "local-llm", endpoint: modelURL, apiKey: "",
            temperature: explicitZero ? 0 : HanlinChatGenerationDefaults.temperature,
            topP: explicitZero ? 0 : HanlinChatGenerationDefaults.topP,
            maxTokens: explicitZero ? 37 : HanlinChatGenerationDefaults.maxTokens,
            supportsToolUse: false)
        let engine = try HanlinLocalTextProvider.makeEngine(configuration: configuration,
            backend: backend, requireCurrent: {})
        let control = HanlinAISDKRunControl()
        defer { control.cancel() }
        let stream = try await engine.stream(messages: [
            .init(role: .user, text: "Earlier user"),
            .init(role: .assistant, text: "Earlier assistant"),
            .init(role: .user, text: "Current user")
        ], baseSystemPrompt: "Original backend system", tools: [], maxSteps: 1, runControl: control,
            prepareStep: { _ in .init(activeToolAliases: []) })
        var text = ""
        for try await event in stream {
            if case .textDelta(let delta) = event { text += delta }
            if case .toolCall = event { Issue.record("LOCAL acquired tool authority") }
        }
        await control.waitUntilFinished()
        #expect(factoryCalls == 1 && admissions > 0)
        #expect(capturedPath == modelURL.path && capturedSystem == "Original backend system")
        #expect(capturedHistory == ["Earlier user", "Earlier assistant"])
        #expect(capturedInput == "Current user")
        #expect(capturedTemperature == (explicitZero ? Float(0) : Float(0.8)))
        #expect(capturedTopP == (explicitZero ? Float(0) : Float(0.9)))
        // Unlike the sampling sentinels, the original engine always supplies its
        // normalized max-token value. This branch does not claim a nil token limit.
        #expect(capturedMaxTokens == (explicitZero ? Int32(37) : Int32(HanlinChatGenerationDefaults.maxTokens)))
        #expect(text == "שלום from the original App backend")
    }

    @Test(.timeLimit(.minutes(1)))
    func localSendUsesOriginalSessionRecordAndFrozenProfile() async throws {
        try await withFixture { fixture in
            var callback: (@Sendable (String?) -> Void)?
            var factoryCalls = 0
            var capturedTemperature: Float?
            var capturedTopP: Float?
            var capturedMaxTokens: Int32?
            var capturedSystem = ""
            fixture.manager.localLLMDriverOverride = { path, system, _, topP, temperature, maxTokens in
                #expect(path == fixture.modelFileURL.path)
                factoryCalls += 1
                capturedSystem = system
                capturedTemperature = temperature
                capturedTopP = topP
                capturedMaxTokens = maxTokens
                return LocalLLMStreamDriver(setUpdate: { callback = $0 }, respond: { _ in
                    callback?("Original LOCAL Session answer")
                    callback?(nil)
                }, stop: {})
            }
            let (stream, request) = try await fixture.begin("Use the original LOCAL Session.")
            var text = ""
            for try await chunk in stream { text += chunk.content ?? "" }
            let session = try #require(fixture.owner.session)
            #expect(!session.isRunning && session.identity.conversationID == request.conversationID)
            let record = try fixture.record(request)
            let bindings = try HanlinAppAgentSessionOwner.historicalBindings(in: record)
            let binding = try #require(bindings.first)
            #expect(bindings.count == 1 && binding.session == session.identity)
            #expect(binding.reference.rowID == request.rowID && binding.reference.uiRunID == request.uiRunID)
            #expect(Set(record.entries.map(\.runID)) == [binding.canonicalRunID])
            #expect(record.agentProfileSnapshots?[binding.canonicalRunID] == fixture.profile)
            #expect(record.entries.contains { if case .text("Original LOCAL Session answer") = $0.payload { return true }; return false })
            #expect(text == "Original LOCAL Session answer")
            #expect(factoryCalls == 1 && fixture.transportCreations == 0)
            #expect(capturedSystem.contains(fixture.profile.instructions))
            #expect(capturedTemperature == 0 && capturedTopP == 0.25 && capturedMaxTokens == 79)
            #expect(try fixture.context.fetch(FetchDescriptor<ChatRecords>()).count == 1)
            #expect(try fixture.context.fetch(FetchDescriptor<ChatMessages>()).count == 1)
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func consecutiveSuccessfulLocalSendsUseCurrentAdmissionAndCanonicalHistory() async throws {
        try await withFixture { fixture in
            var factoryCalls = 0
            var prompts: [String] = []
            let expectedPath = fixture.modelFileURL.path
            fixture.manager.localLLMDriverOverride = { path, _, _, _, _, _ in
                #expect(path == expectedPath)
                factoryCalls += 1
                let answer = "Original LOCAL answer \(factoryCalls)"
                var callback: (@Sendable (String?) -> Void)?
                return LocalLLMStreamDriver(setUpdate: { callback = $0 }, respond: { prompt in
                    prompts.append(prompt)
                    callback?(answer)
                    callback?(nil)
                }, stop: {})
            }
            let (firstStream, firstRequest) = try await fixture.begin("First successful LOCAL turn.")
            var firstOutput = ""
            for try await chunk in firstStream { firstOutput += chunk.content ?? "" }
            let firstSession = try #require(fixture.owner.session)
            #expect(!firstSession.isRunning)
            let firstRecord = try fixture.record(firstRequest)
            let firstBinding = try #require(HanlinAppAgentSessionOwner.historicalBindings(in: firstRecord).first)
            #expect(firstOutput == "Original LOCAL answer 1" && factoryCalls == 1)

            // Ordinary successful completion must be sufficient. No cancellation,
            // invalidation, manager replacement or configuration change occurs here.
            let (secondStream, secondRequest) = try await fixture.begin("Second successful LOCAL turn.")
            var secondOutput = ""
            for try await chunk in secondStream { secondOutput += chunk.content ?? "" }
            let secondSession = try #require(fixture.owner.session)
            let record = try fixture.record(secondRequest)
            let bindings = try HanlinAppAgentSessionOwner.historicalBindings(in: record)
            let retainedFirst = try #require(bindings.first { $0.reference.rowID == firstRequest.rowID })
            let second = try #require(bindings.first { $0.reference.rowID == secondRequest.rowID })
            #expect(factoryCalls == 2 && fixture.transportCreations == 0)
            #expect(prompts == ["First successful LOCAL turn.", "Second successful LOCAL turn."])
            #expect(secondOutput == "Original LOCAL answer 2" && !secondSession.isRunning)
            #expect(bindings.count == 2 && retainedFirst.canonicalRunID == firstBinding.canonicalRunID)
            #expect(second.canonicalRunID != firstBinding.canonicalRunID)
            #expect(second.session == secondSession.identity && second.reference.uiRunID == secondRequest.uiRunID)
            #expect(firstSession.identity.conversationID == secondSession.identity.conversationID)
            #expect(firstRequest.conversationID == secondRequest.conversationID)
            #expect(firstSession.isInvalidated)
            #expect(record.agentProfileSnapshots?[firstBinding.canonicalRunID] == fixture.profile)
            #expect(record.agentProfileSnapshots?[second.canonicalRunID] == fixture.profile)
            #expect(record.entries.contains { if case .text("Original LOCAL answer 1") = $0.payload { return true }; return false })
            #expect(record.entries.contains { if case .text("Original LOCAL answer 2") = $0.payload { return true }; return false })
            #expect(try fixture.context.fetch(FetchDescriptor<ChatRecords>()).count == 1)
            #expect(try fixture.context.fetch(FetchDescriptor<ChatMessages>()).count == 2)
        }
    }

    @Test(.timeLimit(.minutes(1)))
    func localStopJoinsOriginalDriverAndNextRunKeepsCanonicalHistory() async throws {
        try await withFixture { fixture in
            let driver = LocalAgentHeldDriver()
            fixture.manager.localLLMDriverOverride = { _, _, _, _, _, _ in driver.makeDriver() }
            let cleanup = Task { @MainActor in
                do { try await Task.sleep(for: .seconds(5)) } catch { return }
                driver.emergencyCleanup()
            }
            defer { cleanup.cancel(); driver.release() }
            let (stream, firstRequest) = try await fixture.begin("Hold the original LOCAL driver.")
            let (firstTokens, firstTokenSignal) = AsyncStream.makeStream(of: String.self)
            var firstOutput = ""
            let consumer = Task { @MainActor in
                defer { firstTokenSignal.finish() }
                do {
                    for try await chunk in stream {
                        if let text = chunk.content, !text.isEmpty {
                            firstOutput += text
                            firstTokenSignal.yield(text)
                        }
                    }
                } catch {
                    // The original cancellation may end or throw. Receipt identity,
                    // actual provider join and rejected late output are the oracles.
                }
            }
            var tokenIterator = firstTokens.makeAsyncIterator()
            #expect(await tokenIterator.next() == "Visible before Stop")
            await driver.entered.wait()
            let originalSession = try #require(fixture.owner.session)
            let originalRun = try #require(originalSession.currentRunID)
            fixture.manager.cancelCurrentRequest()
            let drainStarted = LocalAgentFixtureSignal()
            var drained = false
            let drain = Task { @MainActor in
                drainStarted.signal()
                try await fixture.owner.invalidateAndDrain()
                drained = true
            }
            await drainStarted.wait()
            await driver.stopped.wait()
            #expect(driver.stopCount >= 1 && !driver.returned && !drained)
            driver.release()
            try await drain.value
            await consumer.value
            #expect(drained && driver.returned && !driver.emergencyCleanupFired)
            #expect(!originalSession.isRunning && !firstOutput.contains("Cancelled leak token"))

            var nextCallback: (@Sendable (String?) -> Void)?
            fixture.manager.localLLMDriverOverride = { _, _, _, _, _, _ in
                LocalLLMStreamDriver(setUpdate: { nextCallback = $0 }, respond: { _ in
                    nextCallback?("Clean next LOCAL run")
                    nextCallback?(nil)
                }, stop: {})
            }
            let (next, nextRequest) = try await fixture.begin("Start a clean next LOCAL run.")
            var nextOutput = ""
            for try await chunk in next { nextOutput += chunk.content ?? "" }
            let record = try fixture.record(nextRequest)
            let bindings = try HanlinAppAgentSessionOwner.historicalBindings(in: record)
            let first = try #require(bindings.first { $0.reference.rowID == firstRequest.rowID })
            let second = try #require(bindings.first { $0.reference.rowID == nextRequest.rowID })
            #expect(bindings.count == 2 && first.canonicalRunID == originalRun)
            #expect(second.canonicalRunID != originalRun && second.reference.uiRunID == nextRequest.uiRunID)
            #expect(first.session.conversationID == second.session.conversationID)
            #expect(record.agentProfileSnapshots?[originalRun] == fixture.profile)
            #expect(record.agentProfileSnapshots?[second.canonicalRunID] == fixture.profile)
            #expect(!record.entries.contains { if case .text(let value) = $0.payload { return value.contains("Cancelled leak token") }; return false })
            #expect(nextOutput == "Clean next LOCAL run" && fixture.transportCreations == 0)
            #expect(try fixture.context.fetch(FetchDescriptor<ChatRecords>()).count == 1)
        }
    }
}
