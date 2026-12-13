import Foundation
import Observation
import SwiftData
import HanlinAgentCore
import HanlinHostContracts
import HanlinPlatformContracts
import HanlinPresentationKit

/// Adapts the original rowless Home owner to its existing presentation state.
/// The owner-issued binding remains the only execution and persistence authority.
@MainActor @Observable
final class HanlinApplicationAgentHome {
    let profile: HanlinAgentProfile
    let part: MessageRichPart
    private(set) var state: MessageOpenUIStateStore
    private(set) var stateError: (any Error)?
    private(set) var isReleased = false
    private(set) var rendererGeneration: PresentationRendererGeneration?
    private(set) var rendererError: (any Error)?
    private(set) var cancellationError: (any Error)?
    /// Full original outcomes remain separate from local persistence errors.
    /// A denied duplicate attempt does not erase the first operation's receipt.
    private(set) var lastResult: HanlinAgentHostOperationResult?
    private(set) var lastResultInvocation: PresentationToolInvocationContext?
    private(set) var lastFailure: HanlinAgentHostOperationFailure?
    private(set) var lastFailureInvocation: PresentationToolInvocationContext?
    private var pendingInvocations: [UUID: PresentationToolInvocationContext] = [:]
    private var cancelledInvocations: Set<PresentationToolInvocationContext> = []

    @ObservationIgnored private let owner: HanlinAppAgentSessionOwner
    @ObservationIgnored private var retainedAPIManager: APIManager?
    @ObservationIgnored private let binding: HanlinAppAgentSessionOwner.HomeBinding
    @ObservationIgnored private let initialPresentation: MessagePresentationSnapshot
    @ObservationIgnored private let authoredBindings: HanlinObject<String>
    private var persisted: HanlinAgentHomeStateSnapshot
    private var acceptedPresentation: MessagePresentationSnapshot
    @ObservationIgnored private var releaseCompleted = false

    var recordRevision: UInt64? { persisted.recordRevision }
    var stateKey: HanlinAgentHomeStateKey { binding.stateKey }
    var hasUnsavedState: Bool { state.snapshot != acceptedPresentation }
    var pendingInvocationIDs: Set<UUID> { Set(pendingInvocations.keys) }
    var currentRendererResult: HanlinAgentHostOperationResult? {
        guard let invocation = lastResultInvocation, (try? requireInvocation(invocation)) != nil else { return nil }
        return lastResult
    }

    /// The live mount supplies its actual owner, row, scene and resolved
    /// presentation. The sole original factory prepares the tools; retaining its
    /// manager keeps the original weak callbacks alive until release has joined.
    /// Local previews never call this preparation method.
    static func prepare(owner: HanlinAppAgentSessionOwner,
                        conversation: ChatRecords, conversationID: UUID, sceneID: UUID,
                        temporary: Bool, modelContext: ModelContext, profile: HanlinAgentProfile,
                        localeIdentifier: String, part: MessageRichPart,
                        initialPresentation: MessagePresentationSnapshot,
                        requireCurrentProfile: @escaping @MainActor () throws -> Void) async throws
        -> HanlinApplicationAgentHome {
        let manager = APIManager(context: modelContext, agentSessionOwner: owner, expectedAgentProfile: profile)
        defer { withExtendedLifetime(manager) {} }
        let binding = try await manager.prepareAgentHome(conversation: conversation,
            conversationID: conversationID, sceneID: sceneID, temporary: temporary,
            profile: profile, localeIdentifier: localeIdentifier, requireCurrentProfile: requireCurrentProfile)
        do {
            let frozen = try owner.agentHomeProfile(binding)
            guard frozen == profile else { throw HanlinHostError.staleContext }
            let home = try HanlinApplicationAgentHome(owner: owner, binding: binding, profile: frozen,
                part: part, initialPresentation: initialPresentation)
            home.retainedAPIManager = manager
            return home
        } catch {
            let failure = error
            try await owner.releaseAgentHome(binding)
            throw failure
        }
    }

    /// The original Home mount supplies its real resolved part and initial snapshot.
    /// Preview never prepares a Home binding or constructs this live facade.
    init(owner: HanlinAppAgentSessionOwner, binding: HanlinAppAgentSessionOwner.HomeBinding,
         profile: HanlinAgentProfile, part: MessageRichPart,
         initialPresentation: MessagePresentationSnapshot) throws {
        guard try owner.agentHomeProfile(binding) == profile else { throw HanlinHostError.staleContext }
        try Self.validate(profile: profile, part: part, initial: initialPresentation, binding: binding)
        let bindings = try Self.readBindings(from: profile)
        let saved = try owner.agentHomeState(binding)
        let presentation = try Self.presentation(from: saved, initial: initialPresentation, binding: binding)
        self.owner = owner
        self.binding = binding
        self.profile = profile
        self.part = part
        self.initialPresentation = initialPresentation
        authoredBindings = bindings
        persisted = saved
        acceptedPresentation = presentation
        state = MessageOpenUIStateStore(snapshot: presentation)
    }

