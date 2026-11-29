import Foundation
import HanlinMiniAppCore
import HanlinPlatformContracts
import HanlinScriptContracts
import HanlinScriptStore
import XCTest
@testable import AI_Hanlin

/// Tests the actual catalog/typed broker adapter with an injected handler.
/// Native Expo/NativeScript engine execution remains a separate acceptance gate.
@MainActor
final class HanlinPreparedAssistantToolAdapterTests: XCTestCase {
    func testBothPreparedEnginesReturnTheAwaitedTypedBrokerValue() async throws {
        for runtime in [HanlinRuntimeProfile.hanlinExpo, .hanlinNativeScript] {
            let package = try fixture(runtime: runtime)
            let broker = HanlinMiniAppRequestBroker(limits: .personalHost)
            let appID = package.appID
            let capability = try HanlinCapabilityID(validating: "assistant-tool")
            let actionID = try HanlinActionID(validating: "LookupText")
            await broker.register(target: appID, action: actionID, capability: capability) { request in
                .object(["echo": request.payload, "action": .string(request.action.rawValue)])
            }
            let adapter = try HanlinPreparedAssistantToolAdapter(packages: [package],
                currentPackages: { [package] }, dispatch: { binding, parameters in
                    let response = try await broker.request(.init(
                        caller: try .init(validating: "hanlin.host"), target: appID,
                        action: binding.actionID, capability: capability, payload: parameters))
                    return response.value
                })
            let authority = try HanlinCanonicalToolAuthority.build(nativeSources: [], mcpTools: [],
                                                                    scriptSources: adapter.canonicalSources())
            let alias = try XCTUnwrap(authority.catalog.entries.first?.modelAlias)
            var legacyCalls = 0
            let prepared = AssistantToolBridge.PreparedTools(authority: authority,
                executors: .init(executeNative: { _, _, _, _ in
                    XCTFail("A prepared package is not a static native tool.")
                    return .init(modelText: "unexpected native route", outcome: .failed)
                }, executeScripting: { _, _ in
                    legacyCalls += 1
                    return .init(modelText: "unexpected legacy runtime", outcome: .failed)
                }), preparedTools: adapter)
            let executed = await prepared.execute(alias: alias,
                argumentsJSON: #"{"query":"טקסט","limit":2}"#,
                context: .init(localeIdentifier: "en"))
            let result = try XCTUnwrap(executed)
            XCTAssertEqual(result.outcome, .succeeded)
            XCTAssertEqual(try HanlinJSONValue.decodeCanonicalJSON(Data(result.modelText.utf8)),
                .object(["echo": .object([
                            "arguments": try HanlinJSONValue.decodeCanonicalJSON(Data(#"{"query":"טקסט","limit":2}"#.utf8)),
                            "configuration": .object([:])]),
                         "action": .string("LookupText")]))
            XCTAssertEqual(legacyCalls, 0)
            let audit = await broker.auditEvents()
            XCTAssertEqual(audit.map(\.outcome), ["success"])
        }
    }

    func testUpdatedDisabledAndRemovedInstallationsDoNotDispatchOldTools() async throws {
        let original = try fixture()
        var current = [original]
        var dispatches = 0
        let adapter = try HanlinPreparedAssistantToolAdapter(packages: current,
            currentPackages: { current }, dispatch: { _, _ in
                dispatches += 1
                return .string("must not run")
            })
        let source = try XCTUnwrap(adapter.canonicalSources().first)
        for packages in [[try fixture(generation: 2)], [try fixture(enabled: false)], []] {
            current = packages
            let result = await adapter.execute(route: source.backendRoute, argumentsJSON: "{}")
            XCTAssertEqual(result.outcome, .failed)
            XCTAssertTrue(result.modelText.contains("changed") || result.modelText.contains("enabled"))
        }
        XCTAssertEqual(dispatches, 0)
    }

    func testCaseCollidingActionNamesKeepDistinctRoutesAndOriginalDispatchSpelling() async throws {
        let package = try fixture(actions: ["LookupText", "lookuptext"])
        var observed: [String] = []
        let adapter = try HanlinPreparedAssistantToolAdapter(packages: [package],
            currentPackages: { [package] }, dispatch: { binding, _ in
                observed.append(binding.actionID.rawValue)
                return .object(["action": .string(binding.actionID.rawValue)])
            })
        let sources = try adapter.canonicalSources()
        XCTAssertEqual(Set(sources.map(\.backendRoute.providerInstanceID)).count, 2)
        XCTAssertEqual(Set(sources.map(\.backendRoute.localToolID.rawValue)), ["lookuptext"])
        let authority = try HanlinCanonicalToolAuthority.build(nativeSources: [], mcpTools: [], scriptSources: sources)
        let aliases = authority.catalog.entries.compactMap(\.modelAlias)
        XCTAssertEqual(Set(aliases).count, 2)
        for alias in aliases {
            guard case let .scripting(route)? = authority.resolution(alias: alias)?.backend else {
                return XCTFail("Prepared alias lost its exact backend route.")
            }
            let result = await adapter.execute(route: route, argumentsJSON: "{}")
            XCTAssertEqual(result.outcome, .succeeded)
        }
        XCTAssertEqual(Set(observed), ["LookupText", "lookuptext"])
    }

    func testHandlerErrorsAndMalformedArgumentsRemainFailures() async throws {
        let package = try fixture()
        var calls = 0
        let adapter = try HanlinPreparedAssistantToolAdapter(packages: [package],
            currentPackages: { [package] }, dispatch: { _, _ in
                calls += 1
                throw HandlerError.rejected
            })
        let source = try XCTUnwrap(adapter.canonicalSources().first)
        let malformed = await adapter.execute(route: source.backendRoute, argumentsJSON: "{")
        XCTAssertEqual(malformed.outcome, .failed)
        XCTAssertEqual(calls, 0)
        for arguments in ["null", "[]", "\"text\""] {
            let nonObject = await adapter.execute(route: source.backendRoute, argumentsJSON: arguments)
            XCTAssertEqual(nonObject.outcome, .failed)
        }
        XCTAssertEqual(calls, 0)
        let rejected = await adapter.execute(route: source.backendRoute, argumentsJSON: "{}")
        XCTAssertEqual(rejected.outcome, .failed)
        XCTAssertTrue(rejected.modelText.contains("original handler failure"))
        XCTAssertEqual(calls, 1)
    }

    func testUnavailableMiniAppCatalogDoesNotThrowAwayOrdinarySources() async throws {
        let unavailable = await HanlinPreparedAssistantToolAdapter.catalogContribution {
            throw HandlerError.rejected
        }
        XCTAssertNil(unavailable.adapter)
        XCTAssertTrue(unavailable.sources.isEmpty)
        let native = try NativeToolBridge.canonicalSourcesForRequest()
        XCTAssertFalse(native.isEmpty)
        let ordinary = try HanlinCanonicalToolAuthority.build(nativeSources: native, mcpTools: [])
        let preserved = try HanlinCanonicalToolAuthority.build(nativeSources: native, mcpTools: [],
                                                               scriptSources: unavailable.sources)
        XCTAssertEqual(Set(ordinary.schemasByAlias.keys), Set(preserved.schemasByAlias.keys))
    }

    func testInstallationChangeWhileDispatchIsPendingRejectsTheOldValue() async throws {
        let original = try fixture()
        var current = [original]
        var dispatches = 0
        let adapter = try HanlinPreparedAssistantToolAdapter(packages: current,
            currentPackages: { current }, dispatch: { _, _ in
                dispatches += 1
                current = [try self.fixture(generation: 2)]
                return .string("completed for the retired generation")
            })
        let source = try XCTUnwrap(adapter.canonicalSources().first)
        let result = await adapter.execute(route: source.backendRoute, argumentsJSON: "{}")
        XCTAssertEqual(dispatches, 1)
        XCTAssertEqual(result.outcome, .failed)
        XCTAssertTrue(result.modelText.contains("changed") || result.modelText.contains("enabled"))
        XCTAssertFalse(result.modelText.contains("completed for the retired generation"))
    }

    func testDeclaredOutputSchemaRejectsAnIncompatibleHandlerValue() async throws {
        let package = try fixture()
        var dispatches = 0
        let adapter = try HanlinPreparedAssistantToolAdapter(packages: [package],
            currentPackages: { [package] }, dispatch: { _, _ in
                dispatches += 1
                return .string("This handler value violates the declared object output schema")
            })
        let source = try XCTUnwrap(adapter.canonicalSources().first)
        let result = await adapter.execute(route: source.backendRoute, argumentsJSON: "{}")
        XCTAssertEqual(dispatches, 1)
        XCTAssertEqual(result.outcome, .failed)
    }

    func testPreparedResultKeepsItsExactEmbeddedOwnerAndGeneration() async throws {
        let package = try fixture(exportedSymbol: "RegisteredLookup", embeddedResultID: "result.lookup")
        let adapter = try HanlinPreparedAssistantToolAdapter(packages: [package],
            currentPackages: { [package] }, dispatch: { _, _ in .object(["ordinal": .integer(42)]) })
        let source = try XCTUnwrap(adapter.canonicalSources().first)
        let result = await adapter.execute(route: source.backendRoute, argumentsJSON: "{}")
        XCTAssertEqual(result.outcome, .succeeded)
        let payload = try XCTUnwrap(result.embeddedPayload)
        XCTAssertEqual(payload.ownerID, package.record.packageID.rawValue)
        XCTAssertEqual(payload.metadata?["installedPackageID"], package.record.installedPackageID.rawValue)
        XCTAssertEqual(payload.metadata?["generation"], String(package.record.activeGeneration))
        XCTAssertEqual(payload.metadata?["assistantToolEntrypointID"], "assistant.tools")
        XCTAssertEqual(payload.metadata?["assistantToolActionID"], "LookupText")
        XCTAssertEqual(try payload.payload?.jsonValue(), .object(["ordinal": .integer(42)]))
    }

    private enum HandlerError: LocalizedError {
        case rejected
        var errorDescription: String? { "original handler failure" }
    }

    func testDedicatedHandlerAndEmbeddedResultRemainOwnerBound() throws {
        let package = try fixture(exportedSymbol: "RegisteredLookup", embeddedResultID: "result.lookup")
        let binding = try XCTUnwrap(package.preparedAssistantTools().first)
        XCTAssertEqual(binding.exportedSymbol, "RegisteredLookup")
        XCTAssertEqual(binding.actionID.rawValue, "LookupText")
        let adapter = try HanlinPreparedAssistantToolAdapter(packages: [package],
            currentPackages: { [package] }, dispatch: { _, _ in
                XCTFail("Reading the catalog must not execute a handler.")
                throw HandlerError.rejected
            })
        let source = try XCTUnwrap(adapter.canonicalSources().first)
        XCTAssertEqual(source.descriptor.presentation.embeddedPresentation?.handler,
                       "test.assistant:result.lookup")
        XCTAssertEqual(source.backendRoute.entrypointPath, "assistant.tools")
        XCTAssertTrue(try package.appDescriptor().actions.isEmpty)
    }

    /// Callback grammar only; the original native-engine suite below the app
    /// target remains responsible for actual JavaScript execution and state.
    func testStrictNativeAssistantReplyNeverSynthesizesNull() async throws {
        let appID = try HanlinAppID(validating: "test.assistant")
        let caller = try HanlinAppID(validating: "hanlin.host")
        let capability = try HanlinCapabilityID(validating: "assistant-tool")
        let action = try HanlinActionID(validating: "LookupText")
        let adapter = NativeScriptHostServicesAdapter(appID: appID,
            grantedCapabilities: [capability.rawValue])
        do {
            _ = try await adapter.invokePreparedAssistantAction(
                action, capability: capability, caller: caller, payload: .object([:]))
            XCTFail("An unregistered handler must not produce a result.")
        } catch let error as HanlinMiniAppRequestError {
            XCTAssertEqual(error, .routeNotFound)
        }
        for reply in [Optional<String>.none, Optional("{")] {
            adapter.registerRequestHandler(action.rawValue, capability: capability.rawValue) { _, _, complete in
                complete(reply, nil)
            }
            do {
                _ = try await adapter.invokePreparedAssistantAction(
                    action, capability: capability, caller: caller, payload: .object([:]))
                XCTFail("Missing or malformed JSON must not become a successful null.")
            } catch {
                XCTAssertFalse(error is CancellationError)
            }
        }
        adapter.registerRequestHandler(action.rawValue, capability: capability.rawValue) { _, _, complete in
            complete("null", nil)
            complete(#"{"late":true}"#, nil)
        }
        do {
            _ = try await adapter.invokePreparedAssistantAction(action,
                capability: try HanlinCapabilityID(validating: "inter-app.share"),
                caller: caller, payload: .object([:]))
            XCTFail("An external sharing capability must not relabel an internal assistant handler.")
        } catch let error as HanlinMiniAppRequestError {
            XCTAssertEqual(error, .capabilityMismatch)
        }
        let explicitNull = try await adapter.invokePreparedAssistantAction(
            action, capability: capability, caller: caller, payload: .object([:]))
        XCTAssertEqual(explicitNull, .null)
        adapter.invalidateRuntimeRequests()
    }

    private func fixture(runtime: HanlinRuntimeProfile = .hanlinExpo, generation: UInt64 = 1,
                         enabled: Bool = true, actions: [String] = ["LookupText"],
                         exportedSymbol: String? = nil, embeddedResultID: String? = nil) throws -> HanlinStoredPackageSnapshot {
        let foreground = runtime == .hanlinNativeScript ? "source/nativescript/app/bundle.mjs" : "source/bundle.js"
        let path = runtime == .hanlinNativeScript ? "source/nativescript/assistant/bundle.mjs" : "source/assistant/bundle.js"
        let schema = try HanlinJSONSchemaDocument.decodeCanonicalJSON(
            Data(#"{"type":"object"}"#.utf8), defaultDialect: .draft2020_12)
        let declarations = actions.map {
            HanlinAssistantToolAction(id: $0, title: "Look up text", summary: "Read saved text",
                inputSchema: schema, outputSchema: schema, exportedSymbol: exportedSymbol,
                embeddedResultID: embeddedResultID)
        }
        var entrypoints: [HanlinPackageEntrypointDescriptor] = [
            .init(id: "app", kind: .app, sourcePath: foreground,
                supportedContexts: [.mainApplication], runtimePolicyID: "prepared-app-v1",
                runtimeProfile: runtime, compatibility: .supported),
            .init(id: "assistant.tools", kind: .assistantTool, sourcePath: path,
                supportedContexts: [.mainApplication], runtimePolicyID: "prepared-assistant-tool-v1",
                runtimeProfile: runtime, compatibility: .supported,
                assistantTool: .init(title: "Assistant fixture", summary: "Dedicated installed tools",
                    actions: declarations))
        ]
        if let embeddedResultID {
            entrypoints.append(.init(id: embeddedResultID, kind: .embeddedResult, sourcePath: foreground,
                supportedContexts: [.mainApplication], runtimePolicyID: "embedded-result-v1",
                runtimeProfile: runtime, compatibility: .supported))
        }
        return .init(record: .init(installedPackageID: try .init(validating: "installed.assistant"),
            packageID: try .init(validating: "test.assistant"), version: try .init(validating: "1.0.0"),
            sourceDigest: String(repeating: "a", count: 64), artifactDigest: String(repeating: "b", count: 64),
            activeGeneration: generation, installedAt: .distantPast, updatedAt: .distantPast),
            entrypoints: entrypoints, enabled: enabled, availableGenerations: [generation],
            grantedCapabilities: [try .init(validating: "inter-app.share")],
            manifest: .init(name: "Assistant fixture", version: "1.0.0",
                unknownFields: ["hanlinRuntime": .string(runtime.rawValue),
                                "capabilities": .array([.string("inter-app.share")])]))
    }
}
