import AISDKProvider
import AISDKProviderUtils
import Foundation
import SwiftAISDK
import Testing
@testable import HanlinChatCore

/// Controlled FetchFunction fixtures running the original provider SDK and
/// original Hanlin engine. No service account, live provider, or billing proof.
@Suite("Original SDK Gateway turn boundary", .timeLimit(.minutes(2)))
@MainActor
struct HanlinGatewayTurnTransportTests {
    private typealias Gateway = HanlinGatewayTurnTransport
    private enum FixtureFailure: Error { case unexpectedRequest }

    private actor Gate {
        var opened = false
        var waiters: [CheckedContinuation<Void, Never>] = []
        func wait() async {
            if opened { return }
            await withCheckedContinuation { waiters.append($0) }
        }
        func open() {
            opened = true
            let pending = waiters
            waiters.removeAll()
            for waiter in pending { waiter.resume() }
        }
    }

    private actor Fixture {
        let profile: String
        let mode: String
        let token: String
        var requests: [URLRequest] = []
        var authorizations = 0
        var catalogOverride: Data?
        var statusOverride: Data?

        init(profile: String = "messages", mode: String = "text", token: String = "scoped-account-a-fixture") {
            self.profile = profile
            self.mode = mode
            self.token = token
        }

        func authorize() -> String { authorizations += 1; return token }
        func replaceCatalog(_ data: Data) { catalogOverride = data }
        func replaceStatus(_ data: Data) { statusOverride = data }

        func fetch(_ request: URLRequest) throws -> FetchResponse {
            requests.append(request)
            guard let url = request.url else { throw FixtureFailure.unexpectedRequest }
            if url.path == "/ai/models" {
                return Self.response(url, body: try catalogOverride ?? Self.catalog(profile), contentType: "application/json")
            }
            if url.path.hasPrefix("/ai/requests/") {
                return Self.response(url, body: try statusOverride ?? Self.status(
                    id: String(url.path.dropFirst("/ai/requests/".count)), profile: profile),
                    contentType: "application/json")
            }
            guard request.httpMethod == "POST" else { throw FixtureFailure.unexpectedRequest }
            if mode == "connection-lost" { throw URLError(.networkConnectionLost) }
            if mode == "cancelled" { throw CancellationError() }
            if mode == "scope_required" || mode == "account_not_linked" {
                let body = try JSONSerialization.data(withJSONObject: ["error": mode])
                return Self.response(url, body: body, contentType: "application/json", status: 403)
            }
            if let code = Int(mode) {
                return Self.response(url, body: Data(#"{"error":"upstream_reconciliation_required"}"#.utf8),
                                     contentType: "application/json", status: code)
            }
            if mode == "redirect" {
                return Self.response(URL(string: "https://vendor.invalid/unapproved")!,
                    body: Data(), contentType: "text/event-stream")
            }
            let chunks: [String]
            switch (profile, mode) {
            case (_, "empty"): chunks = []
            case (_, "malformed"): chunks = ["data: invalid-json\n\n"]
            case ("messages", "whitespace"): chunks = ProviderResponseFixtures.anthropicTextChunks(text: " \n\t ")
            case ("messages", "reasoning"): chunks = ProviderResponseFixtures.anthropicThinkingAndToolUseChunks(
                thinking: "Only reasoning", signature: "fixture-signature", calls: [], stopReason: "end_turn")
            case ("messages", _): chunks = ProviderResponseFixtures.anthropicTextChunks(text: "A")
            case ("gemini", _): chunks = ProviderResponseFixtures.googleTextChunks(text: "A")
            default:
                chunks = [
                    "data: {\"type\":\"response.output_text.delta\",\"item_id\":\"item-1\",\"output_index\":0,\"content_index\":0,\"delta\":\"A\"}\n\n",
                    "data: {\"type\":\"response.completed\",\"response\":{\"id\":\"resp-1\",\"model\":\"fixture-openai-responses\",\"created_at\":1,\"output\":[],\"usage\":{\"input_tokens\":2,\"output_tokens\":1,\"total_tokens\":3}}}\n\n"
                ]
            }
            return Self.response(url, body: Data(chunks.joined().utf8), contentType: "text/event-stream")
        }

        nonisolated static func modelID(_ profile: String) -> String {
            switch profile {
            case "responses": "fixture-openai-responses"
            case "gemini": "fixture-google-gemini"
            default: "fixture-anthropic-messages"
            }
        }

        nonisolated static func catalog(_ profile: String) throws -> Data {
            let route = profile == "gemini" ? "/ai/gemini/stream" : "/ai/" + profile
            return try JSONSerialization.data(withJSONObject: [
                "mode": "synthetic-only",
                "data": [[
                    "id": modelID(profile), "streaming": true, "route": route, "protocol": profile,
                    "max_output": 128,
                    "capabilities": [
                        "qualification": "synthetic-only", "input_modalities": ["text"], "max_input_utf8_bytes": 512,
                        "client_tool_definitions": false, "hosted_tools": false, "cache_writes": false,
                        "multimodal": false, "reasoning_controls": false, "live_provider_verified": false,
                        "commercial_billing_enabled": false, "automatic_retry_after_ambiguous_dispatch": false,
                        "automatic_provider_fallback": false
                    ]
                ]]
            ])
        }

        nonisolated static func status(id: String, profile: String, state: String = "reserved",
                                      reasoning: Any = NSNull()) throws -> Data {
            try JSONSerialization.data(withJSONObject: [
                "mode": "synthetic-only", "id": id, "state": state,
                "pending_reason": state == "reserved" ? "awaiting_terminal_receipt" : NSNull(),
                "model": modelID(profile), "rate_revision": "synthetic-fixture-v1",
                "reserved_fixture_units": state == "reserved" ? 130 : 0, "used_fixture_units": 4,
                "illustrative_quote_nanos_usd": 130, "illustrative_cost_nanos_usd": 4,
                "usage": state == "settled" ? [
                    "input_tokens": 2, "output_tokens": 1, "cached_input_tokens": 0, "reasoning_tokens": reasoning
                ] : NSNull()
            ])
        }

        nonisolated static func response(_ url: URL, body: Data, contentType: String, status: Int = 200) -> FetchResponse {
            .init(body: .data(body), urlResponse: HTTPURLResponse(url: url, statusCode: status,
                httpVersion: "HTTP/1.1", headerFields: ["Content-Type": contentType])!)
        }
    }

    private static func service(_ fixture: Fixture) throws -> Gateway.Service {
        try .init(origin: URL(string: "https://gateway.invalid")!,
            authorization: { await fixture.authorize() }, fetch: { try await fixture.fetch($0) })
    }

    private static func turn(_ fixture: Fixture, id: String = "turn_original-123") async throws -> Gateway {
        let model = try #require(try await service(fixture).models().first)
        return try Gateway(model: model, requestID: id)
    }

    private static func configuration(_ profile: String = "messages",
                                      cache: HanlinPromptCachePolicy? = .noExplicitCaching,
                                      maxTokens: Int = 64) -> HanlinChatModelConfiguration {
        .init(modelID: Fixture.modelID(profile),
            company: profile == "gemini" ? "GOOGLE" : profile == "messages" ? "ANTHROPIC" : "OPENAI",
            apiType: profile == "responses" ? "openai-responses" : profile == "gemini" ? "gemini" : "anthropic",
            endpoint: URL(string: profile == "gemini"
                ? "https://vendor.invalid/v1beta?key=vendor-url-secret"
                : "https://vendor.invalid/v1")!,
            apiKey: "", maxTokens: maxTokens, promptCachePolicy: cache)
    }

    private static func body() -> Data {
        Data(#"{ "model":"fixture-anthropic-messages", "messages":[{"role":"user","content":[{"type":"text","text":"Q"}]}], "max_tokens":64, "stream":true }"#.utf8)
    }

    private static func vendorRequest(body: Data = body()) -> URLRequest {
        var request = URLRequest(url: URL(string: "https://vendor.invalid/v1/messages?api_key=vendor-url-secret")!)
        request.httpMethod = "POST"
        request.httpBody = body
        request.setValue("vendor-key", forHTTPHeaderField: "x-api-key")
        request.setValue("Bearer vendor-bearer", forHTTPHeaderField: "Authorization")
        request.setValue("vendor-cookie", forHTTPHeaderField: "Cookie")
        request.setValue("vendor-organization", forHTTPHeaderField: "OpenAI-Organization")
        return request
    }

    private static func collect(_ fixture: Fixture, turn: Gateway?,
                                configuration: HanlinChatModelConfiguration? = nil,
                                overload: Int = 3) async throws -> (String, (any Error)?) {
        let engine = try HanlinAISDKAgentEngine(configuration: configuration ?? Self.configuration(fixture.profile),
            fetch: { try await fixture.fetch($0) })
        let control = HanlinAISDKRunControl()
        let messages: [HanlinAISDKMessage] = [.init(role: .user, text: "Q")]
        var text = ""
        var failure: (any Error)?
        do {
            let stream: AsyncThrowingStream<HanlinAISDKStreamEvent, Error>
            switch overload {
            case 0:
                let prepare: @MainActor @Sendable () -> HanlinAISDKStepPreparation = { .init(activeToolAliases: []) }
                stream = try await engine.stream(messages: messages, baseSystemPrompt: nil, tools: [],
                    gatewayTransport: turn, prepareStep: prepare)
            case 1:
                let prepare: @MainActor @Sendable () async -> HanlinAISDKStepPreparation = { .init(activeToolAliases: []) }
                stream = try await engine.stream(messages: messages, baseSystemPrompt: nil, tools: [],
                    gatewayTransport: turn, prepareStep: prepare)
            case 2:
                let prepare: HanlinAISDKAgentEngine.StepPreparation = { _ in .init(activeToolAliases: []) }
                stream = try await engine.stream(messages: messages, baseSystemPrompt: nil, tools: [],
                    gatewayTransport: turn, prepareStep: prepare)
            default:
                stream = try await engine.stream(messages: messages, baseSystemPrompt: nil, tools: [],
                    gatewayTransport: turn, runControl: control, prepareStep: { _ in .init(activeToolAliases: []) })
            }
            for try await event in stream {
                if case .textDelta(let delta) = event { text += delta }
            }
        } catch { failure = error }
        if overload == 3 { await control.waitUntilFinished() }
        return (text, failure)
    }

    @Test func fixedHTTPSOriginAndCookieFreeOriginalSession() throws {
        for value in ["http://gateway.invalid", "https://user:password@gateway.invalid",
                      "https://gateway.invalid/api", "https://gateway.invalid?key=x", "https://gateway.invalid#x"] {
            #expect(throws: Gateway.Failure.invalidOrigin) {
                try Gateway.Service(origin: URL(string: value)!, authorization: { "fixture" })
            }
        }
        let configuration = Gateway.Service.sessionConfiguration()
        #expect(configuration.httpCookieStorage == nil)
        #expect(!configuration.httpShouldSetCookies)
        #expect(configuration.urlCredentialStorage == nil)
        #expect(configuration.urlCache == nil)
    }

    @Test func absentCatalogBodyFailsBeforeAnyGeneration() async throws {
        let service = try Gateway.Service(origin: URL(string: "https://gateway.invalid")!,
            authorization: { "scoped-fixture" }, fetch: { request in
                FetchResponse(body: .none, urlResponse: HTTPURLResponse(url: request.url!, statusCode: 200,
                    httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!)
            })
        await #expect(throws: Gateway.Failure.invalidServiceResponse) { try await service.models() }
    }

    @Test func sameRawIDAndExactBytesReplaceAllVendorAuthority() async throws {
        let fixture = Fixture()
        let turn = try await Self.turn(fixture, id: "request_A-9")
        let original = Self.vendorRequest()
        _ = try await turn.turnTransport().fetch(original)
        let request = try #require(await fixture.requests.last)
        #expect(request.url?.absoluteString == "https://gateway.invalid/ai/messages")
        #expect(request.httpBody == original.httpBody)
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer scoped-account-a-fixture")
        #expect(request.value(forHTTPHeaderField: "Idempotency-Key") == "request_A-9")
        #expect(request.allHTTPHeaderFields?.count == 4)
        #expect(request.value(forHTTPHeaderField: "x-api-key") == nil)
        #expect(request.value(forHTTPHeaderField: "Cookie") == nil)
        #expect(request.value(forHTTPHeaderField: "OpenAI-Organization") == nil)
        #expect(!request.httpShouldHandleCookies)
        #expect(turn.requiresStatusLookup)
    }

    @Test(arguments: ["responses", "messages", "gemini"])
    func originalNativeProtocolAndEngineReturnText(_ profile: String) async throws {
        let fixture = Fixture(profile: profile)
        let turn = try await Self.turn(fixture)
        let (text, failure) = try await Self.collect(fixture, turn: turn)
        #expect(failure == nil)
        #expect(text == "A")
        let posts = await fixture.requests.filter { $0.httpMethod == "POST" }
        #expect(posts.count == 1)
        let request = try #require(posts.first)
        #expect(request.url?.host == "gateway.invalid")
        #expect(request.url?.query == nil)
        #expect(request.value(forHTTPHeaderField: "Idempotency-Key") == turn.requestID)
        let object = try JSONDecoder().decode(JSONValue.self, from: #require(request.httpBody))
        if profile == "gemini", case .object(let fields) = object {
            #expect(fields["model"] == nil)
            #expect(fields["generationConfig"] == .object(["maxOutputTokens": .number(64)]))
        }
        #expect(turn.requiresStatusLookup)
    }

    @Test(arguments: [0, 1, 2, 3])
    func allOriginalStreamOverloadsCarryFundedPolicy(_ overload: Int) async throws {
        let fixture = Fixture(mode: "503")
        let turn = try await Self.turn(fixture)
        let (_, failure) = try await Self.collect(fixture, turn: turn, overload: overload)
        #expect(failure as? Gateway.Failure == .statusRequired(requestID: turn.requestID))
        #expect(await fixture.requests.filter { $0.httpMethod == "POST" }.count == 1)
        #expect(await fixture.authorizations == 2)
    }

    @Test(arguments: ["empty", "whitespace", "reasoning"])
    func originalNonEmptyReplayIsRejectedBeforeBearerAndBaseFetch(_ mode: String) async throws {
        let fixture = Fixture(mode: mode)
        let turn = try await Self.turn(fixture)
        let (_, failure) = try await Self.collect(fixture, turn: turn)
        #expect(failure as? Gateway.Failure == .statusRequired(requestID: turn.requestID))
        #expect(await fixture.requests.filter { $0.httpMethod == "POST" }.count == 1)
        #expect(await fixture.authorizations == 2)
        #expect(turn.requiresStatusLookup)
    }

    @Test func ordinaryEmptyProviderRetainsItsOriginalTwoAttempts() async throws {
        let fixture = Fixture(mode: "empty")
        let (_, failure) = try await Self.collect(fixture, turn: nil)
        #expect(failure != nil)
        #expect(await fixture.requests.count == 2)
        #expect(await fixture.authorizations == 0)
    }

    @Test func concurrentCopiesShareOneAtomicClaim() async throws {
        let fixture = Fixture()
        let turn = try await Self.turn(fixture)
        let request = Self.vendorRequest()
        let successes = await withTaskGroup(of: Int.self) { group in
            for _ in 0..<64 {
                let transport = turn.turnTransport()
                group.addTask {
                    do { _ = try await transport.fetch(request); return 1 }
                    catch {
                        #expect(error as? Gateway.Failure == .statusRequired(requestID: turn.requestID))
                        return 0
                    }
                }
            }
            var total = 0
            for await count in group { total += count }
            return total
        }
        #expect(successes == 1)
        #expect(await fixture.requests.filter { $0.httpMethod == "POST" }.count == 1)
        #expect(await fixture.authorizations == 2)
    }

    @Test func originalEntryRejectsFallbackAndOrdinaryTransportBeforeAuthorization() async throws {
        let fixture = Fixture()
        let turn = try await Self.turn(fixture)
        let engine = try HanlinAISDKAgentEngine(configuration: Self.configuration(), fetch: { try await fixture.fetch($0) })
        let fallback: HanlinAISDKFallbackResolver = { _ in throw FixtureFailure.unexpectedRequest }
        for overload in 0..<4 {
            for hasOrdinary in [false, true] {
                let ordinary = hasOrdinary ? HanlinAISDKTurnTransport(fetch: { try await fixture.fetch($0) }) : nil
                do {
                    switch overload {
                    case 0:
                        let prepare: @MainActor @Sendable () -> HanlinAISDKStepPreparation = { .init(activeToolAliases: []) }
                        _ = try await engine.stream(messages: [.init(role: .user, text: "Q")],
                            baseSystemPrompt: nil, tools: [], transport: ordinary, gatewayTransport: turn,
                            fallback: hasOrdinary ? nil : fallback, prepareStep: prepare)
                    case 1:
                        let prepare: @MainActor @Sendable () async -> HanlinAISDKStepPreparation = { .init(activeToolAliases: []) }
                        _ = try await engine.stream(messages: [.init(role: .user, text: "Q")],
                            baseSystemPrompt: nil, tools: [], transport: ordinary, gatewayTransport: turn,
                            fallback: hasOrdinary ? nil : fallback, prepareStep: prepare)
                    case 2:
                        let prepare: HanlinAISDKAgentEngine.StepPreparation = { _ in .init(activeToolAliases: []) }
                        _ = try await engine.stream(messages: [.init(role: .user, text: "Q")],
                            baseSystemPrompt: nil, tools: [], transport: ordinary, gatewayTransport: turn,
                            fallback: hasOrdinary ? nil : fallback, prepareStep: prepare)
                    default:
                        _ = try await engine.stream(messages: [.init(role: .user, text: "Q")],
                            baseSystemPrompt: nil, tools: [], transport: ordinary, gatewayTransport: turn,
                            runControl: HanlinAISDKRunControl(), fallback: hasOrdinary ? nil : fallback,
                            prepareStep: { _ in .init(activeToolAliases: []) })
                    }
                    Issue.record("Conflicting funded entry was accepted")
                } catch {
                    #expect(error as? Gateway.Failure == .conflictingTransportOrFallback)
                }
            }
        }
        #expect(await fixture.requests.count == 1)
        #expect(await fixture.authorizations == 1)
        #expect(!turn.requiresStatusLookup)
    }

    @Test func cacheDefaultAndOversizedOutputFailBeforeDispatch() async throws {
        for configuration in [Self.configuration(cache: nil), Self.configuration(maxTokens: 2048)] {
            let fixture = Fixture()
            let turn = try await Self.turn(fixture)
            let (_, failure) = try await Self.collect(fixture, turn: turn, configuration: configuration)
            #expect(failure as? Gateway.Failure == .unsupportedRequest)
            #expect(await fixture.requests.count == 1)
            #expect(await fixture.authorizations == 1)
            #expect(!turn.requiresStatusLookup)
        }
    }

    @Test func unsupportedNativeFieldsRemainUnchangedAndUnsent() async throws {
        let fixture = Fixture()
        let turn = try await Self.turn(fixture)
        var value = try #require(try JSONSerialization.jsonObject(with: Self.body()) as? [String: Any])
        value["cache_control"] = ["type": "ephemeral"]
        let raw = try JSONSerialization.data(withJSONObject: value)
        await #expect(throws: Gateway.Failure.unsupportedRequest) {
            _ = try await turn.turnTransport().fetch(Self.vendorRequest(body: raw))
        }
        #expect(await fixture.requests.count == 1)
        #expect(await fixture.authorizations == 1)
        #expect(!turn.requiresStatusLookup)
    }

    @Test(arguments: ["401", "403", "402", "409", "502", "connection-lost", "redirect"])
    func errorsKeepTheSameIDAndCannotRearm(_ mode: String) async throws {
        let fixture = Fixture(mode: mode)
        let turn = try await Self.turn(fixture)
        do { _ = try await turn.turnTransport().fetch(Self.vendorRequest()); Issue.record("Expected failure") }
        catch {
            let expected: Gateway.Failure
            switch mode {
            case "401": expected = .authenticationRequired
            case "403": expected = .permissionRequired
            case "402": expected = .quotaUnavailable
            default: expected = .statusRequired(requestID: turn.requestID)
            }
            #expect(error as? Gateway.Failure == expected)
        }
        await #expect(throws: Gateway.Failure.statusRequired(requestID: turn.requestID)) {
            _ = try await turn.turnTransport().fetch(Self.vendorRequest())
        }
        #expect(await fixture.requests.filter { $0.httpMethod == "POST" }.count == 1)
        #expect(await fixture.authorizations == 2)
        #expect(turn.requiresStatusLookup)
    }

    @Test(arguments: ["scope_required", "account_not_linked"])
    func originalServiceCodeIdentifiesConsentOrScopeRepair(_ mode: String) async throws {
        let fixture = Fixture(mode: mode)
        let turn = try await Self.turn(fixture)
        let expected: Gateway.Failure = mode == "scope_required" ? .scopeRequired : .accountNotLinked
        await #expect(throws: expected) { _ = try await turn.turnTransport().fetch(Self.vendorRequest()) }
        #expect(turn.requiresStatusLookup)
        #expect(await fixture.requests.filter { $0.httpMethod == "POST" }.count == 1)
    }

    @Test func malformedOriginalStreamRetainsStatusRequirement() async throws {
        let fixture = Fixture(mode: "malformed")
        let turn = try await Self.turn(fixture)
        let (_, failure) = try await Self.collect(fixture, turn: turn)
        #expect(failure != nil)
        #expect(turn.requiresStatusLookup)
        #expect(await fixture.requests.filter { $0.httpMethod == "POST" }.count == 1)
        let status = try await turn.status()
        #expect(status.id == turn.requestID && status.state == .reserved)
        #expect(status.usage == nil)
    }

    @Test func cancellationDuringAuthorizationNeverRearmsOrDispatches() async throws {
        let fixture = Fixture()
        let entered = Gate()
        let release = Gate()
        let service = try Gateway.Service(origin: URL(string: "https://gateway.invalid")!, authorization: {
            let token = await fixture.authorize()
            if await fixture.authorizations == 2 {
                await entered.open()
                await release.wait()
            }
            return token
        }, fetch: { try await fixture.fetch($0) })
        let model = try #require(try await service.models().first)
        let turn = try Gateway(model: model, requestID: "cancel-original")
        let request = Self.vendorRequest()
        let task = Task { try await turn.turnTransport().fetch(request) }
        await entered.wait()
        task.cancel()
        await release.open()
        do { _ = try await task.value; Issue.record("Cancelled authorization returned success") }
        catch { #expect(error is CancellationError) }
        #expect(turn.requiresStatusLookup)
        await #expect(throws: Gateway.Failure.statusRequired(requestID: turn.requestID)) {
            _ = try await turn.turnTransport().fetch(request)
        }
        #expect(await fixture.requests.count == 1)
        #expect(await fixture.authorizations == 2)
    }

    @Test func originalEngineCancellationStaysRecognizable() async throws {
        let fixture = Fixture(mode: "cancelled")
        let turn = try await Self.turn(fixture)
        let engine = try HanlinAISDKAgentEngine(configuration: Self.configuration(),
            fetch: { try await fixture.fetch($0) })
        let control = HanlinAISDKRunControl()
        var cancelledEvents = 0
        var completed = false
        var text = ""
        do {
            let stream = try await engine.stream(messages: [.init(role: .user, text: "Q")],
                baseSystemPrompt: nil, tools: [], gatewayTransport: turn, runControl: control,
                prepareStep: { _ in .init(activeToolAliases: []) })
            for try await event in stream {
                switch event {
                case .cancelled: cancelledEvents += 1
                case .finished: completed = true
                case .textDelta(let delta): text += delta
                default: break
                }
            }
        } catch HanlinChatError.cancelled {
            // The original outer catch may also throw; the SDK abort path
            // emits the same cancellation event and finishes without a throw.
        } catch {
            Issue.record("Cancellation was replaced by another failure: \(error)")
        }
        await control.waitUntilFinished()
        #expect(cancelledEvents == 1)
        #expect(!completed && text.isEmpty)
        #expect(turn.requiresStatusLookup)
        #expect(await fixture.requests.filter { $0.httpMethod == "POST" }.count == 1)
        #expect(await fixture.authorizations == 2)
    }

    @Test func statusAndCatalogReadsNeverClaimOrResetGeneration() async throws {
        let fixture = Fixture()
        let turn = try await Self.turn(fixture)
        let pending = try await turn.status()
        #expect(pending.state == .reserved && pending.pendingReason == "awaiting_terminal_receipt")
        #expect(!turn.requiresStatusLookup)
        _ = try await turn.turnTransport().fetch(Self.vendorRequest())
        await fixture.replaceStatus(try Fixture.status(id: turn.requestID, profile: "messages", state: "settled"))
        let settled = try await turn.status()
        #expect(settled.state == .settled && settled.usage?.reasoningTokens == nil)
        #expect(turn.requiresStatusLookup)
        await #expect(throws: Gateway.Failure.statusRequired(requestID: turn.requestID)) {
            _ = try await turn.turnTransport().fetch(Self.vendorRequest())
        }
        #expect(await fixture.requests.filter { $0.httpMethod == "POST" }.count == 1)
        let statusRequests = await fixture.requests.filter { $0.url?.path.hasPrefix("/ai/requests/") == true }
        #expect(statusRequests.count == 2)
        #expect(statusRequests.allSatisfy { $0.url?.path == "/ai/requests/" + turn.requestID })
        #expect(statusRequests.allSatisfy { $0.value(forHTTPHeaderField: "Idempotency-Key") == nil })
    }

