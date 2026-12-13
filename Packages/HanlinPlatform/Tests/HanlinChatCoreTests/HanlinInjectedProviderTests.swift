import AISDKProvider
import Foundation
import HanlinChatCore
import Testing

private actor NativePreflightSpy {
    var capabilities = 0
    var executions = 0
    func capabilityQueried() { capabilities += 1 }
    func executed() { executions += 1 }
}
private struct NativePreflightModel: LanguageModelV3 {
    let provider = "fixture-native"
    let modelId = "fixture-native"
    let spy: NativePreflightSpy
    var supportedUrls: [String: [NSRegularExpression]] {
        get async throws { await spy.capabilityQueried(); return [:] }
    }
    func doGenerate(options: LanguageModelV3CallOptions) async throws -> LanguageModelV3GenerateResult {
        await spy.executed(); throw HanlinAISDKError.nativeUnsupportedContent
    }
    func doStream(options: LanguageModelV3CallOptions) async throws -> LanguageModelV3StreamResult {
        await spy.executed(); throw HanlinAISDKError.nativeUnsupportedContent
    }
}

@Suite struct HanlinInjectedProviderTests {

    @Test("CoreAI's exact native API preserves current and legacy provider identities",
        arguments: ["COREAI", "APPLE"])
    func coreAILocalDescriptorRequiresOriginalNativeInjection(company: String) throws {
        let configuration = HanlinChatModelConfiguration(
            modelID: "coreai-selected-model", company: company, apiType: "coreai-local",
            endpoint: URL(filePath: "/models/selected-coreai-export"), apiKey: "")
        let descriptor = HanlinAISDKProviderFactory.descriptor(for: configuration)
        #expect(descriptor.kind == .appleOnDevice)
        #expect(descriptor.modelID == configuration.baseModelID)
        #expect(descriptor.baseURL.isFileURL)
        do {
            _ = try HanlinAISDKAgentEngine(configuration: configuration)
            Issue.record("The CoreAI native API must require the original injected native adapter.")
        } catch HanlinAISDKError.nativeProviderInjectionRequired { }
    }

    @Test("A CoreAI company label without the exact native API does not claim a native adapter")
    func coreAICompanyWithoutNativeAPIKeepsExplicitRemoteDialect() {
        let configuration = HanlinChatModelConfiguration(
            modelID: "custom-remote-model", company: "COREAI", apiType: "coreai-local-remote",
            endpoint: URL(string: "https://example.invalid/v1")!, apiKey: "")
        #expect(HanlinAISDKProviderFactory.descriptor(for: configuration).kind == .openAICompatible)
        #expect(!HanlinAISDKProviderFactory.descriptor(for: configuration).baseURL.isFileURL)
    }

    @Test func nativeNonTextRejectedBeforeProviderCapabilityOrDownloadPath() async throws {
        let configuration = HanlinChatModelConfiguration(modelID: "apple-system-on-device", company: "APPLE", apiType: "apple-on-device", endpoint: URL(filePath: "/local"), apiKey: "")
        let spy = NativePreflightSpy()
        let engine = HanlinAISDKAgentEngine(configuration: configuration, model: .v3(NativePreflightModel(spy: spy)))
        // Current public message enum permits text, imageURL and imageData; no file/tool part exists.
        for part in [HanlinAISDKMessagePart.imageURL(URL(string: "https://example.invalid/private-image")!, mediaType: "image/png"), .imageData(Data([0x01]), mediaType: "image/png")] {
            for role in [HanlinAISDKMessage.Role.user, .assistant, .system] {
                do {
                    _ = try await engine.stream(messages: [.init(role: role, parts: [part])], baseSystemPrompt: nil, tools: [], prepareStep: { .init(activeToolAliases: []) })
                    Issue.record("Native non-text content reached the stream")
                } catch let error as HanlinAISDKError {
                    guard case .nativeUnsupportedContent = error else { Issue.record("Unexpected native error"); return }
                }
            }
        }
        #expect(await spy.capabilities == 0)
        #expect(await spy.executions == 0)
    }

