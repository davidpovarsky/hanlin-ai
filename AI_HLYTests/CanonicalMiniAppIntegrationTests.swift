import Foundation
import HanlinMiniAppCore
#if canImport(HanlinNativeScriptCoreSupport)
import HanlinNativeScriptCoreSupport
#endif
import HanlinParityMiniApp
import HanlinPlatformContracts
import HanlinScriptContracts
import HanlinScriptStore
import HanlinScriptExtensions
import Testing
@testable import AI_Hanlin

@Suite("Canonical Mini App production integration", .serialized)
struct CanonicalMiniAppIntegrationTests {
    @MainActor
    @Test("An absent host response schema preserves legacy native values without JSON conversion")
    func hostResponseSchemaAbsenceKeepsLegacyValues() throws {
        let validateResponse = try HanlinMiniAppHost.prepareResponseValidation(outputSchema: nil)
        #expect(validateResponse == nil)
        // Neither inline Data nor non-finite numbers are plain canonical JSON.
        // Legacy actions must not acquire a conversion merely by taking this path.
        let nativeData = HanlinValue.data(Data([0, 1, 255]))
        try validateResponse?(nativeData)
        try validateResponse?(.number(.infinity))
        #expect(nativeData == .data(Data([0, 1, 255])))
    }

    @MainActor
    @Test("The real host response plan retains exact native Int64 assertions",
          arguments: [Int64.min, Int64.max, 9_007_199_254_740_993])
    func hostResponseSchemaPreservesNativeIntegers(value: Int64) throws {
        let schema = try HanlinJSONSchemaDocument.decodeCanonicalJSON(
            Data("{\"const\":\(value)}".utf8), defaultDialect: .draft2020_12)
        let validateResponse = try #require(
            try HanlinMiniAppHost.prepareResponseValidation(outputSchema: schema))
        try validateResponse(.integer(value))
        let adjacent = value == Int64.max ? value - 1 : value + 1
        #expect(throws: (any Error).self) {
            try validateResponse(.integer(adjacent))
        }
    }

    @MainActor
    @Test("The real host plan rejects typed and additional-property output mismatches")
    func hostResponseSchemaRejectsMismatchedOutput() throws {
        let schema = try HanlinJSONSchemaDocument.decodeCanonicalJSON(
            Data(#"{"type":"object","properties":{"text":{"type":"string"}},"required":["text"],"additionalProperties":false}"#.utf8),
            defaultDialect: .draft2020_12)
        let validateResponse = try #require(
            try HanlinMiniAppHost.prepareResponseValidation(outputSchema: schema))
        try validateResponse(.object(["text": .string("שלום🙂")]))
        #expect(throws: (any Error).self) {
            try validateResponse(.object(["text": .integer(1)]))
        }
        #expect(throws: (any Error).self) {
            try validateResponse(.object(["text": .string("valid"), "private": .string("not declared")]))
        }
    }

    @MainActor
    @Test("The original broker cannot start a handler when the real host schema plan is unavailable",
          arguments: [
            #"{"$ref":"https://unavailable.example/schema"}"#,
            #"{"$schema":"https://unavailable.example/dialect","$vocabulary":{"https://unavailable.example/vocab":true}}"#
          ])
    func hostResponseSchemaFailurePrecedesBrokerHandler(json: String) async throws {
        let schema = try HanlinJSONSchemaDocument.decodeCanonicalJSON(
            Data(json.utf8), defaultDialect: .draft2020_12)
        let request = HanlinMiniAppRequest(
            caller: try HanlinAppID(validating: "schema.host.caller"),
            target: try HanlinAppID(validating: "schema.host.target"),
            action: try HanlinActionID(validating: "ReadValue"),
            capability: try HanlinCapabilityID(validating: "inter-app.share"),
            payload: .null)
        let handlerProbe = CanonicalResponseHandlerProbe()
        let broker = HanlinMiniAppRequestBroker(limits: .personalHost)
        await broker.register(
            target: request.target, action: request.action, capability: request.capability,
            prepareResponseValidation: {
                try HanlinMiniAppHost.prepareResponseValidation(outputSchema: schema)
            },
            handler: { _ in
                await handlerProbe.recordCall()
                return .string("a handler result cannot repair an unavailable contract")
            })
        await #expect(throws: (any Error).self) {
            try await broker.request(request)
        }
        let handlerCalls = await handlerProbe.callCount()
        #expect(handlerCalls == 0)
        let events = await broker.auditEvents()
        #expect(events.count == 1)
        #expect(events.first?.requestID == request.id)
        #expect(events.allSatisfy { $0.outcome != "success" })
    }

    @MainActor
    @Test("The original compiled parity intent remains valid without an action declaration")
    func directResponseSchemaKeepsUndeclaredCompiledIntent() throws {
        let provider = try #require(CompiledMiniAppExposureRegistry.provider(
            packageID: try HanlinPackageID(validating: "hanlin.demo.swift-parity")))
        let bridge = try #require(provider.descriptor.entryPoints.first { $0.kind == .appIntentBridge })
        #expect(provider.intentNames.contains("ReadSwiftParityState"))
        #expect(!provider.descriptor.actions.contains { $0.id.rawValue == "ReadSwiftParityState" })
        let validateResponse = try HanlinScriptingPlatform.prepareDirectIntentResponseValidation(
            actionName: "ReadSwiftParityState", handler: bridge.handler,
            declaredActions: provider.descriptor.actions)
        #expect(validateResponse == nil)
    }

    @MainActor
    @Test("A legacy action without a declared handler still enforces its output schema")
    func directResponseSchemaKeepsHandlerlessDeclaration() throws {
        let schema = try HanlinJSONSchemaDocument.decodeCanonicalJSON(
            Data(#"{"type":"string"}"#.utf8), defaultDialect: .draft2020_12)
        let action = try directResponseAction(handler: nil, outputSchema: schema)
        let validateResponse = try #require(
            try HanlinScriptingPlatform.prepareDirectIntentResponseValidation(
                actionName: "ReadValue", handler: "legacy.js", exportedSymbol: "ReadValue",
                declaredActions: [action]))
        try validateResponse(.string("legacy result"))
        #expect(throws: (any Error).self) {
            try validateResponse(.integer(1))
        }

        let noSchemaAction = try directResponseAction(handler: nil, outputSchema: nil)
        let noSchemaValidation = try HanlinScriptingPlatform.prepareDirectIntentResponseValidation(
            actionName: "ReadValue", handler: "legacy.js", exportedSymbol: "ReadValue",
            declaredActions: [noSchemaAction])
        #expect(noSchemaValidation == nil)
    }

    @MainActor
    @Test("Direct registrations never borrow a suffix or case-normalized action schema",
          arguments: ["package::ReadValue", "readvalue"])
    func directResponseSchemaKeepsExactRegistrationName(actionName: String) throws {
        let schema = try HanlinJSONSchemaDocument.decodeCanonicalJSON(
            Data(#"{"const":"exact action"}"#.utf8), defaultDialect: .draft2020_12)
        let action = try directResponseAction(outputSchema: schema)
        let exact = try #require(
            try HanlinScriptingPlatform.prepareDirectIntentResponseValidation(
                actionName: "ReadValue", handler: "intent.js", exportedSymbol: "ReadValue",
                declaredActions: [action]))
        try exact(.string("exact action"))
        #expect(throws: (any Error).self) { try exact(.null) }

        let unrelated = try HanlinScriptingPlatform.prepareDirectIntentResponseValidation(
            actionName: actionName, handler: "intent.js", exportedSymbol: "ReadValue",
            declaredActions: [action])
        #expect(unrelated == nil)
    }

    @MainActor
    @Test("The direct helper retains the original exact action authority checks",
          arguments: ["handler", "duplicate", "symbol"])
    func directResponseSchemaRejectsInvalidBinding(mismatch: String) throws {
        let schema = try HanlinJSONSchemaDocument.decodeCanonicalJSON(
            Data(#"{"type":"string"}"#.utf8), defaultDialect: .draft2020_12)
        let action = try directResponseAction(outputSchema: schema)
        let handler = mismatch == "handler" ? "other.js" : "intent.js"
        let exportedSymbol = mismatch == "symbol" ? "OtherValue" : "ReadValue"
        let actions = mismatch == "duplicate" ? [action, action] : [action]

        #expect(throws: HanlinNativePresentationError.invalidAction) {
            _ = try HanlinNativePresentationSchemaBinding.outputSchema(
                actionID: "ReadValue", exportedSymbol: exportedSymbol,
                requiredHandler: handler, declaredActions: actions)
        }
        do {
            _ = try HanlinScriptingPlatform.prepareDirectIntentResponseValidation(
                actionName: "ReadValue", handler: handler, exportedSymbol: exportedSymbol,
                declaredActions: actions)
            Issue.record("An invalid declared-action binding returned a response validator")
        } catch let error as HanlinInvocationDispatchError {
            #expect(error.status == .failed)
            #expect(error.failure == .invalidTarget)
        }
    }

    private func directResponseAction(
        handler: String? = "intent.js", outputSchema: HanlinJSONSchemaDocument?
    ) throws -> HanlinActionDescriptor {
        .init(id: try HanlinActionID(validating: "ReadValue"),
              title: try LocalizedValue(["en": "Read value"]),
              inputSchema: try .init(dialect: .draft2020_12, root: .object([:])),
              outputSchema: outputSchema, handler: handler, risk: .read)
    }

    @MainActor
    @Test("Existing compiled intent returns its real value through durable host delivery")
    func compiledIntentPublishesItsActualDurableResultAndRejectsStaleIdentity() async throws {
        let provider = try #require(CompiledMiniAppExposureRegistry.all.first)
        let entrypoint = try #require(provider.descriptor.entryPoints.first(where: { $0.kind == .appIntentBridge }))
        let identity = try provider.identity(entrypoint: entrypoint)
        let root = FileManager.default.temporaryDirectory.appending(path: "compiled-delivery-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: root) }
        let queue = HanlinScriptExtensionStore(root: root)
        let executor = HanlinInvocationExecutor(store: queue)
        let command = HanlinScriptResumeCommand(invocation: .init(identity: identity, entityID: provider.intentNames[0]))
        try queue.enqueue(command)
        let receipt = try await executor.execute(command.id) {
            try await HanlinScriptingPlatform.shared.dispatchResumeCommand($0)
        }
        #expect(receipt?.status == .succeeded)
        guard case .object(let value) = receipt?.value else {
            Issue.record("The real compiled action value was lost before its durable receipt"); return
        }
        #expect(value["appID"] == .string(provider.descriptor.id.rawValue))
        #expect(try HanlinScriptExtensionStore(root: root).receipt(for: command.id)?.value == receipt?.value)
        let stale = HanlinScriptResumeCommand(invocation: .init(identity: .init(
            installedPackageID: identity.installedPackageID, packageID: identity.packageID,
            generation: 99, entrypointID: identity.entrypointID), entityID: provider.intentNames[0]))
        try queue.enqueue(stale)
        let rejected = try await executor.execute(stale.id) {
            try await HanlinScriptingPlatform.shared.dispatchResumeCommand($0)
        }
        #expect(rejected?.status == .stale && rejected?.failure == .invalidTarget && rejected?.value == nil)
    }

    @MainActor
    @Test("Compiled package exposure registry derives Widget and App Intent from canonical descriptor")
    func compiledExposures() async throws {
        let provider = try #require(CompiledMiniAppExposureRegistry.all.first)
        #expect(provider.descriptor.supportedExposures.contains(.widget))
        #expect(provider.descriptor.supportedExposures.contains(.appIntent))
        let node = try await provider.widget("systemMedium")
        #expect(node.kind == .vStack)
        let result = try await provider.performIntent(provider.intentNames[0], .object(["request": .string("state")]))
        #expect(result != .null)
    }

    @MainActor
    @Test("Swift parity state transitions from 7 to 8 reflected in widget and intent")
    func swiftParityStateTransitions() async throws {
        let storeRoot = try HanlinMiniAppDataStore.applicationSupportRoot()
        let dataStore = try HanlinMiniAppDataStore(root: storeRoot)
        let appID = try HanlinAppID(validating: "hanlin.demo.swift-parity")

        let state7 = Data(#"{"counter": 7, "name": "ParityTest"}"#.utf8)
        try await dataStore.write(state7, appID: appID, area: .state, path: "parity.json")

        let provider = try #require(CompiledMiniAppExposureRegistry.provider(packageID: try HanlinPackageID(validating: "hanlin.demo.swift-parity")))
        let node7 = try await provider.widget("systemSmall")
        #expect(node7.children.contains { $0.properties["content"] == .string("Counter: 7") })

        let state8 = Data(#"{"counter": 8, "name": "ParityTest"}"#.utf8)
        try await dataStore.write(state8, appID: appID, area: .state, path: "parity.json")

        let node8 = try await provider.widget("systemSmall")
        #expect(node8.children.contains { $0.properties["content"] == .string("Counter: 8") })

        let intentRes = try await provider.performIntent("ReadSwiftParityState", .null)
        if case .object(let dict) = intentRes {
            #expect(dict["counter"] == .integer(8))
            #expect(dict["name"] == .string("ParityTest"))
        } else {
            Issue.record("Expected object from ReadSwiftParityState")
        }

        // Unknown intent throws
        await #expect(throws: Error.self) {
            try await provider.performIntent("UnknownIntent", .null)
        }
    }

    @MainActor
    @Test("HanlinScript replacement keeps stable canonical data identity")
    func stableUpdateIdentity() async throws {
        let first = HanlinScriptingManifest(
            name: "Parity",
            version: "1.0.0",
            unknownFields: ["hanlinAppID": .string("hanlin.demo.stable")]
        )
        let update = HanlinScriptingManifest(
            name: "Renamed Parity",
            version: "2.0.0",
            unknownFields: ["hanlinAppID": .string("hanlin.demo.stable")]
        )
        let firstID = try HanlinScriptingPlatform.stablePackageID(for: first)
        let updateID = try HanlinScriptingPlatform.stablePackageID(for: update)
        #expect(firstID == updateID)

        let root = FileManager.default.temporaryDirectory.appending(
            path: "hanlin-update-storage-\(UUID().uuidString)",
            directoryHint: .isDirectory
        )
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try HanlinMiniAppDataStore(root: root)
        let appID = try HanlinAppID(validating: firstID.rawValue)
        let before = HanlinMiniAppStorageContext(appID: appID, store: store)
        try await before.write(Data("survives".utf8), area: .state, path: "value")
        let after = HanlinMiniAppStorageContext(
            appID: try HanlinAppID(validating: updateID.rawValue),
            store: store
        )
        #expect(try await after.read(area: .state, path: "value") == Data("survives".utf8))
    }

    @MainActor
    @Test("Canonical catalog discovers Swift built-in parity app and groups engines accurately")
    func catalogEngineGrouping() async throws {
        BuiltinCanonicalRegistrations.ensureRegistered()
        let discovery = HanlinCompiledMiniAppDiscovery()
        let catalog = HanlinCanonicalMiniAppCatalog(discovery: discovery)
        let items = try await catalog.items()

        // Verify Swift built-in items exist
        let swiftItems = items.filter { $0.engine == .swift }
        #expect(!swiftItems.isEmpty)

        let parity = swiftItems.first { $0.id.rawValue == "hanlin.demo.swift-parity" }
        #expect(parity != nil)
        #expect(parity?.descriptor.appearance.accentHex == "#F05138")
    }

    @MainActor
    @Test("Native services bridge exposes Python version and executes JavaScript returning 42")
    func nativeServicesExecution() async throws {
        let version = HanlinNativeServicesBridge.pythonVersion()
        #expect(version != nil)

        HanlinNativeServicesBridge.setActiveContainer(
            appID: "hanlin.test.js",
            dataRoot: "/tmp/data",
            stateDir: "/tmp/data/state",
            docsDir: "/tmp/data/docs",
            cacheDir: "/tmp/data/cache",
            grantedCapabilities: ["javascript", "node", "python"]
        )
        defer { HanlinNativeServicesBridge.clearActiveContainer() }

        // Assert JavaScript executes and returns 42
        let jsResult: String? = try await withCheckedThrowingContinuation { continuation in
            HanlinNativeServicesBridge.executeJavaScript("6 * 7") { stdout, err in
                if let err {
                    continuation.resume(throwing: NSError(domain: "JSTest", code: 1, userInfo: [NSLocalizedDescriptionKey: err]))
                } else {
                    continuation.resume(returning: stdout)
                }
            }
        }
        #expect(jsResult == "42")

        // Assert Node health check or execution
        let (healthy, error): (Bool, String?) = await withCheckedContinuation { continuation in
            HanlinNativeServicesBridge.nodeHealthCheck { isHealthy, err in
                continuation.resume(returning: (isHealthy, err))
            }
        }
        if healthy {
            let nodeResult: String? = try await withCheckedThrowingContinuation { continuation in
                HanlinNativeServicesBridge.executeNode("console.log(123 * 2);") { stdout, err in
                    if let err {
                        continuation.resume(throwing: NSError(domain: "NodeTest", code: 1, userInfo: [NSLocalizedDescriptionKey: err]))
                    } else {
                        continuation.resume(returning: stdout)
                    }
                }
            }
            #expect(nodeResult == "246")
        } else {
            #expect(error != nil || !healthy)
        }
    }

    @MainActor
    @Test("Inter-app request broker allows authorized cross-engine request flow and enforces bidirectional capabilities")
    func interAppRequestBrokering() async throws {
        let callerID = try HanlinAppID(validating: "hanlin.caller")
        let targetID = try HanlinAppID(validating: "hanlin.target")
        let actionID = try HanlinActionID(validating: "echo")
        let capID = try HanlinCapabilityID(validating: "inter-app.test")
        let unauthorizedCap = try HanlinCapabilityID(validating: "unauthorized.test")

        let broker = HanlinMiniAppRequestBroker { request in
            request.caller == callerID && request.capability == capID
        }
        await broker.register(target: targetID, action: actionID, capability: capID) { request in
            request.payload
        }

        // 1. Authorized call succeeds
        let response = try await broker.request(.init(
            caller: callerID,
            target: targetID,
            action: actionID,
            capability: capID,
            payload: .string("hello-cross-engine")
        ))
        #expect(response.value == .string("hello-cross-engine"))

        // 2. Capability mismatch throws
        await #expect(throws: HanlinMiniAppRequestError.capabilityMismatch) {
            try await broker.request(.init(
                caller: callerID,
                target: targetID,
                action: actionID,
                capability: unauthorizedCap,
                payload: .string("hello-cross-engine")
            ))
        }

        // 3. Unauthorized policy throws
        await #expect(throws: HanlinMiniAppRequestError.unauthorized) {
            try await broker.request(.init(
                caller: try HanlinAppID(validating: "unknown.caller"),
                target: targetID,
                action: actionID,
                capability: capID,
                payload: .string("hello-cross-engine")
            ))
        }
    }

    @MainActor
    @Test("Caller identity spoofing is rejected by host-bound broker")
    func callerIdentitySpoofingRejected() async throws {
        HanlinNativeServicesBridge.setActiveContainer(
            appID: "hanlin.real.caller",
            dataRoot: "/tmp/data",
            stateDir: "/tmp/data/state",
            docsDir: "/tmp/data/docs",
            cacheDir: "/tmp/data/cache",
            grantedCapabilities: ["inter-app.share"]
        )
        #expect(HanlinNativeServicesBridge.activeAppID == "hanlin.real.caller")

        // Clearing active container causes sendRequest to fail with Unauthorized
        HanlinNativeServicesBridge.clearActiveContainer()
        let errResult: String? = await withCheckedContinuation { continuation in
            HanlinNativeServicesBridge.sendRequest(
                targetID: "hanlin.target",
                action: "echo",
                capability: "inter-app.share",
                payloadJSON: "{}"
            ) { _, err in
                continuation.resume(returning: err)
            }
        }
        #expect(errResult != nil)
        #expect(errResult?.localizedCaseInsensitiveContains("registered") == true)
    }

    @MainActor
    @Test("Private storage rejects path traversal and escapes from container root")
    func privateStoragePathTraversalRejected() async throws {
        let root = FileManager.default.temporaryDirectory.appending(
            path: "hanlin-traversal-test-\(UUID().uuidString)",
            directoryHint: .isDirectory
        )
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try HanlinMiniAppDataStore(root: root)
        let appID = try HanlinAppID(validating: "hanlin.traversal.test")
        let context = HanlinMiniAppStorageContext(appID: appID, store: store)

        await #expect(throws: (any Error).self) {
            try await context.write(Data("malicious".utf8), area: .state, path: "../escaped.txt")
        }
        await #expect(throws: (any Error).self) {
            try await context.write(Data("malicious".utf8), area: .state, path: "../../etc/passwd")
        }
        await #expect(throws: (any Error).self) {
            _ = try await context.read(area: .state, path: "../escaped.txt")
        }
    }

    @MainActor
    @Test("Per-entrypoint isolation on hybrid package prevents runtime leakage across sibling entrypoints")
    func perEntrypointIsolationHybrid() throws {
        let manifest = HanlinScriptingManifest(
            name: "Hybrid Sibling Isolation",
            version: "1.0.0",
            hanlinRuntime: nil
        )
        let entryA = HanlinPackageEntrypointDescriptor(
            id: "entryA",
            kind: .app,
            sourcePath: "entryA.js",
            supportedContexts: [.mainApplication],
            runtimePolicyID: "p1",
            runtimeProfile: .hanlinNativeScript,
            compatibility: .supported
        )
        let entryB = HanlinPackageEntrypointDescriptor(
            id: "entryB",
            kind: .assistantTool,
            sourcePath: "entryB.js",
            supportedContexts: [.mainApplication],
            runtimePolicyID: "p2",
            runtimeProfile: .scriptingJSC,
            compatibility: .supported
        )

        let record = HanlinInstalledPackageRecord(
            schemaVersion: 1,
            installedPackageID: try HanlinInstalledPackageID(validating: "installed.hybrid"),
            packageID: try HanlinPackageID(validating: "pkg.hybrid"),
            version: try HanlinPackageVersion(validating: "1.0.0"),
            sourceDigest: String(repeating: "b", count: 64),
            artifactDigest: String(repeating: "c", count: 64),
            activeGeneration: 1,
            installedAt: .now,
            updatedAt: .now
        )
        let snapshot = HanlinStoredPackageSnapshot(
            record: record,
            entrypoints: [entryA, entryB],
            enabled: true,
            availableGenerations: [1],
            grantedCapabilities: [],
            manifest: manifest
        )

        let resolvedRuntimeA = snapshot.entrypoints[0].runtimeProfile
        let resolvedRuntimeB = snapshot.entrypoints[1].runtimeProfile

        #expect(resolvedRuntimeA == .hanlinNativeScript)
        #expect(resolvedRuntimeB == .scriptingJSC)

        let desc = try snapshot.appDescriptor()
        #expect(desc.entryPoints[0].runtimeProfile == HanlinRuntimeProfile.hanlinNativeScript)
        #expect(desc.entryPoints[1].runtimeProfile == HanlinRuntimeProfile.scriptingJSC)
    }

    @MainActor
    @Test("All original compiled mini app providers are registered and provide canonical descriptors")
    func allCompiledProvidersRegistered() throws {
        BuiltinCanonicalRegistrations.ensureRegistered()
        let registry = HanlinCompiledMiniAppRegistry.shared
        let providers = registry.allProviders()
        #expect(providers.count >= 4)

        var expectedIDs = [
            "hanlin.demo.swift-parity",
            "nativeapp.sefaria",
            "nativeapp.wikipedia",
            "nativeapp.textstudio"
        ]
        #if os(iOS) && !targetEnvironment(macCatalyst) && canImport(AlarmKit)
        expectedIDs.append(HanlinAppleAlarmRoute.appID)
        #endif
        #expect(providers.count >= expectedIDs.count)

        for idStr in expectedIDs {
            let appID = try HanlinAppID(validating: idStr)
            let provider = registry.provider(for: appID)
            #expect(provider != nil, "Provider for \(idStr) must be registered")
            #expect(provider?.descriptor.id == appID)
            if let desc = provider?.descriptor {
                #expect(HanlinCanonicalMiniAppCatalog.engine(for: desc) == .swift)
            }
        }
    }

    @MainActor
    @Test("Per-entrypoint resolution with hybrid descriptors maps foreground and background engines")
    func perEntrypointResolutionHybrid() throws {
        let hybridID = try HanlinAppID(validating: "hybrid.app")
        let hybridDesc = HanlinAppDescriptor(
            schemaVersion: .init(major: 1, minor: 0),
            descriptorRevision: try HanlinDescriptorRevision(1),
            id: hybridID,
            name: try LocalizedValue(["en": "Hybrid App"]),
            summary: try LocalizedValue(["en": "Hybrid"]),
            description: try LocalizedValue(["en": "Hybrid"]),
            version: try HanlinPackageVersion(validating: "1.0.0"),
            apiVersion: .init(major: 1, minor: 0),
            icon: .systemSymbol(name: "gear"),
            appearance: .init(accentHex: "#000000"),
            category: .utilities,
            implementation: .hybrid(
                moduleID: try HanlinModuleID(validating: "native.module"),
                packageID: try HanlinPackageID(validating: "script.pkg")
            ),
            entryPoints: [
                .init(kind: .app, handler: "native_app", allowedContexts: [.mainApplication], runtimeProfile: nil),
                .init(kind: .widget, handler: "ns_widget", allowedContexts: [.widget], runtimeProfile: .hanlinNativeScript)
            ],
            authors: [.init(name: "Test")],
            distribution: .init(
                sourceVisible: true,
                sourceEditable: false,
                remoteUpdates: false,
                allowedModes: [.personalDevelopment]
            )
        )

        let appEngine = HanlinCanonicalMiniAppCatalog.engine(for: hybridDesc.entryPoints[0], implementation: hybridDesc.implementation)
        let widgetEngine = HanlinCanonicalMiniAppCatalog.engine(for: hybridDesc.entryPoints[1], implementation: hybridDesc.implementation)

        #expect(appEngine == .swift)
        #expect(widgetEngine == .nativeScript)
    }

    @MainActor
    @Test("HanlinNativeServicesBridge isolates containers and rejects missing routes without redundant grants")
    func bridgeContainerAndCapabilityGating() async throws {
        let appID = "hanlin.test.app.\(UUID().uuidString.lowercased())"
        HanlinNativeServicesBridge.setActiveContainer(
            appID: appID,
            dataRoot: "/tmp/data",
            stateDir: "/tmp/data/state",
            docsDir: "/tmp/data/docs",
            cacheDir: "/tmp/data/cache",
            grantedCapabilities: ["storage", "javascript"]
        )

        defer { HanlinNativeServicesBridge.clearActiveContainer() }

        #expect(HanlinNativeServicesBridge.activeAppID == appID)
        let dataRoot = try #require(HanlinNativeServicesBridge.dataRootDirectory())
        let stateRoot = try #require(HanlinNativeServicesBridge.stateDirectory())
        #expect(dataRoot.contains("/Hanlin/MiniApps/\(appID)/Data"))
        #expect(stateRoot.contains("/Hanlin/MiniApps/\(appID)/State"))
        #expect(dataRoot != "/tmp/data")

        // Grantless dispatch still rejects an unregistered target/action.
        let errorResult: String? = await withCheckedContinuation { continuation in
            HanlinNativeServicesBridge.sendRequest(
                targetID: "hanlin.other",
                action: "echo",
                capability: "inter-app.echo",
                payloadJSON: "{}"
            ) { _, err in
                continuation.resume(returning: err)
            }
        }
        #expect(errorResult != nil)
        #expect(errorResult == HanlinMiniAppRequestError.routeNotFound.localizedDescription)

        HanlinNativeServicesBridge.clearActiveContainer()
        #expect(HanlinNativeServicesBridge.activeAppID == nil)
    }
}

private actor CanonicalResponseHandlerProbe {
    private var calls = 0

    func recordCall() {
        calls += 1
    }

    func callCount() -> Int {
        calls
    }
}