    @Test func statusRejectsDifferentIdentityAndPreservesExplicitZeroReasoning() async throws {
        let fixture = Fixture()
        let turn = try await Self.turn(fixture)
        await fixture.replaceStatus(try Fixture.status(id: "another-request", profile: "messages", state: "settled"))
        await #expect(throws: Gateway.Failure.invalidServiceResponse) { try await turn.status() }
        await fixture.replaceStatus(try Fixture.status(id: turn.requestID, profile: "messages", state: "settled", reasoning: 0))
        #expect(try await turn.status().usage?.reasoningTokens == 0)
    }

    @Test func modelsRetainTheirOriginalAccountService() async throws {
        let first = Fixture(token: "account-a")
        let second = Fixture(token: "account-b")
        let firstTurn = try await Self.turn(first, id: "same-id")
        let secondTurn = try await Self.turn(second, id: "same-id")
        _ = try await firstTurn.turnTransport().fetch(Self.vendorRequest())
        _ = try await secondTurn.turnTransport().fetch(Self.vendorRequest())
        _ = try await firstTurn.status()
        _ = try await secondTurn.status()
        #expect(await first.requests.allSatisfy { $0.value(forHTTPHeaderField: "Authorization") == "Bearer account-a" })
        #expect(await second.requests.allSatisfy { $0.value(forHTTPHeaderField: "Authorization") == "Bearer account-b" })
    }

    @Test func invalidRawIDsFailAndUnqualifiedCatalogEntriesStayUnavailable() async throws {
        let fixture = Fixture()
        let service = try Self.service(fixture)
        let model = try #require(try await service.models().first)
        for id in ["", "gateway:original", "a/b", "with space", "עברית", String(repeating: "a", count: 97)] {
            #expect(throws: Gateway.Failure.invalidRequestID) { try Gateway(model: model, requestID: id) }
        }
        var catalog = try #require(try JSONSerialization.jsonObject(with: Fixture.catalog("messages")) as? [String: Any])
        var data = try #require(catalog["data"] as? [[String: Any]])
        data[0]["route"] = "https://vendor.invalid/messages"
        catalog["data"] = data
        await fixture.replaceCatalog(try JSONSerialization.data(withJSONObject: catalog))
        let unqualified = try #require(try await service.models().first)
        #expect(!unqualified.isQualifiedTextModel)
        #expect(throws: Gateway.Failure.unqualifiedModel) { try Gateway(model: unqualified, requestID: "valid") }
        #expect(await fixture.requests.allSatisfy { $0.httpMethod == "GET" })
    }
}
