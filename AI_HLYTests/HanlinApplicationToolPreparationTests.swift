import Foundation
import SwiftData
import HanlinAgentCore
import HanlinChatCore
import HanlinHostContracts
import HanlinPlatformContracts
import Testing
@testable import AI_Hanlin

@MainActor
@Suite("Original application tool preparation", .serialized)
struct HanlinApplicationToolPreparationTests {
    private static let arguments = #"{"text":"hello"}"#
    private static let schema = Data(#"{"type":"object","properties":{"text":{"type":"string"}},"required":["text"],"additionalProperties":false}"#.utf8)

    private static func tool(alias: String = "preparation_read", localID: String = "read") throws -> HanlinHostTool {
        let logical = try HanlinLogicalToolID(providerInstanceID: .init(validating: "fixture.preparation"),
            localToolID: .init(validating: localID))
        let revision = try HanlinDescriptorRevision(2)
        let descriptor = try HanlinToolDescriptor(logicalID: logical, descriptorRevision: revision,
            owner: .system, title: .init(["en": "Preparation fixture"]),
            summary: .init(["en": "Read the original preparation fixture"]),
            inputSchema: HanlinJSONSchemaDocument.decodeCanonicalJSON(schema, defaultDialect: .draft2020_12),
            risk: .read, presentation: .init())
        return .init(route: .init(alias: alias, logicalToolID: logical, descriptorRevision: revision),
            descriptor: descriptor, writeGuarantee: .readOnly, originalInputSchemaJSON: schema)
    }

    private static func native(_ name: String) -> HanlinCanonicalToolAuthority.NativeSource {
        let entry = NativeToolCatalogEntry(name: name, title: "Original native fixture",
            summary: "Read the original native fixture", categories: ["read"], keywords: ["fixture"],
            examples: [], systemImage: "doc.text",
            presentationProfile: ToolPresentationProfileRegistry.resolve(toolName: name))
        let wrapper: [String: Any] = ["type": "function", "function": [
            "name": name, "description": "Read the original native fixture",
            "parameters": ["type": "object", "properties": [:], "additionalProperties": false]
        ]]
        return .init(entry: entry, canonicalSchema: wrapper, modelSchema: wrapper)
    }

    @MainActor
    private final class OrdinaryCalls {
        var native = 0
        var scripting = 0
        var mcp = 0
        var legacy = 0

        var executors: AssistantToolBridge.Executors {
            .init(executeNative: { [self] _, _, _, _ in
                native += 1
                return NativeToolResult(modelText: "Unexpected native dispatch", outcome: .failed)
            }, executeMCP: { [self] _, _, _, _ in
                mcp += 1
                return NativeToolResult(modelText: "Unexpected MCP dispatch", outcome: .failed)
            }, executeScripting: { [self] _, _ in
                scripting += 1
                return NativeToolResult(modelText: "Unexpected script dispatch", outcome: .failed)
            }, executeLegacy: { [self] _, _, _ in
                legacy += 1
                return NativeToolResult(modelText: "Unexpected legacy dispatch", outcome: .failed)
            })
        }

        var total: Int { native + scripting + mcp + legacy }
    }

    @MainActor
    private final class Contributor: HanlinApplicationToolContributor {
        var offered: [HanlinHostTool]
        var calls = 0
        var alongside: [HanlinHostTool] = []
        var observedInvocation: HanlinHostInvocation?

        init(_ offered: [HanlinHostTool]) { self.offered = offered }

        func tools(for context: HanlinHostContext,
                   alongside original: [HanlinHostTool]) async throws -> [HanlinHostTool] {
            alongside = original
            return offered
        }

        func recognizes(_ invocation: HanlinHostInvocation) -> Bool {
            offered.contains { $0.route.alias == invocation.request.aliasUsed
                && $0.route.logicalToolID == invocation.request.logicalToolID
                && $0.route.descriptorRevision == invocation.request.descriptorRevision }
        }

        func execute(_ invocation: HanlinHostInvocation, progress: @escaping HanlinHostProgressHandler,
                     validateCurrent: @escaping @MainActor @Sendable () async throws -> Void)
            async throws -> HanlinHostExecutionResult {
            try await validateCurrent()
            calls += 1
            observedInvocation = invocation
            await Task.yield()
            try await validateCurrent()
            return .init(result: .init(invocationID: invocation.request.id,
                logicalToolID: invocation.request.logicalToolID,
                outcome: .completed([.text("original prepared contribution")]), completedAt: .now),
                effectState: .confirmedNoEffect, context: invocation.session.context)
        }
    }

    @MainActor
    private final class Fixture {
        @MainActor final class State { var current = true }
        let container: ModelContainer
        let row: ChatRecords
        let identity: HanlinHostSession
        let store: HanlinAppConversationStore
        let host: HanlinAppHostIntegration
        let services: HanlinApplicationHostServices
        let capability: AssistantCapabilitySession
        let adapter: HanlinAISDKToolAdapter
        let state: State
        let ordinary: OrdinaryCalls
        var session: HanlinAgentSession?

        init(choice: HanlinApplicationToolPreparation,
             prepared: AssistantToolBridge.PreparedTools,
             capability: AssistantCapabilitySession, ordinary: OrdinaryCalls) throws {
            let container = try ModelContainer(for: ChatRecords.self,
                configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
            let row = ChatRecords(name: "Original preparation fixture", type: "chat")
            container.mainContext.insert(row)
            try container.mainContext.save()
            let namespace = try HanlinConversationNamespace(app: "preparation-fixture",
                account: UUID().uuidString, workspace: "fixture", space: "fixture")
            let identity = HanlinHostSession(conversationID: row.id,
                context: .init(namespace: namespace, sceneID: UUID(), generation: UUID()))
            let store = HanlinAppConversationStore(context: container.mainContext, conversation: row,
                namespace: namespace, conversationID: row.id, temporary: false)
            let state = State()
            let host = HanlinAppHostIntegration(identity: identity, store: store,
                toolPreparation: choice, isCurrent: { state.current })
            try capability.bindHostSession(identity)
            let adapter = HanlinAISDKToolAdapter(session: capability, preparedTools: prepared,
                modelContext: container.mainContext)
            host.toolAdapter = adapter
            host.confirmInvocation = { _, _ in
                Issue.record("These read-only cases must not request a native or remembered grant.")
                return false
            }
            self.container = container; self.row = row; self.identity = identity; self.store = store
            self.state = state; self.host = host; self.capability = capability; self.adapter = adapter; self.ordinary = ordinary
            self.services = HanlinApplicationHostServices(host: host, capabilities: host, interactions: host)
                .bindingOriginalDisplayedSource(HanlinWorkspaceLifetimeBinding(nil), for: identity)
        }

        func start(_ source: Contributor) async throws {
            let installed = try await services.installingToolContribution(source, for: identity)
            let session = HanlinAgentSession(identity: identity, host: installed.host, store: store,
                capabilities: installed.capabilities, interactions: installed.interactions)
            host.splitSession = session
            self.session = session
        }

        func dispatch(_ tool: HanlinHostTool) async throws -> HanlinHostExecutionResult {
            try await dispatch(alias: tool.route.alias, argumentsJSON: HanlinApplicationToolPreparationTests.arguments)
        }

        func dispatch(alias: String, argumentsJSON: String) async throws -> HanlinHostExecutionResult {
            let session = try #require(session)
            let catalog = try await host.catalog(for: identity.context)
            return try await session.dispatcher.dispatch(alias: alias, argumentsJSON: argumentsJSON,
                providerCallID: UUID().uuidString, runID: UUID(), step: 1, session: identity,
                catalog: catalog, expectedRevision: nil, limits: .init())
        }

        func cleanup() async throws {
            // Retain the original row if its original Session cannot drain.
            try await session?.invalidateAndDrain()
            container.mainContext.delete(row)
            try container.mainContext.save()
        }
    }

    private func withFixture(choice: HanlinApplicationToolPreparation,
                             attachments: [HanlinCapabilityAttachment] = [],
                             restriction: [HanlinCapabilityAttachment]? = nil,
                             profile: HanlinAgentProfile? = nil,
                             _ body: @MainActor (Fixture) async throws -> Void) async throws {
        let authority = try HanlinCanonicalToolAuthority.build(nativeSources: [], mcpTools: [],
            toolPreparation: choice)
        let ordinary = OrdinaryCalls()
        let initial = AssistantToolBridge.PreparedTools(authority: authority,
            executors: ordinary.executors, toolPreparation: choice)
        var scope = try AssistantToolRequestScope.nativeOnly.preparingTools(choice)
        scope.capabilityAttachments = attachments
        scope.capabilityRestriction = restriction
        let prepared = try await initial.applyingCapabilityRestriction(scope)
        let capability = AssistantCapabilitySession(isTemporaryChat: true,
            capabilityAttachments: attachments, capabilityRestriction: restriction, agentProfile: profile)
        capability.boundToolScope = scope
        try await capability.prepareExplicitSelections(using: prepared)
        let fixture = try Fixture(choice: choice, prepared: prepared,
            capability: capability, ordinary: ordinary)
        let result: Result<Void, Error>
        do { try await body(fixture); result = .success(()) }
        catch { result = .failure(error) }
        try await fixture.cleanup()
        try result.get()
    }

    @Test func nativeDefaultAndExplicitReplacementKeepOneOriginalBackendIndex() throws {
        let old = Self.native("preparation_read")
        let retained = Self.native("preparation_retained")
        let nativeID = try HanlinLogicalToolID(
            providerInstanceID: NativeToolCanonicalShadowAdapter.providerInstanceID(for: old.entry),
            localToolID: .init(validating: old.entry.name))
        let declaration = try Self.tool()
        let baseline = try HanlinCanonicalToolAuthority.build(nativeSources: [old, retained], mcpTools: [])
        let explicitDefault = try HanlinCanonicalToolAuthority.build(nativeSources: [old, retained],
            mcpTools: [], toolPreparation: nil)
        #expect(baseline.routingTable.routes == explicitDefault.routingTable.routes)
        #expect(baseline.catalog.revision == explicitDefault.catalog.revision)
        #expect(baseline.backendRoutes == explicitDefault.backendRoutes)
        #expect(try JSONSerialization.data(withJSONObject: baseline.modelSchemas, options: [.sortedKeys])
            == JSONSerialization.data(withJSONObject: explicitDefault.modelSchemas, options: [.sortedKeys]))

        let choice = try HanlinApplicationToolPreparation(declarations: [declaration],
            replacingNativeToolIDs: [nativeID])
        let selected = try HanlinCanonicalToolAuthority.build(nativeSources: [old, retained],
            mcpTools: [], toolPreparation: choice)
        let route = try #require(selected.resolution(alias: declaration.route.alias))
        #expect(route.route == declaration.route)
        guard case let .declaredContribution(provider, _) = route.backend else {
            Issue.record("The selected declaration must use the one original backend index.")
            return
        }
        #expect(provider == declaration.route.logicalToolID.providerInstanceID)
        #expect(selected.backendRoutes.count == baseline.backendRoutes.count)
        #expect(!selected.backendRoutes.contains { $0.route.logicalToolID == nativeID })
        #expect(selected.resolution(alias: retained.entry.name)?.route
            == baseline.resolution(alias: retained.entry.name)?.route)
        #expect(selected.originalInputSchemasByAlias[declaration.route.alias] == Self.schema)
        #expect(selected.catalog.revision != baseline.catalog.revision)

        do {
            let collision = try HanlinApplicationToolPreparation(declarations: [declaration])
            _ = try HanlinCanonicalToolAuthority.build(nativeSources: [old, retained], mcpTools: [],
                toolPreparation: collision)
            Issue.record("An original native alias must not be silently renamed or shadowed.")
        } catch HanlinCanonicalToolAuthorityError.routeInvariant(_) {}
    }

