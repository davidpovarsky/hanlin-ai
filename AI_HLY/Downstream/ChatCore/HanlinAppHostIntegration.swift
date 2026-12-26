import CryptoKit
import Foundation
import HanlinAgentCore
import HanlinChatCore
import HanlinHostContracts
import HanlinPlatformContracts

/// A finite contribution to this application's original Host. A domain adapter
/// keeps its existing catalog and execution implementation; it owns no dispatcher
/// or replacement permission store.
public protocol HanlinApplicationToolContributor: Sendable {
    @MainActor func tools(for context: HanlinHostContext,
                          alongside original: [HanlinHostTool]) async throws -> [HanlinHostTool]
    @MainActor func recognizes(_ invocation: HanlinHostInvocation) -> Bool

    /// Call validateCurrent inside the domain authority before and after its
    /// awaited work, and before native dispatch. It checks the original issued
    /// route, cancellation and effective consent without opening another dialog.
    /// A native mutation must return its correlated durable effect receipt.
    @MainActor func execute(_ invocation: HanlinHostInvocation,
                            progress: @escaping HanlinHostProgressHandler,
                            validateCurrent: @escaping @MainActor @Sendable () async throws -> Void)
        async throws -> HanlinHostExecutionResult
}

/// Adopt for reads whose authority depends on product state outside the SDK.
/// Capture an immutable witness for this invocation before suspension. The
/// returned check must synchronously reject a changed lifetime, selection,
/// revision or permission, including changes away and back to the same values.
public protocol HanlinApplicationReadDeliveryAuthority: HanlinApplicationToolContributor {
    @MainActor func readDeliveryCheck(for invocation: HanlinHostInvocation) throws
        -> @MainActor @Sendable () throws -> Void
}

extension HanlinApplicationHostServices {
    /// Installs once into the concrete original Host and returns these same
    /// services, including their private provenance, optional ports and observers.
    /// This does not grant composer or request permissions. Explicitly prepared
    /// contributions remain subject to the original resolved selection and ceilings.
    @MainActor
    public func installingToolContribution(_ contribution: any HanlinApplicationToolContributor,
                                          for session: HanlinHostSession) async throws -> Self {
        guard let original = host as? HanlinAppHostIntegration,
              let profileSource = capabilities as? HanlinAppHostIntegration,
              profileSource === original else { throw HanlinHostError.unsupportedProviderCapability }
        try await original.installToolContribution(contribution, for: session) {
            _ = try originalDisplayedLifetime(for: session)
        }
        return self
    }
}