    func requireCurrent() throws {
        guard !isReleased else { throw HanlinHostError.staleContext }
        guard try owner.agentHomeProfile(binding) == profile else { throw HanlinHostError.staleContext }
        try Self.validate(profile: profile, part: part, initial: state.snapshot, binding: binding)
    }

    /// Only the actual renderer's mounted tuple grants presentation admission.
    /// Retiring an old tuple cannot retire or cancel a newer renderer's callback.
    func rendererLifecycle(_ event: PresentationRendererLifecycleEvent) {
        switch event {
        case .mounted(let next):
            do {
                try requireCurrent()
                try requireRendererIdentity(next)
                let previous = rendererGeneration
                rendererGeneration = next
                rendererError = nil
                if let previous, previous != next { cancelPendingInvocations(for: previous) }
            } catch { rendererError = error }
        case .invalidated(let previous):
            if rendererGeneration == previous { rendererGeneration = nil }
            cancelPendingInvocations(for: previous)
        @unknown default:
            if let previous = rendererGeneration { cancelPendingInvocations(for: previous) }
            rendererGeneration = nil
            rendererError = HanlinHostError.unsupportedVersion
        }
    }

    /// Uses the existing original Query/Mutation context, catalog and owner.
    /// No UI UUID, purpose, alias or retry identity is inferred or manufactured.
    func performToolInvocation(_ action: PresentationAction) async throws -> HanlinAgentHostOperationResult {
        guard action.name == "tool", action.identity == part.identity, action.partID == part.id,
              let invocation = action.toolInvocation else { throw HanlinHostError.denied }
        try requireInvocation(invocation)
        guard action.parameters["kind"] == .string("tool"),
              let key = action.parameters["name"]?.string,
              let input = action.parameters["args"] else { throw HanlinHostError.invalidArguments }
        guard pendingInvocations[invocation.invocationID] == nil else { throw HanlinHostError.duplicateInvocation }
        let arguments = try HanlinJSONValue.decodeCanonicalJSON(JSONEncoder().encode(input))
        pendingInvocations[invocation.invocationID] = invocation
        defer {
            if pendingInvocations[invocation.invocationID] == invocation {
                pendingInvocations.removeValue(forKey: invocation.invocationID)
                cancelledInvocations.remove(invocation)
            }
        }
        let catalog = try await catalog(forToolKey: key)
        try requirePendingInvocation(invocation)
        guard catalog.context == binding.session.context, catalog.tools.count == 1 else {
            throw HanlinHostError.resultMismatch
        }
        let tool = catalog.tools[0]
        let result: HanlinAgentHostOperationResult
        do {
            switch invocation.purpose {
            case .query:
                guard tool.writeGuarantee == .readOnly else { throw HanlinHostError.denied }
                result = try await owner.readHomeQuery(binding, logicalToolID: tool.route.logicalToolID,
                    catalogRevision: catalog.revision, arguments: arguments, invocationID: invocation.invocationID)
            case .explicitAction:
                result = try await owner.executeHomeAction(binding, logicalToolID: tool.route.logicalToolID,
                    catalogRevision: catalog.revision, arguments: arguments, invocationID: invocation.invocationID)
            @unknown default:
                throw HanlinHostError.denied
            }
        } catch let failure as HanlinAgentHostOperationFailure {
            guard failure.session == binding.session,
                  failure.receipt == nil || failure.receipt?.context == binding.session.context else {
                throw HanlinHostError.resultMismatch
            }
            lastFailure = failure
            lastFailureInvocation = invocation
            // notDispatched/receipt:nil describes this denied attempt only. It
            // never proves a previous invocation had no effect or permits replay.
            if (try? requireInvocation(invocation)) != nil { refreshStateAfterOperation() }
            throw failure
        }
        return try acceptOriginalResult(result, invocation: invocation, logicalToolID: tool.route.logicalToolID)
    }

    /// The existing OpenUI callback consumes JSON or text, as in the original
    /// Chat host. Keep the complete original result/receipt for rich result cards
    /// and reject an integer the JavaScript destination cannot represent exactly.
    func performPresentationToolInvocation(_ action: PresentationAction) async throws -> PresentationValue {
        let result = try await performToolInvocation(action)
        let text = result.output.modelText
        guard let json = try? HanlinJSONValue.decodeCanonicalJSON(Data(text.utf8)) else { return .string(text) }
        let value = try HanlinValue(jsonValue: json).jsonValue(destination: .javaScriptBinary64)
        return try JSONDecoder().decode(PresentationValue.self, from: value.canonicalJSONData())
    }

