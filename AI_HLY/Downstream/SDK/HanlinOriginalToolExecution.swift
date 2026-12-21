import Foundation
import HanlinAgentCore
import HanlinChatCore
import HanlinHostContracts
import HanlinPlatformContracts

/// Original application tool boundary. Implementations provide existing tool
/// definitions and receipt observers; they do not replace dispatch policy.
@MainActor
protocol HanlinOriginalToolSource: AnyObject {
    var catalogGeneration: UUID { get }
    var session: AssistantCapabilitySession { get }
    func allToolDefinitions() throws -> [HanlinAISDKToolDefinition]
    func descriptor(for alias: String) -> HanlinToolDescriptor?
    func isMCP(_ alias: String) -> Bool
    func originalMCPInputSchema(for alias: String) -> Data?
    func mcpServerID(for alias: String) -> UUID?
    var sdkProgressHandlers: [String: @MainActor @Sendable (String) -> Void] { get set }
    var sdkPreDispatchHandlers: [String: @MainActor @Sendable (String) throws -> Void] { get set }
    var sdkPreDispatchFailureHandlers: [String: @MainActor @Sendable (Error) -> Void] { get set }
    var sdkOutcomeHandlers: [String: @MainActor @Sendable (NativeToolExecutionOutcome) -> Void] { get set }
}

/// Extracted from HanlinAppHostIntegration. The application and embedding
/// component share exact-schema validation, original scoped consent, dispatch
/// revalidation, cancellation and honest effect receipts in this one owner.
@MainActor
final class HanlinOriginalToolExecution {
    private let source: @MainActor () -> (any HanlinOriginalToolSource)?
    private let context: @MainActor (HanlinHostSession) async throws -> HanlinHostContext
    private let catalog: @MainActor (HanlinHostContext) async throws -> HanlinHostCatalog
    private let definitionForAlias: @MainActor (String) -> HanlinAISDKToolDefinition?
    private let validateCurrent: @MainActor (HanlinHostSession) throws -> Void
    private let confirmInvocation: @MainActor (HanlinHostInvocation, HanlinToolApprovalScope) async -> Bool
    private var validationPlans: [Data: HanlinHostSchemaValidation] = [:]
    private var executions: [HanlinToolInvocationID: Task<HanlinAISDKToolExecutionOutput, Error>] = [:]
    typealias ContributionValidation = @MainActor @Sendable () async throws -> Void
    private struct ContributionExecution {
        let token: UUID
        let task: Task<HanlinHostExecutionResult, Error>
    }
    private var contributionExecutions: [HanlinToolInvocationID: ContributionExecution] = [:]

    init(source: @escaping @MainActor () -> (any HanlinOriginalToolSource)?,
         context: @escaping @MainActor (HanlinHostSession) async throws -> HanlinHostContext,
         catalog: @escaping @MainActor (HanlinHostContext) async throws -> HanlinHostCatalog,
         definitionForAlias: @escaping @MainActor (String) -> HanlinAISDKToolDefinition?,
         validateCurrent: @escaping @MainActor (HanlinHostSession) throws -> Void,
         confirmInvocation: @escaping @MainActor (HanlinHostInvocation, HanlinToolApprovalScope) async -> Bool) {
        self.source = source; self.context = context; self.catalog = catalog
        self.definitionForAlias = definitionForAlias; self.validateCurrent = validateCurrent
        self.confirmInvocation = confirmInvocation
    }

    @MainActor private final class ExecutionObservation {
        var outcome: NativeToolExecutionOutcome?
        var enteredExecutor = false
        var contributionApproval: HanlinToolApprovalScope?
        var denial: HanlinPlatformError?
        var progress: UInt64 = 0
    }

