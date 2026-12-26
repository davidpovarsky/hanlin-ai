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
        let request = HanlinToolInvocationRequest(id: try .init(validating: UUID().uuidString.lowercased()),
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