/// Projects original application authority and a finite contribution into one Host catalog.
/// Original tools retain their adapter and native policies; contributions keep this Host's
/// admission and consent boundary plus their original domain authority and effect receipts.
@MainActor
final class HanlinAppHostIntegration: HanlinHostIntegration, HanlinHostAgentProfileSource, HanlinHostInteractionSource {
    nonisolated let apiVersion = HanlinAPIVersion(major: 1, minor: 1)
    let identity: HanlinHostSession
    var splitCoordinator = HanlinAppSplitOriginCoordinator.shared
    // The actual original Session also proves contributed invocation reservations.
    weak var splitSession: HanlinAgentSession?
    var splitRowReference: (@MainActor @Sendable () -> HanlinAppAgentRowReference?)?
    var toolAdapter: HanlinAISDKToolAdapter? {
        didSet {
            if oldValue?.contributionHost === self { oldValue?.contributionHost = nil }
            toolAdapter?.contributionHost = self
        }
    }
    private let toolPreparation: HanlinApplicationToolPreparation?
    var confirmInvocation: (@MainActor @Sendable (HanlinHostInvocation, HanlinToolApprovalScope) async -> Bool)?
    private let store: HanlinAppConversationStore
    private let isCurrent: @MainActor @Sendable () -> Bool
    private var definitions: [String: HanlinAISDKToolDefinition] = [:]
    private struct CatalogCache {
        let adapterID: ObjectIdentifier?
        let generation: UUID?
        let includesSplit: Bool
        let catalog: HanlinHostCatalog
    }
    private var catalogCache: CatalogCache?
    private struct CatalogSource: Equatable {
        let adapterID: ObjectIdentifier?
        let generation: UUID?
        let includesSplit: Bool
    }
    private struct ToolContribution {
        let id = UUID()
        let source: any HanlinApplicationToolContributor
    }
    private var toolContribution: ToolContribution?
    private var isInstallingContribution = false
    private var catalogSource: CatalogSource {
        .init(adapterID: toolAdapter.map(ObjectIdentifier.init),
              generation: toolAdapter?.catalogGeneration, includesSplit: supportsSplit)
    }
    private var selectedProfile: HanlinAgentProfile? {
        toolAdapter?.session.agentProfile ?? HanlinAgentProfileContext.current
    }
    private lazy var originalExecution = HanlinOriginalToolExecution(
        source: { [weak self] in self?.toolAdapter },
        context: { [weak self] session in
            guard let self else { throw HanlinHostError.staleContext }
            return try await self.context(for: session)
        },
        catalog: { [weak self] context in
            guard let self else { throw HanlinHostError.staleContext }
            return try await self.catalog(for: context)
        },
        definitionForAlias: { [weak self] alias in self?.definitions[alias] },
        validateCurrent: { [weak self] session in
            guard let self, self.isCurrent(), session == self.identity else { throw HanlinHostError.staleContext }
            _ = try self.store.requireOriginalConversation()
        },
        confirmInvocation: { [weak self] invocation, scope in
            guard let confirm = self?.confirmInvocation else { return false }
            return await confirm(invocation, scope)
        })

    var permitsSplit: Bool { !store.isChild }

    init(identity: HanlinHostSession, store: HanlinAppConversationStore,
         toolPreparation: HanlinApplicationToolPreparation? = nil,
         isCurrent: @escaping @MainActor @Sendable () -> Bool) {
        self.identity = identity; self.store = store; self.isCurrent = isCurrent
        self.toolPreparation = toolPreparation
    }

    func context(for session: HanlinHostSession) async throws -> HanlinHostContext {
        guard isCurrent(), session == identity else { throw HanlinHostError.staleContext }
        _ = try store.requireOriginalConversation()
        return identity.context
    }

    func catalog(for context: HanlinHostContext) async throws -> HanlinHostCatalog {
        try await catalogProjection(for: context).catalog
    }

    fileprivate func installToolContribution(_ contribution: any HanlinApplicationToolContributor,
                                             for session: HanlinHostSession,
                                             validateOrigin: @MainActor () throws -> Void) async throws {
        guard toolContribution == nil, !isInstallingContribution else { throw HanlinHostError.duplicateAlias }
        isInstallingContribution = true
        defer { isInstallingContribution = false }
        try Task.checkCancellation()
        try validateOrigin()
        _ = try await context(for: session)
        let original = try await originalCatalog(for: session.context)
        let source = catalogSource
        let additional = try await contribution.tools(for: session.context, alongside: original.tools)
        try Task.checkCancellation()
        _ = try await context(for: session)
        try validateOrigin()
        guard catalogSource == source, toolContribution == nil else { throw HanlinHostError.staleContext }
        try requireContributionReservations(additional)
        _ = try HanlinOriginalToolCatalog.appending(additional, to: original)
        toolContribution = .init(source: contribution)
    }

    private func catalogProjection(for context: HanlinHostContext) async throws
        -> (catalog: HanlinHostCatalog, additional: [HanlinHostTool]) {
        let original = try await originalCatalog(for: context)
        guard let contribution = toolContribution else {
            guard toolPreparation == nil else { throw HanlinHostError.unsupportedProviderCapability }
            return (original, [])
        }
        if toolPreparation == nil, toolAdapter?.session.capabilityRestriction != nil { return (original, []) }
        let source = catalogSource
        let offered = try await contribution.source.tools(for: context, alongside: original.tools)
        try Task.checkCancellation()
        _ = try await self.context(for: identity)
        guard toolContribution?.id == contribution.id, catalogSource == source else { throw HanlinHostError.staleContext }
        try toolAdapter?.requireCurrentToolPreparation(toolPreparation)
        guard toolPreparation != nil || toolAdapter?.session.capabilityRestriction == nil else {
            throw HanlinHostError.staleContext
        }
        try requireContributionReservations(offered)
        let additional = offered.filter(contributionIsPermitted)
        try requireDirectContributionsAvailable(additional)
        let combined = try HanlinOriginalToolCatalog.appending(additional, to: original)
        return (combined, additional)
    }