    func execute(_ invocation: HanlinHostInvocation,
                 progress: @escaping HanlinHostProgressHandler) async throws -> HanlinHostExecutionResult {
        let entry: HanlinHostTool
        let definition: HanlinAISDKToolDefinition
        let original: Data
        let deadline: Date
        do {
            _ = try await context(invocation.session)
            guard invocation.expectedRevision == nil else { throw HanlinHostError.unsupportedConditionalWrite }
            let current = try await catalog(invocation.session.context)
            guard current.revision == invocation.request.routingTableRevision,
                  let found = current.tools.first(where: { $0.route.alias == invocation.request.aliasUsed }),
                  found.route.logicalToolID == invocation.request.logicalToolID,
                  found.route.descriptorRevision == invocation.request.descriptorRevision,
                  let foundDefinition = definitionForAlias(invocation.request.aliasUsed),
                  let expiry = invocation.request.deadline, expiry > Date(),
                  let bytes = invocation.originalArgumentsJSON else { throw HanlinHostError.staleContext }
            entry = found; definition = foundDefinition; deadline = expiry; original = bytes
            // MCP must retain the schema from its original wire, and the original adapter
            // must prove the provider projection preserves that exact business schema.
            if source()?.isMCP(entry.route.alias) == true,
               source()?.originalMCPInputSchema(for: entry.route.alias) == nil {
                throw HanlinHostSchemaValidation.Failure.unsupportedSchema
            }
            let plan: HanlinHostSchemaValidation
            if let cached = validationPlans[definition.inputSchemaData] { plan = cached }
            else {
                plan = try HanlinHostSchemaValidation(schemaJSON: definition.inputSchemaData)
                if validationPlans.count >= 8 { validationPlans.removeAll() }
                validationPlans[definition.inputSchemaData] = plan
            }
            try plan.validate(argumentsJSON: original)
            try HanlinHostSchemaValidation.requirePortableProjection(
                originalJSON: original, projected: invocation.request.arguments)
            // Audit the exact existing metadata extraction now and again immediately before the
            // original executor. No replacement metadata parser or alternate business value exists.
            let extraction = ToolInvocationMetadataExtractor.extract(from: String(decoding: original, as: UTF8.self))
            if source()?.isMCP(invocation.request.aliasUsed) == true {
                _ = try MCPClientSession.checkedArguments(extraction.sanitizedArgumentsJSON)
            }
            try HanlinHostSchemaValidation.requireSameValue(originalJSON: original,
                projectedJSON: Data(extraction.sanitizedArgumentsJSON.utf8), removingMetadataKeys: [
                    ToolSchemaDecorator.progressSummaryKey, ToolSchemaDecorator.resultPresentationKey])
            _ = try await context(invocation.session)
            try Task.checkCancellation()
            guard deadline > Date() else { throw HanlinHostError.staleContext }
        } catch { return Self.noDispatch(invocation, error: error) }
        let approvalScope: HanlinToolApprovalScope?
        let remoteConsent: MCPRemoteToolConsent?
        let approvalSource = source()
        do {
            if let serverID = approvalSource?.mcpServerID(for: entry.route.alias) {
                remoteConsent = try await MCPRuntimeProvider.shared.controller.remoteToolConsent(serverID: serverID)
            } else {
                remoteConsent = nil
            }
            try validateCurrent(invocation.session)
            try requireOriginalRoute(entry, definition: definition, source: approvalSource)
            try Task.checkCancellation()
            guard deadline > Date() else { throw HanlinHostError.staleContext }
            approvalScope = try HanlinToolApprovalScopeFactory.scope(
                for: invocation, tool: entry, source: approvalSource, remoteConsent: remoteConsent)
        } catch { return Self.noDispatch(invocation, error: error) }
        if let approvalScope {
            guard await confirmInvocation(invocation, approvalScope) else {
                return Self.noDispatch(invocation, error: HanlinHostError.denied)
            }
            // The sheet can stay open while selection, source, or deadline changes.
            do {
                try Task.checkCancellation()
                _ = try await context(invocation.session)
                guard deadline > Date() else { throw HanlinHostError.staleContext }
                try requireOriginalRoute(entry, definition: definition, source: source())
                try await requireCurrentRemoteConsent(remoteConsent)
                try validateCurrent(invocation.session)
                try requireOriginalRoute(entry, definition: definition, source: approvalSource)
                guard deadline > Date() else { throw HanlinHostError.staleContext }
            } catch { return Self.noDispatch(invocation, error: error) }
        }
        let observation = ExecutionObservation()
        let callID = invocation.providerCallID
        let adapter = source()
        let callIdentity = HanlinHostCallIdentity(session: invocation.session, runID: invocation.runID,
            step: invocation.step, providerCallID: callID, invocationID: invocation.request.id,
            logicalToolID: invocation.request.logicalToolID)
        adapter?.session.hostCallIdentities[callID] = callIdentity
        adapter?.sdkOutcomeHandlers[callID] = { outcome in observation.outcome = outcome }
        adapter?.sdkPreDispatchFailureHandlers[callID] = { error in observation.denial = Self.preDispatchError(error) }
        adapter?.sdkPreDispatchHandlers[callID] = { [weak self] actualArguments in
            do {
                try Task.checkCancellation()
                guard let self, deadline > Date() else {
                    throw HanlinHostError.staleContext
                }
                try self.validateCurrent(invocation.session)
                try self.requireOriginalRoute(entry, definition: definition, source: adapter)
                let currentScope = try HanlinToolApprovalScopeFactory.scope(for: invocation, tool: entry, source: adapter)
                guard currentScope == approvalScope else { throw HanlinHostError.staleContext }
                if let currentScope, !HanlinToolApprovalStore.shared.allows(currentScope) {
                    throw HanlinHostError.denied
                }
                try HanlinHostSchemaValidation.requireSameValue(originalJSON: original,
                    projectedJSON: Data(actualArguments.utf8), removingMetadataKeys: [
                        ToolSchemaDecorator.progressSummaryKey, ToolSchemaDecorator.resultPresentationKey])
                observation.enteredExecutor = true
            } catch {
                observation.denial = Self.preDispatchError(error)
                throw error
            }
        }
        adapter?.sdkProgressHandlers[callID] = { message in
            observation.progress += 1
            if let event = try? HanlinToolProgressEvent(invocationID: invocation.request.id,
                sequence: observation.progress, timestamp: .now, message: message) {
                Task { await progress(event) }
            }
        }
        defer {
            if adapter?.session.hostCallIdentities[callID] == callIdentity {
                adapter?.session.hostCallIdentities[callID] = nil
            }
            adapter?.sdkOutcomeHandlers[callID] = nil
            adapter?.sdkProgressHandlers[callID] = nil
            adapter?.sdkPreDispatchHandlers[callID] = nil
            adapter?.sdkPreDispatchFailureHandlers[callID] = nil
            executions[invocation.request.id] = nil
        }
        let arguments = String(decoding: original, as: UTF8.self)
        let task = Task {
            try Task.checkCancellation()
            _ = try await context(invocation.session)
            try Task.checkCancellation()
            guard deadline > Date() else { throw HanlinHostError.staleContext }
            try requireOriginalRoute(entry, definition: definition, source: adapter)
            try await requireCurrentRemoteConsent(remoteConsent)
            try validateCurrent(invocation.session)
            try requireOriginalRoute(entry, definition: definition, source: adapter)
            guard deadline > Date() else { throw HanlinHostError.staleContext }
            // Metadata tools have no prepared business executor; their existing implementation
            // is read-only. All general operations mark entry at the adapter's actual boundary.
            if entry.writeGuarantee == .readOnly { observation.enteredExecutor = true }
            return try await SkillRuntimeAuthorization.$approved.withValue(approvalScope != nil) {
                try await MCPRemoteToolConsentContext.$requiresBoundRemoteConsent.withValue(true) {
                    try await MCPRemoteToolConsentContext.$expected.withValue(remoteConsent) {
                        try await MCPRemoteToolConsentContext.$originalMCPServerID.withValue(
                            adapter?.mcpServerID(for: entry.route.alias)
                        ) {
                            try await MCPRemoteToolConsentContext.$validateOriginalDispatch.withValue({ actualArguments in
                                guard let check = adapter?.sdkPreDispatchHandlers[callID] else {
                                    throw HanlinHostError.staleContext
                                }
                                try check(actualArguments)
                            }) {
                                #if HANLIN_ASSISTANT_CAPABILITIES_SDK
                                try await definition.execute(arguments, callID)
                                #else
                                try await HanlinAISDKToolAdapter.$originalHostInvocation.withValue(invocation) {
                                    try await definition.execute(arguments, callID)
                                }
                                #endif
                            }
                        }
                    }
                }
            }
        }
        executions[invocation.request.id] = task
        let output: HanlinAISDKToolExecutionOutput
        do {
            output = try await withTaskCancellationHandler(operation: { try await task.value }, onCancel: { task.cancel() })
        } catch {
            if !observation.enteredExecutor { return Self.noDispatch(invocation, error: error) }
            let uncertain = entry.writeGuarantee != .readOnly
            return .init(result: .init(invocationID: invocation.request.id, logicalToolID: invocation.request.logicalToolID,
                outcome: .failed(.init(code: .nativeFailure, userMessage: uncertain
                    ? "The operation outcome is uncertain. Do not retry automatically." : "The host operation failed.")),
                completedAt: .now), effectState: uncertain ? .uncertain : .confirmedNoEffect,
                context: invocation.session.context, reconciliationReference: uncertain ? invocation.request.id.rawValue : nil)
        }
        if let denial = observation.denial { return Self.noDispatch(invocation, error: denial) }
        let effect: HanlinHostEffectState
        if entry.writeGuarantee == .readOnly { effect = .confirmedNoEffect }
        else {
            // A nonempty string or lack of thrown error is not an effect receipt.
            switch observation.outcome {
            case .succeeded?: effect = .confirmedCommitted
            case .invalidArguments?, .rejectedByCapability?, .rejectedByAvailability?: effect = .confirmedNoEffect
            default: effect = .uncertain
            }
        }
        let outcome: HanlinToolOutcome = output.isError
            ? .failed(.init(code: .nativeFailure, userMessage: output.modelText))
            : .completed([.text(output.modelText)])
        return .init(result: .init(invocationID: invocation.request.id, logicalToolID: invocation.request.logicalToolID,
            outcome: outcome, completedAt: .now), effectState: effect, context: invocation.session.context,
            reconciliationReference: effect == .uncertain ? invocation.request.id.rawValue : output.resultReference)
    }

