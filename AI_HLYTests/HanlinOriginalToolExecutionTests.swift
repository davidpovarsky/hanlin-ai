import Foundation
import HanlinAgentCore
import HanlinChatCore
import HanlinHostContracts
import HanlinPlatformContracts
import Testing
@testable import AI_Hanlin

@MainActor
@Suite("Shared original local tool execution", .serialized)
struct HanlinOriginalToolExecutionTests {
    @Test func invalidReadRetainsOnlyTheMatchingHostRoute() async throws {
        let session = try OriginalLocalExecutionFixture.make().invocation.session
        let capabilities = AssistantCapabilitySession(isTemporaryChat: true)
        try capabilities.bindHostSession(session)
        let authority = try HanlinCanonicalToolAuthority.build(nativeSources: [], mcpTools: [])
        let executors = AssistantToolBridge.Executors(
            executeNative: { _, _, _, _ in NativeToolResult(modelText: "", outcome: .failed) },
            executeScripting: { _, _ in NativeToolResult(modelText: "", outcome: .failed) })
        let adapter = HanlinAISDKToolAdapter(session: capabilities,
            preparedTools: .init(authority: authority, executors: executors),
            callbacks: .init(onAgentEvent: { _ in Issue.record("Rejected input entered the executor") }))
        let snapshot = try HanlinOriginalToolCatalog.make(source: adapter, context: session.context)
        let name = ReadToolResultTool.toolName
        let entry = try #require(snapshot.catalog.tools.first { $0.route.alias == name })
        let executor = HanlinOriginalToolExecution(source: { adapter }, context: { $0.context },
            catalog: { _ in snapshot.catalog }, definitionForAlias: { snapshot.definitions[$0] },
            validateCurrent: { _ in }, confirmInvocation: { _, _ in false })
        let request = HanlinToolInvocationRequest(id: try .init(validating: UUID().uuidString),
            logicalToolID: entry.route.logicalToolID, aliasUsed: name,
            descriptorRevision: entry.route.descriptorRevision, routingTableRevision: snapshot.catalog.revision,
            arguments: .object([:]), origin: .assistantModel, deadline: Date().addingTimeInterval(30),
            limits: try .init())
        let run = UUID()
        let invocation = HanlinHostInvocation(request: request, session: session, runID: run, step: 1,
            providerCallID: "reader", writeGuarantee: .readOnly, originalArgumentsJSON: Data("{}".utf8))
        let result = try await executor.execute(invocation, progress: { _ in })
        #expect(result.effectState == .notDispatched)
        #expect(adapter.completedCallIDs.isEmpty)
        #expect(capabilities.hostCallIdentities.isEmpty)
        #expect(adapter.takeRejectedReadProfile(session: session, runID: UUID(), step: 1,
            callID: "reader", name: name) == nil)
        #expect(adapter.takeRejectedReadProfile(session: session, runID: run, step: 2,
            callID: "reader", name: name) == nil)
        let profile = adapter.takeRejectedReadProfile(session: session, runID: run, step: 1,
            callID: "reader", name: name)
        #expect(profile?.identity == "hanlin.meta.read_tool_result")
        #expect(adapter.takeRejectedReadProfile(session: session, runID: run, step: 1,
            callID: "reader", name: name) == nil)

        let other = HanlinLogicalToolID(providerInstanceID: try .init(validating: "external.fixture"),
            localToolID: entry.route.logicalToolID.localToolID)
        let shadow = HanlinHostTool(route: .init(alias: name, logicalToolID: other,
            descriptorRevision: entry.route.descriptorRevision), descriptor: entry.descriptor,
            writeGuarantee: .readOnly, originalInputSchemaJSON: entry.originalInputSchemaJSON)
        let handler = adapter.readRejectionHandler(invocation, entry: shadow)
        #expect(handler == nil)
    }

    @Test func originalLocalDefinitionRetainsHostCallScopeAndReceipt() async throws {
        let fixture = try OriginalLocalExecutionFixture.make()
        let result = try await fixture.executor.execute(fixture.invocation, progress: { _ in })
        #expect(fixture.source.calls == 1)
        #expect(fixture.source.observedScopedRemoteRequirement)
        #expect(fixture.source.observedRemoteConsent == nil)
        #expect(fixture.source.observedHostCall?.session == fixture.invocation.session)
        #expect(fixture.source.observedHostCall?.invocationID == fixture.invocation.request.id)
        #expect(fixture.source.session.hostCallIdentities.isEmpty)
        #expect(result.effectState == .confirmedNoEffect)
        #expect(result.context == fixture.invocation.session.context)
        #expect(result.result.invocationID == fixture.invocation.request.id)
        guard case .completed(let content) = result.result.outcome else {
            Issue.record("The original local definition must return its successful receipt.")
            return
        }
        #expect(content == [.text("original-local-receipt")])
    }
}

/// A legitimate original tool-source seam, with a local definition. It owns no
/// transport, registry, grant, model or alternate execution engine.
@MainActor
struct OriginalLocalExecutionFixture {
    let source: OriginalLocalToolSource
    let invocation: HanlinHostInvocation
    let executor: HanlinOriginalToolExecution

