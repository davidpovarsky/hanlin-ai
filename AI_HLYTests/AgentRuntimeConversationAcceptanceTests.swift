import Foundation
import HanlinChatCore
import HanlinHostContracts
import HanlinPlatformContracts
import SwiftData
import Testing
@testable import AI_Hanlin

/// The direct APIManager fixtures use the same persisted conversation and response-row
/// identity as the production send path. Reusing this fixture preserves one scene and
/// conversation across cancellation, supersession and subsequent turns on that manager.
@MainActor
final class OriginalConversationRequestFixture {
    private let context: ModelContext
    private let conversation: ChatRecords
    private let conversationID: UUID
    private let sceneID = UUID()

    init(context: ModelContext) throws {
        self.context = context
        let conversationID = UUID()
        self.conversationID = conversationID
        conversation = ChatRecords(id: conversationID, name: "Original acceptance conversation", type: "chat")
        context.insert(conversation)
        try context.save()
    }

    var nativeOnlyScope: AssistantToolRequestScope {
        var scope = AssistantToolRequestScope.nativeOnly
        scope.chatID = conversationID
        return scope
    }

    func request(groupID: UUID, runID: UUID) throws -> HanlinAppAgentSessionOwner.Request {
        let assistant = ChatMessages(role: "assistant", text: "", groupID: groupID, record: conversation)
        context.insert(assistant)
        try context.save()
        _ = try HanlinAppConversationStore.requireOriginalConversation(context: context,
            conversation: conversation, conversationID: conversationID, temporary: false)
        let rowID = assistant.id
        let rows = try context.fetch(FetchDescriptor<ChatMessages>(predicate: #Predicate { $0.id == rowID }))
        try #require(rows.count == 1 && rows.first === assistant)
        try #require(assistant.record === conversation && assistant.groupID == groupID)
        return .init(conversation: conversation, conversationID: conversationID, sceneID: sceneID,
            rowID: rowID, uiRunID: runID, temporary: false, interaction: nil)
    }
}

@MainActor
final class OriginalConversationConsentParticipant {
    private struct ScriptedCall {
        let alias: String
        let arguments: Data
    }

    private let owner: HanlinAppAgentSessionOwner
    private let originalRequest: HanlinAppAgentSessionOwner.Request
    private let expectedCalls: [String: ScriptedCall]
    private let previous: ((HanlinAppToolConsent.Request, Bool?) -> Void)?
    private var observedRequestIDs = Set<UUID>()
    private var createdGrantIDs = Set<UUID>()
    private var installed = true

    init(owner: HanlinAppAgentSessionOwner,
         originalRequest: HanlinAppAgentSessionOwner.Request,
         responses: [String]) throws {
        self.owner = owner
        self.originalRequest = originalRequest
        expectedCalls = try Self.scriptedCalls(in: responses)
        let previous = owner.consent.onChange
        self.previous = previous
        owner.consent.onChange = { [weak self, previous] pending, allowed in
            // Keep the real owner's operation and approval presentation callbacks.
            previous?(pending, allowed)
            guard allowed == nil, let self, self.installed else { return }
            self.observedRequestIDs.insert(pending.id)
            Task { @MainActor [weak self] in self?.answer(pending) }
        }
    }

    private func answer(_ observed: HanlinAppToolConsent.Request) {
        guard installed, let pending = owner.consent.pending, pending.id == observed.id else { return }
        guard let expected = expectedCalls[pending.providerCallID],
              pending.providerApprovalID == nil,
              pending.tool == expected.alias,
              pending.originalArgumentsJSON == expected.arguments,
              owner.pendingApprovalRowID == originalRequest.rowID,
              let session = owner.session,
              session.identity.conversationID == originalRequest.conversationID,
              session.identity.context.sceneID == originalRequest.sceneID,
              owner.bindings.contains(where: {
                  $0.session == session.identity
                      && $0.reference.rowID == originalRequest.rowID
                      && $0.reference.uiRunID == originalRequest.uiRunID
                      && $0.canonicalRunID == pending.canonicalRunID
              }),
              let scope = pending.approvalScope, scope.isValid,
              scope.app == session.identity.context.namespace.app,
              scope.account == session.identity.context.namespace.account,
              scope.workspace == session.identity.context.namespace.workspace else {
            Issue.record("The original consent request did not match its scripted call and admitted conversation row.")
            owner.consent.answer(id: pending.id, allowed: false)
            return
        }

        let grants = HanlinToolApprovalStore.shared
        let before = grants.grants
        // remember() supersedes a same-permission grant when its manifest changes.
        // This fixture must preserve every pre-existing grant, including that case.
        guard !before.contains(where: {
            let old = $0.scope
            return old.app == scope.app && old.account == scope.account
                && old.workspace == scope.workspace && old.providerID == scope.providerID
                && old.toolID == scope.toolID
                && old.permissionFingerprint == scope.permissionFingerprint
                && old.manifestFingerprint != scope.manifestFingerprint
        }) else {
            Issue.record("The scripted consent would supersede a pre-existing grant.")
            owner.consent.answer(id: pending.id, allowed: false)
            return
        }

        let beforeIDs = Set(before.map(\.id))
        // The same entry point used by the shipping consent sheet performs the grant.
        owner.consent.answer(id: pending.id, allowed: true)
        createdGrantIDs.formUnion(grants.grants.filter {
            $0.scope == scope && !beforeIDs.contains($0.id)
        }.map(\.id))
    }

    func finish() {
        guard installed else { return }
        installed = false
        if let pending = owner.consent.pending, observedRequestIDs.contains(pending.id) {
            owner.consent.answer(id: pending.id, allowed: false)
        }
        owner.consent.onChange = previous
        let grants = HanlinToolApprovalStore.shared
        for id in createdGrantIDs where grants.grants.contains(where: { $0.id == id }) {
            #expect(grants.revoke(id: id), "The fixture must remove only the grant it created.")
        }
    }

    private static func scriptedCalls(in responses: [String]) throws -> [String: ScriptedCall] {
        var calls: [String: ScriptedCall] = [:]
        for response in responses {
            for line in response.split(whereSeparator: \.isNewline) where line.hasPrefix("data: ") {
                let raw = String(line.dropFirst(6))
                if raw == "[DONE]" { continue }
                let payload = try JSONSerialization.jsonObject(with: Data(raw.utf8))
                let object = try #require(payload as? [String: Any])
                let choices = try #require(object["choices"] as? [[String: Any]])
                for choice in choices {
                    guard let delta = choice["delta"] as? [String: Any] else { continue }
                    for call in delta["tool_calls"] as? [[String: Any]] ?? [] {
                        let id = try #require(call["id"] as? String)
                        let function = try #require(call["function"] as? [String: Any])
                        let alias = try #require(function["name"] as? String)
                        let arguments = try #require(function["arguments"] as? String)
                        try #require(!id.isEmpty && !alias.isEmpty && calls[id] == nil)
                        calls[id] = .init(alias: alias, arguments: Data(arguments.utf8))
                    }
                }
            }
        }
        return calls
    }
}

private final class ScriptedAgentURLProtocol: URLProtocol, @unchecked Sendable {
    private static let lock = NSLock()
    private nonisolated(unsafe) static var responses: [Data] = []
    private nonisolated(unsafe) static var capturedBodies: [Data] = []
    private nonisolated(unsafe) static var providerRequestID: String = "acceptance-request"

    static func configure(responses: [String], providerRequestID: String = "acceptance-request") {
        lock.lock()
        self.responses = responses.map { Data($0.utf8) }
        self.providerRequestID = providerRequestID
        capturedBodies = []
        lock.unlock()
    }

    static func bodies() -> [Data] {
        lock.lock()
        defer { lock.unlock() }
        return capturedBodies
    }

    override class func canInit(with request: URLRequest) -> Bool {
        request.url?.host == "agent.acceptance"
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        Self.lock.lock()
        Self.capturedBodies.append(Self.bodyData(from: request))
        let responseData = Self.responses.isEmpty ? nil : Self.responses.removeFirst()
        let reqID = Self.providerRequestID
        Self.lock.unlock()

        guard let responseData else {
            client?.urlProtocol(
                self,
                didFailWithError: URLError(.badServerResponse, userInfo: [
                    NSLocalizedDescriptionKey: "No scripted Agent response remains."
                ])
            )
            return
        }

        let response = HTTPURLResponse(
            url: request.url!,
            statusCode: 200,
            httpVersion: "HTTP/1.1",
            headerFields: [
                "Content-Type": "text/event-stream",
                "x-request-id": reqID
            ]
        )!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: responseData)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}

    private static func bodyData(from request: URLRequest) -> Data {
        if let body = request.httpBody { return body }
        guard let stream = request.httpBodyStream else { return Data() }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4_096)
        while true {
            let count = stream.read(&buffer, maxLength: buffer.count)
            guard count > 0 else { break }
            data.append(contentsOf: buffer.prefix(count))
        }
        return data
    }
}