    /// The same original execution owner admits a contributed route against the
    /// aggregate catalog. Domain execution returns its own original effect receipt.
    func executeContribution(_ invocation: HanlinHostInvocation, tool entry: HanlinHostTool,
                             validateSource: @escaping @MainActor @Sendable () async throws -> Void,
                             validateReadDelivery: @MainActor @Sendable () throws -> Void,
                             operation: @escaping @MainActor @Sendable (@escaping ContributionValidation) async throws
                                -> HanlinHostExecutionResult) async -> HanlinHostExecutionResult {
        guard executions[invocation.request.id] == nil,
              contributionExecutions[invocation.request.id] == nil else {
            return Self.noDispatch(invocation, error: HanlinHostError.duplicateInvocation)
        }
        let token = UUID()
        let observation = ExecutionObservation()
        let task = Task<HanlinHostExecutionResult, Error> { @MainActor [weak self] in
            guard let self else { throw HanlinHostError.cancelled }
            try await requireContribution(invocation, tool: entry,
                token: token, validateSource: validateSource)
            guard let schema = entry.originalInputSchemaJSON,
                  let original = invocation.originalArgumentsJSON else { throw HanlinHostError.invalidArguments }
            let plan: HanlinHostSchemaValidation
            if let cached = validationPlans[schema] { plan = cached }
            else {
                plan = try HanlinHostSchemaValidation(schemaJSON: schema)
                if validationPlans.count >= 8 { validationPlans.removeAll() }
                validationPlans[schema] = plan
            }
            try plan.validate(argumentsJSON: original)
            try HanlinHostSchemaValidation.requirePortableProjection(
                originalJSON: original, projected: invocation.request.arguments)
            try requireContributionExecution(invocation.request.id, token: token)
            try validateCurrent(invocation.session)
            try await validateSource()
            try requireContributionExecution(invocation.request.id, token: token)
            try validateCurrent(invocation.session)
            guard let deadline = invocation.request.deadline, deadline > Date() else { throw HanlinHostError.staleContext }
            let approvalScope = try HanlinToolApprovalScopeFactory.scope(for: invocation, tool: entry,
                source: nil, remoteConsent: nil)
            if let approvalScope {
                guard await confirmInvocation(invocation, approvalScope) else { throw HanlinHostError.denied }
            }
            observation.contributionApproval = approvalScope
            let validate: ContributionValidation = { [weak self] in
                guard let self else { throw HanlinHostError.cancelled }
                try await self.requireContribution(invocation, tool: entry,
                    token: token, validateSource: validateSource)
                let current = try HanlinToolApprovalScopeFactory.scope(for: invocation, tool: entry,
                    source: nil, remoteConsent: nil)
                guard current == approvalScope,
                      approvalScope.map({ HanlinToolApprovalStore.shared.allows($0) }) ?? true else {
                    throw HanlinHostError.denied
                }
            }
            try await validate()
            observation.enteredExecutor = true
            let receipt: HanlinHostExecutionResult
            #if HANLIN_ASSISTANT_CAPABILITIES_SDK
            receipt = try await operation(validate)
            #else
            receipt = try await HanlinAISDKToolAdapter.$originalHostInvocation.withValue(invocation) {
                try await operation(validate)
            }
            #endif
            guard receipt.result.invocationID == invocation.request.id,
                  receipt.result.logicalToolID == invocation.request.logicalToolID,
                  receipt.context == invocation.session.context else { throw HanlinHostError.resultMismatch }
            if entry.writeGuarantee == .readOnly {
                guard receipt.effectState == .notDispatched || receipt.effectState == .confirmedNoEffect else {
                    throw HanlinHostError.resultMismatch
                }
                if case .completed = receipt.result.outcome { try await validate() }
            } else if receipt.effectState == .confirmedCommitted {
                guard case .completed = receipt.result.outcome,
                      let reference = receipt.reconciliationReference,
                      !reference.isEmpty, reference.utf8.count <= 4096,
                      !reference.contains("\0") else { throw HanlinHostError.resultMismatch }
            }
            // Never re-admit a completed native write after the domain returns its
            // durable receipt. Cancellation or later revocation cannot erase it.
            return receipt
        }
        contributionExecutions[invocation.request.id] = .init(token: token, task: task)
        defer {
            if contributionExecutions[invocation.request.id]?.token == token {
                contributionExecutions[invocation.request.id] = nil
            }
        }
        do {
            let receipt = try await withTaskCancellationHandler(operation: { try await task.value },
                onCancel: { task.cancel() })
            // Resuming the caller after task.value is another suspension. Keep
            // the final read check synchronous all the way to the return.
            if entry.writeGuarantee == .readOnly, case .completed = receipt.result.outcome {
                try requireContributionExecution(invocation.request.id, token: token)
                try validateCurrent(invocation.session)
                guard let deadline = invocation.request.deadline, deadline > Date() else {
                    throw HanlinHostError.staleContext
                }
                let effective = try HanlinToolApprovalScopeFactory.scope(for: invocation, tool: entry,
                    source: nil, remoteConsent: nil)
                guard effective == observation.contributionApproval,
                      effective.map({ HanlinToolApprovalStore.shared.allows($0) }) ?? true else {
                    throw HanlinHostError.denied
                }
                try validateReadDelivery()
            }
            return receipt
        } catch {
            if !observation.enteredExecutor { return Self.noDispatch(invocation, error: error) }
            let uncertain = entry.writeGuarantee != .readOnly
            return .init(result: .init(invocationID: invocation.request.id, logicalToolID: invocation.request.logicalToolID,
                outcome: .failed(.init(code: .nativeFailure, userMessage: uncertain
                    ? "The operation outcome is uncertain. Do not retry automatically." : "The host operation failed.")),
                completedAt: .now), effectState: uncertain ? .uncertain : .confirmedNoEffect,
                context: invocation.session.context, reconciliationReference: uncertain ? invocation.request.id.rawValue : nil)
        }
    }

