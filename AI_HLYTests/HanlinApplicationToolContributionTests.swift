import Foundation
import SwiftData
import HanlinAgentCore
import HanlinChatCore
import HanlinHostContracts
import HanlinPlatformContracts
import Testing
@testable import AI_Hanlin

@MainActor
@Suite("Original application tool contribution", .serialized)
struct HanlinApplicationToolContributionTests {
    private static let arguments = #"{"text":"hello"}"#
    private static let schema = Data(#"{"type":"object","properties":{"text":{"type":"string"}},"required":["text"],"additionalProperties":false}"#.utf8)

    private static func tool(alias: String = "contributed_read", localID: String = "read",
                             guarantee: HanlinHostWriteGuarantee = .readOnly,
                             readRisk: HanlinRiskLevel = .read) throws -> HanlinHostTool {
        let logical = try HanlinLogicalToolID(providerInstanceID: .init(validating: "fixture.contribution"),
            localToolID: .init(validating: localID))
        let revision = try HanlinDescriptorRevision(1)
        let descriptor = try HanlinToolDescriptor(logicalID: logical, descriptorRevision: revision,
            owner: .system, title: .init(["en": "Contributed fixture"]),
            summary: .init(["en": "Exercise the original application's contribution boundary"]),
            inputSchema: HanlinJSONSchemaDocument.decodeCanonicalJSON(schema, defaultDialect: .draft2020_12),
            risk: guarantee == .readOnly ? readRisk : .write, presentation: .init())
        return .init(route: .init(alias: alias, logicalToolID: logical, descriptorRevision: revision),
            descriptor: descriptor, writeGuarantee: guarantee, originalInputSchemaJSON: schema)
    }

    /// Used only for negative direct-entry and original-executor revision checks.
    /// Positive contribution calls below obtain their invocation from the real dispatcher.
    private static func invocation(tool: HanlinHostTool, session: HanlinHostSession,
                                   catalog: HanlinHostCatalog) throws -> HanlinHostInvocation {
        let request = try HanlinToolInvocationRequest(id: .init(validating: UUID().uuidString.lowercased()),
            logicalToolID: tool.route.logicalToolID, aliasUsed: tool.route.alias,
            descriptorRevision: tool.route.descriptorRevision, routingTableRevision: catalog.revision,
            arguments: HanlinJSONValue.decodeCanonicalJSON(Data(arguments.utf8)),
            origin: .assistantModel, deadline: Date().addingTimeInterval(30), limits: .init())
        return .init(request: request, session: session, runID: UUID(), step: 1,
            providerCallID: UUID().uuidString, writeGuarantee: tool.writeGuarantee,
            originalArgumentsJSON: Data(arguments.utf8))
    }

    private static func receipt(_ invocation: HanlinHostInvocation,
                                effect: HanlinHostEffectState = .confirmedNoEffect,
                                reference: String? = nil) -> HanlinHostExecutionResult {
        .init(result: .init(invocationID: invocation.request.id,
            logicalToolID: invocation.request.logicalToolID, outcome: .completed([.text("contributed receipt")]),
            completedAt: .now), effectState: effect, context: invocation.session.context,
            reconciliationReference: reference)
    }

    @MainActor
    private final class Contributor: HanlinApplicationReadDeliveryAuthority {
        var authorityGeneration = UUID()
        var deliveryChecks = 0
        var capturedReads = 0

        func readDeliveryCheck(for invocation: HanlinHostInvocation) throws
            -> @MainActor @Sendable () throws -> Void {
            capturedReads += 1
            let generation = authorityGeneration
            return { [weak self] in
                guard let self else { throw HanlinHostError.staleContext }
                self.deliveryChecks += 1
                guard self.observedInvocation?.request.id == invocation.request.id,
                      self.observedInvocation?.session == invocation.session,
                      self.authorityGeneration == generation else { throw HanlinHostError.staleContext }
            }
        }

        let declarations: [HanlinHostTool]
        var onCatalog: (@MainActor @Sendable () async throws -> Void)?
        var onExecute: (@MainActor @Sendable (HanlinHostInvocation,
            @escaping HanlinOriginalToolExecution.ContributionValidation) async throws -> HanlinHostExecutionResult)?
        var savedValidation: HanlinOriginalToolExecution.ContributionValidation?
        var observedInvocation: HanlinHostInvocation?
        var originalResultID: UUID?
        var calls = 0

        init(_ declarations: [HanlinHostTool]) { self.declarations = declarations }

        func tools(for context: HanlinHostContext,
                   alongside original: [HanlinHostTool]) async throws -> [HanlinHostTool] {
            try await onCatalog?()
            return declarations
        }

        func recognizes(_ invocation: HanlinHostInvocation) -> Bool {
            declarations.contains {
                $0.route.alias == invocation.request.aliasUsed
                    && $0.route.logicalToolID == invocation.request.logicalToolID
                    && $0.route.descriptorRevision == invocation.request.descriptorRevision
            }
        }

        func execute(_ invocation: HanlinHostInvocation, progress: @escaping HanlinHostProgressHandler,
                     validateCurrent: @escaping @MainActor @Sendable () async throws -> Void)
            async throws -> HanlinHostExecutionResult {
            try await validateCurrent()
            calls += 1
            observedInvocation = invocation
            originalResultID = HanlinAISDKToolAdapter.originalHostInvocation?.resultID
            savedValidation = validateCurrent
            if let onExecute { return try await onExecute(invocation, validateCurrent) }
            await Task.yield()
            try await validateCurrent()
            return HanlinApplicationToolContributionTests.receipt(invocation)
        }
    }

    @MainActor
    private final class RetainedValidationProbe {
        weak var source: Contributor?
        var validation: HanlinOriginalToolExecution.ContributionValidation?
    }

    @MainActor
    private final class Fixture {
        @MainActor final class State {
            var current = true
            var invalidations: [HanlinHostSession] = []
            var confirmationCount = 0
            var allowRememberedGrant = false
            var attemptedMutation = false
            var committedReceipt: HanlinHostExecutionResult?
        }
        let container: ModelContainer
        let row: ChatRecords
        let identity: HanlinHostSession
        let store: HanlinAppConversationStore
        let host: HanlinAppHostIntegration
        let services: HanlinApplicationHostServices
        let state: State
        var session: HanlinAgentSession?
        private var revokeOwnedGrants: [@MainActor () -> Void] = []

        init(child: Bool = false) throws {
            let container = try ModelContainer(for: ChatRecords.self,
                configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
            let row = ChatRecords(name: "Original contribution fixture", type: "chat")
            container.mainContext.insert(row)
            try container.mainContext.save()
            let namespace = try HanlinConversationNamespace(app: "contribution-fixture",
                account: UUID().uuidString, workspace: "fixture", space: "fixture")
            let rowID = try #require(row.id)
            let target = child ? UUID() : rowID
            let identity = HanlinHostSession(conversationID: target,
                context: .init(namespace: namespace, sceneID: UUID(), generation: UUID()))
            let store = HanlinAppConversationStore(context: container.mainContext, conversation: row,
                namespace: namespace, conversationID: rowID, temporary: false,
                childConversationID: child ? target : nil)
            let state = State()
            let host = HanlinAppHostIntegration(identity: identity, store: store, isCurrent: { state.current })
            self.container = container; self.row = row; self.identity = identity
            self.store = store; self.state = state; self.host = host
            services = HanlinApplicationHostServices(host: host, capabilities: host, interactions: host,
                onHostResult: { _ in }, onHostProgress: { _ in }, onRunCompletion: { _ in },
                onSessionInvalidated: { state.invalidations.append($0) })
                .bindingOriginalDisplayedSource(HanlinWorkspaceLifetimeBinding(nil), for: identity)
        }

        func start(_ contribution: Contributor) async throws -> HanlinApplicationHostServices {
            let installed = try await services.installingToolContribution(contribution, for: identity)
            let session = HanlinAgentSession(identity: identity, host: installed.host, store: store,
                capabilities: installed.capabilities, interactions: installed.interactions)
            host.splitSession = session
            session.onSessionInvalidated = { installed.onSessionInvalidated?($0) }
            self.session = session
            return installed
        }

        func dispatch(_ tool: HanlinHostTool, expectedRevision: String? = nil,
                      catalog supplied: HanlinHostCatalog? = nil) async throws -> HanlinHostExecutionResult {
            let session = try #require(session)
            let current: HanlinHostCatalog
            if let supplied { current = supplied }
            else { current = try await host.catalog(for: identity.context) }
            return try await session.dispatcher.dispatch(alias: tool.route.alias,
                argumentsJSON: HanlinApplicationToolContributionTests.arguments,
                providerCallID: UUID().uuidString, runID: UUID(), step: 1, session: identity,
                catalog: current, expectedRevision: expectedRevision, limits: .init())
        }

        func remember(_ scope: HanlinToolApprovalScope) -> Bool {
            let original = HanlinToolApprovalStore.shared
            let before = Set(original.grants.map(\.id))
            guard original.remember(scope, title: "Owned contribution fixture") else { return false }
            for grant in original.grants where grant.scope == scope && !before.contains(grant.id) {
                revokeOwnedGrants.append { _ = original.revoke(id: grant.id) }
            }
            return original.allows(scope)
        }

        func revokeGrants() {
            let owned = revokeOwnedGrants
            revokeOwnedGrants.removeAll()
            for revoke in owned { revoke() }
        }

        func cleanup() async throws {
            revokeGrants()
            // A failed original drain deliberately retains the original fixture row.
            try await session?.invalidateAndDrain()
            container.mainContext.delete(row)
            try container.mainContext.save()
        }
    }

    private func withFixture(child: Bool = false,
                             _ body: @MainActor (Fixture) async throws -> Void) async throws {
        let fixture = try Fixture(child: child)
        let result: Result<Void, Error>
        do { try await body(fixture); result = .success(()) }
        catch { result = .failure(error) }
        try await fixture.cleanup()
        try result.get()
    }

    @Test func aggregateCatalogKeepsOriginalBytesAndRejectsAliasAndLogicalCollisions() throws {
        let original = try OriginalLocalExecutionFixture.make()
        let base = try HanlinOriginalToolCatalog.make(source: original.source,
            context: original.invocation.session.context).catalog
        let first = try Self.tool(alias: "contributed_a", localID: "a")
        let second = try Self.tool(alias: "contributed_b", localID: "b")
        let combined = try HanlinOriginalToolCatalog.appending([second, first], to: base)
        let repeated = try HanlinOriginalToolCatalog.appending([first, second], to: base)
        #expect(combined.revision == repeated.revision)
        #expect(combined.revision != base.revision)
        #expect(combined.context == base.context)
        #expect(combined.tools.count == base.tools.count + 2)
        for (before, after) in zip(base.tools, combined.tools) {
            #expect(before.route.alias == after.route.alias)
            #expect(before.route.logicalToolID == after.route.logicalToolID)
            #expect(before.route.descriptorRevision == after.route.descriptorRevision)
            #expect(before.descriptor == after.descriptor)
            #expect(before.writeGuarantee == after.writeGuarantee)
            #expect(before.originalInputSchemaJSON == after.originalInputSchemaJSON)
        }
        #expect(try HanlinOriginalToolCatalog.appending([], to: base).revision == base.revision)
        let existing = try #require(base.tools.first)
        let aliasCollision = HanlinHostTool(route: .init(alias: existing.route.alias,
            logicalToolID: first.route.logicalToolID, descriptorRevision: first.route.descriptorRevision),
            descriptor: first.descriptor, writeGuarantee: first.writeGuarantee,
            originalInputSchemaJSON: first.originalInputSchemaJSON)
        let identityCollision = HanlinHostTool(route: .init(alias: "new_alias_for_original_identity",
            logicalToolID: existing.route.logicalToolID, descriptorRevision: existing.route.descriptorRevision),
            descriptor: existing.descriptor, writeGuarantee: existing.writeGuarantee,
            originalInputSchemaJSON: existing.originalInputSchemaJSON)
        for collision in [aliasCollision, identityCollision] {
            do {
                _ = try HanlinOriginalToolCatalog.appending([collision], to: base)
                Issue.record("A contribution must not shadow an original alias or logical identity.")
            } catch {}
        }
    }

    @Test func originalExecutorAcceptsOnlyTheAggregateRevisionWithoutRewritingTheInvocation() async throws {
        let original = try OriginalLocalExecutionFixture.make()
        let base = try HanlinOriginalToolCatalog.make(source: original.source,
            context: original.invocation.session.context).catalog
        let combined = try HanlinOriginalToolCatalog.appending([Self.tool()], to: base)
        let entry = try #require(base.tools.first)
        let identity = original.invocation.session
        let executor = HanlinOriginalToolExecution(source: { original.source }, context: { session in
            guard session == identity else { throw HanlinHostError.staleContext }
            return identity.context
        }, catalog: { context in
            guard context == identity.context else { throw HanlinHostError.staleContext }
            return combined
        }, definitionForAlias: { original.source.descriptor(for: $0) == nil ? nil : original.source.definition() },
        validateCurrent: { session in
            guard session == identity else { throw HanlinHostError.staleContext }
        }, confirmInvocation: { _, _ in
            Issue.record("The original read manifest must not acquire a new confirmation policy.")
            return false
        })
        let stale = try Self.invocation(tool: entry, session: identity, catalog: base)
        let refusal = try await executor.execute(stale, progress: { _ in })
        #expect(refusal.effectState == .notDispatched)
        #expect(original.source.calls == 0)
        let admitted = try Self.invocation(tool: entry, session: identity, catalog: combined)
        let result = try await executor.execute(admitted, progress: { _ in })
        #expect(original.source.calls == 1)
        #expect(original.source.observedHostCall?.invocationID == admitted.request.id)
        #expect(original.source.observedHostCall?.session == identity)
        #expect(result.result.invocationID == admitted.request.id)
        #expect(result.context == identity.context)
        #expect(original.source.session.hostCallIdentities.isEmpty)
        guard case .completed(let content) = result.result.outcome else {
            Issue.record("The aggregate revision must reach the original local definition.")
            return
        }
        #expect(content == [.text("original-local-receipt")])
    }

    @Test func servicesAndCanonicalProfileExposureKeepOriginalPortsAndPrivateProvenance() async throws {
        try await withFixture { f in
            let direct = try Self.tool(alias: "contributed_direct", localID: "direct")
            let deferred = try Self.tool(alias: "contributed_deferred", localID: "deferred")
            let disabled = try Self.tool(alias: "contributed_disabled", localID: "disabled")
            let contribution = Contributor([direct, deferred, disabled])
            let services = try await f.start(contribution)
            #expect((services.host as? HanlinAppHostIntegration) === f.host)
            #expect((services.capabilities as? HanlinAppHostIntegration) === f.host)
            #expect((services.interactions as? HanlinAppHostIntegration) === f.host)
            #expect(services.onHostResult != nil)
            #expect(services.onHostProgress != nil)
            #expect(services.onRunCompletion != nil)
            #expect(try services.originalDisplayedLifetime(for: f.identity) == nil)
            let lookalike = HanlinHostSession(conversationID: f.identity.conversationID,
                context: f.identity.context)
            do {
                _ = try services.originalDisplayedLifetime(for: lookalike)
                Issue.record("Returning copied ports must not discard the exact issued-session provenance.")
            } catch HanlinHostError.staleContext {}

            func selection(_ tool: HanlinHostTool, _ exposure: HanlinAgentToolExposure) -> HanlinAgentToolSelection {
                .init(attachment: .init(reference: .init(kind: .tool,
                    sourceID: tool.route.logicalToolID.providerInstanceID.rawValue,
                    capabilityID: tool.route.logicalToolID.localToolID.rawValue), title: tool.route.alias),
                    exposure: exposure)
            }
            let profile = HanlinAgentProfile(name: "Canonical contribution fixture",
                model: .init(provider: "fixture", modelID: "fixture"),
                tools: [selection(direct, .direct), selection(deferred, .deferred)],
                defaultToolExposure: .disabled)
            try await HanlinAgentProfileContext.$current.withValue(profile) {
                let scope = try await f.host.prepareAgentProfile(profile, session: f.identity)
                #expect(scope.allowedToolIDs == Set([direct.route.logicalToolID, deferred.route.logicalToolID]))
                #expect(scope.directToolIDs == Set([direct.route.logicalToolID]))
                let step = try await f.host.prepareStep(1, session: f.identity)
                #expect(step.activeAliases == [direct.route.alias])
                #expect(step.skillIDs.isEmpty && step.instructions.isEmpty)
                let result = try await f.dispatch(direct)
                #expect(result.effectState == .confirmedNoEffect)
                let refused = try await f.dispatch(disabled)
                #expect(refused.effectState == .notDispatched)
                #expect(contribution.calls == 1)
            }
            services.onSessionInvalidated?(f.identity)
            #expect(f.state.invalidations == [f.identity])
        }
    }

    @Test func installationIsExclusiveAcrossAwaitAndCannotClaimAnOriginalReservedAlias() async throws {
        try await withFixture { f in
            let reserved = Contributor([try Self.tool(alias: HanlinAppHostIntegration.splitAlias)])
            do {
                _ = try await f.services.installingToolContribution(reserved, for: f.identity)
                Issue.record("An unavailable original alias remains reserved to its original implementation.")
            } catch HanlinHostError.duplicateAlias {}
            let first = Contributor([try Self.tool()])
            let second = Contributor([try Self.tool(alias: "other_contribution", localID: "other")])
            first.onCatalog = { [weak f] in
                let f = try #require(f)
                do {
                    _ = try await f.services.installingToolContribution(second, for: f.identity)
                    Issue.record("A second installation must not enter while the first catalog is awaited.")
                } catch HanlinHostError.duplicateAlias {}
                await Task.yield()
                f.state.current = false
            }
            do {
                _ = try await f.services.installingToolContribution(first, for: f.identity)
                Issue.record("Expired original admission must prevent contribution publication.")
            } catch HanlinHostError.staleContext {}
            f.state.current = true
            _ = try await f.start(second)
            let catalog = try await f.host.catalog(for: f.identity.context)
            #expect(catalog.tools.map(\.route.alias) == ["other_contribution"])
            do {
                _ = try await f.services.installingToolContribution(first, for: f.identity)
                Issue.record("An installed contribution cannot be replaced.")
            } catch HanlinHostError.duplicateAlias {}
        }
    }

    @Test(arguments: [false, true])
    func actualRootAndChildDispatchersOwnReservationsAndValidationExpires(child: Bool) async throws {
        let probe = RetainedValidationProbe()
        try await withFixture(child: child) { f in
            let tool = try Self.tool()
            let contribution = Contributor([tool])
            probe.source = contribution
            _ = try await f.start(contribution)
            #expect(f.store.isChild == child)
            #expect(f.host.permitsSplit == !child)
            #expect(!f.host.supportsSplit)
            if child { #expect(f.identity.conversationID != f.row.id) }
            let catalog = try await f.host.catalog(for: f.identity.context)
            let invented = try Self.invocation(tool: tool, session: f.identity, catalog: catalog)
            let refused = try await f.host.execute(invented, progress: { _ in })
            #expect(refused.effectState == .notDispatched)
            #expect(contribution.calls == 0)
            let session = try #require(f.session)
            let badArguments = try await session.dispatcher.dispatch(alias: tool.route.alias,
                argumentsJSON: #"{"text":7}"#, providerCallID: UUID().uuidString, runID: UUID(),
                step: 1, session: f.identity, catalog: catalog, limits: .init())
            #expect(badArguments.effectState == .notDispatched)
            #expect(contribution.calls == 0)
            let result = try await f.dispatch(tool, catalog: catalog)
            let issued = try #require(contribution.observedInvocation)
            #expect(contribution.calls == 1)
            #expect(issued.session == f.identity)
            #expect(contribution.originalResultID == issued.resultID)
            #expect(result.result.invocationID == issued.request.id)
            #expect(result.result.logicalToolID == issued.request.logicalToolID)
            #expect(result.context == f.identity.context)
            #expect(result.effectState == .confirmedNoEffect)
            let stillReserved = await session.dispatcher.isReserved(issued)
            #expect(!stillReserved)
            let validate = try #require(contribution.savedValidation)
            probe.validation = validate
            do {
                try await validate()
                Issue.record("A retained callback must not outlive its original execution reservation.")
            } catch HanlinHostError.cancelled {}
        }
        // Saving the weak validation callback cannot keep its contributor, Host,
        // or Session alive after the original fixture owner has drained.
        #expect(probe.source == nil)
        let retained = try #require(probe.validation)
        do {
            try await retained()
            Issue.record("A callback retained after owner release cannot acquire a new execution.")
        } catch HanlinHostError.cancelled {}
    }

    @Test(arguments: [false, true])
    func finalReadCheckRejectsProductRevocationDuringCatalogRefresh(_ revoked: Bool) async throws {
        try await withFixture { f in
            let read = try Self.tool()
            let contribution = Contributor([read])
            _ = try await f.start(contribution)
            contribution.onExecute = { [weak contribution] invocation, _ in
                contribution?.onCatalog = { [weak contribution] in
                    await Task.yield()
                    if revoked { contribution?.authorityGeneration = UUID() }
                }
                return Self.receipt(invocation)
            }
            let receipt = try await f.dispatch(read)
            #expect(contribution.capturedReads == 1)
            #expect(contribution.deliveryChecks == 1)
            #expect(contribution.calls == 1)
            #expect(receipt.effectState == .confirmedNoEffect)
            switch receipt.result.outcome {
            case .completed(let values):
                #expect(!revoked)
                #expect(values == [.text("contributed receipt")])
            case .failed:
                #expect(revoked)
                let bytes = try JSONEncoder().encode(receipt)
                #expect(!String(decoding: bytes, as: UTF8.self).contains("contributed receipt"))
            default:
                Issue.record("Unexpected contributed read outcome")
            }
        }
    }

    @Test func sensitiveReadRequiresAnEffectiveGrantThroughDelivery() async throws {
        try await withFixture { f in
            let read = try Self.tool(readRisk: .sensitiveRead)
            let contribution = Contributor([read])
            _ = try await f.start(contribution)
            f.host.confirmInvocation = { [weak f] _, scope in
                guard let f else { return false }
                f.state.confirmationCount += 1
                return !f.state.allowRememberedGrant || f.remember(scope)
            }

            let missing = try await f.dispatch(read)
            #expect(missing.effectState == .notDispatched)
            #expect(contribution.calls == 0)

            f.state.allowRememberedGrant = true
            let allowed = try await f.dispatch(read)
            let admitted = try #require(contribution.observedInvocation)
            #expect(allowed.result.invocationID == admitted.request.id)
            #expect(allowed.result.logicalToolID == read.route.logicalToolID)
            guard case .completed(let values) = allowed.result.outcome else {
                Issue.record("An authorized sensitive read did not complete")
                return
            }
            #expect(values == [.text("contributed receipt")])
            f.revokeGrants()

            contribution.onExecute = { [weak f] invocation, _ in
                await Task.yield()
                f?.revokeGrants()
                return Self.receipt(invocation)
            }
            let revoked = try await f.dispatch(read)
            #expect(contribution.calls == 2)
            #expect(f.state.confirmationCount == 3)
            #expect(revoked.effectState == .confirmedNoEffect)
            #expect(revoked.result.invocationID != admitted.request.id)
            #expect(revoked.result.invocationID == contribution.observedInvocation?.request.id)
            guard case .failed = revoked.result.outcome else {
                Issue.record("Revoked read returned a result")
                return
            }
            let bytes = try JSONEncoder().encode(revoked)
            #expect(!String(decoding: bytes, as: UTF8.self).contains("contributed receipt"))
        }
    }

    @Test func effectiveConsentIsCheckedWithoutAnotherPromptAndCancellationStopsFurtherWork() async throws {
        try await withFixture { f in
            let write = try Self.tool(alias: "contributed_write", localID: "write", guarantee: .hostManagedMutation)
            let contribution = Contributor([write])
            _ = try await f.start(contribution)
            f.host.confirmInvocation = { [weak f] _, scope in
                guard let f else { return false }
                f.state.confirmationCount += 1
                // A positive dialog answer alone is not an effective original grant.
                return !f.state.allowRememberedGrant || f.remember(scope)
            }
            let refused = try await f.dispatch(write)
            #expect(refused.effectState == .notDispatched)
            #expect(contribution.calls == 0)
            #expect(f.state.confirmationCount == 1)
            f.state.allowRememberedGrant = true
            contribution.onExecute = { [weak f] invocation, validate in
                let f = try #require(f)
                try await validate()
                await Task.yield()
                try await validate()
                #expect(f.state.confirmationCount == 2)
                await f.host.cancel(invocation.request.id)
                try await validate()
                f.state.attemptedMutation = true
                return Self.receipt(invocation, effect: .confirmedCommitted, reference: "must-not-be-issued")
            }
            let result = try await f.dispatch(write)
            #expect(contribution.calls == 1)
            #expect(f.state.confirmationCount == 2)
            #expect(!f.state.attemptedMutation)
            // Generic post-entry failure cannot assert rollback, even when this
            // synthetic fixture knows its own mutation marker was not reached.
            #expect(result.effectState == .uncertain)
            #expect(result.reconciliationReference == contribution.observedInvocation?.request.id.rawValue)
        }
    }

    @Test func originalDispatcherRetainsCommittedReceiptAfterRevocationAndRefusesUnanchoredAtomicMutation() async throws {
        try await withFixture { f in
            let atomic = try Self.tool(alias: "contributed_atomic", localID: "atomic", guarantee: .atomicRevisionMutation)
            let contribution = Contributor([atomic])
            _ = try await f.start(contribution)
            f.host.confirmInvocation = { [weak f] _, _ in
                guard let f else { return false }
                f.state.confirmationCount += 1
                return false
            }
            do {
                _ = try await f.dispatch(atomic, expectedRevision: "invented-revision")
                Issue.record("A synthetic revision cannot confer an original document revision.")
            } catch HanlinHostError.staleContext {}
            #expect(contribution.calls == 0)
            #expect(f.state.confirmationCount == 0)
        }
        try await withFixture { f in
            let write = try Self.tool(alias: "contributed_committed", localID: "committed", guarantee: .hostManagedMutation)
            let contribution = Contributor([write])
            _ = try await f.start(contribution)
            f.host.confirmInvocation = { [weak f] _, scope in
                guard let f else { return false }
                f.state.confirmationCount += 1
                return f.remember(scope)
            }
            contribution.onExecute = { [weak f] invocation, validate in
                let f = try #require(f)
                try await validate()
                let receipt = Self.receipt(invocation, effect: .confirmedCommitted,
                    reference: "owned-fixture:" + invocation.request.id.rawValue)
                f.state.committedReceipt = receipt
                f.revokeGrants()
                f.state.current = false
                await f.host.cancel(invocation.request.id)
                return receipt
            }
            do {
                _ = try await f.dispatch(write)
                Issue.record("Live delivery must still honor the original revoked context.")
            } catch HanlinHostError.staleContext {}
            #expect(contribution.calls == 1)
            #expect(f.state.confirmationCount == 1)
            #expect(contribution.capturedReads == 0)
            #expect(contribution.deliveryChecks == 0)
            let committed = try #require(f.state.committedReceipt)
            let session = try #require(f.session)
            let retained = await session.dispatcher.receipts(for: f.identity)
            #expect(retained == [committed])
            #expect(retained.first?.effectState == .confirmedCommitted)
            #expect(retained.first?.reconciliationReference == committed.reconciliationReference)
            // This is a synthetic domain receipt at the real dispatcher boundary.
            // It does not qualify a native editor mutation or a durable document CAS.
        }
    }
}
