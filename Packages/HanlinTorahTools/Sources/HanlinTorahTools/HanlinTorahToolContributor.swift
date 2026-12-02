import Foundation
import HanlinAgentCore
import HanlinHostContracts
import HanlinPlatformContracts
import TorahInspectorCore

/// A finite domain contribution to the ORIGINAL host catalog/executor.
/// Use the same instance from the existing host execute switch for embedded and
/// external calls. The original HanlinHostDispatcher owns reservations, deadlines,
/// cancellation, receipt retention and replay prevention; this is not a dispatcher.
public struct HanlinTorahToolContributor: Sendable {
    private let registry: TorahProviderRegistry
    private let authority: HanlinTorahHostAuthority
    private let nativeQuoteInsertion: HanlinTorahNativeQuoteInsertion?
    private let definitions: [HanlinTorahOperation: HanlinTorahToolDefinition]

    public init(registry: TorahProviderRegistry, authority: HanlinTorahHostAuthority,
                nativeQuoteInsertion: HanlinTorahNativeQuoteInsertion? = nil) throws {
        self.registry = registry
        self.authority = authority
        self.nativeQuoteInsertion = nativeQuoteInsertion
        definitions = try Dictionary(uniqueKeysWithValues: HanlinTorahOperation.allCases.map {
            ($0, try HanlinTorahToolDefinition(operation: $0))
        })
    }

    public func recognizes(_ invocation: HanlinHostInvocation) -> Bool {
        guard let operation = HanlinTorahOperation(rawValue: invocation.request.aliasUsed),
              let definition = definitions[operation] else { return false }
        return invocation.request.logicalToolID == definition.tool.route.logicalToolID
            && invocation.request.descriptorRevision == definition.tool.route.descriptorRevision
    }

    /// Returns only this contribution. The host combines it with its original
    /// entries and computes the full original catalog revision. Alias/identity
    /// collisions fail instead of adding a second legacy read/search route.
    public func tools(for context: HanlinHostContext,
                      alongside existing: [HanlinHostTool]) async throws -> [HanlinHostTool] {
        try Task.checkCancellation()
        let access = try await authority.catalogAccess(context)
        try Task.checkCancellation()
        try access.validate(context: context)
        let providers = await registry.descriptors()
        try Task.checkCancellation()
        let current = try await authority.catalogAccess(context)
        try Task.checkCancellation()
        try current.validate(context: context)
        guard current == access else { throw HanlinHostError.staleContext }
        let permitted = providers.filter { access.providerIDs.contains($0.id) }
        let hasText = permitted.contains { $0.capabilities.contains(.text) }
        let hasSearch = permitted.contains { $0.capabilities.contains(.search) }
        let offered = HanlinTorahOperation.allCases.filter { operation in
            guard access.operations.contains(operation) else { return false }
            switch operation {
            case .read, .cite: return hasText
            case .search: return hasSearch
            case .insertQuote:
                return hasText && nativeQuoteInsertion != nil && access.hasNativeInsertionAnchor
            }
        }.compactMap { definitions[$0]?.tool }
        let aliases = Set(existing.map(\.route.alias))
        let identities = Set(existing.map(\.route.logicalToolID))
        guard !offered.contains(where: {
            aliases.contains($0.route.alias) || identities.contains($0.route.logicalToolID)
        }) else { throw HanlinHostError.duplicateAlias }
        return offered
    }