private actor ControllableGate {
    static let shared = ControllableGate()

    private var isToolStarted: Bool = false
    private var isGateReleased: Bool = false

    func reset() {
        isToolStarted = false
        isGateReleased = false
    }

    func waitForToolStarted(timeoutSeconds: Double = 10) async {
        let deadline = Date().addingTimeInterval(timeoutSeconds)
        while Date() < deadline {
            if isToolStarted { break }
            try? await Task.sleep(nanoseconds: 50_000_000)
        }
    }

    func recordToolStarted() {
        isToolStarted = true
    }

    func hasStartedTool() -> Bool {
        isToolStarted
    }

    func waitForGate(timeoutSeconds: Double = 10) async {
        let deadline = Date().addingTimeInterval(timeoutSeconds)
        while Date() < deadline {
            if isGateReleased { break }
            try? await Task.sleep(nanoseconds: 50_000_000)
        }
    }

    func releaseGate() {
        isGateReleased = true
    }
}

private final class ControllableDelayedTool: NativeTool, @unchecked Sendable {
    let name = "controllable_delayed_tool"

    static func reset() async {
        await ControllableGate.shared.reset()
    }

    static func waitForToolStarted() async {
        await ControllableGate.shared.waitForToolStarted()
    }

    static func hasStartedTool() async -> Bool {
        await ControllableGate.shared.hasStartedTool()
    }

    static func releaseGate() async {
        await ControllableGate.shared.releaseGate()
    }

    var catalogEntry: NativeToolCatalogEntry {
        .init(
            name: name,
            title: "Controllable Delayed Tool",
            summary: "Gate-controlled delay for acceptance testing",
            categories: ["test"],
            keywords: ["delayed"],
            examples: [],
            systemImage: "clock",
            presentationProfile: .generic(toolName: name)
        )
    }

    func openAIToolSchema() -> [String: Any] {
        NativeToolSchema.function(
            name: name,
            description: "A tool that waits on a gate before completing.",
            parameters: NativeToolSchema.object(properties: [:])
        )
    }

    func execute(argumentsJSON: String, context: NativeToolExecutionContext) async -> NativeToolResult {
        await ControllableGate.shared.recordToolStarted()
        await ControllableGate.shared.waitForGate()

        return NativeToolResult(
            modelText: "delayed_tool_finished",
            userText: "Delayed tool finished",
            outcome: .succeeded
        )
    }
}

@MainActor
@Suite("Deterministic Agent Runtime Conversation Acceptance", .serialized)
struct AgentRuntimeConversationAcceptanceTests {
    private nonisolated(unsafe) static var lastRunDiagnostics: AgentDiagnosticsSession?

    private struct ConversationResult {
        var answer: String
        var events: [AgentEvent]
        var requests: [Data]
        var diagnostics: AgentDiagnosticsSession
        var localPythonAvailableAfterExecution: Bool?
    }

    @Test("Conversation A runs the complete runtime chain through the production loop")
    func successfulRuntimeChain() async throws {
        let result = try await runConversation(
            responses: [
                toolCall("a-python", "execute_local_python_code", ["source": "print(6 * 7)"]),
                toolCall("a-jsc", "execute_javascript_code", ["source": "6 * 7", "runtime": "jscore"]),
                toolCall("a-node", "execute_javascript_code", ["source": "console.log(6 * 7)", "runtime": "node"]),
                toolCall("a-ts", "execute_typescript_code", ["source": "const answer: number = 42; console.log(answer);", "compile_only": false]),
                toolCall("a-shell", "execute_shell_command", ["program": "ls", "arguments": []]),
                finalAnswer("AGENT_RUNTIME_CHAIN_COMPLETE")
            ]
        )

        #expect(result.answer.contains("AGENT_RUNTIME_CHAIN_COMPLETE"))
        #expect(result.requests.count == 6)
        #expect(result.diagnostics.isComplete)
        #expect(result.diagnostics.status == "completed")
        #expect(result.diagnostics.efficiency.toolCallCount == 5)
        #expect(result.diagnostics.efficiency.succeededToolCount == 5)
        #expect(result.diagnostics.efficiency.failedToolCount == 0)
        #expect(result.diagnostics.rounds.flatMap(\.toolCalls).allSatisfy { $0.canonicalLogicalToolID != nil })
        #expect(completedOutcomes(result.events).filter { $0 == .succeeded }.count == 5)
        #expect(requestContains(result.requests[1], "42"), "The Python result was not returned to the provider on the next round.")
    }

