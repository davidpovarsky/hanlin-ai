import Foundation
import HanlinPlatformContracts
import SwiftUI
import Testing
@testable import AI_Hanlin

@Suite("Canonical downstream adapters", .serialized)
struct CanonicalAdapterTests {

    @MainActor
    @Test("Original native assistant and card adapters survive existential dispatch")
    func nativeAssistantExistentialDispatch() {
        let context = NativeAppContext()
        let cases: [(module: any NativeAppModule, tools: [String], cards: [String])] = [
            (NativeAppSefariaAppModule(),
             NativeAppSefariaExports.assistantTools(context: context).map(\.name),
             [NativeAppSefariaChatCardProvider().id]),
            (NativeAppTextStudioAppModule(),
             NativeAppTextStudioExports.assistantTools(context: context).map(\.name),
             [NativeAppTextStudioChatCardProvider().id]),
            (NativeAppWikipediaAppModule(),
             NativeAppWikipediaExports.assistantTools(context: context).map(\.name),
             [NativeAppWikipediaChatCardProvider().id])
        ]
        for item in cases {
            #expect(!item.tools.isEmpty)
            #expect(item.module.assistantTools(context: context).map(\.name) == item.tools)
            #expect(item.module.chatCards(context: context).map(\.id) == item.cards)
        }
    }