    private func requireContribution(_ invocation: HanlinHostInvocation, tool entry: HanlinHostTool,
                                     token: UUID,
                                     validateSource: @MainActor @Sendable () async throws -> Void) async throws {
        try requireContributionExecution(invocation.request.id, token: token)
        try validateCurrent(invocation.session)
        try await validateSource()
        try requireContributionExecution(invocation.request.id, token: token)
        try validateCurrent(invocation.session)
        guard invocation.writeGuarantee == entry.writeGuarantee,
              let deadline = invocation.request.deadline, deadline > Date(),
              invocation.originalArgumentsJSON != nil else { throw HanlinHostError.staleContext }
        if entry.writeGuarantee == .atomicRevisionMutation {
            guard let revision = invocation.expectedRevision, !revision.isEmpty,
                  invocation.session.context.matchesRevision(revision) else {
                throw HanlinHostError.unsupportedConditionalWrite
            }
        } else if invocation.expectedRevision != nil { throw HanlinHostError.unsupportedConditionalWrite }
        guard try await context(invocation.session) == invocation.session.context else { throw HanlinHostError.staleContext }
        try requireContributionExecution(invocation.request.id, token: token)
        try await validateSource()
        let current = try await catalog(invocation.session.context)
        try current.validate()
        try requireContributionExecution(invocation.request.id, token: token)
        try validateCurrent(invocation.session)
        try await validateSource()
        try requireContributionExecution(invocation.request.id, token: token)
        try validateCurrent(invocation.session)
        guard deadline > Date(), current.context == invocation.session.context,
              current.revision == invocation.request.routingTableRevision,
              let found = current.tools.first(where: { $0.route.alias == invocation.request.aliasUsed }),
              found.route.logicalToolID == invocation.request.logicalToolID,
              found.route.descriptorRevision == invocation.request.descriptorRevision,
              found.descriptor == entry.descriptor, found.writeGuarantee == entry.writeGuarantee,
              found.originalInputSchemaJSON == entry.originalInputSchemaJSON,
              found.route.alias == entry.route.alias,
              found.route.logicalToolID == entry.route.logicalToolID,
              found.route.descriptorRevision == entry.route.descriptorRevision else { throw HanlinHostError.staleContext }
    }

