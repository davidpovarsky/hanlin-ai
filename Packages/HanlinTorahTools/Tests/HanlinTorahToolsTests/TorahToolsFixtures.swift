import Foundation
import HanlinAgentCore
import HanlinHostContracts
import HanlinPlatformContracts
import TorahInspectorCore
@testable import HanlinTorahTools

// Synthetic domain-boundary fixtures only. These are not a native editor,
// physical shared corpus, real model or signed app acceptance fixture.
actor TorahAuthorityFixture {
    enum MutationMode: Sendable { case complete, throwAfterEntry, changeContextAfterCommit, missingReceipt }
    private(set) var current: HanlinHostContext
    private(set) var reads = 0
    private(set) var nativeCalls = 0
    private(set) var lastCitation: TorahCitation?
    private var permitted = true
    private let mode: MutationMode

    init(context: HanlinHostContext, mode: MutationMode = .complete) {
        current = context; self.mode = mode
    }
    func deny() { permitted = false }
    func revoke() {
        current = .init(namespace: current.namespace, sceneID: current.sceneID, generation: UUID(),
                        objectReference: current.objectReference, selectionReferences: current.selectionReferences,
                        sourceRevision: current.sourceRevision)
    }
    func recordRead() { reads += 1 }
    func access(_ context: HanlinHostContext) throws -> HanlinTorahAccess {
        guard context == current else { throw HanlinHostError.staleContext }
        guard permitted else { throw HanlinHostError.denied }
        return .init(context: context, providerIDs: ["otzaria", "zayit", "sefaria"],
                     operations: Set(HanlinTorahOperation.allCases))
    }
    func invocationAccess(_ invocation: HanlinHostInvocation,
                          operation: HanlinTorahOperation) throws -> HanlinTorahAccess {
        guard invocation.request.routingTableRevision == .init(1) else { throw HanlinHostError.staleContext }
        return try access(invocation.session.context)
    }
    func insert(_ invocation: HanlinHostInvocation, citation: TorahCitation) throws -> HanlinHostExecutionResult {
        _ = try access(invocation.session.context)
        guard current.matchesRevision(invocation.expectedRevision),
              !current.selectionReferences.isEmpty else { throw HanlinHostError.staleContext }
        nativeCalls += 1
        lastCitation = citation
        if mode == .throwAfterEntry { throw CancellationError() }
        if mode == .changeContextAfterCommit { revoke() }
        return .init(result: .init(invocationID: invocation.request.id,
            logicalToolID: invocation.request.logicalToolID, outcome: .completed([.text("Synthetic original receipt")]),
            completedAt: .now), effectState: .confirmedCommitted, context: invocation.session.context,
            reconciliationReference: mode == .missingReceipt ? nil : "fixture/editor/\(nativeCalls)")
    }
}

struct TorahHostFixture: HanlinHostIntegration {
    let contributor: HanlinTorahToolContributor
    let authority: TorahAuthorityFixture
    var apiVersion: HanlinAPIVersion { .init(major: 1, minor: 0) }
    func context(for session: HanlinHostSession) async throws -> HanlinHostContext {
        try await authority.access(session.context).context
    }
    func catalog(for context: HanlinHostContext) async throws -> HanlinHostCatalog {
        .init(revision: .init(1), context: context,
              tools: try await contributor.tools(for: context, alongside: []))
    }
    func execute(_ invocation: HanlinHostInvocation,
                 progress: @escaping HanlinHostProgressHandler) async throws -> HanlinHostExecutionResult {
        await contributor.execute(invocation)
    }
    func cancel(_ invocation: HanlinToolInvocationID) async {}
    func open(_ destination: HanlinHostDestination) async throws -> HanlinHostNavigationResult {
        _ = try await authority.access(destination.context)
        return .queued(requestID: destination.requestID, context: destination.context)
    }
}

struct TorahToolsFixture: Sendable {
    static let source = TorahSourceReference(providerID: "otzaria", stableBookID: "book-א",
        editionID: "מקרא", profileID: "miniTest10", generationID: "fixture-generation",
        canonicalRef: "otzaria:v1:1:0", sectionRef: "otzaria:v1:1:0", startLine: 0)
    let registry: TorahProviderRegistry
    let contributor: HanlinTorahToolContributor
    let authority: TorahAuthorityFixture
    let host: TorahHostFixture
    let dispatcher: HanlinHostDispatcher
    let session: HanlinHostSession