    @Test func nativeDescriptorNeverSelectsNetworkProvider() throws {
        let configuration = HanlinChatModelConfiguration(modelID: "apple-system-on-device", company: "APPLE", apiType: "apple-on-device", endpoint: URL(filePath: "/local"), apiKey: "")
        #expect(HanlinAISDKProviderFactory.descriptor(for: configuration).kind == .appleOnDevice)
        #expect(HanlinAISDKProviderFactory.descriptor(for: configuration).baseURL.isFileURL)
        #expect(throws: HanlinAISDKError.self) { try HanlinAISDKAgentEngine(configuration: configuration) }
    }

    @Test func duplicateDefinitionsThrowBeforeDictionaryConstruction() async throws {
        let configuration = HanlinChatModelConfiguration(modelID: "fixture", company: "OPENAI", endpoint: URL(string: "https://api.openai.com/v1")!, apiKey: "fixture-never-sent")
        let engine = try HanlinAISDKAgentEngine(configuration: configuration)
        let definition = HanlinAISDKToolDefinition(name: "duplicate", description: "test", inputSchemaData: Data(#"{"type":"object"}"#.utf8)) { _, _ in .init(modelText: "Must never execute") }
        do {
            _ = try await engine.stream(messages: [.init(role: .user, text: "test")], baseSystemPrompt: nil, tools: [definition, definition], prepareStep: { .init(activeToolAliases: []) })
            Issue.record("Duplicate definitions did not throw")
        } catch let error as HanlinAISDKError {
            guard case .invalidToolSchema("duplicate") = error else { Issue.record("Unexpected SDK error"); return }
        }
    }

    @Test(arguments: ["missing", "wrong-type", "additional", "valid"], [false, true])
    func declaredToolSchemaPrecedesExecutionAndApproval(_ inputCase: String,
                                                        _ requiresApproval: Bool) async throws {
        let arguments: String
        switch inputCase {
        case "missing": arguments = "{}"
        case "wrong-type": arguments = #"{"query":false}"#
        case "additional": arguments = #"{"query":"valid","extra":"not declared"}"#
        default: arguments = #" { "query" : "  שלום e\u0301 " } "#
        }
        let fixture = ToolSchemaFixture(arguments: arguments)
        let configuration = HanlinChatModelConfiguration(
            modelID: "schema-fixture", company: "OPENAI",
            endpoint: URL(string: "https://example.invalid/v1")!, apiKey: "")
        let engine = HanlinAISDKAgentEngine(
            configuration: configuration, model: .v3(ToolSchemaModel(fixture: fixture)))
        let tool = HanlinAISDKToolDefinition(
            name: "schema_fixture", description: "Original schema admission fixture",
            inputSchemaData: Data(#"{"type":"object","properties":{"query":{"type":"string"}},"required":["query"],"additionalProperties":false}"#.utf8),
            execute: { _, _ in
                await fixture.recordLegacyExecution()
                return .init(modelText: "Unexpected legacy executor")
            },
            executeWithInputProvenance: { input, callID, provenance in
                await fixture.recordExecution(input, callID: callID, provenance: provenance)
                return .init(modelText: "Accepted declared input")
            },
            requiresApproval: requiresApproval)
        let control = HanlinAISDKRunControl()
        let stream = try await engine.stream(
            messages: [.init(role: .user, text: "Exercise the original tool schema boundary")],
            baseSystemPrompt: nil, tools: [tool], maxSteps: 1,
            requestApproval: { request in
                await fixture.recordApproval(request)
                throw ToolSchemaFixtureError.approvalBoundary
            },
            runControl: control,
            prepareStep: { _ in .init(activeToolAliases: ["schema_fixture"]) })
        var errorResults = 0
        var successResults = 0
        var finished = 0
        var stoppedAtApproval = false
        var unexpectedError: (any Error)?
        do {
            for try await event in stream {
                switch event {
                case .toolResult(let callID, let name, _, _, let isError):
                    #expect(callID == "schema-call")
                    #expect(name == "schema_fixture")
                    if isError { errorResults += 1 } else { successResults += 1 }
                case .finished: finished += 1
                default: break
                }
            }
        } catch ToolSchemaFixtureError.approvalBoundary {
            stoppedAtApproval = true
        } catch {
            unexpectedError = error
        }
        await control.waitUntilFinished()
        let executions = await fixture.executions
        let approvals = await fixture.approvals
        #expect(await fixture.providerCalls == 1)
        #expect(await fixture.legacyExecutions == 0)
        #expect(unexpectedError == nil)
        if inputCase == "valid" && requiresApproval {
            #expect(stoppedAtApproval)
            #expect(finished == 0)
            #expect(approvals.count == 1)
            #expect(approvals.first?.toolCallID == "schema-call")
            #expect(approvals.first?.toolName == "schema_fixture")
            #expect(approvals.first?.argumentsJSON == arguments)
            #expect(executions.isEmpty)
            #expect(errorResults == 0 && successResults == 0)
        } else {
            #expect(!stoppedAtApproval)
            #expect(finished == 1)
            #expect(approvals.isEmpty)
            let valid = inputCase == "valid"
            #expect(executions.count == (valid ? 1 : 0))
            #expect(errorResults == (valid ? 0 : 1))
            #expect(successResults == (valid ? 1 : 0))
            if let execution = executions.first {
                #expect(Array(execution.input.utf8) == Array(arguments.utf8))
                #expect(execution.callID == "schema-call")
                #expect(execution.provenance == .acceptedOriginal)
            }
        }
    }

    private enum ToolSchemaFixtureError: Error {
        case approvalBoundary
        case unexpectedProviderCall
    }

    private actor ToolSchemaFixture {
        struct Execution: Sendable {
            let input: String
            let callID: String
            let provenance: HanlinAISDKToolInputProvenance
        }
        let arguments: String
        private(set) var providerCalls = 0
        private(set) var legacyExecutions = 0
        private(set) var executions: [Execution] = []
        private(set) var approvals: [HanlinAISDKToolApprovalRequest] = []
        init(arguments: String) { self.arguments = arguments }
        func recordLegacyExecution() { legacyExecutions += 1 }
        func recordExecution(_ input: String, callID: String, provenance: HanlinAISDKToolInputProvenance) {
            executions.append(.init(input: input, callID: callID, provenance: provenance))
        }
        func recordApproval(_ request: HanlinAISDKToolApprovalRequest) { approvals.append(request) }
        func stream() throws -> LanguageModelV3StreamResult {
            providerCalls += 1
            guard providerCalls == 1 else { throw ToolSchemaFixtureError.unexpectedProviderCall }
            let parts: [LanguageModelV3StreamPart] = [
                .streamStart(warnings: []),
                .textStart(id: "schema-text", providerMetadata: nil),
                .textDelta(id: "schema-text", delta: "Original schema fixture", providerMetadata: nil),
                .textEnd(id: "schema-text", providerMetadata: nil),
                .toolCall(.init(toolCallId: "schema-call", toolName: "schema_fixture", input: arguments)),
                .finish(finishReason: .init(unified: .stop, raw: "stop"),
                        usage: .init(), providerMetadata: nil)
            ]
            return .init(stream: AsyncThrowingStream { continuation in
                for part in parts { continuation.yield(part) }
                continuation.finish()
            })
        }
    }

    private struct ToolSchemaModel: LanguageModelV3 {
        let fixture: ToolSchemaFixture
        let provider = "original-schema-fixture", modelId = "schema-fixture"
        var supportedUrls: [String: [NSRegularExpression]] { get async throws { [:] } }
        func doGenerate(options: LanguageModelV3CallOptions) async throws -> LanguageModelV3GenerateResult {
            throw ToolSchemaFixtureError.unexpectedProviderCall
        }
        func doStream(options: LanguageModelV3CallOptions) async throws -> LanguageModelV3StreamResult {
            try await fixture.stream()
        }
    }
}