    /// Consumes an actual original owner result; it cannot dispatch another
    /// operation. A form CAS failure must not turn a successful operation into
    /// an execution failure or discard its original receipt and references.
    @discardableResult
    private func acceptOriginalResult(_ result: HanlinAgentHostOperationResult,
                              invocation: PresentationToolInvocationContext,
                              logicalToolID: HanlinLogicalToolID) throws -> HanlinAgentHostOperationResult {
        guard result.session == binding.session, result.receipt.context == binding.session.context,
              result.receipt.result.logicalToolID == logicalToolID,
              invocation.identity == part.identity, invocation.partID == part.id else {
            throw HanlinHostError.resultMismatch
        }
        lastResult = result
        lastResultInvocation = invocation
        try requireInvocation(invocation)
        refreshStateAfterOperation()
        return result
    }

    private func requireRendererIdentity(_ generation: PresentationRendererGeneration) throws {
        guard generation.identity == part.identity, generation.identity == state.identity,
              generation.partID == part.id, generation.generation >= 0,
              generation.generation <= 9_007_199_254_740_991 else { throw HanlinHostError.staleContext }
    }

    private func requireInvocation(_ invocation: PresentationToolInvocationContext) throws {
        try requireCurrent()
        try requireRendererIdentity(invocation.rendererGeneration)
        guard invocation.rendererGeneration == rendererGeneration else { throw HanlinHostError.staleContext }
        guard !invocation.statementID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              invocation.invocationID.uuid.6 & 0xf0 == 0x40,
              invocation.invocationID.uuid.8 & 0xc0 == 0x80 else { throw HanlinHostError.invalidArguments }
    }

    /// Stop may arrive while the original catalog is suspended, before the Owner
    /// has an admitted operation to cancel. Keep that cancellation on this exact
    /// pending context until its preparation exits; it grants no replay authority.
    private func requirePendingInvocation(_ invocation: PresentationToolInvocationContext) throws {
        try requireInvocation(invocation)
        guard pendingInvocations[invocation.invocationID] == invocation,
              !cancelledInvocations.contains(invocation) else { throw HanlinHostError.cancelled }
    }

    private func cancelPendingInvocations(for generation: PresentationRendererGeneration) {
        let invocations = pendingInvocations.values.filter { $0.rendererGeneration == generation }
        for invocation in invocations {
            cancelledInvocations.insert(invocation)
            let owner = owner, binding = binding
            Task { @MainActor [weak self] in
                do { try await owner.cancelAgentHomeInvocation(binding, invocationID: invocation.invocationID) }
                catch { self?.cancellationError = error }
            }
        }
    }

    private func refreshStateAfterOperation() {
        do {
            try requireCurrent()
            let current = try owner.agentHomeState(binding)
            guard current.state == persisted.state else { throw HanlinHostError.storeConflict }
            // Only the record token advances. The accepted form baseline and
            // any local edits change only after a successful original save.
            persisted = current
            if hasUnsavedState { _ = try saveState() }
            else { stateError = nil }
        } catch { stateError = error }
    }

    /// An authored key selects only a configured attachment in the frozen profile.
    /// The original owner supplies the exact live route and catalog revision.
    func catalog(forToolKey authoredKey: String) async throws -> HanlinHostCatalog {
        try requireCurrent()
        guard let selectionKey = authoredBindings[authoredKey] else { throw HanlinHostError.unknownTool }
        let selections = profile.tools.filter { $0.attachment.selectionKey.utf8.elementsEqual(selectionKey.utf8) }
        guard selections.count == 1 else {
            throw selections.isEmpty ? HanlinHostError.unknownTool : .duplicateAlias
        }
        guard selections[0].exposure != .disabled else { throw HanlinHostError.denied }
        let catalog = try await owner.agentHomeCatalog(binding, resolving: selections[0].attachment)
        try requireCurrent()
        return catalog
    }

    /// Read the original acknowledgment without dispatch or local persistence.
    /// Historical call/session/result identities remain unchanged. A retained
    /// receipt can have no payload; missing or uncertain evidence permits no replay.
    func invocationReceipt(_ invocationID: UUID) async throws
        -> HanlinAppAgentSessionOwner.HomeInvocationReceipt {
        try requireCurrent()
        let receipt = try await owner.agentHomeInvocationReceipt(binding, invocationID: invocationID)
        try requireCurrent()
        guard receipt.invocationID == invocationID else { throw HanlinHostError.resultMismatch }
        return receipt
    }

    /// Cancellation retires already-owned work, so it must remain available after
    /// profile or presentation revocation. The owner checks the exact opaque
    /// binding and invocation; no execution admission or replacement scope is used.
    func cancelInvocation(_ invocationID: UUID) async throws {
        if let pending = pendingInvocations[invocationID] { cancelledInvocations.insert(pending) }
        try await owner.cancelAgentHomeInvocation(binding, invocationID: invocationID)
    }