    @Test("Conversation B records one failed tool and recovers in the same completed run")
    func recoversAfterRejectedShellCall() async throws {
        let result = try await runConversation(
            responses: [
                toolCall("b-python", "execute_local_python_code", ["source": "print('ready')"]),
                toolCall("b-shell-invalid", "execute_shell_command", ["program": "echo", "arguments": ["not-approved"]]),
                toolCall("b-shell-repair", "execute_shell_command", ["program": "ls", "arguments": []]),
                finalAnswer("AGENT_RECOVERY_COMPLETE")
            ]
        )

        let calls = result.diagnostics.rounds.flatMap(\.toolCalls)
        #expect(result.answer.contains("AGENT_RECOVERY_COMPLETE"))
        #expect(result.diagnostics.status == "completed")
        #expect(calls.map(\.outcome) == [
            NativeToolExecutionOutcome.succeeded.rawValue,
            NativeToolExecutionOutcome.invalidArguments.rawValue,
            NativeToolExecutionOutcome.succeeded.rawValue
        ])
        #expect(result.diagnostics.efficiency.failedToolCount == 1)
        #expect(result.diagnostics.efficiency.invalidArgumentToolCount == 1)
        #expect(requestContains(result.requests[2], "echo") || requestContains(result.requests[2], "approved"))
    }

    @Test("Conversation C preserves every advertised runtime parameter")
    func runtimeParameters() async throws {
        let result = try await runConversation(
            responses: [
                toolCall("c-python", "execute_local_python_code", [
                    "source": "import sys; print(sys.argv[1])", "arguments": ["python-arg"], "timeout_seconds": 20
                ]),
                toolCall("c-jsc", "execute_javascript_code", [
                    "source": "arguments[0]", "runtime": "jscore", "arguments": ["jsc-arg"]
                ]),
                toolCall("c-node", "execute_javascript_code", [
                    "source": "console.log(process.argv.at(-1))", "runtime": "node", "arguments": ["node-arg"], "timeout_seconds": 20
                ]),
                toolCall("c-auto", "execute_javascript_code", [
                    "source": "console.log('auto-node')", "runtime": "auto", "timeout_seconds": 20
                ]),
                toolCall("c-ts-compile", "execute_typescript_code", [
                    "source": "const value: number = 42;", "file_name": "acceptance.ts", "compile_only": true
                ]),
                toolCall("c-ts-run", "execute_typescript_code", [
                    "source": "const value: number = 42; console.log(value);", "file_name": "acceptance-run.ts", "compile_only": false, "timeout_seconds": 20
                ]),
                toolCall("c-shell", "execute_shell_command", [
                    "program": "curl", "arguments": ["--version"], "allow_network": true
                ]),
                finalAnswer("AGENT_PARAMETERS_COMPLETE")
            ]
        )

        let calls = result.diagnostics.rounds.flatMap(\.toolCalls)
        #expect(result.answer.contains("AGENT_PARAMETERS_COMPLETE"))
        #expect(calls.count == 7)
        #expect(calls.allSatisfy { $0.outcome == NativeToolExecutionOutcome.succeeded.rawValue })
        #expect(calls.contains { Set($0.argumentKeys ?? []) == ["arguments", "source", "timeout_seconds"] })
        #expect(calls.contains { Set($0.argumentKeys ?? []).contains("file_name") })
        #expect(calls.contains { Set($0.argumentKeys ?? []).contains("allow_network") })
    }

    @Test("Malformed calls fail semantically and a later corrected call still completes")
    func malformedCallsRecover() async throws {
        let result = try await runConversation(
            responses: [
                toolCall("m-unknown", "runtime_alias_that_does_not_exist", [:]),
                toolCall("m-missing", "execute_local_python_code", [:]),
                toolCall("m-type", "execute_local_python_code", ["source": 42]),
                toolCall("m-extra", "execute_local_python_code", ["source": "print(1)", "mystery": true]),
                toolCall("m-enum", "execute_javascript_code", ["source": "1 + 1", "runtime": "browser"]),
                toolCall("m-timeout", "execute_typescript_code", ["source": "const x = 1", "timeout_seconds": 0]),
                toolCall("m-repair", "execute_javascript_code", ["source": "40 + 2", "runtime": "jscore"]),
                finalAnswer("AGENT_MALFORMED_RECOVERY_COMPLETE")
            ]
        )

        let calls = result.diagnostics.rounds.flatMap(\.toolCalls)
        #expect(result.answer.contains("AGENT_MALFORMED_RECOVERY_COMPLETE"))
        #expect(calls.count == 7)
        #expect(calls.prefix(6).allSatisfy { $0.outcome == NativeToolExecutionOutcome.invalidArguments.rawValue })
        #expect(calls.last?.outcome == NativeToolExecutionOutcome.succeeded.rawValue)
        #expect(result.diagnostics.efficiency.failedToolCount == 6)
        #expect(result.diagnostics.efficiency.invalidArgumentToolCount == 6)
    }

    @Test("Production code skill loads local python and completes in the same user turn without extra nudge")
    func productionCodeSkillLocalPythonCompletesSameUserTurn() async throws {
        let catalog = NativeToolCatalog.shared
        catalog.ensureBuiltinsRegistered()
        let pythonEntry = try #require(catalog.entry(named: "execute_local_python_code"))

        // execute_local_python_code permission ON before send
        catalog.setEnabled(true, for: pythonEntry)
        #expect(catalog.isEnabled(pythonEntry))

        // localPython initially OFF before send
        let availability = RuntimeAvailabilityStore.shared
        availability.setAvailable(false, for: .localPython)
        #expect(!availability.isAvailable(.localPython))

        let result = try await runConversation(
            responses: [
                toolCall("call-load-code", "load_skill", ["skill_id": "code"]),
                toolCall("call-exec-python", "execute_local_python_code", ["source": "print(6 * 7)"]),
                finalAnswer("42 / LOCAL_PYTHON_COMPLETE")
            ],
            overrideRuntimes: [.localPython: false]
        )

        // Round 0: load_skill/meta controls available; execute_local_python_code and execute_remote_python_code NOT exposed
        let round0Body = String(decoding: result.requests[0], as: UTF8.self)
        #expect(round0Body.contains("load_skill"))
        #expect(!round0Body.contains("execute_local_python_code"))
        #expect(!round0Body.contains("execute_remote_python_code"))

        // After load_skill (Round 1): execute_local_python_code exposed; execute_remote_python_code NOT exposed
        #expect(result.requests.count >= 2)
        let round1Body = String(decoding: result.requests[1], as: UTF8.self)
        #expect(round1Body.contains("execute_local_python_code"))
        #expect(!round1Body.contains("execute_remote_python_code"))

        // Local Python execution: exactly ONE call, call ID = call-exec-python, result = 42, runtime becomes ON
        let pythonCalls = result.diagnostics.rounds.flatMap(\.toolCalls).filter { $0.toolName == "execute_local_python_code" }
        #expect(pythonCalls.count == 1)
        let pyCall = try #require(pythonCalls.first)
        #expect(pyCall.callID == "call-exec-python")
        #expect(pyCall.status == "succeeded")
        #expect(pyCall.runtimeKind == RuntimeKind.localPython.rawValue || pyCall.canonicalLogicalToolID == "execute_local_python_code")
        #expect(result.localPythonAvailableAfterExecution == true)

        // Continuation (Round 2 request): assistant tool call contains call-exec-python; role=tool result contains call-exec-python and 42
        #expect(result.requests.count >= 3)
        let round2Body = String(decoding: result.requests[2], as: UTF8.self)
        #expect(round2Body.contains("role") && round2Body.contains("tool"))
        #expect(round2Body.contains("call-exec-python"))
        #expect(round2Body.contains("42"))

        // Terminal: final contains "42 / LOCAL_PYTHON_COMPLETE", same run, one user message, exactly one terminal completion, no mutations
        #expect(result.answer.contains("42") && result.answer.contains("LOCAL_PYTHON_COMPLETE"))
        #expect(result.diagnostics.status == "completed")
        #expect(result.diagnostics.isComplete)
        #expect(result.diagnostics.completedAt != nil)
        #expect(result.diagnostics.efficiency.failedToolCount == 0)
        #expect(result.diagnostics.efficiency.succeededToolCount == 2)
    }

    @Test("Production tool failure renders error card and recovers in same turn")
    func productionToolFailureRecoversAndAnswersSameTurn() async throws {
        let result = try await runConversation(
            responses: [
                toolCall("call-load-code", "load_skill", ["skill_id": "code"]),
                toolCall("call-invalid-1", "execute_shell_command", ["program": "not_an_approved_program_binary", "arguments": []]),
                toolCall("call-valid-2", "execute_local_python_code", ["source": "print(40 + 2)"]),
                finalAnswer("TOOL_RECOVERY_COMPLETE")
            ]
        )

        #expect(result.answer.contains("TOOL_RECOVERY_COMPLETE"))
        #expect(result.diagnostics.status == "completed")
        #expect(result.diagnostics.efficiency.failedToolCount == 1)
        #expect(result.diagnostics.efficiency.succeededToolCount == 2)

        let calls = result.diagnostics.rounds.flatMap(\.toolCalls)
        #expect(calls.count == 3)
        #expect(calls[0].toolName == "load_skill" && calls[0].status == "succeeded")
        #expect(calls[1].callID == "call-invalid-1")
        #expect(calls[1].resultPresentationSuppressed == false)
        #expect(calls[1].status != "succeeded")
        #expect(calls[2].callID == "call-valid-2" && calls[2].status == "succeeded")

        // Verify request 2 (continuation after invalid call) contains error info
        #expect(result.requests.count >= 4)
        let req2Text = String(decoding: result.requests[2], as: UTF8.self)
        #expect(req2Text.contains("call-invalid-1"))

        // Verify request 3 (continuation after valid call) contains 42 and call-valid-2
        let req3Text = String(decoding: result.requests[3], as: UTF8.self)
        #expect(req3Text.contains("42"))
        #expect(req3Text.contains("call-valid-2"))
    }

    @Test("Cancellation during agent run cancels coordinator and marks run cancelled")
    func cancelDuringAgentWorkStopsAllLaterToolExecution() async throws {
        await ControllableDelayedTool.reset()
        let delayedTool = ControllableDelayedTool()
        if NativeToolCatalog.shared.entry(named: delayedTool.name) == nil {
            NativeToolCatalog.shared.register(delayedTool)
        }
        if let entry = NativeToolCatalog.shared.entry(named: delayedTool.name) {
            NativeToolCatalog.shared.setEnabled(true, for: entry)
        }

        ScriptedAgentURLProtocol.configure(responses: [
            toolCall("del-1", "controllable_delayed_tool", [:]),
            finalAnswer("LATE_ANSWER_SHOULD_NOT_APPEAR")
        ])
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ScriptedAgentURLProtocol.self]

        let container = try makeContainer()
        let context = container.mainContext
        context.insert(AllModels(name: "acceptance-model", displayName: "Acceptance Model", position: 0, company: "ACCEPTANCE", supportsTextGen: true, supportsToolUse: true))
        context.insert(APIKeys(name: "Acceptance", company: "ACCEPTANCE", key: "acceptance-fixture-key", requestURL: "https://agent.acceptance/v1/chat/completions", apiType: .openAI))
        try context.save()

        let session = AssistantCapabilitySession()
        session.exposeTools(aliases: [delayedTool.name])

        let originalConversation = try OriginalConversationRequestFixture(context: context)
        let manager = APIManager(
            context: context,
            chatEngineFactory: { HanlinChatEngine(sessionConfiguration: configuration) }
        )

        let requestGroupID1 = UUID()
        let requestRunID1 = UUID()
        let originalRequest1 = try originalConversation.request(groupID: requestGroupID1, runID: requestRunID1)
        let runTask = Task { @MainActor () -> (String, [AgentEvent], Error?) in
            var text = ""
            var evts: [AgentEvent] = []
            do {
                let stream = try await manager.sendStreamRequest(
                    messages: [RequestMessage(role: "user", text: "Run delayed tool.", modelName: "acceptance-model", modelDisplayName: "Acceptance Model")],
                    modelName: "acceptance-model",
                    groupID: requestGroupID1,
                    runID: requestRunID1,
                    ifSearch: false,
                    ifKnowledge: false,
                    ifToolUse: true,
                    assistantToolScope: originalConversation.nativeOnlyScope,
                    ifThink: false,
                    ifAudio: false,
                    ifPlanning: false,
                    thinkingLength: 0,
                    isObservation: false,
                    temperature: 0,
                    topP: 1,
                    maxTokens: 1024,
                    canvasData: CanvasData(),
                    selectedURLs: nil,
                    selectedPromptsContent: nil,
                    systemMessage: "Deterministic acceptance fixture.",
                    selectedImageSize: "1024x1024",
                    imageReversePrompt: "",
                    agentSDKRequest: originalRequest1
                )
                for try await item in stream {
                    text += item.content ?? ""
                    evts.append(contentsOf: item.agentEvents)
                }
                return (text, evts, nil)
            } catch {
                return (text, evts, error)
            }
        }

        // Wait until tool starts executing
        await ControllableDelayedTool.waitForToolStarted()
        #expect(await ControllableDelayedTool.hasStartedTool(), "The actual tool handler must enter before cancellation or replacement")

        // Cancel the current request while tool is mid-execution!
        manager.cancelCurrentRequest()

        let snapshotBeforeGate = try #require(await manager.diagnosticsSnapshot())
        #expect(snapshotBeforeGate.status == "running")
        #expect(!snapshotBeforeGate.isComplete)

        // Release gate after cancellation
        await ControllableDelayedTool.releaseGate()

        let (text, finalEvts, _) = await runTask.value

        // Assert NO late text arrived from finalAnswer
        #expect(!text.contains("LATE_ANSWER_SHOULD_NOT_APPEAR"))

        let snapshotAfterGate = try #require(await manager.diagnosticsSnapshot())
        #expect(snapshotAfterGate.status == "cancelled")
        #expect(snapshotAfterGate.isComplete)
        #expect(snapshotAfterGate.rounds.count == snapshotBeforeGate.rounds.count)
        #expect(!finalEvts.contains { event in
            if case .toolExecutionCompleted(let tool, _) = event {
                return tool == "finalAnswer"
            }
            return false
        })
    }

    @Test("Starting a new run cancels old run without ghost work")
    func startingNewRunCancelsOldRunWithoutGhostWork() async throws {
        await ControllableDelayedTool.reset()
        let delayedTool = ControllableDelayedTool()
        if NativeToolCatalog.shared.entry(named: delayedTool.name) == nil {
            NativeToolCatalog.shared.register(delayedTool)
        }
        if let entry = NativeToolCatalog.shared.entry(named: delayedTool.name) {
            NativeToolCatalog.shared.setEnabled(true, for: entry)
        }

        ScriptedAgentURLProtocol.configure(responses: [
            toolCall("del-run-a", "controllable_delayed_tool", [:]),
            finalAnswer("RUN_A_LATE_TEXT")
        ])
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ScriptedAgentURLProtocol.self]

        let container = try makeContainer()
        let context = container.mainContext
        context.insert(AllModels(name: "acceptance-model", displayName: "Acceptance Model", position: 0, company: "ACCEPTANCE", supportsTextGen: true, supportsToolUse: true))
        context.insert(APIKeys(name: "Acceptance", company: "ACCEPTANCE", key: "acceptance-fixture-key", requestURL: "https://agent.acceptance/v1/chat/completions", apiType: .openAI))
        try context.save()

        let sessionA = AssistantCapabilitySession()
        sessionA.exposeTools(aliases: [delayedTool.name])

        let originalConversation = try OriginalConversationRequestFixture(context: context)
        let manager = APIManager(
            context: context,
            chatEngineFactory: { HanlinChatEngine(sessionConfiguration: configuration) }
        )

        let runAID = UUID()
        let requestGroupID2 = UUID()
        let originalRequest2 = try originalConversation.request(groupID: requestGroupID2, runID: runAID)
        let runATask = Task { @MainActor () -> (String, Error?) in
            var text = ""
            do {
                let stream = try await manager.sendStreamRequest(
                    messages: [RequestMessage(role: "user", text: "Start Run A", modelName: "acceptance-model", modelDisplayName: "Acceptance Model")],
                    modelName: "acceptance-model",
                    groupID: requestGroupID2,
                    runID: runAID,
                    ifSearch: false,
                    ifKnowledge: false,
                    ifToolUse: true,
                    assistantToolScope: originalConversation.nativeOnlyScope,
                    ifThink: false,
                    ifAudio: false,
                    ifPlanning: false,
                    thinkingLength: 0,
                    isObservation: false,
                    temperature: 0,
                    topP: 1,
                    maxTokens: 1024,
                    canvasData: CanvasData(),
                    selectedURLs: nil,
                    selectedPromptsContent: nil,
                    systemMessage: "Deterministic acceptance fixture.",
                    selectedImageSize: "1024x1024",
                    imageReversePrompt: "",
                    agentSDKRequest: originalRequest2
                )
                for try await item in stream {
                    text += item.content ?? ""
                }
                return (text, nil)
            } catch {
                return (text, error)
            }
        }

        // Wait until Run A's tool starts executing
        await ControllableDelayedTool.waitForToolStarted()
        #expect(await ControllableDelayedTool.hasStartedTool(), "The actual tool handler must enter before cancellation or replacement")
        #expect(AgentRunLifecycleCoordinator.shared.isCurrentRun(runAID))

        // Before A finishes, configure Run B responses and start Run B on the SAME APIManager!
        ScriptedAgentURLProtocol.configure(responses: [
            toolCall("run-b-calc", "quick_calculate", ["expression": "6 * 7"]),
            finalAnswer("RUN_B_COMPLETE")
        ])

        let runBID = UUID()
        var runBText = ""
        let requestGroupID3 = UUID()
        let originalRequest3 = try originalConversation.request(groupID: requestGroupID3, runID: runBID)
        let streamB = try await manager.sendStreamRequest(
            messages: [RequestMessage(role: "user", text: "Start Run B", modelName: "acceptance-model", modelDisplayName: "Acceptance Model")],
            modelName: "acceptance-model",
            groupID: requestGroupID3,
            runID: runBID,
            ifSearch: false,
            ifKnowledge: false,
            ifToolUse: true,
            assistantToolScope: originalConversation.nativeOnlyScope,
            ifThink: false,
            ifAudio: false,
            ifPlanning: false,
            thinkingLength: 0,
            isObservation: false,
            temperature: 0,
            topP: 1,
            maxTokens: 1024,
            canvasData: CanvasData(),
            selectedURLs: nil,
            selectedPromptsContent: nil,
            systemMessage: "Deterministic acceptance fixture.",
            selectedImageSize: "1024x1024",
            imageReversePrompt: "",
            agentSDKRequest: originalRequest3
        )
        for try await item in streamB {
            runBText += item.content ?? ""
        }

        // Run B completed!
        #expect(runBText.contains("RUN_B_COMPLETE"))
        #expect(!AgentRunLifecycleCoordinator.shared.isCurrentRun(runAID))

        let diagBBeforeRelease = try #require(await manager.diagnosticsSnapshot())
        #expect(diagBBeforeRelease.status == "completed")
        #expect(diagBBeforeRelease.isComplete)

        // Release Run A's delayed tool gate
        await ControllableDelayedTool.releaseGate()
        let (runAText, _) = await runATask.value

        // Assert Run A was cancelled and its text was NOT part of Run B
        #expect(!runBText.contains("RUN_A_LATE_TEXT"))
        #expect(!runAText.contains("RUN_A_LATE_TEXT"))

        let diagBAfterRelease = try #require(await manager.diagnosticsSnapshot())
        #expect(diagBAfterRelease == diagBBeforeRelease) // Run B diagnostics remain final after A gate is released!
        #expect(diagBAfterRelease.status == "completed")
        #expect(diagBAfterRelease.isComplete)
        #expect(diagBAfterRelease.efficiency.toolCallCount == 1) // only Run B's quick_calculate, no ghost calls
    }

    @Test("Terminal diagnostics are immutable and reject late mutations across all mutation methods")
    func terminalDiagnosticsAreImmutable() async throws {
        let runID = UUID()
        let recorder = try #require(await AgentDiagnosticsRecorder.start(
            runID: runID,
            groupID: UUID(),
            providerID: "TEST",
            modelID: "test"
        ))

        let roundID = await recorder.beginRound(
            index: 0,
            trigger: "initialUserRequest",
            requestData: Data("req".utf8)
        )

        await recorder.complete(status: "completed")
        let snapshot1 = await recorder.session
        #expect(snapshot1.isComplete)
        #expect(snapshot1.status == "completed")
        #expect(snapshot1.completedAt != nil)

        // Attempt mutations after completion across all recorder methods
        _ = await recorder.beginRound(index: 1, trigger: "late", requestData: Data())
        await recorder.recordModelRequest(roundID: roundID, requestData: Data("late-model-req".utf8))
        await recorder.responseStarted(roundID: roundID, httpStatus: 200, providerRequestID: "late-id")
        await recorder.recordStreamEvent(roundID: roundID, visibleContent: "late content", visibleReasoningSummary: nil)
        let lateCall = AgentToolCall.parse(
            id: "late-call",
            name: "quick_calculate",
            argumentsJSON: "{}",
            presentationProfile: .generic(toolName: "quick_calculate")
        )
        await recorder.recordToolCall(roundID: roundID, call: lateCall)
        await recorder.completeToolCall(roundID: roundID, callID: "late-call", resultForModel: "late", resultForUser: nil, duration: 1.0)
        await recorder.finishRound(roundID: roundID, finishReason: "stop", usage: nil)
        await recorder.complete(status: "failed", error: "late error")

        let snapshot2 = await recorder.session
        #expect(snapshot1 == snapshot2)

        // JSON serialization equality check guarantees bit-for-bit full session immutability
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let json1 = try encoder.encode(snapshot1)
        let json2 = try encoder.encode(snapshot2)
        #expect(json1 == json2)
    }

    @Test("Unexpected SDK stream end without terminal event marks diagnostics as failed and throws error")
    func unexpectedSDKStreamEndIsFailureNotCompleted() async throws {
        let unclosedSSE = "data: {\"choices\":[{\"delta\":{\"content\":\"partial answer\"}}]}\n\n"
        var thrownError: Error?
        do {
            _ = try await runConversation(responses: [unclosedSSE])
            Issue.record("Expected stream failure from unexpected unclosed SSE")
        } catch {
            thrownError = error
        }

        #expect(thrownError != nil)
        let diagnostics = try #require(Self.lastRunDiagnostics)
        #expect(diagnostics.status == "failed")
        #expect(diagnostics.isComplete == true)
        #expect(diagnostics.status != "completed")
        #expect(diagnostics.status != "succeeded")
        #expect(diagnostics.completedAt != nil)
        #expect(diagnostics.error != nil && !diagnostics.error!.isEmpty)
        #expect(diagnostics.error?.contains("Stream ended unexpectedly") == true)

        // No later terminal mutation
        let snapshot1 = diagnostics
        let recorder = try #require(await AgentDiagnosticsRecorder.current(runID: diagnostics.runID))
        await recorder.complete(status: "completed")
        let snapshot2 = await recorder.session
        #expect(snapshot1 == snapshot2)
    }

    @Test("Round order uses exact SDK step numbers starting at zero")
    func roundOrderUsesExactSDKStepNumbers() async throws {
        let result = try await runConversation(
            responses: [
                toolCall("step-0-call", "load_skill", ["skill_id": "code"]),
                toolCall("step-1-call", "execute_local_python_code", ["source": "print(2 + 2)"]),
                finalAnswer("Answer is 4.")
            ]
        )

        let rounds = result.diagnostics.rounds
        #expect(rounds.count == 3)
        #expect(rounds[0].index == 0)
        #expect(rounds[0].trigger == "initialUserRequest")
        #expect(rounds[1].index == 1)
        #expect(rounds[1].trigger == "continueAfterToolResult")
        #expect(rounds[2].index == 2)
        #expect(rounds[2].trigger == "continueAfterToolResult")
    }

    @Test("Diagnostics capture actual continuation request body and headers")
    func diagnosticsCaptureActualContinuationRequest() async throws {
        let secretKey = "SUPER_SECRET_DIAGNOSTICS_KEY"
        let reqID = "diagnostics-request-123"
        let callID = "diag-call-123"

        let result = try await runConversation(
            responses: [
                toolCall(callID, "quick_calculate", ["expression": "10 * 10"]),
                finalAnswer("100")
            ],
            apiKey: secretKey,
            providerRequestID: reqID
        )

        let rounds = result.diagnostics.rounds
        #expect(rounds.count == 2)

        // Request byte counts > 4
        #expect(rounds[0].request.byteCount > 4)
        #expect(rounds[1].request.byteCount > 4)

        // Valid SHA-256 hashes (64 hex characters)
        #expect(rounds[0].request.contentHash.count == 64)
        #expect(rounds[1].request.contentHash.count == 64)
        #expect(rounds[0].request.contentHash != rounds[1].request.contentHash)

        // HTTP status & provider request ID
        #expect(rounds[0].response.httpStatus == 200)
        #expect(rounds[0].response.providerRequestID == reqID)
        #expect(rounds[1].response.httpStatus == 200)
        #expect(rounds[1].response.providerRequestID == reqID)

        // Assistant continuation contains diag-call-123
        let calls = rounds.flatMap(\.toolCalls)
        #expect(calls.contains { $0.callID == callID })

        // Continuation request contains role=tool, matching tool_call_id diag-call-123, and actual tool result (100)
        #expect(result.requests.count >= 2)
        let continuationReq = String(decoding: result.requests[1], as: UTF8.self)
        #expect(continuationReq.contains("role") && continuationReq.contains("tool"))
        #expect(continuationReq.contains(callID))
        #expect(continuationReq.contains("100"))

        // Assert diagnostics DO NOT contain secret key or raw auth header
        let diagnosticsJSON = String(decoding: (try? JSONEncoder().encode(result.diagnostics)) ?? Data(), as: UTF8.self)
        #expect(!diagnosticsJSON.contains(secretKey))
        #expect(!diagnosticsJSON.contains("Bearer \(secretKey)"))
        #expect(!continuationReq.contains(secretKey))

        // Check sanitizedHeaders in diagnostics requests
        for round in rounds {
            if let headers = round.request.sanitizedHeaders {
                for (k, v) in headers {
                    #expect(!v.contains(secretKey))
                    if k.lowercased() == "authorization" {
                        #expect(v == "<redacted>")
                    }
                }
            }
        }
    }

    @Test("Persisted Agent and Workflow picker selections reach the original provider send")
    func liveAgentAndWorkflowCapabilitiesReachProvider() async throws {
        let fixture = try makeCapabilitySendFixture()
        let profileBytes = fixture.row.agentProfileJSON
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let selectionBytes = try encoder.encode(fixture.attachments)
        let groupID = UUID(), runID = UUID()
        let request = try fixture.original.request(groupID: groupID, runID: runID)
        let user = ChatMessages(role: "user", text: "Use my selected capabilities.",
                                groupID: groupID, record: request.conversation)
        user.capabilityAttachmentsData = selectionBytes
        fixture.context.insert(user)
        try fixture.context.save()
        var scope = fixture.original.nativeOnlyScope
        scope.capabilityAttachments = fixture.attachments
        scope.capabilityRestriction = fixture.attachments

        let result = try await sendCapabilitySelection(fixture, request: request, scope: scope,
                                                       groupID: groupID, runID: runID)
        #expect(result.answer.contains("LIVE_CAPABILITY_ADMISSION_COMPLETE"))
        #expect(completedOutcomes(result.events).isEmpty,
                "Selecting capabilities and receiving a plain answer must not execute them")
        let requests = ScriptedAgentURLProtocol.bodies()
        #expect(requests.count == 1)
        let requestBody = try #require(requests.first)
        let body = try #require(try JSONSerialization.jsonObject(with: requestBody) as? [String: Any])
        let tools = try #require(body["tools"] as? [[String: Any]])
        let aliases = Set(tools.compactMap { ($0["function"] as? [String: Any])?["name"] as? String })
        let selectedNames = Set(fixture.attachments.map { $0.reference.capabilityID })
        #expect(selectedNames.count == 2 && selectedNames.isSubset(of: aliases),
                "The actual request must advertise both original canonical export names")
        #expect(!aliases.contains(HanlinAgentAssistantToolExports.toolName(
            profileID: fixture.profile.id, actionID: "disabled")))
        #expect(!aliases.contains(HanlinAgentWorkflowTools.toolName(
            profileID: fixture.profile.id, workflowID: fixture.profile.workflows[1].id)))
        #expect(user.capabilityAttachmentsData == selectionBytes)
        #expect(try encoder.encode(fixture.attachments) == selectionBytes)
        #expect(fixture.row.agentProfileJSON == profileBytes,
                "Request admission must not rewrite the saved agent or selection")
    }

    @Test("Unavailable live selections fail before provider work or session admission",
          arguments: ["revision-attachment", "revision-restriction",
                      "disabled-attachment", "disabled-restriction",
                      "deleted-attachment", "deleted-restriction"])
    func changedAgentCapabilitiesRejectBeforeAdmission(_ scenario: String) async throws {
        let fixture = try makeCapabilitySendFixture()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let selectionBytes = try encoder.encode(fixture.attachments)
        if scenario.hasPrefix("deleted-") {
            fixture.context.delete(fixture.row)
        } else {
            var changed = fixture.profile
            if scenario.hasPrefix("disabled-") {
                changed.toolExports[0].exposure = .disabled
                changed.workflows[0].toolExposure = .disabled
            } else {
                changed.summary = "A newer saved revision after the picker selection"
            }
            try fixture.row.setAgentProfile(changed)
        }
        try fixture.context.save()

        let groupID = UUID(), runID = UUID()
        let request = try fixture.original.request(groupID: groupID, runID: runID)
        // The original caller fixture creates its response row. Count only after
        // that setup, so a preflight failure cannot be confused with fixture work.
        let messagesBefore = try fixture.context.fetchCount(FetchDescriptor<ChatMessages>())
        let conversationsBefore = try fixture.context.fetchCount(FetchDescriptor<ChatRecords>())
        var scope = fixture.original.nativeOnlyScope
        if scenario.hasSuffix("-restriction") {
            scope.capabilityRestriction = fixture.attachments
        } else {
            scope.capabilityAttachments = fixture.attachments
        }

        var rejected = false
        do {
            _ = try await sendCapabilitySelection(fixture, request: request, scope: scope,
                                                  groupID: groupID, runID: runID)
        } catch is HanlinComposerCapabilityError {
            rejected = true
        }
        #expect(rejected, "The actual send front door must reject the stale or unavailable selection")
        #expect(ScriptedAgentURLProtocol.bodies().isEmpty)
        #expect(fixture.manager.agentSessionOwner.session == nil)
        #expect(try fixture.context.fetchCount(FetchDescriptor<ChatMessages>()) == messagesBefore)
        #expect(try fixture.context.fetchCount(FetchDescriptor<ChatRecords>()) == conversationsBefore)
        #expect(try encoder.encode(fixture.attachments) == selectionBytes)
    }

    private struct CapabilitySendFixture {
        let container: ModelContainer
        let context: ModelContext
        let row: AllModels
        let profile: HanlinAgentProfile
        let attachments: [HanlinCapabilityAttachment]
        let original: OriginalConversationRequestFixture
        let manager: APIManager
    }

    private func makeCapabilitySendFixture() throws -> CapabilitySendFixture {
        ScriptedAgentURLProtocol.configure(responses: [finalAnswer("LIVE_CAPABILITY_ADMISSION_COMPLETE")])
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ScriptedAgentURLProtocol.self]
        let container = try makeContainer()
        let writer = container.mainContext
        writer.insert(AllModels(name: "acceptance-model", displayName: "Acceptance Model",
                                position: 0, company: "ACCEPTANCE",
                                supportsTextGen: true, supportsToolUse: true, systemProvision: false))
        writer.insert(APIKeys(name: "Acceptance", company: "ACCEPTANCE",
                              key: "acceptance-fixture-key",
                              requestURL: "https://agent.acceptance/v1/chat/completions",
                              apiType: .openAI))
        let profile = HanlinAgentProfile(name: "Capability send fixture", icon: "person.crop.circle",
            model: .init(provider: "ACCEPTANCE", modelID: "acceptance-model"),
            toolExports: [.init(id: "review", title: "Review"),
                          .init(id: "disabled", title: "Disabled", exposure: .disabled)],
            workflows: [.init(title: "Review workflow", toolExposure: .deferred),
                        .init(title: "Disabled workflow", toolExposure: .disabled)])
        let stored = AllModels(id: profile.id, name: "acceptance-model_agent_" + profile.id.uuidString,
                               displayName: profile.name, identity: "agent", position: 1,
                               company: "ACCEPTANCE", systemProvision: false)
        try stored.setAgentProfile(profile, in: writer)
        writer.insert(stored)
        try writer.save()

        // Exercise real persisted rows in a fresh context, as an application
        // reopened after editing its agent library would do.
        let context = ModelContext(container)
        let row = try #require(try context.fetch(FetchDescriptor<AllModels>())
            .first { $0.id == profile.id })
        let current = try #require(try row.agentProfileSnapshot())
        let catalog = try HanlinComposerCapabilities.catalog(in: context)
        let names = [
            HanlinAgentAssistantToolExports.toolName(profileID: current.id, actionID: "review"),
            HanlinAgentWorkflowTools.toolName(profileID: current.id, workflowID: current.workflows[0].id)
        ]
        let attachments = try names.map { name in
            try #require(catalog.first { $0.reference.capabilityID == name }).makeAttachment()
        }
        let original = try OriginalConversationRequestFixture(context: context)
        let manager = APIManager(context: context,
                                 chatEngineFactory: { HanlinChatEngine(sessionConfiguration: configuration) })
        return .init(container: container, context: context, row: row, profile: current,
                     attachments: attachments, original: original, manager: manager)
    }

    private func sendCapabilitySelection(
        _ fixture: CapabilitySendFixture,
        request: HanlinAppAgentSessionOwner.Request,
        scope: AssistantToolRequestScope,
        groupID: UUID,
        runID: UUID
    ) async throws -> (answer: String, events: [AgentEvent]) {
        // Use the production APIManager and original URLProtocol fixture. Do not
        // validate manually with a supplied catalog; that would miss this regression.
        let stream = try await fixture.manager.sendStreamRequest(
            messages: [RequestMessage(role: "user", text: "Use my selected capabilities.",
                                      modelName: "acceptance-model", modelDisplayName: "Acceptance Model")],
            modelName: "acceptance-model", groupID: groupID, runID: runID,
            ifSearch: false, ifKnowledge: false, ifToolUse: true, assistantToolScope: scope,
            ifThink: false, ifAudio: false, ifPlanning: false, thinkingLength: 0,
            isObservation: false, temperature: 0, topP: 1, maxTokens: 1_024,
            canvasData: CanvasData(), selectedURLs: nil, selectedPromptsContent: nil,
            systemMessage: "Deterministic capability admission fixture.",
            selectedImageSize: "1024x1024", imageReversePrompt: "", agentSDKRequest: request)
        var answer = ""
        var events: [AgentEvent] = []
        for try await item in stream {
            answer += item.content ?? ""
            events.append(contentsOf: item.agentEvents)
        }
        return (answer, events)
    }

    private func runConversation(
        responses: [String],
        overrideRuntimes: [RuntimeKind: Bool]? = nil,
        apiKey: String = "acceptance-fixture-key",
        providerRequestID: String = "acceptance-request"
    ) async throws -> ConversationResult {
        ScriptedAgentURLProtocol.configure(responses: responses, providerRequestID: providerRequestID)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ScriptedAgentURLProtocol.self]

        let container = try makeContainer()
        let context = container.mainContext
        context.insert(AllModels(
            name: "acceptance-model",
            displayName: "Acceptance Model",
            position: 0,
            company: "ACCEPTANCE",
            supportsTextGen: true,
            supportsToolUse: true
        ))
        context.insert(APIKeys(
            name: "Acceptance",
            company: "ACCEPTANCE",
            key: apiKey,
            requestURL: "https://agent.acceptance/v1/chat/completions",
            apiType: .openAI
        ))
        try context.save()

        let availability = RuntimeAvailabilityStore.shared
        let runtimeKinds: [RuntimeKind] = [.localPython, .javaScriptCore, .node, .typeScript, .shell]
        let originalAvailability = Dictionary(uniqueKeysWithValues: runtimeKinds.map { ($0, availability.isAvailable($0)) })
        for kind in runtimeKinds {
            if let custom = overrideRuntimes?[kind] {
                availability.setAvailable(custom, for: kind)
            } else {
                availability.setAvailable(true, for: kind)
            }
        }

        let catalog = NativeToolCatalog.shared
        catalog.ensureBuiltinsRegistered()
        let shellEntry = try #require(catalog.entry(named: "execute_shell_command"))
        let shellWasEnabled = catalog.isEnabled(shellEntry)
        catalog.setEnabled(true, for: shellEntry)
        var capturedPythonAvailable: Bool?
        defer {
            catalog.setEnabled(shellWasEnabled, for: shellEntry)
            for kind in runtimeKinds {
                availability.setAvailable(originalAvailability[kind] ?? true, for: kind)
            }
        }

        let originalConversation = try OriginalConversationRequestFixture(context: context)
        let manager = APIManager(
            context: context,
            chatEngineFactory: { HanlinChatEngine(sessionConfiguration: configuration) }
        )
        do {
            let requestGroupID4 = UUID()
            let requestRunID4 = UUID()
            let originalRequest4 = try originalConversation.request(groupID: requestGroupID4, runID: requestRunID4)
            let consentParticipant = try OriginalConversationConsentParticipant(
                owner: manager.agentSessionOwner, originalRequest: originalRequest4, responses: responses)
            defer { consentParticipant.finish() }
            let stream = try await manager.sendStreamRequest(
                messages: [RequestMessage(
                    role: "user",
                    text: "Run the deterministic runtime acceptance conversation.",
                    modelName: "acceptance-model",
                    modelDisplayName: "Acceptance Model"
                )],
                modelName: "acceptance-model",
                groupID: requestGroupID4,
                runID: requestRunID4,
                ifSearch: false,
                ifKnowledge: false,
                ifToolUse: true,
                assistantToolScope: originalConversation.nativeOnlyScope,
                ifThink: false,
                ifAudio: false,
                ifPlanning: false,
                thinkingLength: 0,
                isObservation: false,
                temperature: 0,
                topP: 1,
                maxTokens: 1_024,
                canvasData: CanvasData(),
                selectedURLs: nil,
                selectedPromptsContent: nil,
                systemMessage: "Deterministic acceptance fixture.",
                selectedImageSize: "1024x1024",
                imageReversePrompt: "",
                agentSDKRequest: originalRequest4
            )

            var answer = ""
            var events: [AgentEvent] = []
            for try await item in stream {
                answer += item.content ?? ""
                events.append(contentsOf: item.agentEvents)
            }
            capturedPythonAvailable = availability.isAvailable(.localPython)
            let diagnostics = try #require(await manager.diagnosticsSnapshot())
            Self.lastRunDiagnostics = diagnostics
            return ConversationResult(
                answer: answer,
                events: events,
                requests: ScriptedAgentURLProtocol.bodies(),
                diagnostics: diagnostics,
                localPythonAvailableAfterExecution: capturedPythonAvailable
            )
        } catch {
            Self.lastRunDiagnostics = await manager.diagnosticsSnapshot()
            throw error
        }
    }

    private func makeContainer() throws -> ModelContainer {
        let configuration = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        return try ModelContainer(
            for: ChatMessages.self,
            APIKeys.self,
            SearchKeys.self,
            AllModels.self,
            ChatRecords.self,
            UserInfo.self,
            PromptRepo.self,
            KnowledgeRecords.self,
            KnowledgeChunk.self,
            MemoryArchive.self,
            TranslationDic.self,
            ToolKeys.self,
            configurations: configuration
        )
    }

    private func toolCall(_ id: String, _ name: String, _ arguments: [String: Any]) -> String {
        // Match the required metadata in the published ordinary-tool schemas.
        // Meta-tools and the deliberately unknown alias keep their exact inputs.
        let ordinaryTools: Set<String> = [
            "quick_calculate", "execute_local_python_code", "execute_javascript_code",
            "execute_typescript_code", "execute_shell_command", "controllable_delayed_tool"
        ]
        var suppliedArguments = arguments
        if ordinaryTools.contains(name), suppliedArguments["progress_summary"] == nil {
            suppliedArguments["progress_summary"] = "Perform the requested operation and report its result."
        }
        let argumentsData = try! JSONSerialization.data(withJSONObject: suppliedArguments, options: [.sortedKeys])
        let argumentsJSON = String(decoding: argumentsData, as: UTF8.self)
        let payload: [String: Any] = [
            "choices": [[
                "delta": [
                    "tool_calls": [[
                        "index": 0,
                        "id": id,
                        "type": "function",
                        "function": ["name": name, "arguments": argumentsJSON]
                    ]]
                ],
                "finish_reason": "tool_calls"
            ]]
        ]
        return sse(payload)
    }

    private func finalAnswer(_ text: String) -> String {
        sse([
            "choices": [[
                "delta": ["content": text],
                "finish_reason": "stop"
            ]]
        ])
    }

    private func sse(_ payload: [String: Any]) -> String {
        let data = try! JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys])
        return "data: \(String(decoding: data, as: UTF8.self))\n\ndata: [DONE]\n\n"
    }

    private func requestContains(_ request: Data, _ value: String) -> Bool {
        String(decoding: request, as: UTF8.self).localizedCaseInsensitiveContains(value)
    }

    private func completedOutcomes(_ events: [AgentEvent]) -> [NativeToolExecutionOutcome] {
        events.compactMap { event in
            if case .toolExecutionCompleted(_, let result) = event {
                return result.semanticOutcome
            }
            return nil
        }
    }
}