    func availableToolAliases(for adapter: HanlinAISDKToolAdapter) async throws -> Set<String> {
        guard toolAdapter === adapter, toolPreparation != nil else { throw HanlinHostError.staleContext }
        let projection = try await catalogProjection(for: identity.context)
        guard toolAdapter === adapter else { throw HanlinHostError.staleContext }
        return Set(projection.catalog.tools.map(\.route.alias))
    }

    private func contributionIsPermitted(_ tool: HanlinHostTool) -> Bool {
        guard toolPreparation != nil else { return toolAdapter?.session.capabilityRestriction == nil }
        guard let toolAdapter else { return true }
        return toolAdapter.preparedTools.permitsAlias(tool.route.alias)
            && toolAdapter.session.permitsToolAlias(tool.route.alias)
    }

    private func requireDirectContributionsAvailable(_ offered: [HanlinHostTool]) throws {
        guard let toolPreparation, let toolAdapter else { return }
        let available = Set(offered.map(\.route.alias))
        let explicit = toolAdapter.session.explicitlySelectedToolAliases
            .intersection(toolPreparation.aliases).filter(toolAdapter.session.permitsToolAlias)
        guard explicit.isSubset(of: available) else { throw HanlinHostError.unknownTool }
        for selection in toolAdapter.session.agentProfile?.tools ?? [] where selection.exposure == .direct {
            let required = Set(toolAdapter.session.resolvedAliases(for: selection.attachment,
                using: toolAdapter.preparedTools)).intersection(toolPreparation.aliases)
                .filter(toolAdapter.session.permitsToolAlias)
            guard required.isSubset(of: available) else {
                throw HanlinComposerCapabilityError.unavailable(selection.attachment.title)
            }
        }
    }

    private func requireContributionReservations(_ tools: [HanlinHostTool]) throws {
        try toolAdapter?.requireCurrentToolPreparation(toolPreparation)
        try toolPreparation?.requireMatchingDeclarations(tools)
        var aliases: Set<String> = [Self.splitAlias, LoadSkillTool.toolName, ReadSkillResourceTool.toolName,
            ToolSearchTool.toolName, ReadToolResultTool.toolName, ToolSchemaDecorator.reportProgressName]
        var identities: Set<HanlinLogicalToolID> = [try Self.splitTool().route.logicalToolID]
        if let toolAdapter {
            // Profile visibility cannot transfer an original native/provider route
            // to a contribution. The already prepared authority retains its names.
            let reserved = toolAdapter.preparedTools.authority.backendRoutes.filter {
                toolPreparation == nil || !$0.backend.isDeclaredContribution
            }
            let declared = toolPreparation == nil ? Set<String>() : toolAdapter.preparedTools.declaredContributionAliases
            aliases.formUnion(Set(toolAdapter.preparedTools.authority.schemasByAlias.keys).subtracting(declared))
            identities.formUnion(reserved.map(\.route.logicalToolID))
        }
        guard !tools.contains(where: {
            aliases.contains($0.route.alias) || identities.contains($0.route.logicalToolID)
        }) else { throw HanlinHostError.duplicateAlias }
    }

    private static func capabilityReference(for tool: HanlinHostTool) -> HanlinCapabilityReference {
        let id = tool.route.logicalToolID
        return HanlinCapabilityReference(
            kind: UUID(uuidString: id.providerInstanceID.rawValue) == nil ? .tool : .mcp,
            sourceID: id.providerInstanceID.rawValue, capabilityID: id.localToolID.rawValue)
    }