    /// UI revision is deliberately unrelated to the original whole-record CAS.
    /// A failed save keeps both the user's current form and the accepted baseline.
    @discardableResult
    func saveState() throws -> HanlinAgentHomeStateSnapshot {
        do {
            try requireCurrent()
            let candidate = state.snapshot
            let value = try HanlinJSONValue.decodeCanonicalJSON(JSONEncoder().encode(candidate))
            let saved = try owner.saveAgentHomeState(value, binding: binding, replacing: persisted.recordRevision)
            persisted = saved
            acceptedPresentation = candidate
            stateError = nil
            return saved
        } catch {
            stateError = error
            throw error
        }
    }

    /// An explicit recovery can adopt a newer state. Ordinary refresh must not
    /// discard local form changes merely to obtain a newer record revision.
    func reloadState(discardingLocalChanges: Bool = false) throws {
        do {
            try requireCurrent()
            guard discardingLocalChanges || !hasUnsavedState else { throw HanlinHostError.storeConflict }
            let saved = try owner.agentHomeState(binding)
            let presentation = try Self.presentation(from: saved, initial: initialPresentation, binding: binding)
            let replacement = MessageOpenUIStateStore(snapshot: presentation)
            replacement.onChange = state.onChange
            if let previous = rendererGeneration {
                rendererGeneration = nil
                cancelPendingInvocations(for: previous)
            }
            persisted = saved
            acceptedPresentation = presentation
            state = replacement
            stateError = nil
        } catch {
            stateError = error
            throw error
        }
    }

    /// Releasing this opaque binding cannot revoke a newer chat or another scene.
    func release() async throws {
        guard !releaseCompleted else { return }
        isReleased = true
        rendererGeneration = nil
        try await owner.releaseAgentHome(binding)
        releaseCompleted = true
        retainedAPIManager = nil
    }

    /// Versioned authored bindings contain original selection keys only. Source-only
    /// profiles remain renderable and grant no automatic query or action routes.
    private static func readBindings(from profile: HanlinAgentProfile) throws -> HanlinObject<String> {
        guard case .object(let content) = profile.home.content else { throw HanlinHostError.invalidArguments }
        guard content["bindings"] != nil || content["bindingsVersion"] != nil else { return [:] }
        switch content["bindingsVersion"] {
        case .integer(1)?, .number(1)?: break
        default: throw HanlinHostError.unsupportedVersion
        }
        guard case .object(let values)? = content["bindings"] else { throw HanlinHostError.invalidArguments }
        var bindings: HanlinObject<String> = [:]
        for (key, value) in values {
            guard !key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  case .string(let selectionKey) = value, !selectionKey.isEmpty else {
                throw HanlinHostError.invalidArguments
            }
            bindings[key] = selectionKey
        }
        return bindings
    }

    private static func validate(profile: HanlinAgentProfile, part: MessageRichPart,
                                 initial: MessagePresentationSnapshot,
                                 binding: HanlinAppAgentSessionOwner.HomeBinding) throws {
        try profile.validate()
        guard profile.id == binding.stateKey.profileID,
              profile.revision == binding.stateKey.profileRevision,
              initial.identity.appID == binding.session.context.namespace.app,
              initial.identity.conversationID == binding.stateKey.conversationID,
              initial.identity.messageID == profile.id,
              initial.profile.appID == initial.identity.appID,
              part.identity == initial.identity,
              part.id == "agent-home-\(profile.id.uuidString)-\(profile.revision)",
              part.isComplete,
              part.catalogVersions == initial.profile.catalogs.map(\.reference),
              profile.home.kind == .openUI,
              case .object(let content) = profile.home.content,
              case .string(let source)? = content["source"],
              !source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              case .openUI(let program, let target) = part.payload,
              program.utf8.elementsEqual(source.utf8), initial.profile.renderTargets.contains(target) else {
            throw HanlinHostError.staleContext
        }
    }

    private static func presentation(from saved: HanlinAgentHomeStateSnapshot,
                                     initial: MessagePresentationSnapshot,
                                     binding: HanlinAppAgentSessionOwner.HomeBinding) throws -> MessagePresentationSnapshot {
        guard let value = saved.state else { return initial }
        try value.validate(conversationID: binding.stateKey.conversationID)
        guard value.key == binding.stateKey else { throw HanlinHostError.invalidRecord }
        let snapshot = try JSONDecoder().decode(MessagePresentationSnapshot.self, from: value.value.canonicalJSONData())
        guard snapshot.identity == initial.identity, snapshot.profile == initial.profile else {
            throw HanlinHostError.invalidRecord
        }
        return snapshot
    }
}