    @MainActor
    @Test("UI-only and default assistant refinements retain empty adapters without recursion")
    func nativeAssistantDefaultDispatch() {
        let context = NativeAppContext()
        let modules: [any NativeAppModule] = [TestCapabilityModule(), DefaultNativeAssistantFixture()]
        for module in modules {
            #expect(module.assistantTools(context: context).isEmpty)
            #expect(module.chatCards(context: context).isEmpty)
        }
    }
    @MainActor
    @Test("Native app projection is stable and rejects invalid identity")
    func nativeApplicationProjection() throws {
        let manifest = TestFixtures.nativeManifest()
        let revision = try HanlinDescriptorRevision(1)
        let version = try HanlinPackageVersion(validating: "0.7.3")
        let capabilities = [
            NativeCapabilityRequest.network(
                domain: "example.com",
                reason: "Read public reference data"
            )
        ]
        let first = try NativeAppCanonicalShadowAdapter.project(
            manifest: manifest,
            capabilities: capabilities,
            hostVersion: version,
            descriptorRevision: revision
        )
        let repeated = try NativeAppCanonicalShadowAdapter.project(
            manifest: manifest,
            capabilities: capabilities,
            hostVersion: version,
            descriptorRevision: revision
        )
        #expect(first.descriptor == repeated.descriptor)
        #expect(first.descriptor.id.rawValue == manifest.id)
        #expect(first.descriptor.capabilities.map(\.id.rawValue) == ["network.fetch"])

        let invalid = TestFixtures.nativeManifest(id: "Invalid App ID")
        #expect(throws: HanlinContractError.self) {
            try NativeAppCanonicalShadowAdapter.project(
                manifest: invalid,
                capabilities: [],
                hostVersion: version,
                descriptorRevision: revision
            )
        }
    }

    @MainActor
    @Test("ChatCard entry point projects to canonical embeddedResult")
    func chatCardProjectsToEmbeddedResult() throws {
        var manifest = TestFixtures.nativeManifest(id: "test.chatcard.app")
        manifest = NativeAppManifest(
            id: "test.chatcard.app",
            title: "Chat Card Test",
            subtitle: "Embedded presentation fixture",
            description: "Tests chatCard projection to embeddedResult.",
            systemImage: "bubble.left.and.bubble.right",
            category: .knowledge,
            entryPoints: [.fullApp, .assistantTool, .chatCard],
            keywords: ["test"],
            appearance: .init(startHex: "112233", endHex: "445566")
        )
        let projection = try NativeAppCanonicalShadowAdapter.project(
            manifest: manifest,
            capabilities: [],
            hostVersion: try HanlinPackageVersion(validating: "1.0.0"),
            descriptorRevision: try HanlinDescriptorRevision(1)
        )
        let entryPointKinds = projection.descriptor.entryPoints.map(\.kind)
        #expect(entryPointKinds.contains(.embeddedResult))
        #expect(entryPointKinds.contains(.app))
        #expect(entryPointKinds.contains(.assistantTool))
        let chatCardFindings = projection.findings.filter {
            $0.path.contains("chatCard")
        }
        #expect(chatCardFindings.isEmpty)
    }

    @MainActor
    @Test("Built-in canonical registrations validate cleanly and discover")
    func builtinCanonicalRegistrations() async throws {
        var expected = Set(["nativeapp.sefaria", "nativeapp.wikipedia", "nativeapp.textstudio"])
        #if os(iOS) && !targetEnvironment(macCatalyst) && canImport(AlarmKit)
        expected.insert(HanlinAppleAlarmRoute.appID)
        #endif
        #expect(Set(BuiltinCanonicalRegistrations.all.map { $0.appID.rawValue }) == expected)

        for registration in BuiltinCanonicalRegistrations.all {
            let descriptor = try registration.appDescriptor()
            try descriptor.validate()
            #expect(descriptor.entryPoints.contains { $0.kind == .app })
            if descriptor.id.rawValue == HanlinAppleAlarmRoute.appID {
                // The manager reuses the existing built-in Apple tools; it does
                // not advertise another set of tools or embedded renderers.
                #expect(descriptor.entryPoints.map(\.kind) == [.app])
                #expect(descriptor.tools.isEmpty)
            } else {
                #expect(descriptor.id.rawValue.hasPrefix("nativeapp."))
                #expect(descriptor.entryPoints.contains { $0.kind == .embeddedResult })
                #expect(descriptor.entryPoints.contains { $0.kind == .assistantTool })
            }
        }

        let discovery = BuiltinMiniAppDiscovery()
        let registrations = try await discovery.registrations()
        #expect(Set(registrations.map { $0.appID.rawValue }) == expected)

        let snapshot = try await discovery.catalogSnapshot(revision: .init(1))
        #expect(Set(snapshot.apps.map { $0.id.rawValue }) == expected)
    }

    @MainActor
    @Test("NativeBuiltinRuntimeBinding resolves canonical tool IDs and card handlers")
    func builtinRuntimeBindings() {
        let tools = [
            "sefaria_search",
            "sefaria_get_source",
            "wikipedia_search",
            "wikipedia_get_summary",
            "text_analyze",
            "text_transform"
        ]
        for toolName in tools {
            let tool = NativeBuiltinRuntimeBinding.resolveTool(named: toolName)
            #expect(tool != nil)
            #expect(tool?.name == toolName)
        }

        let cards = [
            "nativeapp.sefaria.source.card",
            "nativeapp.wikipedia.summary.card",
            "nativeapp.textstudio.analysis.card"
        ]
        for cardHandler in cards {
            let card = NativeBuiltinRuntimeBinding.resolveChatCard(handler: cardHandler)
            #expect(card != nil)
            #expect(card?.id == cardHandler)
        }
    }

    @MainActor
    @Test("Native app modules derive manifest and capabilities from canonical descriptor")
    func appModulesDeriveFromCanonicalDescriptor() {
        let sefaria = NativeAppSefariaAppModule()
        #expect(sefaria.manifest.title == "Sefaria")
        #expect(sefaria.manifest.subtitle == "Search, read, save and revisit sources")
        #expect(sefaria.manifest.systemImage == "books.vertical.fill")
        #expect(sefaria.manifest.appearance.startHex == "5CB88A")
        #expect(!sefaria.capabilities(context: NativeAppContext()).isEmpty)

        let wikipedia = NativeAppWikipediaAppModule()
        #expect(wikipedia.manifest.title == "Wikipedia")
        #expect(wikipedia.manifest.subtitle == "Explore, save and revisit knowledge")
        #expect(wikipedia.manifest.systemImage == "globe.americas.fill")
        #expect(wikipedia.manifest.appearance.startHex == "4C83E8")
        #expect(!wikipedia.capabilities(context: NativeAppContext()).isEmpty)

        let textStudio = NativeAppTextStudioAppModule()
        #expect(textStudio.manifest.title == "Text Studio")
        #expect(textStudio.manifest.subtitle == "Write, inspect, transform and keep history")
        #expect(textStudio.manifest.systemImage == "textformat.alt")
        #expect(textStudio.manifest.appearance.startHex == "F06FB5")
    }

    @MainActor
    @Test("Native capability projection maps every supported capability and reports explicit diagnostics for unsupported IDs")
    func capabilityProjectionMappingAndDiagnostics() throws {
        let reason = try LocalizedValue(["en": "Access reason"])

        let supportedIDs: [(String, NativeCapabilityID)] = [
            ("network.fetch", .network),
            ("network", .network),
            ("pasteboard.read", .pasteboardRead),
            ("pasteboard.write", .pasteboardWrite),
            ("contacts.read", .contactsRead),
            ("contacts.write", .contactsWrite),
            ("calendar.read", .calendarRead),
            ("calendar.write", .calendarWrite),
            ("files.read", .filesRead),
            ("files.write", .filesWrite),
            ("location", .location),
            ("notifications", .notifications),
            ("health.read", .healthRead),
            ("camera", .camera),
            ("microphone", .microphone),
            ("speech", .speech),
            ("translation", .translation)
        ]

        for (rawID, expectedNativeID) in supportedIDs {
            let capID = try HanlinCapabilityID(validating: rawID)
            let decl = HanlinCapabilityDeclaration(id: capID, reason: reason)
            let result = NativeCapabilityRequest.project(declaration: decl)

            switch result {
            case let .supported(request):
                #expect(request.capability == expectedNativeID)
            case let .unsupported(diag):
                Issue.record("Expected capability '\(rawID)' to be supported, but got diagnostic: \(diag)")
            }
        }

        // Test unsupported / unrecognized capability ID:
        let unknownCapID = try HanlinCapabilityID(validating: "custom.unsupported.service")
        let unknownDecl = HanlinCapabilityDeclaration(id: unknownCapID, reason: reason)
        let unknownResult = NativeCapabilityRequest.project(declaration: unknownDecl)

        switch unknownResult {
        case let .supported(req):
            Issue.record("Expected unrecognized capability to be unsupported, but got: \(req)")
        case let .unsupported(diagnostic):
            #expect(diagnostic.capabilityID == "custom.unsupported.service")
            #expect(!diagnostic.reason.isEmpty)
        }

        // Test projection structure with mixed declarations
        let mixedDecls = [
            HanlinCapabilityDeclaration(id: try HanlinCapabilityID(validating: "network.fetch"), reason: reason),
            HanlinCapabilityDeclaration(id: unknownCapID, reason: reason)
        ]
        let projection = NativeCapabilityProjection(declarations: mixedDecls)
        #expect(projection.supportedRequests.count == 1)
        #expect(projection.supportedRequests[0].capability == .network)
        #expect(projection.hasUnsupportedCapabilities == true)
        #expect(projection.diagnostics.count == 1)
        #expect(projection.diagnostics[0].capabilityID == "custom.unsupported.service")
    }

    @MainActor
    @Test("Unsupported canonical capability survives module capability projection as diagnostic")
    func moduleCapabilityProjectionPreservesDiagnostics() throws {
        let reason = try LocalizedValue(["en": "Access reason"])
        let supportedCap = HanlinCapabilityDeclaration(
            id: try HanlinCapabilityID(validating: "network.fetch"),
            reason: reason
        )
        let unsupportedCap = HanlinCapabilityDeclaration(
            id: try HanlinCapabilityID(validating: "custom.unsupported.service"),
            reason: reason
        )

        let registration = try TestFixtures.canonicalRegistration(
            id: "test.module.cap",
            capabilities: [supportedCap, unsupportedCap]
        )
        let module = TestCapabilityModule(id: "test.module.cap", registration: registration)
        let context = NativeAppContext()

        let projection = module.capabilityProjection(context: context)
        #expect(projection.hasUnsupportedCapabilities == true)
        #expect(projection.diagnostics.count == 1)
        #expect(projection.diagnostics[0].capabilityID == "custom.unsupported.service")
        #expect(projection.supportedRequests.count == 1)
        #expect(projection.supportedRequests[0].capability == .network)

        // Verify capabilities(context:) exposes only supported requests without dropping diagnostics unobservably
        let moduleRequests = module.capabilities(context: context)
        #expect(moduleRequests.count == 1)
        #expect(moduleRequests[0].capability == .network)
    }

    @MainActor
    @Test("Registry-level capability aggregation preserves diagnostics from canonical modules")
    func registryCapabilityAggregationPreservesDiagnostics() throws {
        let reason = try LocalizedValue(["en": "Registry aggregation test"])
        let supportedCap = HanlinCapabilityDeclaration(
            id: try HanlinCapabilityID(validating: "pasteboard.read"),
            reason: reason
        )
        let unsupportedCap = HanlinCapabilityDeclaration(
            id: try HanlinCapabilityID(validating: "unsupported.hardware.sensor"),
            reason: reason
        )

        let registration = try TestFixtures.canonicalRegistration(
            id: "test.registry.cap",
            capabilities: [supportedCap, unsupportedCap]
        )
        let module = TestCapabilityModule(id: "test.registry.cap", registration: registration)

        let registry = NativeAppRegistry()
        registry.register(module)

        let aggregated = registry.aggregatedCapabilityProjection()
        #expect(aggregated.hasUnsupportedCapabilities == true)
        #expect(aggregated.diagnostics.contains { $0.capabilityID == "unsupported.hardware.sensor" })
        #expect(aggregated.supportedRequests.contains { $0.capability == .pasteboardRead })

        let byModule = registry.allCapabilityProjections()
        #expect(byModule["test.registry.cap"]?.diagnostics.contains { $0.capabilityID == "unsupported.hardware.sensor" } == true)
        #expect(byModule["test.registry.cap"]?.supportedRequests.contains { $0.capability == .pasteboardRead } == true)

        let allCaps = registry.allCapabilities()
        #expect(allCaps.contains { $0.capability == .pasteboardRead })
    }

    @MainActor
    @Test("Supported capabilities project normally with domain, reason, and optionality")
    func supportedCapabilitiesProjectWithMetadata() throws {
        let reason = try LocalizedValue(["en": "Domain specific network access"])
        let decl = HanlinCapabilityDeclaration(
            id: try HanlinCapabilityID(validating: "network.fetch"),
            reason: reason,
            constraints: .object(["domain": .string("api.example.com")]),
            optional: true
        )

        let result = NativeCapabilityRequest.project(declaration: decl)
        switch result {
        case let .supported(request):
            #expect(request.capability == .network)
            #expect(request.domain == "api.example.com")
            #expect(request.reason == "Domain specific network access")
            #expect(request.optional == true)
        case let .unsupported(diag):
            Issue.record("Expected supported capability with metadata, got diagnostic: \(diag)")
        }

        let nonOptionalDecl = HanlinCapabilityDeclaration(
            id: try HanlinCapabilityID(validating: "contacts.read"),
            reason: try LocalizedValue(["en": "Read contacts"]),
            optional: false
        )
        let nonOptionalResult = NativeCapabilityRequest.project(declaration: nonOptionalDecl)
        switch nonOptionalResult {
        case let .supported(request):
            #expect(request.capability == .contactsRead)
            #expect(request.reason == "Read contacts")
            #expect(request.optional == false)
            #expect(request.domain == nil)
        case let .unsupported(diag):
            Issue.record("Expected supported contacts.read, got diagnostic: \(diag)")
        }
    }

    @MainActor
    @Test("Canonical capability projection is non-lossy and partitions declarations without silent drops")
    func canonicalCapabilityProjectionPartitioning() throws {
        let reason = try LocalizedValue(["en": "Partition test"])
        let decls = [
            HanlinCapabilityDeclaration(id: try HanlinCapabilityID(validating: "network.fetch"), reason: reason),
            HanlinCapabilityDeclaration(id: try HanlinCapabilityID(validating: "unknown.capability.one"), reason: reason),
            HanlinCapabilityDeclaration(id: try HanlinCapabilityID(validating: "location"), reason: reason),
            HanlinCapabilityDeclaration(id: try HanlinCapabilityID(validating: "unknown.capability.two"), reason: reason)
        ]

        let projection = NativeCapabilityProjection(declarations: decls)
        // Strict conservation of declarations: supported + diagnostics == total input
        #expect(projection.supportedRequests.count + projection.diagnostics.count == decls.count)
        #expect(projection.supportedRequests.count == 2)
        #expect(projection.diagnostics.count == 2)
        #expect(projection.hasUnsupportedCapabilities == true)
        let diagnosticIDs = Set(projection.diagnostics.map(\.capabilityID))
        #expect(diagnosticIDs == ["unknown.capability.one", "unknown.capability.two"])
    }

    @MainActor
    @Test("Native tool projection preserves qualified identity and rejects schema mismatch")
    func nativeToolProjection() throws {
        let tool = QuickCalculateTool()
        let revision = try HanlinDescriptorRevision(1)
        let first = try NativeToolCanonicalShadowAdapter.project(
            tool: tool,
            entry: tool.catalogEntry,
            descriptorRevision: revision
        )
        let repeated = try NativeToolCanonicalShadowAdapter.project(
            tool: tool,
            entry: tool.catalogEntry,
            descriptorRevision: revision
        )
        #expect(first.descriptor == repeated.descriptor)
        #expect(first.descriptor.logicalID.providerInstanceID.rawValue == "native.system")
        #expect(first.descriptor.logicalID.localToolID.rawValue == tool.name)
        #expect(first.descriptor.outputSchema == nil)
        #expect(first.findings.count == 2)

        var mismatchedEntry = tool.catalogEntry
        mismatchedEntry.name = "different_name"
        #expect(throws: HanlinContractError.self) {
            try NativeToolCanonicalShadowAdapter.project(
                tool: tool,
                entry: mismatchedEntry,
                descriptorRevision: revision
            )
        }
    }

    @Test("MCP projections preserve provider, tool, schema, alias, and runtime state")
    func mcpProjection() throws {
        let server = TestFixtures.mcpServer()
        let provider = try MCPCanonicalShadowAdapter.projectProvider(server)
        #expect(provider.id.rawValue == server.id.uuidString.lowercased())
        #expect(provider.providerID.rawValue == "mcp")
        #expect(provider.configuration.secretReferences == ["TOKEN": "keychain.token"])

        let tool = TestFixtures.mcpTool(serverID: server.id)
        let snapshot = try MCPCanonicalShadowAdapter.projectTools(
            [tool],
            revision: .init(1),
            descriptorRevision: try HanlinDescriptorRevision(1)
        )
        #expect(snapshot.entries.count == 1)
        #expect(snapshot.entries[0].modelAlias == tool.exposedName)
        #expect(snapshot.entries[0].descriptor.logicalID.localToolID.rawValue == tool.originalName)

        let sessionID = try HanlinRuntimeSessionID(validating: "runtime.test.mcp")
        let runtime = try MCPCanonicalShadowAdapter.projectRuntime(
            .init(
                state: .running,
                nodeVersion: "24.5.0",
                protocolVersion: 1,
                activeWorkerCount: 2,
                message: nil
            ),
            sessionID: sessionID,
            createdAt: .distantPast,
            observedAt: .distantPast
        )
        #expect(runtime.kind == .mcp)
        #expect(runtime.state == .ready)
        #expect(runtime.activeExecutionCount == 2)
    }

    @Test("MCP projection rejects duplicate secret names and malformed schemas")
    func mcpRejections() {
        var duplicateSecrets = TestFixtures.mcpServer()
        duplicateSecrets.environment.append(
            .init(name: "TOKEN", value: nil, secretReference: "keychain.other")
        )
        #expect(throws: HanlinContractError.self) {
            try MCPCanonicalShadowAdapter.projectProvider(duplicateSecrets)
        }

        var invalidTool = TestFixtures.mcpTool(serverID: duplicateSecrets.id)
        invalidTool.inputSchemaJSON = Data(#"{"type":"object","x":1,"x":2}"#.utf8)
        #expect(throws: HanlinContractError.self) {
            try MCPCanonicalShadowAdapter.projectTools(
                [invalidTool],
                revision: .init(1),
                descriptorRevision: try HanlinDescriptorRevision(1)
            )
        }
    }

    @Test("RuntimeCore projection is deterministic and does not invent integer provenance")
    func runtimeCoreProjection() throws {
        let source = RuntimeSnapshot(
            kind: .typeScript,
            state: .executing,
            version: "6.0.3",
            source: "bundled",
            lastHealthCheck: nil,
            lastErrorCode: nil,
            storageBytes: 10,
            cacheBytes: 20,
            activeExecutionCount: 1,
            packageCount: 3
        )
        let sessionID = try HanlinRuntimeSessionID(validating: "runtime.test.typescript")
        let providerID = try HanlinProviderInstanceID(validating: "runtime.typescript")
        let first = RuntimeCoreCanonicalShadowAdapter.project(
            source,
            sessionID: sessionID,
            providerInstanceID: providerID,
            createdAt: .distantPast,
            observedAt: .distantPast
        )
        let repeated = RuntimeCoreCanonicalShadowAdapter.project(
            source,
            sessionID: sessionID,
            providerInstanceID: providerID,
            createdAt: .distantPast,
            observedAt: .distantPast
        )
        #expect(first == repeated)
        #expect(first.kind == .typeScript)
        #expect(first.state == .executing)
        #expect(first.activeExecutionCount == 1)

        guard case let .number(number) = try RuntimeCoreCanonicalShadowAdapter.projectJSONValue(
            .number(1.0)
        ) else {
            Issue.record("Runtime binary64 value did not remain a canonical number.")
            return
        }
        #expect(number.bitPattern == 1.0.bitPattern)
        #expect(throws: HanlinContractError.self) {
            try RuntimeCoreCanonicalShadowAdapter.projectJSONValue(.number(.nan))
        }
    }
}

