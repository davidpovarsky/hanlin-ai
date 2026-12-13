import AISDKProvider
import AISDKProviderUtils
import Foundation
import HanlinAgentCore
import HanlinChatCore
import HanlinHostContracts
import HanlinPlatformContracts
import Testing
@testable import AI_Hanlin

@MainActor
@Suite("Original chat catalog publication", .serialized)
struct HanlinNativeCatalogPublicationTests {
    private actor RequestBody {
        private(set) var data: Data?
        func capture(_ body: Data?) { data = body }
    }

    // Use the production registrations, decorators and host catalog. The installed
    // set varies by runtime and settings, so compare aliases instead of a fixed count.
    @Test(arguments: ["OPENROUTER", "CUSTOM_TEST"])
    func assembledCatalogReachesProviderTransport(company: String) async throws {
        NativeToolCatalog.shared.ensureBuiltinsRegistered()
        let prepared = try await AssistantToolBridge.prepare(
            scope: .nativeOnly, legacySources: LegacyToolCanonicalAdapter.sources())
        let session = AssistantCapabilitySession(chatID: UUID().uuidString, isTemporaryChat: false)
        let adapter = HanlinAISDKToolAdapter(session: session, preparedTools: prepared,
            progressSummaryRequired: true, supportsReportProgress: true)
        let namespace = try HanlinConversationNamespace(app: "hanlin", account: "test",
            workspace: "swiftdata", space: "test")
        let context = HanlinHostContext(namespace: namespace, sceneID: UUID(), generation: UUID())
        let projection = try HanlinOriginalToolCatalog.make(source: adapter, context: context)
        let aliases = projection.catalog.tools.map { $0.route.alias }.sorted()
        let canonical = Set(prepared.authority.schemasByAlias.keys)
        #expect(canonical.isSubset(of: Set(aliases)))
        #expect(Set(["apple_media", "apple_photos", "quick_calculate", LoadSkillTool.toolName,
                     ToolSearchTool.toolName, ToolSchemaDecorator.reportProgressName]).isSubset(of: Set(aliases)))
        print("Hanlin publication \(company) prepared=\(canonical.count) published=\(aliases.count)")

        // Exercise the same exact projection gate as HanlinAgentSession before
        // asking the actual provider adapter to serialize every decorated tool.
        for tool in projection.catalog.tools {
            let alias = tool.route.alias
            let original = try #require(tool.originalInputSchemaJSON)
            do {
                let accepted = try HanlinHostSchemaValidation.providerSchema(original)
                #expect(accepted == projection.definitions[alias]?.inputSchemaData)
            } catch {
                Issue.record("Rejected original tool \(alias): \(error)")
                throw error
            }
        }

        // Only the HTTP transport is local. No account, permission prompt or
        // tool execution is needed to inspect the actual outgoing request.
        let body = RequestBody()
        let fetch: FetchFunction = { request in
            await body.capture(request.httpBody)
            let stream = AsyncThrowingStream<Data, Error> { continuation in
                let event = #"{"id":"reply","choices":[{"index":0,"delta":{"content":"ok"},"finish_reason":"stop"}]}"#
                continuation.yield(Data("data: \(event)\n\ndata: [DONE]\n\n".utf8))
                continuation.finish()
            }
            let response = HTTPURLResponse(url: request.url!, statusCode: 200,
                httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "text/event-stream"])!
            return FetchResponse(body: .stream(stream), urlResponse: response)
        }
        let configuration = HanlinChatModelConfiguration(modelID: "test-model", company: company,
            apiType: "openai", endpoint: URL(string: "https://provider.invalid/v1/chat/completions")!,
            apiKey: "unused", supportsToolUse: true)
        let engine = try HanlinAISDKAgentEngine(configuration: configuration, fetch: fetch)
        let events = try await engine.stream(messages: [.init(role: .user, text: "Hello")],
            baseSystemPrompt: nil, tools: Array(projection.definitions.values),
            prepareStep: { HanlinAISDKStepPreparation(activeToolAliases: aliases) })
        var reply = ""
        for try await event in events {
            if case .textDelta(let text) = event { reply += text }
        }
        #expect(reply == "ok")
        let captured = await body.data
        let data = try #require(captured)
        let wire = try JSONDecoder().decode(WireRequest.self, from: data)
        #expect(wire.tools.map { $0.function.name }.sorted() == aliases)
        for tool in wire.tools {
            let definition = try #require(projection.definitions[tool.function.name])
            try HanlinHostSchemaValidation.requireSameValue(originalJSON: definition.inputSchemaData,
                projectedJSON: JSONEncoder().encode(tool.function.parameters))
        }
    }

    private struct WireRequest: Decodable {
        struct Tool: Decodable {
            struct Function: Decodable {
                let name: String
                let parameters: AISDKProvider.JSONValue
            }
            let function: Function
        }
        let tools: [Tool]
    }
}