    @Test func publicReferencesBindExactSchemaBytesAndEffectWithoutGrantingExecution() throws {
        let declaration = try Self.tool()
        let choice = try HanlinApplicationToolPreparation(declarations: [declaration])
        let descriptor = try #require(choice.capabilityDeclarations.first)
        let attachment = descriptor.makeAttachment()
        #expect(descriptor.validationIssues(for: attachment).isEmpty)
        try HanlinComposerCapabilities.validate([attachment], catalog: choice.capabilityDeclarations)
        var missingRevision = attachment
        missingRevision.reference.revision = nil
        #expect(!descriptor.validationIssues(for: missingRevision).isEmpty)
        do {
            try HanlinComposerCapabilities.validate([missingRevision], catalog: choice.capabilityDeclarations)
            Issue.record("A declaration identity without its exact revision must remain refused.")
        } catch HanlinComposerCapabilityError.invalid(_) {}

        let differentBytes = HanlinHostTool(route: declaration.route, descriptor: declaration.descriptor,
            writeGuarantee: declaration.writeGuarantee,
            originalInputSchemaJSON: Self.schema + Data("\n".utf8))
        let differentEffect = HanlinHostTool(route: declaration.route, descriptor: declaration.descriptor,
            writeGuarantee: .hostManagedMutation, originalInputSchemaJSON: Self.schema)
        for changed in [differentBytes, differentEffect] {
            let successor = try HanlinApplicationToolPreparation(declarations: [changed])
            #expect(successor != choice)
            let next = try #require(successor.capabilityDeclarations.first)
            #expect(next.reference.revision != descriptor.reference.revision)
            #expect(!next.validationIssues(for: attachment).isEmpty)
            do {
                try choice.requireMatchingDeclarations([changed])
                Issue.record("Matching the alias and logical ID cannot replace exact admitted metadata.")
            } catch HanlinHostError.staleContext {}
        }

        let omitted = AssistantToolRequestScope.nativeOnly
        let emptyChoice = try HanlinApplicationToolPreparation(declarations: [])
        let explicitEmpty = try omitted.preparingTools(emptyChoice)
        #expect(omitted != explicitEmpty)
        let selected = try omitted.preparingTools(choice)
        #expect(try selected.preparingTools(choice) == selected)
        do {
            _ = try selected.preparingTools(nil)
            Issue.record("An explicit provider choice cannot silently become the native default.")
        } catch HanlinHostError.staleContext {}
    }

