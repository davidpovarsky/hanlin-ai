import Foundation
import HanlinMiniAppCore
import HanlinNativeScriptRuntime
import HanlinPlatformContracts
import HanlinScriptContracts
import HanlinScriptStore
import Testing
@testable import AI_Hanlin

/// Uses the same serialized native-engine suite and original MiniApp authoring
/// producer as the SDK's request-owned acceptance. This separate route retains
/// one dedicated program across calls; the Composer route keeps its own lifetime.
@MainActor
extension HanlinUnifiedHostServicesE2ETests {
    @Test func installedExpoAssistantToolReturnsTheActualHermesHandlerResult() async throws {
        try await exerciseStatefulPreparedAssistant(engine: "expo")
    }

    @Test func installedNativeScriptAssistantToolReturnsTheActualJavaScriptHandlerResult() async throws {
        try await exerciseStatefulPreparedAssistant(engine: "nativescript")
    }

    private func exerciseStatefulPreparedAssistant(engine: String) async throws {
        let suffix = UUID().uuidString.lowercased()
        let nativeScript = engine == "nativescript"
        let appID = "hanlin.prepared-assistant-\(engine)-\(suffix)"
        let root = FileManager.default.temporaryDirectory.appending(path: appID)
        defer { try? FileManager.default.removeItem(at: root) }
        let appEntry = nativeScript ? "nativescript/app/bundle.mjs" : "bundle.js"
        let toolEntry = nativeScript ? "assistant/probe/bundle.mjs" : "assistant/probe/bundle.js"
        let inputSchema: [String: Any] = [
            "type": "object", "properties": [
                "ordinal": ["type": "integer"], "unicode": ["type": "string"],
                "nested": ["type": "array"]
            ], "additionalProperties": false
        ]
        let actionRows: [[String: Any]] = [
            ["id": "LookupText", "title": "Lookup", "summary": "Advance the real program counter",
             "exportedSymbol": "advance", "inputSchema": inputSchema, "outputSchema": ["type": "object"]],
            ["id": "LookupAgain", "title": "Lookup again", "summary": "Use the same declared program",
             "exportedSymbol": "advance", "inputSchema": inputSchema, "outputSchema": ["type": "object"]],
            ["id": "RejectText", "title": "Reject", "summary": "Return the real handler failure",
             "exportedSymbol": "reject", "inputSchema": inputSchema, "outputSchema": ["type": "object"]],
            ["id": "HoldText", "title": "Hold", "summary": "Acknowledge and await cancellation",
             "exportedSymbol": "hold", "inputSchema": inputSchema, "outputSchema": ["type": "object"]]
        ]
        // No inter-app.share grant is manufactured. The generated assistant ABI
        // is internal; the ordinary external broker remains a separate authority.
        let manifest: [String: Any] = [
            "name": appID, "version": "1.0.0", "hanlinAppID": appID,
            "entry": appEntry, "runInApp": true,
            "hanlinRuntime": nativeScript ? "hanlin-nativescript" : "hanlin-expo",
            "entrypoints": [[
                "id": "assistant.tools", "kind": "assistantTool", "sourcePath": toolEntry,
                "assistantTool": [
                    "title": "Prepared assistant probe", "summary": "Execute the dedicated original program",
                    "actions": actionRows,
                    "configuration": ["panels": [[
                        "id": "scope", "title": "Scope", "fields": [[
                            "key": "scope", "title": "Scope", "kind": "text",
                            "required": true, "defaultValue": "prepared-default"
                        ]]
                    ]]]
                ]
            ]]
        ]
        let appSource: String
        let transportImport: String
        let markStarted: String
        if nativeScript {
            appSource = #"""
                import { Application, Label } from "@nativescript/core";
                (globalThis as unknown as { assistantAppSourceLoads: number }).assistantAppSourceLoads = 1;
                Application.run({create: () => { const label = new Label(); label.text = "Foreground only"; return label; }});
                """#
            transportImport = #"import { File } from "@nativescript/core";"#
            markStarted = """
                const bridge = (globalThis as unknown as {
                  HanlinNativeServicesBridge: {activeSessionBridge(): {stateDirectory(): string}}
                }).HanlinNativeServicesBridge.activeSessionBridge();
                File.fromPath(bridge.stateDirectory() + "/assistant-hold").writeTextSync("ready");
                """
        } else {
            appSource = #"""
                import React from "react";
                import { AppRegistry, Text } from "react-native";
                (globalThis as unknown as { assistantAppSourceLoads: number }).assistantAppSourceLoads = 1;
                AppRegistry.registerComponent("main", () => () => React.createElement(Text, null, "Foreground only"));
                """#
            transportImport = #"import { hostServices } from "@hanlin/expo-ui";"#
            markStarted = #"await hostServices.writeFile("assistant-hold", new Uint8Array([1]), "state");"#
        }
        let sourceMarker = nativeScript ? "actual-native-js-handler" : "actual-hermes-js-handler"
        let failureMarker = nativeScript ? "ASSISTANT_NATIVE_EXPECTED_FAILURE" : "HOST_SERVICES_EXPECTED_FAILURE:dedicated"
        let toolSource = """
            \(transportImport)
            type Args = { ordinal?: number; unicode?: string; nested?: unknown[] };
            type Context = { configuration: {scope: string}; actionID: string; caller: string };
            let counter = 40;
            export function advance(parameters: Args, context: Context) {
              counter += 1;
              return {source: "\(sourceMarker)", caller: context.caller, parameters, counter,
                computed: (parameters.ordinal ?? 41) + 1, actionID: context.actionID,
                configuration: context.configuration,
                appSourceLoads: (globalThis as unknown as {assistantAppSourceLoads?: number}).assistantAppSourceLoads ?? 0};
            }
            export function reject(_parameters: Args, _context: Context): never {
              throw new Error("\(failureMarker)");
            }
            export async function hold(_parameters: Args, _context: Context): Promise<never> {
              \(markStarted)
              return new Promise<never>(() => {});
            }
            """
        let authoring: [String: Any] = [
            "schemaVersion": 1, "engine": engine, "entry": "index.ts", "tsconfig": "tsconfig.json",
            "assistantTools": ["assistant.tools": "assistant.ts"]
        ]
        var compiler: [String: Any] = ["strict": true]
        if !nativeScript {
            compiler["skipLibCheck"] = false
            compiler["lib"] = ["ES2023"]
        }
        var tsconfig: [String: Any] = ["compilerOptions": compiler, "include": ["*.ts"]]
        if !nativeScript { tsconfig["extends"] = "expo/tsconfig.base" }
        let files: [[String: String]] = [
            ["path": "script.json", "content": try preparedFixtureJSON(manifest)],
            ["path": "package.json", "content": try preparedFixtureJSON([
                "name": appID, "version": "1.0.0", "private": true, "type": "module"])],
            ["path": "tsconfig.json", "content": try preparedFixtureJSON(tsconfig)],
            ["path": "hanlin.authoring.json", "content": try preparedFixtureJSON(authoring)],
            ["path": "index.ts", "content": appSource], ["path": "assistant.ts", "content": toolSource]
        ]
        let written = await MiniAppAuthoringTool(operation: .write).execute(
            argumentsJSON: try preparedFixtureJSON(["project_path": root.path, "files": files]),
            context: .init(localeIdentifier: "en"))
        try #require(written.outcome == .succeeded, Comment(rawValue: written.modelText))
        let built = await MiniAppAuthoringTool(operation: .build).execute(
            argumentsJSON: try preparedFixtureJSON(["engine": engine, "project_path": root.path]),
            context: .init(localeIdentifier: "en"))
        try #require(built.outcome == .succeeded, Comment(rawValue: built.modelText))
        let report = try JSONDecoder().decode(HanlinMiniAppAuthoringReport.self, from: Data(built.modelText.utf8))
        let archive = URL(fileURLWithPath: try #require(report.archivePath))
        try await withInstalledAssistantPackage(archive, appID: appID) { platform, installed in
            let bindings = try installed.preparedAssistantTools()
            #expect(bindings.count == 4)
            #expect(bindings.first(where: { $0.actionID.rawValue == "LookupText" })?.exportedSymbol == "advance")
            #expect(bindings.first(where: { $0.actionID.rawValue == "LookupAgain" })?.exportedSymbol == "advance")
            #expect(!installed.grantedCapabilities.contains { $0.rawValue == "inter-app.share" })
            #expect(try installed.appDescriptor().actions.isEmpty)
            let prepared = try await liveAssistantCatalog(platform: platform)
            let input = #"{"ordinal":41,"unicode":"שלום🙂","nested":[null,true]}"#
            for (action, count) in [("LookupText", Int64(41)), ("LookupAgain", Int64(42))] {
                let alias = try assistantAlias(prepared, installed: installed.record.installedPackageID, action: action)
                let executed = await prepared.execute(alias: alias, argumentsJSON: input,
                                                      context: .init(localeIdentifier: "en"))
                let result = try #require(executed)
                #expect(result.outcome == .succeeded, Comment(rawValue: result.modelText))
                let value = try HanlinJSONValue.decodeCanonicalJSON(Data(result.modelText.utf8))
                guard case let .object(reply) = value else {
                    Issue.record("The installed original engine did not return its real typed handler result")
                    return
                }
                #expect(reply["source"] == .string(sourceMarker))
                #expect(reply["caller"] == .string("hanlin.host"))
                #expect(reply["parameters"] == (try HanlinJSONValue.decodeCanonicalJSON(Data(input.utf8))))
                #expect(reply["computed"] == .integer(42))
                #expect(reply["counter"] == .integer(count))
                #expect(reply["actionID"] == .string(action))
                #expect(reply["configuration"] == .object(["scope": .string("prepared-default")]))
                #expect(reply["appSourceLoads"] == .integer(0))
                #expect(reply["status"] == nil)
            }
            #expect(platform.activeApplicationID == installed.record.installedPackageID)
            if nativeScript {
                #expect(platform.activeNativeScriptController != nil)
            } else {
                #expect(platform.activeExpoController != nil)
            }
            let artifact = try #require(platform.activeArtifactURL(for: installed))
            #expect(platform.activePreparedAssistantApplicationRoot?.standardizedFileURL ==
                artifact.appending(path: "source/assistant/probe").standardizedFileURL)
            let reject = try assistantAlias(prepared, installed: installed.record.installedPackageID, action: "RejectText")
            let rejected = await prepared.execute(alias: reject, argumentsJSON: input,
                                                  context: .init(localeIdentifier: "en"))
            let failure = try #require(rejected)
            #expect(failure.outcome == .failed)
            #expect(failure.modelText.contains(failureMarker))

            let hold = try assistantAlias(prepared, installed: installed.record.installedPackageID, action: "HoldText")
            let running = Task { @MainActor in
                await prepared.execute(alias: hold, argumentsJSON: input, context: .init(localeIdentifier: "en"))
            }
            do {
                let dataStore = try HanlinMiniAppDataStore(root: HanlinMiniAppDataStore.applicationSupportRoot())
                let deadline = ContinuousClock.now + .seconds(45)
                while try await dataStore.read(appID: installed.appID, area: .state, path: "assistant-hold") == nil {
                    try #require(ContinuousClock.now < deadline, "The real assistant handler did not acknowledge entry")
                    try await Task.sleep(for: .milliseconds(25))
                }
                running.cancel()
                let cancelled = try #require(await running.value)
                #expect(cancelled.outcome == .cancelled)
            } catch {
                running.cancel()
                _ = await running.value
                throw error
            }
            let lookup = try assistantAlias(prepared, installed: installed.record.installedPackageID, action: "LookupText")
            let resumed = try #require(await prepared.execute(alias: lookup, argumentsJSON: input,
                                                              context: .init(localeIdentifier: "en")))
            #expect(resumed.outcome == .succeeded, Comment(rawValue: resumed.modelText))
            let resumedValue = try HanlinJSONValue.decodeCanonicalJSON(Data(resumed.modelText.utf8))
            guard case let .object(resumedReply) = resumedValue else {
                Issue.record("The original program did not return after cancellation")
                return
            }
            #expect(resumedReply["counter"] == .integer(43))
            await platform.setEnabled(false, for: installed.record.installedPackageID)
            let stale = await prepared.execute(alias: lookup, argumentsJSON: input,
                                               context: .init(localeIdentifier: "en"))
            #expect(try #require(stale).outcome == .failed)
        }
    }

    private func preparedFixtureJSON(_ value: [String: Any]) throws -> String {
        String(decoding: try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys]), as: UTF8.self)
    }

    private func withInstalledAssistantPackage(
        _ archive: URL, appID: String,
        body: @MainActor (HanlinScriptingPlatform, HanlinStoredPackageSnapshot) async throws -> Void
    ) async throws {
        let platform = HanlinScriptingPlatform.shared
        await platform.restore()
        #expect(platform.bootstrapError == nil)
        try #require(platform.activeApplicationID == nil, "The serialized fixture must own an idle foreground runtime.")
        try #require(!platform.installedPackages.contains { $0.appID.rawValue == appID })
        await platform.importPackage(from: archive)
        try #require(platform.canInstallPreview,
                     "\(platform.importDiagnostics.map(\.message).joined(separator: "\n"))")
        await platform.installPreview()
        let installed = try #require(platform.installedPackages.first { $0.appID.rawValue == appID })
        do {
            try #require(installed.enabled)
            try await body(platform, installed)
        } catch {
            platform.dismissActiveApplication()
            await platform.uninstall(installed.record.installedPackageID)
            throw error
        }
        platform.dismissActiveApplication()
        await platform.uninstall(installed.record.installedPackageID)
        #expect(!platform.installedPackages.contains { $0.record.installedPackageID == installed.record.installedPackageID })
    }

    private func liveAssistantCatalog(platform: HanlinScriptingPlatform) async throws -> AssistantToolBridge.PreparedTools {
        let adapter = try await HanlinPreparedAssistantToolAdapter.live(platform: platform)
        let authority = try HanlinCanonicalToolAuthority.build(nativeSources: [], mcpTools: [],
                                                               scriptSources: adapter.canonicalSources())
        return .init(authority: authority, executors: .init(executeNative: { _, _, _, _ in
            Issue.record("Installed assistantTool incorrectly used the static native tool route")
            return .init(modelText: "unexpected native route", outcome: .failed)
        }, executeScripting: { _, _ in
            Issue.record("Installed assistantTool incorrectly used legacy JSC")
            return .init(modelText: "unexpected legacy route", outcome: .failed)
        }), preparedTools: adapter)
    }

    private func assistantAlias(_ prepared: AssistantToolBridge.PreparedTools,
                                installed: HanlinInstalledPackageID, action: String) throws -> String {
        let aliases = prepared.authority.catalog.entries.compactMap(\.modelAlias).filter { alias in
            guard case let .scripting(route)? = prepared.authority.resolution(alias: alias)?.backend else { return false }
            return route.installedPackageID == installed && route.localToolID.rawValue == action.lowercased()
        }
        try #require(aliases.count == 1)
        return try #require(aliases.first)
    }
}