    /// Pre-native failures return explicit no-dispatch metadata. Once the original
    /// mutation callback is entered, thrown/malformed outcomes remain uncertain.
    /// The original dispatcher must retain the result before suppressing stale or
    /// cancelled delivery; do not use this method as an alternative permission path.
    public func execute(_ invocation: HanlinHostInvocation) async -> HanlinHostExecutionResult {
        let startedAt = Date()
        var enteredNativeMutation = false
        var enteredProviderRead = false
        do {
            guard let operation = HanlinTorahOperation(rawValue: invocation.request.aliasUsed),
                  let definition = definitions[operation] else { throw HanlinHostError.unknownTool }
            try validateInvocation(invocation, definition: definition, operation: operation)
            guard let original = invocation.originalArgumentsJSON else { throw HanlinHostError.invalidArguments }
            try definition.validation.validate(argumentsJSON: original)
            try HanlinHostSchemaValidation.requirePortableProjection(
                originalJSON: original, projected: invocation.request.arguments)
            let access = try await requireAccess(invocation, operation: operation)
            let decoder = JSONDecoder()
            switch operation {
            case .read:
                let arguments = try decoder.decode(ReadArguments.self, from: original)
                try requireProvider(arguments.providerID, access: access)
                enteredProviderRead = true
                let resolved = try await registry.read(
                    .init(reference: arguments.reference, expectedSource: arguments.expectedSource),
                    providerID: arguments.providerID, allowNetwork: access.allowNetwork)
                try await requireUnchanged(access, invocation: invocation, operation: operation)
                return try completed(ReadOutput(resolved), invocation: invocation, startedAt: startedAt)
            case .search:
                let arguments = try decoder.decode(SearchArguments.self, from: original)
                let providers = await registry.descriptors()
                try await requireUnchanged(access, invocation: invocation, operation: operation)
                let cursors = arguments.cursors ?? [:]
                let requested = arguments.providerIDs
                    ?? (cursors.isEmpty
                        ? providers.filter { access.providerIDs.contains($0.id) && $0.capabilities.contains(.search) }.map(\.id)
                        : Array(cursors.keys))
                for provider in requested { try requireProvider(provider, access: access) }
                guard Set(cursors.keys).isSubset(of: Set(requested)) else {
                    throw HanlinHostError.invalidArguments
                }
                enteredProviderRead = true
                let page = try await registry.search(.init(query: arguments.query,
                    providerIDs: requested, limitPerProvider: arguments.limitPerProvider ?? 25,
                    cursors: cursors, allowNetwork: access.allowNetwork))
                try await requireUnchanged(access, invocation: invocation, operation: operation)
                for hit in page.hits {
                    try requireProvider(hit.source.providerID, access: access)
                }
                return try completed(SearchOutput(page), invocation: invocation, startedAt: startedAt)
            case .cite, .insertQuote:
                let arguments = try decoder.decode(CitationArguments.self, from: original)
                try arguments.source.validate()
                try requireProvider(arguments.source.providerID, access: access)
                if operation == .insertQuote {
                    guard nativeQuoteInsertion != nil, access.hasNativeInsertionAnchor,
                          invocation.expectedRevision != nil,
                          access.context.matchesRevision(invocation.expectedRevision) else {
                        throw HanlinHostError.unsupportedConditionalWrite
                    }
                }
                enteredProviderRead = true
                let citation = try await registry.citation(for: arguments.source,
                    segmentReferences: arguments.segmentReferences ?? [],
                    allowNetwork: access.allowNetwork)
                guard citation.text.utf8.count <= 262_144 else {
                    throw HanlinHostError.outputLimitExceeded
                }
                try await requireUnchanged(access, invocation: invocation, operation: operation)
                if operation == .cite {
                    return try completed(citation, invocation: invocation, startedAt: startedAt)
                }
                guard let nativeQuoteInsertion else { throw HanlinHostError.unsupportedConditionalWrite }
                // No await between this check and entering the original callback.
                // The callback still MUST repeat native revision/selection/consent
                // atomically at its actual mutation boundary after its own awaits.
                try checkLifetime(invocation)
                enteredNativeMutation = true
                let receipt = try await nativeQuoteInsertion.insert(invocation, citation)
                try validateReceipt(receipt, for: invocation)
                // Do not throw on cancellation/freshness here and lose a confirmed
                // original receipt. The existing dispatcher retains it first, then
                // applies its live-context/output/cancellation publication checks.
                return receipt
            }
        } catch {
            return failure(error, invocation: invocation, startedAt: startedAt,
                           enteredNativeMutation: enteredNativeMutation, enteredProviderRead: enteredProviderRead)
        }
    }