    private func directContributionAliases(_ tools: [HanlinHostTool]) -> [String] {
        guard let profile = selectedProfile else { return tools.map(\.route.alias) }
        return tools.filter { profile.exposure(for: Self.capabilityReference(for: $0)) == .direct }.map(\.route.alias)
    }

    private func originalCatalog(for context: HanlinHostContext) async throws -> HanlinHostCatalog {
        guard context == identity.context else { throw HanlinHostError.staleContext }
        _ = try await self.context(for: identity)
        try toolAdapter?.requireCurrentToolPreparation(toolPreparation)
        let adapterID = toolAdapter.map(ObjectIdentifier.init)
        let generation = toolAdapter?.catalogGeneration
        let includesSplit = supportsSplit
        if let cached = catalogCache, cached.adapterID == adapterID,
           cached.generation == generation, cached.includesSplit == includesSplit {
            return cached.catalog
        }
        guard !(try toolAdapter?.allToolDefinitions().contains { $0.name == Self.splitAlias } ?? false) else {
            throw HanlinHostError.duplicateAlias
        }
        let projection = try HanlinOriginalToolCatalog.make(source: toolAdapter, context: context,
            additionalTools: includesSplit ? [try Self.splitTool()] : [],
            excludingAliases: toolAdapter?.preparedTools.declaredContributionAliases ?? [])
        let catalog = projection.catalog
        definitions = projection.definitions
        catalogCache = .init(adapterID: adapterID, generation: generation,
                             includesSplit: includesSplit, catalog: catalog)
        return catalog
    }

    func prepareAgentProfile(_ profile: HanlinAgentProfile, session: HanlinHostSession) async throws -> HanlinAgentToolScope {
        _ = try await context(for: session)
        guard let toolAdapter else {
            let available = try await catalog(for: identity.context)
            return try HanlinAgentToolScope(profile: profile, catalog: available)
        }
        guard toolAdapter.session.agentProfile == profile else { throw HanlinHostError.staleContext }
        try await toolAdapter.session.prepareExplicitSelections(using: toolAdapter.preparedTools,
            catalog: toolAdapter.catalog, store: toolAdapter.skillStore)
        let projection = try await catalogProjection(for: session.context)
        let contributed = Set(projection.additional.map(\.route.logicalToolID))
        let allowed = projection.catalog.tools.filter {
            !contributed.contains($0.route.logicalToolID) || profile.exposure(for: Self.capabilityReference(for: $0)) != .disabled
        }
        return try .init(allowedToolIDs: Set(allowed.map(\.route.logicalToolID)),
            directToolIDs: Set(allowed.filter {
                contributed.contains($0.route.logicalToolID)
                    ? profile.exposure(for: Self.capabilityReference(for: $0)) == .direct
                    : toolAdapter.session.profileDirectToolAliases.contains($0.route.alias)
            }.map(\.route.logicalToolID)))
    }

    func prepareStep(_ step: Int, session: HanlinHostSession) async throws -> HanlinHostStepPreparation {
        _ = try await context(for: session)
        if toolPreparation != nil { return try await prepareDeclaredStep(step, session: session) }
        guard let toolAdapter else {
            guard toolContribution != nil else { return .init(activeAliases: []) }
            let projection = try await catalogProjection(for: session.context)
            return .init(activeAliases: directContributionAliases(projection.additional))
        }
        try await toolAdapter.session.prepareExplicitSelections(using: toolAdapter.preparedTools,
            catalog: toolAdapter.catalog, store: toolAdapter.skillStore)
        let prepared = await toolAdapter.prepareStep(stepNumber: step)
        _ = try await context(for: session)
        let originalAliases = prepared.activeToolAliases
            + (!supportsSplit || prepared.activeToolAliases.contains(Self.splitAlias) ? [] : [Self.splitAlias])
        guard toolContribution != nil else {
            return .init(activeAliases: originalAliases, skillIDs: prepared.loadedSkillIDs,
                instructions: prepared.loadedSkillInstructions)
        }
        let projection = try await catalogProjection(for: session.context)
        let aliases = Array(Set(originalAliases + directContributionAliases(projection.additional))).sorted()
        guard Set(aliases).isSubset(of: Set(projection.catalog.tools.map(\.route.alias))) else {
            throw HanlinHostError.unknownTool
        }
        if let budget = toolAdapter.maxActiveStepSchemaBytes {
            let bytes = try projection.catalog.tools.filter { aliases.contains($0.route.alias) }.reduce(0) {
                try $0 + ($1.originalInputSchemaJSON?.count ?? $1.descriptor.inputSchema.canonicalJSONData().count)
            }
            guard bytes <= budget else {
                throw HanlinComposerCapabilityError.invalid("The selected direct tools exceed this model's schema budget. Change the tool selection or model; direct tools were not silently deferred.")
            }
        }
        return .init(activeAliases: aliases, skillIDs: prepared.loadedSkillIDs,
            instructions: prepared.loadedSkillInstructions)
    }