    @Test func capturedDeclarationSurvivesOriginalChildLimitsAndRejectsChangedRefresh() async throws {
        let declaration = try Self.tool()
        let choice = try HanlinApplicationToolPreparation(declarations: [declaration])
        let attachment = try #require(choice.capabilityDeclarations.first).makeAttachment()
        let authority = try HanlinCanonicalToolAuthority.build(nativeSources: [], mcpTools: [],
            toolPreparation: choice)
        let ordinary = OrdinaryCalls()
        let initial = AssistantToolBridge.PreparedTools(authority: authority,
            executors: ordinary.executors, toolPreparation: choice)
        var scope = try AssistantToolRequestScope.nativeOnly.preparingTools(choice)
        scope.capabilityRestriction = [attachment]
        let prepared = try await initial.applyingCapabilityRestriction(scope)
        let parent = AssistantCapabilitySession(isTemporaryChat: true, capabilityRestriction: [attachment])
        parent.boundToolScope = scope
        try await parent.prepareExplicitSelections(using: prepared)
        try parent.requireCurrentCapabilityRestriction()
        #expect(parent.permitsToolAlias(declaration.route.alias))

        let childScope = try parent.restrictingChildScope(scope)
        #expect(childScope.toolPreparation == choice)
        #expect(childScope.capabilityToolCeiling == Set([declaration.route.logicalToolID]))
        let child = AssistantCapabilitySession(isTemporaryChat: true, capabilityRestriction: [attachment])
        child.boundToolScope = childScope
        try child.inheritCapabilityRestriction(from: parent)
        let childPrepared = try await initial.applyingCapabilityRestriction(childScope)
        try await child.prepareExplicitSelections(using: childPrepared)
        try child.requireCurrentCapabilityRestriction()

        var changed = scope
        changed.toolPreparation = try .init(declarations: [])
        do {
            _ = try await prepared.refreshingMCPTools(scope: changed)
            Issue.record("The original refresh must refuse a different captured provider choice.")
        } catch HanlinHostError.staleContext {}
        #expect(ordinary.total == 0)

        parent.revokeCapabilityRestriction()
        do {
            try child.requireCurrentCapabilityRestriction()
            Issue.record("Captured metadata must not detach a child from original parent revocation.")
        } catch HanlinHostError.staleContext {}
        #expect(!child.permitsToolAlias(declaration.route.alias))
    }