    private func validateInvocation(_ invocation: HanlinHostInvocation,
                                    definition: HanlinTorahToolDefinition,
                                    operation: HanlinTorahOperation) throws {
        try checkLifetime(invocation)
        guard invocation.request.logicalToolID == definition.tool.route.logicalToolID,
              invocation.request.descriptorRevision == definition.tool.route.descriptorRevision,
              invocation.writeGuarantee == definition.tool.writeGuarantee,
              invocation.request.origin == .assistantModel else { throw HanlinHostError.invalidArguments }
        if operation != .insertQuote, invocation.expectedRevision != nil {
            throw HanlinHostError.unsupportedConditionalWrite
        }
    }

    private func requireAccess(_ invocation: HanlinHostInvocation,
                               operation: HanlinTorahOperation) async throws -> HanlinTorahAccess {
        try checkLifetime(invocation)
        let access = try await authority.invocationAccess(invocation, operation)
        try checkLifetime(invocation)
        try access.validate(context: invocation.session.context)
        guard access.operations.contains(operation) else { throw HanlinHostError.denied }
        return access
    }

    private func requireUnchanged(_ access: HanlinTorahAccess, invocation: HanlinHostInvocation,
                                  operation: HanlinTorahOperation) async throws {
        let current = try await requireAccess(invocation, operation: operation)
        guard current == access else { throw HanlinHostError.staleContext }
    }

    private func checkLifetime(_ invocation: HanlinHostInvocation) throws {
        try Task.checkCancellation()
        guard let deadline = invocation.request.deadline, deadline > Date() else {
            throw HanlinHostError.deadlineExceeded
        }
    }

    private func requireProvider(_ providerID: String, access: HanlinTorahAccess) throws {
        guard HanlinTorahAccess.validProviderID(providerID), access.providerIDs.contains(providerID) else {
            throw HanlinHostError.denied
        }
    }

    private func completed<Value: Encodable>(_ value: Value, invocation: HanlinHostInvocation,
                                             startedAt: Date) throws -> HanlinHostExecutionResult {
        try checkLifetime(invocation)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let data = try encoder.encode(value)
        guard data.count <= invocation.request.limits.maximumOutputBytes else {
            throw HanlinHostError.outputLimitExceeded
        }
        // Textual JSON preserves exact original Unicode and integer source
        // addresses without a lossy numeric projection through a UI DTO.
        let result = HanlinHostExecutionResult(
            result: .init(invocationID: invocation.request.id, logicalToolID: invocation.request.logicalToolID,
                          outcome: .completed([.text(String(decoding: data, as: UTF8.self))]),
                          startedAt: startedAt, completedAt: .now),
            effectState: .confirmedNoEffect, context: invocation.session.context)
        guard try encoder.encode(result).count <= invocation.request.limits.maximumOutputBytes else {
            throw HanlinHostError.outputLimitExceeded
        }
        return result
    }

    private func validateReceipt(_ receipt: HanlinHostExecutionResult,
                                 for invocation: HanlinHostInvocation) throws {
        guard receipt.result.invocationID == invocation.request.id,
              receipt.result.logicalToolID == invocation.request.logicalToolID,
              receipt.context == invocation.session.context else { throw HanlinHostError.resultMismatch }
        if receipt.effectState == .confirmedCommitted {
            guard case .completed = receipt.result.outcome,
                  let reference = receipt.reconciliationReference,
                  !reference.isEmpty, reference.utf8.count <= 4_096, !reference.contains("\0") else {
                throw HanlinHostError.resultMismatch
            }
        }
    }