    static func make(native: Bool = false, mode: TorahAuthorityFixture.MutationMode = .complete,
                     read: TorahProviderRegistration.Read? = nil) async throws -> Self {
        let namespace = try HanlinConversationNamespace(app: "fixture.notebook", account: "account",
                                                       workspace: "workspace", space: "space")
        let context = HanlinHostContext(namespace: namespace, sceneID: UUID(), generation: UUID(),
            objectReference: "original-document", selectionReferences: ["original-selection"],
            sourceRevision: "revision-1", localeIdentifier: "he")
        let session = HanlinHostSession(conversationID: UUID(), context: context)
        let authority = TorahAuthorityFixture(context: context, mode: mode)
        let registry = TorahProviderRegistry()
        try await registry.register(.init(descriptor: .init(id: "otzaria", displayName: "Otzaria",
            connectivity: .local, capabilities: [.text], attribution: .init(title: "Fixture"), corpusID: "otzaria"),
            read: { request in
                await authority.recordRead()
                if let read { return try await read(request) }
                return resolved()
            }))
        let hostAuthority = HanlinTorahHostAuthority(
            catalogAccess: { try await authority.access($0) },
            invocationAccess: { try await authority.invocationAccess($0, operation: $1) })
        let insertion: HanlinTorahNativeQuoteInsertion?
        if native {
            insertion = .init(insert: { try await authority.insert($0, citation: $1) })
        } else { insertion = nil }
        let contributor = try HanlinTorahToolContributor(registry: registry, authority: hostAuthority,
                                                        nativeQuoteInsertion: insertion)
        let host = TorahHostFixture(contributor: contributor, authority: authority)
        return .init(registry: registry, contributor: contributor, authority: authority, host: host,
                     dispatcher: HanlinHostDispatcher(host: host), session: session)
    }

    static func resolved(source: TorahSourceReference = source) -> TorahResolvedText {
        .init(source: source, document: .init(providerID: source.providerID, requestedRef: source.canonicalRef,
            canonicalRef: source.canonicalRef, sectionRef: source.sectionRef ?? source.canonicalRef,
            segments: [.init(canonicalRef: source.canonicalRef, text: "בְּרֵאשִׁית בָּרָא", ordinal: 0)],
            version: .init(language: "he", versionTitle: source.editionID, license: "Fixture"),
            rawProviderPayload: "PRIVATE_RAW_PROVIDER_PAYLOAD"))
    }

    static func readArguments() throws -> Data {
        try HanlinJSONValue.object([
            "providerID": .string(source.providerID), "reference": .string(source.canonicalRef),
            "expectedSource": HanlinJSONValue.decodeCanonicalJSON(JSONEncoder().encode(source))
        ]).canonicalJSONData()
    }
    static func citationArguments(source: TorahSourceReference = source) throws -> Data {
        try HanlinJSONValue.object([
            "source": HanlinJSONValue.decodeCanonicalJSON(JSONEncoder().encode(source))
        ]).canonicalJSONData()
    }

    func invocation(_ operation: HanlinTorahOperation, arguments: Data,
                    expectedRevision: String? = nil,
                    projected: HanlinJSONValue? = nil) throws -> HanlinHostInvocation {
        let tool = try HanlinTorahToolDefinition(operation: operation).tool
        return .init(request: .init(id: try .init(validating: UUID().uuidString.lowercased()),
            logicalToolID: tool.route.logicalToolID, aliasUsed: operation.rawValue,
            descriptorRevision: tool.route.descriptorRevision, routingTableRevision: .init(1),
            arguments: try projected ?? HanlinJSONValue.decodeCanonicalJSON(arguments), origin: .assistantModel,
            deadline: Date().addingTimeInterval(30), limits: try .init()),
            session: session, runID: UUID(), step: 0, providerCallID: UUID().uuidString,
            writeGuarantee: tool.writeGuarantee, expectedRevision: expectedRevision,
            originalArgumentsJSON: arguments)
    }

    func dispatch(_ operation: HanlinTorahOperation, arguments: Data, callID: String = UUID().uuidString,
                  runID: UUID = UUID(), expectedRevision: String? = nil) async throws -> HanlinHostExecutionResult {
        let catalog = try await host.catalog(for: session.context)
        return try await dispatcher.dispatch(alias: operation.rawValue,
            argumentsJSON: String(decoding: arguments, as: UTF8.self), providerCallID: callID,
            runID: runID, step: 0, session: session, catalog: catalog, expectedRevision: expectedRevision,
            limits: .init())
    }
}

actor TorahToolGate {
    private var entered = false
    private var released = false
    private var entryWaiters: [CheckedContinuation<Void, Never>] = []
    private var gateWaiters: [CheckedContinuation<Void, Never>] = []
    func enter() async {
        entered = true
        entryWaiters.forEach { $0.resume() }; entryWaiters.removeAll()
        if !released { await withCheckedContinuation { gateWaiters.append($0) } }
    }
    func waitForEntry() async {
        if !entered { await withCheckedContinuation { entryWaiters.append($0) } }
    }
    func release() {
        released = true
        gateWaiters.forEach { $0.resume() }; gateWaiters.removeAll()
    }
}