    static func make(
        operation: @escaping @MainActor @Sendable () async throws -> String = { "original-local-receipt" }
    ) throws -> Self {
        let namespace = try HanlinConversationNamespace(app: "local-fixture", account: "original-owner",
            workspace: "workspace", space: "space")
        let context = HanlinHostContext(namespace: namespace, sceneID: UUID(), generation: UUID())
        let session = HanlinHostSession(conversationID: UUID(), context: context)
        let logicalID = HanlinLogicalToolID(providerInstanceID: try .init(validating: "original.local"),
            localToolID: try .init(validating: "read_receipt"))
        let revision = try HanlinDescriptorRevision(1)
        let schema = Data(#"{"type":"object","properties":{"text":{"type":"string"}},"required":["text"],"additionalProperties":false}"#.utf8)
        let descriptor = HanlinToolDescriptor(logicalID: logicalID, descriptorRevision: revision,
            owner: .system, title: try .init(["en": "Read original receipt"]),
            summary: try .init(["en": "Local fixture at the original executor boundary"]),
            inputSchema: try HanlinJSONSchemaDocument.decodeCanonicalJSON(schema, defaultDialect: .draft2020_12),
            risk: .read, presentation: .init())
        let tool = HanlinHostTool(route: .init(alias: "local_receipt", logicalToolID: logicalID,
            descriptorRevision: revision), descriptor: descriptor, writeGuarantee: .readOnly,
            originalInputSchemaJSON: schema)
        let catalog = HanlinHostCatalog(revision: .init(1), context: context, tools: [tool])
        let source = OriginalLocalToolSource(descriptor: descriptor, schema: schema, operation: operation)
        try source.session.bindHostSession(session)
        let executor = HanlinOriginalToolExecution(source: { source }, context: { current in
            guard current == session else { throw HanlinHostError.staleContext }
            return context
        }, catalog: { current in
            guard current == context else { throw HanlinHostError.staleContext }
            return catalog
        }, definitionForAlias: { alias in
            alias == "local_receipt" ? source.definition() : nil
        }, validateCurrent: { current in
            guard current == session else { throw HanlinHostError.staleContext }
        }, confirmInvocation: { _, _ in
            Issue.record("Read-only local execution must not synthesize an approval.")
            return false
        })
        let request = HanlinToolInvocationRequest(id: try .init(validating: UUID().uuidString),
            logicalToolID: logicalID, aliasUsed: "local_receipt", descriptorRevision: revision,
            routingTableRevision: catalog.revision, arguments: .object(["text": .string("hello")]),
            origin: .assistantModel, deadline: Date().addingTimeInterval(30), limits: try .init())
        let invocation = HanlinHostInvocation(request: request, session: session, runID: UUID(), step: 1,
            providerCallID: UUID().uuidString, writeGuarantee: .readOnly,
            originalArgumentsJSON: Data(#"{"text":"hello"}"#.utf8))
        return .init(source: source, invocation: invocation, executor: executor)
    }
}

@MainActor
final class OriginalLocalToolSource: HanlinOriginalToolSource {
    let catalogGeneration = UUID()
    let session = AssistantCapabilitySession(isTemporaryChat: true)
    private let toolDescriptor: HanlinToolDescriptor
    private let schema: Data
    private let operation: @MainActor @Sendable () async throws -> String
    private(set) var calls = 0
    private(set) var observedScopedRemoteRequirement = false
    private(set) var observedRemoteConsent: MCPRemoteToolConsent?
    private(set) var observedHostCall: HanlinHostCallIdentity?
    var sdkProgressHandlers: [String: @MainActor @Sendable (String) -> Void] = [:]
    var sdkPreDispatchHandlers: [String: @MainActor @Sendable (String) throws -> Void] = [:]
    var sdkPreDispatchFailureHandlers: [String: @MainActor @Sendable (Error) -> Void] = [:]
    var sdkOutcomeHandlers: [String: @MainActor @Sendable (NativeToolExecutionOutcome) -> Void] = [:]

    init(descriptor: HanlinToolDescriptor, schema: Data,
         operation: @escaping @MainActor @Sendable () async throws -> String) {
        toolDescriptor = descriptor
        self.schema = schema
        self.operation = operation
    }

    func definition() -> HanlinAISDKToolDefinition {
        .init(name: "local_receipt", description: "Original local receipt",
              inputSchemaData: schema, execute: { [self] arguments, callID in
            guard let validate = sdkPreDispatchHandlers[callID] else { throw HanlinHostError.staleContext }
            try validate(arguments)
            observedScopedRemoteRequirement = MCPRemoteToolConsentContext.requiresBoundRemoteConsent
            observedRemoteConsent = MCPRemoteToolConsentContext.expected
            observedHostCall = session.hostCallIdentities[callID]
            calls += 1
            let text = try await operation()
            sdkOutcomeHandlers[callID]?(.succeeded)
            return .init(modelText: text)
        })
    }
    func allToolDefinitions() throws -> [HanlinAISDKToolDefinition] { [definition()] }
    func descriptor(for alias: String) -> HanlinToolDescriptor? { alias == "local_receipt" ? toolDescriptor : nil }
    func isMCP(_ alias: String) -> Bool { false }
    func originalMCPInputSchema(for alias: String) -> Data? { nil }
    func mcpServerID(for alias: String) -> UUID? { nil }
}