    private func requireContributionExecution(_ id: HanlinToolInvocationID, token: UUID) throws {
        try Task.checkCancellation()
        guard let owned = contributionExecutions[id], owned.token == token, !owned.task.isCancelled else {
            throw HanlinHostError.cancelled
        }
    }

    private func requireCurrentRemoteConsent(_ expected: MCPRemoteToolConsent?) async throws {
        guard let expected else { return }
        guard try await MCPRuntimeProvider.shared.controller.remoteToolConsent(
            serverID: expected.serverID) == expected else { throw HanlinHostError.staleContext }
    }

    private func requireOriginalRoute(_ entry: HanlinHostTool, definition: HanlinAISDKToolDefinition,
                                      source adapter: (any HanlinOriginalToolSource)?) throws {
        guard let adapter, source().map(ObjectIdentifier.init) == ObjectIdentifier(adapter),
              let current = try adapter.allToolDefinitions().first(where: { $0.name == entry.route.alias }),
              current.inputSchemaData == definition.inputSchemaData else { throw HanlinHostError.staleContext }
        if let descriptor = adapter.descriptor(for: entry.route.alias) {
            guard descriptor.logicalID == entry.route.logicalToolID,
                  descriptor.descriptorRevision == entry.route.descriptorRevision else { throw HanlinHostError.staleContext }
        } else {
            guard entry.route.logicalToolID.providerInstanceID.rawValue == "hanlin.meta",
                  entry.writeGuarantee == .readOnly else { throw HanlinHostError.staleContext }
        }
    }