    @Test func deferredDiscoveryAndNextStepUseOnlyTheLiveOfferedSubset() async throws {
        let read = try Self.tool()
        let unavailable = try Self.tool(alias: "preparation_unavailable", localID: "unavailable")
        let disabled = try Self.tool(alias: "preparation_disabled", localID: "disabled")
        let choice = try HanlinApplicationToolPreparation(declarations: [read, unavailable, disabled])
        func selection(_ tool: HanlinHostTool, _ exposure: HanlinAgentToolExposure) throws -> HanlinAgentToolSelection {
            let descriptor = try #require(choice.capabilityDeclarations.first {
                $0.reference.capabilityID == tool.route.logicalToolID.localToolID.rawValue
            })
            return .init(attachment: descriptor.makeAttachment(), exposure: exposure)
        }
        let profile = try HanlinAgentProfile(name: "Prepared contribution fixture",
            model: .init(provider: "fixture", modelID: "fixture"),
            tools: [selection(read, .deferred), selection(unavailable, .deferred), selection(disabled, .disabled)],
            defaultToolExposure: .disabled)
        try await withFixture(choice: choice, profile: profile) { f in
            let source = Contributor([read, disabled])
            try await f.start(source)
            let scope = try await f.host.prepareAgentProfile(profile, session: f.identity)
            #expect(scope.allowedToolIDs.contains(read.route.logicalToolID))
            #expect(!scope.allowedToolIDs.contains(unavailable.route.logicalToolID))
            #expect(!scope.allowedToolIDs.contains(disabled.route.logicalToolID))
            let first = try await f.host.prepareStep(1, session: f.identity)
            #expect(!first.activeAliases.contains(read.route.alias))
            #expect(try f.adapter.allToolDefinitions().allSatisfy {
                !choice.aliases.contains($0.name)
            })

            // This runs the original meta-tool through its actual Host dispatcher,
            // not a test search closure or a directly invoked contributor.
            let searched = try await f.dispatch(alias: ToolSearchTool.toolName,
                argumentsJSON: #"{"query":"preparation","limit":50}"#)
            let modelText = try #require(Self.modelText(searched))
            #expect(searched.effectState == .confirmedNoEffect)
            #expect(modelText.contains(read.route.alias))
            #expect(!modelText.contains(unavailable.route.alias))
            #expect(!modelText.contains(disabled.route.alias))
            #expect(f.capability.isToolExposed(read.route.alias))
            #expect(!f.capability.isToolExposed(unavailable.route.alias))
            #expect(!f.capability.isToolExposed(disabled.route.alias))
            let next = try await f.host.prepareStep(2, session: f.identity)
            #expect(next.activeAliases.contains(read.route.alias))
            #expect(!next.activeAliases.contains(unavailable.route.alias))
            #expect(!next.activeAliases.contains(disabled.route.alias))

            source.offered = []
            let changed = try await f.host.prepareStep(3, session: f.identity)
            #expect(!changed.activeAliases.contains(read.route.alias))
            let again = try await f.dispatch(alias: ToolSearchTool.toolName,
                argumentsJSON: #"{"query":"preparation","limit":50}"#)
            let repeatedText = try #require(Self.modelText(again))
            #expect(repeatedText.hasPrefix("No matching tools"))
            #expect(source.calls == 0)
            #expect(f.ordinary.total == 0)
        }
    }

    @Test(arguments: [false, true])
    func originalRestrictedDispatcherKeepsSelectionAndEmptyDenial(empty: Bool) async throws {
        let declaration = try Self.tool()
        let choice = try HanlinApplicationToolPreparation(declarations: [declaration])
        let attachment = try #require(choice.capabilityDeclarations.first).makeAttachment()
        let restriction = empty ? [] : [attachment]
        try await withFixture(choice: choice, attachments: restriction, restriction: restriction) { f in
            let source = Contributor([declaration])
            try await f.start(source)
            try f.capability.requireCurrentCapabilityRestriction()
            let current = try await f.host.catalog(for: f.identity.context)
            if empty {
                #expect(current.tools.isEmpty)
                #expect(!f.capability.permitsToolAlias(declaration.route.alias))
                #expect(try f.adapter.allToolDefinitions().isEmpty)
                #expect(try await f.host.prepareStep(1, session: f.identity).activeAliases.isEmpty)
                #expect(source.calls == 0)
            } else {
                let selected = try #require(current.tools.first { $0.route.alias == declaration.route.alias })
                #expect(selected.route == declaration.route)
                #expect(selected.originalInputSchemaJSON == Self.schema)
                #expect(f.capability.explicitlySelectedToolAliases == [declaration.route.alias])
                #expect(!source.alongside.contains { $0.route.alias == declaration.route.alias })
                let result = try await f.dispatch(declaration)
                let invocation = try #require(source.observedInvocation)
                #expect(source.calls == 1)
                #expect(invocation.session == f.identity)
                #expect(result.result.invocationID == invocation.request.id)
                #expect(result.result.logicalToolID == declaration.route.logicalToolID)
                #expect(result.context == f.identity.context)
                #expect(result.effectState == .confirmedNoEffect)
                #expect(await f.session?.dispatcher.isReserved(invocation) == false)
                #expect(f.capability.hostCallIdentities.isEmpty)
            }
            #expect(f.ordinary.total == 0)
        }
    }

    @Test func absentChangedOrRetiredContributionCannotBecomeNativeFallback() async throws {
        let declaration = try Self.tool()
        let choice = try HanlinApplicationToolPreparation(declarations: [declaration])
        try await withFixture(choice: choice) { f in
            do {
                _ = try await f.host.catalog(for: f.identity.context)
                Issue.record("Explicit metadata without its actual contribution must fail closed.")
            } catch HanlinHostError.unsupportedProviderCapability {}
            let mismatch = HanlinHostTool(route: declaration.route, descriptor: declaration.descriptor,
                writeGuarantee: declaration.writeGuarantee,
                originalInputSchemaJSON: Self.schema + Data("\n".utf8))
            do {
                try await f.start(Contributor([mismatch]))
                Issue.record("A same-alias source with different exact schema bytes must not install.")
            } catch HanlinHostError.staleContext {}
            let source = Contributor([declaration])
            try await f.start(source)
            source.offered = [mismatch]
            do {
                _ = try await f.host.catalog(for: f.identity.context)
                Issue.record("A changed live source must not retain the previous prepared identity.")
            } catch HanlinHostError.staleContext {}
            source.offered = [declaration]
            f.state.current = false
            do {
                _ = try await f.host.catalog(for: f.identity.context)
                Issue.record("Original context retirement must refuse the configured contribution.")
            } catch HanlinHostError.staleContext {}
            #expect(source.calls == 0)
            #expect(f.ordinary.total == 0)
        }

        let required = try #require(choice.capabilityDeclarations.first).makeAttachment()
        let profile = HanlinAgentProfile(name: "Required prepared contribution",
            model: .init(provider: "fixture", modelID: "fixture"),
            tools: [.init(attachment: required, exposure: .direct)], defaultToolExposure: .disabled)
        try await withFixture(choice: choice, profile: profile) { f in
            let source = Contributor([])
            try await f.start(source)
            do {
                _ = try await f.host.prepareStep(1, session: f.identity)
                Issue.record("A selected direct tool that is not actually offered must not be silently deferred.")
            } catch HanlinComposerCapabilityError.unavailable(_) {}
            #expect(source.calls == 0)
            #expect(f.ordinary.total == 0)
        }
    }

    private static func modelText(_ result: HanlinHostExecutionResult) -> String? {
        guard case let .completed(content) = result.result.outcome else { return nil }
        return content.compactMap { item in
            if case let .text(text) = item { return text }
            return nil
        }.joined(separator: "\n")
    }
}