    private func failure(_ error: any Error, invocation: HanlinHostInvocation, startedAt: Date,
                         enteredNativeMutation: Bool, enteredProviderRead: Bool) -> HanlinHostExecutionResult {
        let code: HanlinErrorCode
        let message: String
        if enteredNativeMutation {
            code = .nativeFailure
            message = "The original editor outcome is uncertain. Reconcile this invocation; do not retry automatically."
        } else if error is CancellationError {
            code = .cancelled
            message = "The Torah operation was cancelled before any native mutation."
        } else {
            switch error as? HanlinHostError {
            case .denied:
                code = .permissionDenied; message = "The original host does not permit this Torah operation."
            case .staleContext, .invalidContext:
                code = .operationUnavailable; message = "The original source, selection or document is no longer current."
            case .deadlineExceeded:
                code = .timedOut; message = "The Torah operation expired before any native mutation."
            case .outputLimitExceeded:
                code = .resourceLimitExceeded; message = "The requested Torah result exceeds the allowed output size."
            case .unsupportedConditionalWrite:
                code = .operationUnavailable; message = "An original atomic editor and current selection are required."
            case .invalidArguments:
                code = .invalidArguments; message = "The Torah arguments do not match the declared exact source schema."
            default:
                if error is HanlinHostSchemaValidation.Failure || error is DecodingError {
                    code = .invalidArguments; message = "The Torah arguments do not match the declared exact source schema."
                } else {
                    code = .operationUnavailable; message = "The original Torah provider could not complete this operation."
                }
            }
        }
        return .init(result: .init(invocationID: invocation.request.id,
            logicalToolID: invocation.request.logicalToolID,
            outcome: .failed(.init(code: code, userMessage: message)), startedAt: startedAt, completedAt: .now),
            effectState: enteredNativeMutation ? .uncertain : (enteredProviderRead ? .confirmedNoEffect : .notDispatched),
            context: invocation.session.context)
    }
}

private struct ReadArguments: Decodable {
    let providerID: String
    let reference: String
    let expectedSource: TorahSourceReference?
}
private struct SearchArguments: Decodable {
    let query: String
    let providerIDs: [String]?
    let limitPerProvider: Int?
    let cursors: [String: String]?
}
private struct CitationArguments: Decodable {
    let source: TorahSourceReference
    let segmentReferences: [String]?
}

/// Explicit projection excludes rawProviderPayload and local engine details.
private struct ReadOutput: Encodable {
    let source: TorahSourceReference
    let segments: [TorahTextSegment]
    let version: TorahTextVersionMetadata
    let sectionRef: String
    let hebrewSectionRef: String?
    let previousSectionRef: String?
    let nextSectionRef: String?
    init(_ resolved: TorahResolvedText) {
        source = resolved.source
        segments = resolved.document.segments
        version = resolved.document.version
        sectionRef = resolved.document.sectionRef
        hebrewSectionRef = resolved.document.hebrewSectionRef
        previousSectionRef = resolved.document.previousSectionRef
        nextSectionRef = resolved.document.nextSectionRef
    }
}

private struct SearchOutput: Encodable {
    struct Failure: Encodable {
        let providerID: String
        let code: String
    }
    let hits: [TorahSearchHit]
    let nextCursors: [String: String]
    let failures: [Failure]
    let searchedProviderIDs: [String]
    let exhaustedProviderIDs: [String]

    init(_ page: TorahUnifiedSearchPage) {
        hits = page.hits; nextCursors = page.nextCursors
        searchedProviderIDs = page.searchedProviderIDs; exhaustedProviderIDs = page.exhaustedProviderIDs
        failures = page.failures.map { failure in
            let code: String
            switch failure.error {
            case .networkDisabled: code = "network_disabled"
            case .capabilityUnavailable: code = "capability_unavailable"
            case .unavailable: code = "provider_unavailable"
            case .staleProvider, .staleSource: code = "stale_source"
            case .invalidRequest: code = "invalid_request"
            case .invalidResponse: code = "invalid_response"
            case .invalidRegistration, .duplicateProvider, .providerFailure: code = "provider_failure"
            }
            return .init(providerID: failure.providerID, code: code)
        }
    }
}