    private func prepareDeclaredStep(_ step: Int, session: HanlinHostSession) async throws -> HanlinHostStepPreparation {
        guard let toolAdapter else {
            let projection = try await catalogProjection(for: session.context)
            return .init(activeAliases: directContributionAliases(projection.additional))
        }
        try await toolAdapter.session.prepareExplicitSelections(using: toolAdapter.preparedTools,
            catalog: toolAdapter.catalog, store: toolAdapter.skillStore)
        let projection = try await catalogProjection(for: session.context)
        let offered = Set(projection.additional.map(\.route.alias))
        let prepared = await toolAdapter.prepareStep(stepNumber: step, availableContributionAliases: offered)
        let confirmed = try await catalogProjection(for: session.context)
        guard confirmed.catalog.revision == projection.catalog.revision else { throw HanlinHostError.staleContext }
        let originalAliases = prepared.activeToolAliases
            + (!supportsSplit || prepared.activeToolAliases.contains(Self.splitAlias) ? [] : [Self.splitAlias])
        let aliases = Array(Set(originalAliases + directContributionAliases(confirmed.additional))).sorted()
        guard Set(aliases).isSubset(of: Set(confirmed.catalog.tools.map(\.route.alias))) else {
            throw HanlinHostError.unknownTool
        }
        if let budget = toolAdapter.maxActiveStepSchemaBytes {
            let bytes = try confirmed.catalog.tools.filter { aliases.contains($0.route.alias) }.reduce(0) {
                try $0 + ($1.originalInputSchemaJSON?.count ?? $1.descriptor.inputSchema.canonicalJSONData().count)
            }
            guard bytes <= budget else {
                throw HanlinComposerCapabilityError.invalid("The selected direct tools exceed this model's schema budget. Change the tool selection or model; direct tools were not silently deferred.")
            }
        }
        return .init(activeAliases: aliases, skillIDs: prepared.loadedSkillIDs,
            instructions: prepared.loadedSkillInstructions)
    }