    static func preDispatchError(_ error: Error) -> HanlinPlatformError {
        if let error = error as? HanlinPlatformError { return error }
        let code: HanlinErrorCode
        let message: String
        switch error {
        case is CancellationError:
            code = .cancelled
            message = "The operation was cancelled before dispatch."
        case HanlinHostError.denied:
            code = .permissionDenied
            message = "The operation was not approved, or its approval expired. Do not retry it automatically."
        case HanlinHostSchemaValidation.Failure.invalidArguments, HanlinHostError.invalidArguments:
            code = .invalidArguments
            message = "The arguments do not match the tool's input schema. Read the current tool schema and correct the arguments before retrying."
        case HanlinHostSchemaValidation.Failure.lossyProjection:
            code = .schemaProjectionWidensInput
            message = "The tool input cannot be preserved exactly by the current adapter. Repeating the same call will not resolve this."
        case HanlinHostSchemaValidation.Failure.inputTooLarge:
            code = .sizeLimitExceeded
            message = "The tool input exceeds the supported size. Use a smaller input or the tool's supported file reference."
        case HanlinHostSchemaValidation.Failure.unsupportedSchema:
            code = .unsupportedSchemaKeyword
            message = "The original tool schema is unavailable or unsupported. Refresh the available tools before continuing."
        case HanlinHostError.staleContext:
            code = .operationUnavailable
            message = "The conversation, tool catalog, or request deadline changed before dispatch. Continue only with a fresh request in the current conversation."
        default:
            code = .operationUnavailable
            message = "The original operation input or context could not be verified."
        }
        return .init(code: code, userMessage: message + " No operation was dispatched.")
    }

    static func noDispatch(_ invocation: HanlinHostInvocation, error: Error) -> HanlinHostExecutionResult {
        .init(result: .init(invocationID: invocation.request.id, logicalToolID: invocation.request.logicalToolID,
            outcome: .failed(Self.preDispatchError(error)), completedAt: .now), effectState: .notDispatched,
            context: invocation.session.context)
    }

    func cancel(_ invocation: HanlinToolInvocationID) {
        executions[invocation]?.cancel()
        contributionExecutions[invocation]?.task.cancel()
    }

    func revoke() {
        for execution in executions.values { execution.cancel() }
        for execution in contributionExecutions.values { execution.task.cancel() }
    }

}