enum TestFixtures {
    static let serverID = UUID(uuid: (
        0x11, 0x11, 0x11, 0x11,
        0x22, 0x22,
        0x33, 0x33,
        0x44, 0x44,
        0x55, 0x55, 0x55, 0x55, 0x55, 0x55
    ))

    static func nativeManifest(id: String = "test.app") -> NativeAppManifest {
        NativeAppManifest(
            id: id,
            title: "Test App",
            subtitle: "Canonical fixture",
            description: "A deterministic native app fixture.",
            systemImage: "checkmark.circle",
            category: .developer,
            entryPoints: [.fullApp, .assistantTool],
            keywords: ["fixture"],
            appearance: .init(startHex: "112233", endHex: "445566")
        )
    }

    static func mcpServer() -> MCPServerDescriptor {
        MCPServerDescriptor(
            id: serverID,
            slug: "test_server",
            displayName: "Test Server",
            packageName: "test-server",
            resolvedVersion: "1.0.0",
            entryPoint: "/not-observed/server.mjs",
            environment: [
                .init(name: "TOKEN", value: nil, secretReference: "keychain.token")
            ],
            packageRoot: "/not-observed",
            compatibility: .pendingProbe
        )
    }

    static func mcpTool(serverID: UUID = TestFixtures.serverID) -> MCPToolDescriptor {
        MCPToolDescriptor(
            serverID: serverID,
            serverSlug: "test_server",
            serverDisplayName: "Test Server",
            originalName: "echo",
            exposedName: "mcp__test_server__echo",
            title: "Echo",
            summary: "Echo a value",
            inputSchemaJSON: Data(
                #"{"type":"object","properties":{"value":{"type":"string"}},"required":["value"]}"#.utf8
            )
        )
    }