    func execute(_ invocation: HanlinHostInvocation,
                 progress: @escaping HanlinHostProgressHandler) async throws -> HanlinHostExecutionResult {
        if invocation.request.aliasUsed == Self.splitAlias {
            do {
                _ = try await context(for: invocation.session)
                let current = try await catalog(for: invocation.session.context)
                guard invocation.expectedRevision == nil, current.revision == invocation.request.routingTableRevision,
                      let entry = current.tools.first(where: { $0.route.alias == Self.splitAlias }),
                      entry.route.logicalToolID == invocation.request.logicalToolID,
                      entry.route.descriptorRevision == invocation.request.descriptorRevision,
                      let splitSession, splitSession.identity == invocation.session,
                      let row = splitRowReference?(),
                      let deadline = invocation.request.deadline, deadline > Date() else { throw HanlinHostError.staleContext }
                // External-app effects require the same scoped manifest consent.
                guard let approvalScope = try HanlinToolApprovalScopeFactory.scope(for: invocation, tool: entry, adapter: toolAdapter),
                      let confirmInvocation, await confirmInvocation(invocation, approvalScope) else { throw HanlinHostError.denied }
                try Task.checkCancellation()
                _ = try await context(for: invocation.session)
                guard deadline > Date(), splitRowReference?() == row,
                      (try await catalog(for: invocation.session.context)).revision == current.revision,
                      try HanlinToolApprovalScopeFactory.scope(for: invocation, tool: entry, adapter: toolAdapter) == approvalScope,
                      HanlinToolApprovalStore.shared.allows(approvalScope) else { throw HanlinHostError.staleContext }
                return try await splitCoordinator.execute(invocation, host: self, session: splitSession, row: row)
            } catch { return noDispatch(invocation, error: error) }
        }
        if let contribution = toolContribution, contribution.source.recognizes(invocation) {
            do {
                try Task.checkCancellation()
                let productCheck: (@MainActor @Sendable () throws -> Void)?
                if invocation.writeGuarantee == .readOnly,
                   let authority = contribution.source as? any HanlinApplicationReadDeliveryAuthority {
                    productCheck = try authority.readDeliveryCheck(for: invocation)
                } else {
                    productCheck = nil
                }
                _ = try await context(for: invocation.session)
                let source = catalogSource
                let profile = selectedProfile
                let projection = try await catalogProjection(for: invocation.session.context)
                guard let entry = projection.additional.first(where: {
                    $0.route.alias == invocation.request.aliasUsed
                        && $0.route.logicalToolID == invocation.request.logicalToolID
                        && $0.route.descriptorRevision == invocation.request.descriptorRevision
                }) else { throw HanlinHostError.unknownTool }
                let contributionID = contribution.id
                let validateLifetime: @MainActor @Sendable () throws -> Void = { [weak self, weak session = splitSession] in
                    guard let self, let session, self.splitSession === session, !session.isInvalidated,
                          session.identity == invocation.session, self.toolContribution?.id == contributionID,
                          self.catalogSource == source, self.selectedProfile == profile,
                          self.contributionIsPermitted(entry) else {
                        throw HanlinHostError.staleContext
                    }
                    if let profile, profile.exposure(for: Self.capabilityReference(for: entry)) == .disabled {
                        throw HanlinHostError.denied
                    }
                }
                let validateSource: @MainActor @Sendable () async throws -> Void = { [weak session = splitSession] in
                    try validateLifetime()
                    guard let session, await session.dispatcher.isReserved(invocation) else {
                        throw HanlinHostError.resultMismatch
                    }
                    try validateLifetime()
                }
                return await originalExecution.executeContribution(invocation, tool: entry,
                    validateSource: validateSource, validateReadDelivery: {
                        try validateLifetime()
                        try productCheck?()
                    }) { validateCurrent in
                    try await contribution.source.execute(invocation, progress: progress,
                        validateCurrent: validateCurrent)
                }
            } catch { return noDispatch(invocation, error: error) }
        }
        return try await originalExecution.execute(invocation, progress: progress)
    }

    private func noDispatch(_ invocation: HanlinHostInvocation, error: Error) -> HanlinHostExecutionResult {
        HanlinOriginalToolExecution.noDispatch(invocation, error: error)
    }

    func cancel(_ invocation: HanlinToolInvocationID) async { originalExecution.cancel(invocation) }

    func prepareInteraction(_ request: HanlinHostInteractionRequest) async throws -> HanlinHostInteractionContinuation {
        _ = try await context(for: request.origin.session)
        let arguments = try request.arguments.canonicalJSONData()
        guard !request.actionID.isEmpty, request.actionID.utf8.count <= 512, arguments.count <= 1_048_576 else {
            throw HanlinHostError.invalidArguments
        }
        // User input for a new canonical model turn; no native tool is invoked here.
        return .init(userMessage: "The user activated the displayed action \(request.actionID). User-provided action data: "
            + String(decoding: arguments, as: UTF8.self))
    }

    func open(_ destination: HanlinHostDestination) async throws -> HanlinHostNavigationResult {
        // Native tool navigation stays inside the original application's existing executor.
        // This adapter has no scene-mount acknowledgement and cannot invent successful navigation.
        _ = try await context(for: identity)
        throw HanlinHostError.unsupportedProviderCapability
    }
}
