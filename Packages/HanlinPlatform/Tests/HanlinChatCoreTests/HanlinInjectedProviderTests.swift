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

    @Test("Included system and assistant images are rejected before provider capability lookup",
        arguments: ["system-url", "system-data", "assistant-url", "assistant-data"], [false, true])
    func nonTextSystemAndAssistantMessagesFailBeforeProvider(inputCase: String, mixed: Bool) async throws {
        let role: HanlinAISDKMessage.Role = inputCase.hasPrefix("system") ? .system : .assistant
        let image: HanlinAISDKMessagePart = inputCase.hasSuffix("url")
            ? .imageURL(URL(string: "https://example.invalid/unsupported-image.png")!, mediaType: "image/png")
            : .imageData(Data([0x01]), mediaType: "image/png")
        let parts: [HanlinAISDKMessagePart] = mixed
            ? [.text("Before the image"), image, .text("After the image")] : [image]
        let configuration = HanlinChatModelConfiguration(
            modelID: "message-role-fixture", company: "OPENAI",
            endpoint: URL(string: "https://api.openai.com/v1")!, apiKey: "fixture-never-sent")
        let spy = NativePreflightSpy()
        let engine = HanlinAISDKAgentEngine(
            configuration: configuration, model: .v3(NativePreflightModel(spy: spy)))
        let control = HanlinAISDKRunControl()
        var createdStream = false
        var validationMessage: String?
        var unexpectedError: (any Error)?
        do {
            let stream = try await engine.stream(
                messages: [.init(role: role, parts: parts), .init(role: .user, text: "Continue")],
                baseSystemPrompt: nil, tools: [], maxSteps: 1, runControl: control,
                prepareStep: { _ in .init(activeToolAliases: []) })
            createdStream = true
            for try await _ in stream { }
        } catch HanlinAISDKError.invalidConversation(let message) {
            validationMessage = message
        } catch {
            unexpectedError = error
        }
        await control.waitUntilFinished()
        #expect(!createdStream)
        #expect(validationMessage == (role == .system
            ? "System messages support only text." : "Assistant messages support only text."))
        #expect(unexpectedError == nil)
        #expect(await spy.capabilities == 0)
        #expect(await spy.executions == 0)
    }

    @Test("Original text, user image bytes and authoritative system exclusion reach the real provider seam",
        arguments: [false, true])
    func validUserImageAndSystemExclusionPreserveOriginalPrompt(excludeSystemImages: Bool) async throws {
        let image = Data(base64Encoded:
            "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=")!
        let systemParts: [HanlinAISDKMessagePart] = excludeSystemImages
            ? [.text("Excluded system text"),
               .imageURL(URL(string: "https://example.invalid/excluded-image.png")!, mediaType: "image/png"),
               .imageData(image, mediaType: "image/png")]
            : [.text("System first"), .text("System second")]
        let basePrompt = excludeSystemImages ? "Authoritative base prompt" : nil
        let configuration = HanlinChatModelConfiguration(
            modelID: "message-role-fixture", company: "OPENAI",
            endpoint: URL(string: "https://api.openai.com/v1")!, apiKey: "fixture-never-sent")
        let fixture = InitialMessagePromptFixture()
        let engine = HanlinAISDKAgentEngine(
            configuration: configuration, model: .v3(InitialMessagePromptModel(fixture: fixture)))
        let control = HanlinAISDKRunControl()
        let stream = try await engine.stream(messages: [
            .init(role: .system, parts: systemParts, cacheBreakpoint: true),
            .init(role: .assistant, parts: [.text("Assistant first"), .text("תשובה e\u{301}")],
                  cacheBreakpoint: true),
            .init(role: .user, parts: [.text("Inspect these exact bytes"),
                                      .imageData(image, mediaType: "image/png")],
                  cacheBreakpoint: true)
        ], baseSystemPrompt: basePrompt, tools: [], maxSteps: 1, runControl: control,
           prepareStep: { _ in .init(activeToolAliases: []) })
        var output = ""
        var finished = 0
        var unexpectedError: (any Error)?
        do {
            for try await event in stream {
                switch event {
                case .textDelta(let delta): output += delta
                case .finished: finished += 1
                default: break
                }
            }
        } catch {
            unexpectedError = error
        }
        await control.waitUntilFinished()
        let expected: LanguageModelV3Prompt = [
            .system(content: basePrompt ?? "System first\nSystem second", providerOptions: nil),
            .assistant(content: [.text(.init(text: "Assistant first\nתשובה e\u{301}"))],
                       providerOptions: nil),
            .user(content: [.text(.init(text: "Inspect these exact bytes")),
                            .file(.init(data: .data(image), mediaType: "image/png"))],
                  providerOptions: nil)
        ]
        #expect(await fixture.prompts == [expected])
        #expect(await fixture.providerCalls == 1)
        #expect(unexpectedError == nil)
        #expect(output == "Original message fixture")
        #expect(finished == 1)
    }

    private enum InitialMessageFixtureError: Error {
        case unexpectedProviderCall
    }

    private actor InitialMessagePromptFixture {
        private(set) var providerCalls = 0
        private(set) var prompts: [LanguageModelV3Prompt] = []
        func stream(prompt: LanguageModelV3Prompt) throws -> LanguageModelV3StreamResult {
            providerCalls += 1
            guard providerCalls == 1 else { throw InitialMessageFixtureError.unexpectedProviderCall }
            prompts.append(prompt)
            let parts: [LanguageModelV3StreamPart] = [
                .streamStart(warnings: []),
                .textStart(id: "message-text", providerMetadata: nil),
                .textDelta(id: "message-text", delta: "Original message fixture", providerMetadata: nil),
                .textEnd(id: "message-text", providerMetadata: nil),
                .finish(finishReason: .init(unified: .stop, raw: "stop"),
                        usage: .init(), providerMetadata: nil)
            ]
            return .init(stream: AsyncThrowingStream { continuation in
                for part in parts { continuation.yield(part) }
                continuation.finish()
            })
        }
    }

    private struct InitialMessagePromptModel: LanguageModelV3 {
        let fixture: InitialMessagePromptFixture
        let provider = "original-message-fixture", modelId = "message-role-fixture"
        var supportedUrls: [String: [NSRegularExpression]] { get async throws { [:] } }
        func doGenerate(options: LanguageModelV3CallOptions) async throws -> LanguageModelV3GenerateResult {
            throw InitialMessageFixtureError.unexpectedProviderCall
        }
        func doStream(options: LanguageModelV3CallOptions) async throws -> LanguageModelV3StreamResult {
            try await fixture.stream(prompt: options.prompt)
        }
    }
}