    static func canonicalRegistration(
        id: String = "test.custom.app",
        capabilities: [HanlinCapabilityDeclaration] = []
    ) throws -> any HanlinStaticMiniAppRegistration {
        let appID = try HanlinAppID(validating: id)
        let moduleID = try HanlinModuleID(validating: id)
        let descriptor = HanlinAppDescriptor(
            schemaVersion: .init(major: 1, minor: 0),
            descriptorRevision: try HanlinDescriptorRevision(1),
            id: appID,
            name: try LocalizedValue(["en": "Test App"]),
            summary: try LocalizedValue(["en": "Test summary"]),
            description: try LocalizedValue(["en": "Test description"]),
            version: try HanlinPackageVersion(validating: "1.0.0"),
            apiVersion: .init(major: 1, minor: 0),
            icon: .systemSymbol(name: "app"),
            appearance: .init(accentHex: "#000000"),
            category: .utilities,
            implementation: .native(moduleID: moduleID),
            entryPoints: [
                HanlinEntryPointDescriptor(
                    kind: .app,
                    handler: id,
                    allowedContexts: [.mainApplication]
                )
            ],
            capabilities: capabilities,
            authors: [HanlinAuthor(name: "Test")],
            distribution: .init(
                sourceVisible: true,
                sourceEditable: false,
                remoteUpdates: false,
                allowedModes: [.personalDevelopment]
            )
        )
        return TestStaticRegistration(appID: appID, descriptor: descriptor)
    }
}

struct TestStaticRegistration: HanlinStaticMiniAppRegistration {
    let appID: HanlinAppID
    let descriptor: HanlinAppDescriptor
}

@MainActor
struct TestCapabilityModule: NativeAppModule {
    let manifest: NativeAppManifest
    let canonicalRegistration: (any HanlinStaticMiniAppRegistration)?

    init(
        id: String = "test.capability.app",
        registration: (any HanlinStaticMiniAppRegistration)? = nil
    ) {
        self.manifest = TestFixtures.nativeManifest(id: id)
        self.canonicalRegistration = registration
    }

    func makeRootView(context: NativeAppContext) -> AnyView {
        AnyView(EmptyView())
    }
}

@MainActor
private struct DefaultNativeAssistantFixture: NativeAppAssistantProviding {
    let manifest = TestFixtures.nativeManifest(id: "test.assistant.default")
    func makeRootView(context: NativeAppContext) -> AnyView { AnyView(EmptyView()) }
}
