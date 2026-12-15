import Foundation
import HanlinAgentCore
import HanlinChatUI
import HanlinHostContracts
import HanlinMiniAppCore
import HanlinPlatformContracts
import HanlinScriptExtensions
import SwiftUI
import Testing
#if canImport(UIKit)
import UIKit
#endif

@testable import AI_Hanlin

@Suite("Embedded Result Resolver and Engine Adapters Tests", .serialized)
struct EmbeddedResultResolverTests {

    @MainActor
    @Test("Resolver dispatches to injected Swift test double")
    func resolverDispatchesToSwift() throws {
        let resolver = HanlinEmbeddedResultResolver()
        let expectedAppID = try HanlinAppID(validating: "test.miniapp")
        var receivedHandler: String?
        var receivedPayload: HanlinEmbeddedResultPayload?

        resolver.customSwiftResolver = { appID, handler, payload in
            guard appID == expectedAppID else { return nil }
            receivedHandler = handler
            receivedPayload = payload
            return AnyEmbeddedResultSession(
                engine: .swift,
                appID: appID,
                rootView: AnyView(Text("Swift Mock View"))
            )
        }

        let testPayload = HanlinEmbeddedResultPayload(
            payload: .string("{\"metric\": 42}"),
            resultReference: "ref_test",
            title: "Test summary",
            metadata: ["metric": "42"]
        )

        let session = resolver.resolve(
            handler: "test.miniapp:render_chart",
            payload: testPayload
        )

        #expect(session != nil)
        #expect(session?.engine == .swift)
        #expect(session?.appID == expectedAppID)
        #expect(receivedHandler == "render_chart")
        #expect(receivedPayload?.title == "Test summary")
    }

    @MainActor
    @Test("Resolver dispatches to injected ScriptUI, NativeScript and Expo test doubles")
    func resolverDispatchesToScriptingEngines() throws {
        let resolver = HanlinEmbeddedResultResolver()
        let packageID = try HanlinPackageID(validating: "com.example.package")

        resolver.customScriptUIResolver = { pkgID, handler, _ in
            guard pkgID == packageID && handler == "script_view" else { return nil }
            return AnyEmbeddedResultSession(
                engine: .scriptUI,
                appID: try! HanlinAppID(validating: "script.ui"),
                rootView: AnyView(Text("ScriptUI View"))
            )
        }

        resolver.customNativeScriptResolver = { pkgID, handler, _ in
            guard pkgID == packageID && handler == "native_view" else { return nil }
            return AnyEmbeddedResultSession(
                engine: .nativeScript,
                appID: try! HanlinAppID(validating: "native.script"),
                rootView: AnyView(Text("NativeScript View"))
            )
        }

        resolver.customExpoResolver = { pkgID, handler, _ in
            guard pkgID == packageID && handler == "expo_view" else { return nil }
            return AnyEmbeddedResultSession(
                engine: .expo,
                appID: try! HanlinAppID(validating: "expo.app"),
                rootView: AnyView(Text("Expo View"))
            )
        }

        let s1 = resolver.resolve(handler: "com.example.package:script_view")
        #expect(s1?.engine == .scriptUI)

        let s2 = resolver.resolve(handler: "com.example.package:native_view")
        #expect(s2?.engine == .nativeScript)

        let s3 = resolver.resolve(handler: "com.example.package:expo_view")
        #expect(s3?.engine == .expo)
    }

    @MainActor
    @Test("Resolver returns nil for unknown handler enabling fallback")
    func resolverFallbackOnUnknown() throws {
        let resolver = HanlinEmbeddedResultResolver()
        let session = resolver.resolve(handler: "nonexistent.app:unknown_card")
        #expect(session == nil)

        let empty = resolver.resolve(handler: "")
        #expect(empty == nil)
    }

    @MainActor
    @Test("Session lifecycle correctly executes onTearDown handler")
    func sessionLifecycleTearDown() throws {
        var didTearDown = false
        let session = AnyEmbeddedResultSession(
            engine: .swift,
            appID: try HanlinAppID(validating: "lifecycle.test"),
            rootView: AnyView(Text("Content")),
            onTearDown: {
                didTearDown = true
            }
        )

        #expect(!didTearDown)
        session.tearDown()
        #expect(didTearDown)
    }

    @MainActor
    @Test("EmbeddedResultPayload preserves payload, reference, title, and metadata")
    func payloadPreservation() throws {
        let payload = HanlinEmbeddedResultPayload(
            payload: .string("{\"val\": 123}"),
            resultReference: "ref_analytics",
            title: "Calculated analytics",
            metadata: ["source": "tool_exec"]
        )

        #expect(payload.title == "Calculated analytics")
        #expect(payload.resultReference == "ref_analytics")
        #expect(payload.metadata?["source"] == "tool_exec")
        if case .string(let val)? = payload.payload {
            #expect(val == "{\"val\": 123}")
        } else {
            #expect(Bool(false), "Payload value was not string")
        }
    }

    @MainActor
    @Test("BoundedToolResultStore enforces capacity bounds and provides slices")
    func boundedResultStoreCapacity() throws {
        let store = BoundedToolResultStore(maxStoredBytes: 500)
        let ref1 = try #require(store.store(String(repeating: "A", count: 200)))
        let ref2 = try #require(store.store(String(repeating: "B", count: 200)))

        #expect(!ref1.isEmpty && !ref2.isEmpty)
        #expect(store.currentTotalBytes == 400)
        #expect(store.read(reference: ref1, offset: 0, limit: 10)?.text == "AAAAAAAAAA")
        #expect(store.read(reference: ref2, offset: 0, limit: 10)?.text == "BBBBBBBBBB")

        // 1. Oversized entry that individually exceeds maxTotalBytes (600 > 500) is rejected returning nil
        let refOversized = store.store(String(repeating: "Z", count: 600))
        #expect(refOversized == nil)
        #expect(store.currentTotalBytes == 400)
        #expect(store.read(reference: ref1, offset: 0, limit: 10)?.text == "AAAAAAAAAA")

        // 2. Adding a valid entry (200 bytes) pushes total (600 > 500), evicting oldest (ref1)
        let ref3 = try #require(store.store(String(repeating: "C", count: 200)))
        #expect(!ref3.isEmpty)
        #expect(store.currentTotalBytes == 400)
        #expect(store.read(reference: ref1, offset: 0, limit: 10) == nil)
        #expect(store.read(reference: ref2, offset: 0, limit: 10)?.text == "BBBBBBBBBB")
        #expect(store.read(reference: ref3, offset: 0, limit: 10)?.text == "CCCCCCCCCC")
    }

    @MainActor
    @Test("BoundedToolResultStore hard bound rejection returns nil and preserves existing data")
    func boundedResultStoreHardBoundRejection() throws {
        let store = BoundedToolResultStore(maxStoredBytes: 1000)
        let initialRef = try #require(store.store("Initial data that fits", mimeType: "text/plain"))
        #expect(store.currentTotalBytes == "Initial data that fits".utf8.count)

        // Attempting to store single payload strictly exceeding 1000 bytes returns nil
        let hugePayload = String(repeating: "X", count: 1001)
        let rejectedRef = store.store(hugePayload, mimeType: "text/plain")
        #expect(rejectedRef == nil)

        // Existing store data is completely uncorrupted and retains its exact bytes
        #expect(store.currentTotalBytes == "Initial data that fits".utf8.count)
        #expect(store.read(reference: initialRef, offset: 0, limit: 50)?.text == "Initial data that fits")
    }

    @MainActor
    @Test("BoundedToolResultStore supports Unicode UTF-8 multi-byte pagination without truncation")
    func resultStoreUnicodePagination() throws {
        let store = BoundedToolResultStore(maxStoredBytes: 2048)
        let hebrewText = "שלום עולם! בדיקת תוצאה משובצת במסד נתונים מקומי."
        let ref = try #require(store.store(hebrewText))
        #expect(!ref.isEmpty)

        // Read initial chunk
        let slice1 = store.read(reference: ref, offset: 0, limit: 15)
        #expect(slice1 != nil)
        #expect(!slice1!.chunk.isEmpty)
        #expect(slice1!.hasMore)

        // Read with offset mid-character: snaps forward to valid leading UTF-8 byte
        let sliceMid = store.read(reference: ref, offset: 1, limit: 20)
        #expect(sliceMid != nil)
        #expect(!sliceMid!.chunk.isEmpty)

        // Full payload retrieval returns identical string
        let full = store.fullPayload(for: ref)
        #expect(full == hebrewText)
    }

    @MainActor
    @Test("ResultStore retains history on run finish and deletes only on explicit clear")
    func resultStoreSessionCleanup() throws {
        let session = AssistantCapabilitySession()
        defer { session.resultStore.clear() }
        let ref = try #require(session.resultStore.store("temporary run artifact"))
        #expect(!ref.isEmpty)
        #expect(session.resultStore.read(reference: ref, offset: 0, limit: 10)?.text == "temporary ")

        session.finishRun()
        #expect(session.resultStore.fullPayload(for: ref) == "temporary run artifact")
        let unrelated = AssistantCapabilitySession()
        defer { unrelated.resultStore.clear() }
        #expect(unrelated.resultStore.fullPayload(for: ref) == nil)

        session.resultStore.clear()
        #expect(session.resultStore.currentTotalBytes == 0)
        #expect(session.resultStore.read(reference: ref, offset: 0, limit: 10) == nil)
    }

    @MainActor
    @Test("Swift embedded adapter strictly resolves custom view and never embeds full app")
    func swiftAdapterStrictResolution() throws {
        let sefariaAppID = try HanlinAppID(validating: "nativeapp.sefaria")
        // Sefaria provider exists and conforms to HanlinCompiledMiniAppProvider (makeRootView),
        // but does NOT conform to HanlinCompiledEmbeddedResultProvider.
        // It must cleanly return nil rather than embedding the entire foreground application!
        let session = SwiftEmbeddedResultAdapter.resolve(
            appID: sefariaAppID,
            handler: "custom_card",
            payload: nil
        )
        #expect(session == nil)
    }

    @MainActor
    @Test("ScriptUI, NativeScript and Expo adapters return nil for undeclared handlers")
    func scriptingAdaptersStrictResolution() throws {
        let unknownPackageID = try HanlinPackageID(validating: "com.example.nonexistent")
        let scriptSession = ScriptUIEmbeddedResultAdapter.resolve(
            packageID: unknownPackageID,
            handler: "chart_view",
            payload: nil
        )
        #expect(scriptSession == nil)

        let nativeSession = NativeScriptEmbeddedResultAdapter.resolve(
            packageID: unknownPackageID,
            handler: "native_chart",
            payload: nil
        )
        #expect(nativeSession == nil)

        let expoSession = ExpoEmbeddedResultAdapter.resolve(
            packageID: unknownPackageID,
            handler: "expo_chart",
            payload: nil
        )
        #expect(expoSession == nil)
    }

    @MainActor
    @Test("Resolver uses explicit owner identity and never falls back to toolName guessing")
    func resolverOwnerIdentityRouting() throws {
        let resolver = HanlinEmbeddedResultResolver()
        var receivedAppID: HanlinAppID?

        resolver.customSwiftResolver = { appID, handler, _ in
            receivedAppID = appID
            return AnyEmbeddedResultSession(
                engine: .swift,
                appID: appID,
                rootView: AnyView(Text("View"))
            )
        }

        // 1. Explicit ownerID is respected
        let session1 = resolver.resolve(
            handler: "render_view",
            ownerID: "explicit.app",
            toolName: "some_unrelated_tool",
            payload: nil
        )
        #expect(session1 != nil)
        #expect(receivedAppID?.rawValue == "explicit.app")

        // 2. Unqualified handler with NO ownerID returns nil — toolName is NEVER guessed as appID!
        receivedAppID = nil
        let session2 = resolver.resolve(
            handler: "render_view",
            ownerID: nil,
            toolName: "some_unrelated_tool",
            payload: nil
        )
        #expect(session2 == nil)
        #expect(receivedAppID == nil)

        // 3. Qualified handler format "owner:handler" resolves
        let session3 = resolver.resolve(
            handler: "qualified.app:render_view",
            ownerID: nil,
            toolName: nil,
            payload: nil
        )
        #expect(session3 != nil)
        #expect(receivedAppID?.rawValue == "qualified.app")
    }

    @MainActor
    @Test("ChatPresentationBridge resolves multiple valid expansions and validates expandedHandler")
    func chatPresentationBridgeMultiExpansions() throws {
        // 1. Multiple valid expansion modes coexist
        let multiDescriptor = HanlinExpansionDescriptor(
            supportedModes: [.sheet, .fullScreen]
        )
        let expansions = ChatPresentationBridge.resolveExpansions(
            descriptor: multiDescriptor,
            title: "Result View"
        )
        #expect(expansions.count == 2)
        #expect(expansions[0].mode == .sheet)
        #expect(expansions[1].mode == .fullScreen)

        // 2. When expandedHandler cannot resolve, expansion is excluded
        let expDescriptor = HanlinExpansionDescriptor(
            supportedModes: [.sheet],
            expandedHandler: "modal_expanded_view"
        )
        let rejected = ChatPresentationBridge.resolveExpansions(
            descriptor: expDescriptor,
            canResolveHandler: { _ in false }
        )
        #expect(rejected.isEmpty)

        // The real modern-native fallback has no arbitrary-handler resolver.
        // Absence of that resolver must be just as restrictive as a rejection.
        let unverified = ChatPresentationBridge.resolveExpansions(descriptor: expDescriptor)
        #expect(unverified.isEmpty)
        let blank = ChatPresentationBridge.resolveExpansions(
            descriptor: HanlinExpansionDescriptor(supportedModes: [.sheet], expandedHandler: "  "),
            canResolveHandler: { _ in true }
        )
        #expect(blank.isEmpty)

        // 3. When expandedHandler resolves, expansion is included with expandedHandler
        let accepted = ChatPresentationBridge.resolveExpansions(
            descriptor: expDescriptor,
            canResolveHandler: { handler in handler == "modal_expanded_view" }
        )
        #expect(accepted.count == 1)
        #expect(accepted.first?.expandedHandler == "modal_expanded_view")
    }

    @MainActor
    @Test("HanlinEmbeddedContentAction and HanlinLaunchRequest preserve canonical structure")
    func contentActionsAndLaunchRequestStructure() throws {
        let appID = try HanlinAppID(validating: "nativeapp.maps")
        let legacyRequest = NativeAppLaunchRequest(
            id: UUID(),
            appID: "nativeapp.maps",
            presentationStyle: .fullScreen,
            initialRoute: NativeAppRoute(
                appID: "nativeapp.maps", screen: "search",
                payload: .dictionary(["query": "ירושלים", "selection": "e\u{0301}"])
            )
        )

        let canonicalRequest = legacyRequest.toCanonical()
        #expect(canonicalRequest.target.appID == appID)
        #expect(canonicalRequest.presentation == .fullScreen)
        #expect(canonicalRequest.initialRoute?.appID == appID)
        #expect(canonicalRequest.initialRoute?.routeID.rawValue == "search")
        #expect(canonicalRequest.initialRoute?.requestID == canonicalRequest.requestID)
        #expect(canonicalRequest.initialRoute?.parameters ==
            .object(["query": .string("ירושלים"), "selection": .string("e\u{0301}")]))

        let action = HanlinEmbeddedContentAction(
            id: "navigate_maps",
            title: "Navigate",
            systemImage: "map.fill",
            launchRequest: canonicalRequest
        )

        let payload = HanlinEmbeddedResultPayload(
            ownerID: "nativeapp.maps",
            actions: [action]
        )

        #expect(payload.ownerID == "nativeapp.maps")
        #expect(payload.actions.count == 1)
        #expect(payload.actions[0].id == "navigate_maps")
        #expect(payload.actions[0].title == "Navigate")
        #expect(payload.actions[0].systemImage == "map.fill")

        // Round-trip conversion
        let roundTripLegacy = canonicalRequest.toLegacy()
        #expect(roundTripLegacy.appID == "nativeapp.maps")
        #expect(roundTripLegacy.presentationStyle == .fullScreen)
        #expect(roundTripLegacy.id == legacyRequest.id)
        #expect(roundTripLegacy.initialRoute == legacyRequest.initialRoute)
        #expect(roundTripLegacy.initialRoute?.payload.string("selection")?.utf8
            .elementsEqual("e\u{0301}".utf8) == true)
    }

    @MainActor
    @Test("Nil and empty native routes keep their navigation meaning")
    func launchBridgePreservesAbsentAndEmptyRoutes() {
        let absent = NativeAppLaunchRequest(appID: "nativeapp.maps", presentationStyle: .largeSheet)
        #expect(absent.toCanonical().initialRoute == nil)
        #expect(absent.toCanonical().toLegacy().initialRoute == nil)
        let empty = NativeAppLaunchRequest(
            appID: "nativeapp.maps", presentationStyle: .newWindow,
            initialRoute: NativeAppRoute(appID: "nativeapp.maps", screen: "search")
        )
        let restored = empty.toCanonical().toLegacy()
        #expect(restored.initialRoute == empty.initialRoute)
        #expect(restored.presentationStyle == .newWindow)
    }

    @MainActor
    @Test("Legacy route projection does not coerce unsupported canonical payloads")
    func launchBridgeRejectsLossyLegacyRoutes() throws {
        let appID = try HanlinAppID(validating: "nativeapp.maps")
        let requestID = HanlinRequestID(unchecked: "route-projection")
        let routeID = try HanlinRouteID(validating: "search")
        let collision = try HanlinObject<HanlinJSONValue>(uniqueMembers: [
            (key: "\u{00e9}", value: .string("first")),
            (key: "e\u{0301}", value: .string("second"))
        ])
        let unsupported: [HanlinJSONValue] = [
            .string("not an object"),
            .object(["count": .integer(2)]),
            .object(["nested": .object(["query": .string("value")])]),
            .object(collision)
        ]
        for parameters in unsupported {
            let request = HanlinLaunchRequest(
                id: HanlinLaunchID(unchecked: "route-projection"), requestID: requestID,
                target: HanlinLaunchTarget(appID: appID), presentation: .largeSheet,
                initialRoute: HanlinRouteRequest(
                    requestID: requestID, appID: appID, routeID: routeID, parameters: parameters),
                origin: .assistantModel
            )
            #expect(request.toLegacy().initialRoute == nil)
            #expect(request.initialRoute?.parameters == parameters)
        }
        let mismatched = NativeAppLaunchRequest(
            appID: "nativeapp.maps", presentationStyle: .fullScreen,
            initialRoute: NativeAppRoute(appID: "nativeapp.files", screen: "search")
        )
        #expect(mismatched.toCanonical().initialRoute == nil)
        let invalidScreen = NativeAppLaunchRequest(
            appID: "nativeapp.maps", presentationStyle: .fullScreen,
            initialRoute: NativeAppRoute(appID: "nativeapp.maps", screen: "Search Screen")
        )
        #expect(invalidScreen.toCanonical().initialRoute == nil)
    }

    @MainActor
    @Test("HanlinEmbeddedContentAction pipeline correctly bridges from payload to transcript item and handles callback dispatch")
    func contentActionsPipelineAndDispatch() throws {
        let launchReq = HanlinLaunchRequest(
            id: HanlinLaunchID(unchecked: "launch-pipeline-test"),
            requestID: HanlinRequestID(unchecked: "req-pipeline-test"),
            target: HanlinLaunchTarget(appID: try HanlinAppID(validating: "test.app")),
            presentation: .largeSheet,
            initialRoute: HanlinRouteRequest(
                requestID: HanlinRequestID(unchecked: "req-pipeline-test"),
                appID: try HanlinAppID(validating: "test.app"),
                routeID: try HanlinRouteID(validating: "details"),
                parameters: .object(["record": .string("שלום")])
            ),
            origin: .assistantModel
        )
        let action1 = HanlinEmbeddedContentAction(
            id: "action_1",
            title: "Action One",
            systemImage: "play.circle",
            launchRequest: launchReq
        )
        let action2 = HanlinEmbeddedContentAction(
            id: "action_2",
            title: "Action Two",
            systemImage: "star.fill"
        )

        let payload = HanlinEmbeddedResultPayload(
            ownerID: "test.app",
            actions: [action1, action2]
        )

        let item = AgentTranscriptItem(
            externalID: "item-test",
            sequence: 1,
            kind: .userVisibleToolResult,
            callID: "call-1",
            toolName: "test_tool",
            resultRendererKind: .modernNative,
            resultPresentationRequest: .card,
            startedAt: Date(),
            completedAt: Date(),
            status: .completed,
            nativeUIBlocks: [],
            visibilityAfterCompletion: .remainInChat,
            embeddedResultPayload: payload
        )

        #expect(item.embeddedResultPayload?.actions.count == 2)
        #expect(item.embeddedResultPayload?.actions[0].id == "action_1")
        #expect(item.embeddedResultPayload?.actions[0].launchRequest?.id.rawValue == "launch-pipeline-test")

        // Launch request conversion to legacy for chat host
        var dispatchedLegacyLaunch: NativeAppLaunchRequest?
        let onLaunch: (NativeAppLaunchRequest) -> Void = { req in
            dispatchedLegacyLaunch = req
        }
        if let legacy = item.embeddedResultPayload?.actions[0].launchRequest?.toLegacy() {
            onLaunch(legacy)
        }
        #expect(dispatchedLegacyLaunch?.appID == "test.app")
        #expect(dispatchedLegacyLaunch?.presentationStyle == .largeSheet)
        #expect(dispatchedLegacyLaunch?.initialRoute?.screen == "details")
        #expect(dispatchedLegacyLaunch?.initialRoute?.payload.string("record") == "שלום")
    }

    @MainActor
    @Test("ScriptUI application session receives structured EmbeddedInput when launched via embeddedResult context")
    func scriptUIEmbeddedInputContext() throws {
        let packageID = try HanlinPackageID(validating: "com.example.scriptui")
        let installedPackageID = try HanlinInstalledPackageID(validating: "pkg-scriptui-test")
        let payload = HanlinEmbeddedResultPayload(
            resultReference: "ref_script_123",
            ownerID: packageID.rawValue
        )

        let context = HanlinScriptingEntrypointContext.embeddedResult(
            handler: "custom_embedded_card",
            payloadJSON: "{\"score\": 99}",
            resultReference: payload.resultReference,
            ownerID: packageID.rawValue
        )

        let session = try HanlinScriptingApplicationSession(
            installedPackageID: installedPackageID,
            program: #"Navigation.present({ element: createElement(Text, null, "Ready") });"#,
            filename: "main.js",
            entrypointContext: context,
            storageAllowed: false
        )

        #expect(session.embeddedInput != nil)
        #expect(session.embeddedInput?.handler == "custom_embedded_card")
        #expect(session.embeddedInput?.payloadJSON == "{\"score\": 99}")
        #expect(session.embeddedInput?.resultReference == "ref_script_123")
        #expect(session.embeddedInput?.ownerID == "com.example.scriptui")

        session.dispose()
    }


    @MainActor
    @Test("Capability probes never instantiate any renderer")
    func readOnlyProbeDoesNotCallEngineFactories() {
        let resolver = HanlinEmbeddedResultResolver()
        var factories = 0, probes = 0
        let factory: @MainActor (HanlinPackageID, String, HanlinEmbeddedResultPayload?) -> (any HanlinEmbeddedResultSession)? = { _, _, _ in
            factories += 1
            return AnyEmbeddedResultSession(engine: .expo, rootView: AnyView(Text("Fixture")))
        }
        resolver.customSwiftResolver = { _, _, _ in
            factories += 1
            return AnyEmbeddedResultSession(engine: .swift, rootView: AnyView(Text("Fixture")))
        }
        resolver.customScriptUIResolver = factory
        resolver.customNativeScriptResolver = factory
        resolver.customExpoResolver = factory
        resolver.customCanResolve = { owner, handler, _ in
            probes += 1
            return owner == "fixture.embedded.probe" && handler == "expanded"
        }
        for _ in 0..<10 {
            #expect(resolver.canResolve(handler: "expanded", ownerID: "fixture.embedded.probe"))
        }
        #expect(probes == 10)
        #expect(factories == 0)
        resolver.customCanResolve = nil
        #expect(!resolver.canResolve(handler: "expanded", ownerID: "fixture.embedded.probe"))
        #expect(factories == 0)
    }

    @MainActor
    @Test("Mounted lifetime opens once and retires each real session once")
    func lifecycleCreatesOnceAndReopensAfterDisappearance() {
        let lifetime = HanlinEmbeddedResultLifetime()
        var created = 0, retired = 0
        let factory: @MainActor () -> (any HanlinEmbeddedResultSession)? = {
            created += 1
            return AnyEmbeddedResultSession(engine: .nativeScript, rootView: AnyView(Text("Fixture")),
                onTearDown: { retired += 1 })
        }
        lifetime.open(resolve: factory)
        let firstID = lifetime.session?.sessionID
        for _ in 0..<10 { lifetime.open(resolve: factory) }
        #expect(created == 1)
        #expect(lifetime.isActive)
        lifetime.close(keepingPresentation: true)
        lifetime.close(keepingPresentation: true)
        #expect(retired == 1)
        #expect(!lifetime.isActive)
        #expect(lifetime.session?.sessionID == firstID)
        #expect(!lifetime.hasResolvedCurrentLifetime)
        lifetime.open(resolve: factory)
        #expect(created == 2)
        #expect(lifetime.session?.sessionID != firstID)
        lifetime.close()
        #expect(retired == 2)
        #expect(lifetime.session == nil)
    }

    @MainActor
    @Test("Reentrant close during native initialization retires its returned session")
    func reentrantCloseCannotInstallLateRenderer() {
        let lifetime = HanlinEmbeddedResultLifetime()
        var retired = 0
        lifetime.open {
            lifetime.close()
            return AnyEmbeddedResultSession(engine: .expo, rootView: AnyView(Text("Late fixture")),
                onTearDown: { retired += 1 })
        }
        #expect(retired == 1)
        #expect(lifetime.session == nil)
        #expect(!lifetime.isActive)
        #expect(!lifetime.hasResolvedCurrentLifetime)
    }

    @MainActor
    @Test("Closing an original native launch cancels both current and late work")
    func closedNativeLaunchRejectsLateWork() async {
        let session = NativeAppSession(appID: "test.app", presentationStyle: .largeSheet)
        var writes = 0
        let original = Task<Void, Never> { @MainActor in
            if !Task.isCancelled { writes += 1 }
        }
        session.track(original)
        session.close()

        let late = Task<Void, Never> { @MainActor in
            if !Task.isCancelled { writes += 1 }
        }
        let lateToken = session.track(late)
        #expect(session.isClosed)
        #expect(original.isCancelled)
        #expect(late.isCancelled)
        session.close()
        session.finishTask(lateToken)

        await original.value
        await late.value
        #expect(writes == 0)
    }

    @MainActor
    @Test("Native task cancellation preserves completed work and an open session")
    func nativeTaskCancellationPreservesCompletedAndFutureWork() async {
        let session = NativeAppSession(appID: "test.app", presentationStyle: .largeSheet)
        var completions = 0
        let completed = Task<Void, Never> { @MainActor in completions += 1 }
        let completedToken = session.track(completed)
        await completed.value
        session.finishTask(completedToken)

        let cancelled = Task<Void, Never> { @MainActor in
            if !Task.isCancelled { completions += 1 }
        }
        session.track(cancelled)
        session.cancelAllTasks()
        #expect(!session.isClosed)
        #expect(cancelled.isCancelled)
        #expect(!completed.isCancelled)

        let future = Task<Void, Never> { @MainActor in
            if !Task.isCancelled { completions += 1 }
        }
        let futureToken = session.track(future)
        #expect(!future.isCancelled)
        await cancelled.value
        await future.value
        session.finishTask(futureToken)
        session.close()
        #expect(completions == 2)
        #expect(!completed.isCancelled)
        #expect(!future.isCancelled)
    }

    #if canImport(UIKit)
    @MainActor
    @Test("Public native app embedding uses the original factory and closes once", arguments: [true, false])
    func publicNativeAppViewUsesOriginalFactoryAndClosesOnce(installed: Bool) async throws {
        let context = try #require(HanlinApplicationContextRegistry.soleContext(),
            "The original application test host must supply its existing context")
        let appID = installed ? "nativeapp.textstudio" : "test.nativeui03.missing"
        #expect((NativeAppRegistry.shared.module(id: appID) != nil) == installed)
        let request = NativeAppLaunchRequest(appID: appID, presentationStyle: .largeSheet)
        var closeCount = 0

        try await withNativeAppHost(HanlinNativeAppView(context: context, request: request,
            onClose: { closeCount += 1 })) { host in
            try await eventuallyNativeApp {
                guard findNativeAppElement(identifier: "hanlin-native-app-close",
                    button: true, in: host.view) != nil else { return false }
                return installed
                    ? findNativeAppElement(identifier: "miniapps.textstudio.editor", in: host.view) != nil
                    : findNativeAppElement(label: appID, in: host.view) != nil
            }
            let close = try #require(findNativeAppElement(identifier: "hanlin-native-app-close",
                button: true, in: host.view))
            let firstActivation = close.accessibilityActivate()
            let secondActivation = close.accessibilityActivate()
            #expect(firstActivation)
            #expect(secondActivation)
            #expect(closeCount == 1)
        }
    }

    @MainActor
    @Test("Public native app embedding acknowledges only its mounted original factory", arguments: [true, false])
    func publicNativeAppViewAcknowledgesOnlyMountedOriginalFactories(installed: Bool) async throws {
        let application = try #require(HanlinApplicationContextRegistry.soleContext(),
            "The original application test host must supply its existing context")
        let appID = installed ? "nativeapp.textstudio" : "test.nativeui03.missing"
        #expect((NativeAppRegistry.shared.module(id: appID) != nil) == installed)
        let scene = try #require(UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first(where: { $0.activationState == .foregroundActive }))
        let previous = scene.windows.first(where: { $0.isKeyWindow })
        let window = UIWindow(windowScene: scene)
        window.frame = scene.coordinateSpace.bounds

        let conversationID = UUID()
        let context = HanlinHostContext(namespace: try application.configuration.namespace(
            conversationID: conversationID, temporary: true), sceneID: UUID(), generation: UUID())
        let logical = HanlinLogicalToolID(providerInstanceID: try .init(validating: "nativeui03"),
            localToolID: try .init(validating: "original-screen"))
        let revision = try HanlinDescriptorRevision(1)
        let outputJSON = Data(#"{"type":"object","properties":{"appID":{"type":"string"}},"required":["appID"],"additionalProperties":false}"#.utf8)
        let outputSchema = try HanlinJSONSchemaDocument.decodeCanonicalJSON(outputJSON, defaultDialect: .draft2020_12)
        let outputValidator = try HanlinHostSchemaValidation(schemaJSON: outputJSON)
        let descriptor = try HanlinToolDescriptor(logicalID: logical, descriptorRevision: revision, owner: .system,
            title: .init(["en": "Original native app"]), summary: .init(["en": "Host-owned original factory"]),
            inputSchema: HanlinHostNativeUIComponent.credentialInputSchema, outputSchema: outputSchema,
            risk: .read, presentation: .init())
        let tool = HanlinHostTool(route: .init(alias: "original_screen", logicalToolID: logical,
            descriptorRevision: revision), descriptor: descriptor, writeGuarantee: .readOnly,
            nativeUI: .init(kind: .screen, placements: [.fullScreen]))
        let call = try HanlinToolInvocationRequest(id: .init(validating: UUID().uuidString.lowercased()),
            logicalToolID: logical, aliasUsed: tool.route.alias, descriptorRevision: revision,
            routingTableRevision: .init(1), arguments: .object([:]), origin: .assistantModel,
            deadline: .now.addingTimeInterval(60), limits: .init(maximumOutputBytes: 4096))
        let invocation = HanlinHostInvocation(request: call,
            session: .init(conversationID: conversationID, context: context), runID: UUID(), step: 0,
            providerCallID: "original-native-app-mount", writeGuarantee: .readOnly)
        let nativeRequest = try HanlinHostNativeUIRequest(invocation: invocation, tool: tool,
            placement: .fullScreen, currentContext: context)
        let payload: HanlinJSONValue = .object(["appID": .string(appID)])
        var mount: HanlinHostNativeUIMount?
        var mountCount = 0
        var unmounted: [UUID] = []
        var rejections: [HanlinHostError] = []
        var authorityChecks = 0
        var closeCount = 0
        let observer = HanlinHostNativeUIMountObserver(request: nativeRequest, currentContext: { context },
            isExpectedWindow: { [weak window] candidate in candidate === window },
            validateLiveAuthority: { request in
                authorityChecks += 1
                guard request.matches(nativeRequest),
                      NativeAppRegistry.shared.module(id: appID) != nil else { throw HanlinHostError.denied }
            },
            onMounted: { mount = $0; mountCount += 1 },
            onUnmounted: { request in
                #expect(request.matches(nativeRequest))
                mount = nil
                unmounted.append(request.invocation.resultID)
            },
            onRejected: { request, error in
                #expect(request.matches(nativeRequest))
                rejections.append(error)
            })
        let request = NativeAppLaunchRequest(appID: appID, presentationStyle: .fullScreen)
        let controller = UIHostingController(rootView: HanlinNativeAppView(context: application,
            request: request, mountObserver: observer, onClose: { closeCount += 1 }))
        defer {
            controller.view.endEditing(true)
            window.isHidden = true
            window.rootViewController = nil
            previous?.makeKey()
        }
        controller.loadViewIfNeeded()
        controller.view.layoutIfNeeded()
        for _ in 0..<8 { await Task.yield() }
        #expect(controller.view.window == nil && mount == nil && mountCount == 0)
        #expect(throws: HanlinHostError.resultMismatch) {
            try HanlinHostNativeUIResult(request: nativeRequest, status: .completed, payload: payload, mount: mount)
        }

        window.rootViewController = controller
        window.makeKeyAndVisible()
        controller.view.layoutIfNeeded()
        try #require(controller.view.window === window && !window.isHidden)
        try await eventuallyNativeApp {
            installed
                ? findNativeAppElement(identifier: "miniapps.textstudio.editor", in: controller.view) != nil
                : findNativeAppElement(label: appID, in: controller.view) != nil
        }
        if !installed {
            for _ in 0..<8 { await Task.yield() }
            #expect(mount == nil && mountCount == 0 && authorityChecks == 0)
            #expect(unmounted.isEmpty && rejections.isEmpty)
            #expect(throws: HanlinHostError.resultMismatch) {
                try HanlinHostNativeUIResult(request: nativeRequest, status: .completed, payload: payload, mount: mount)
            }
            return
        }

        try await eventuallyNativeApp { mount != nil }
        let receipt = try #require(mount)
        #expect(mountCount == 1 && authorityChecks > 0 && rejections.isEmpty)
        // The host exercises the original result contract; the view never completes a tool call.
        let completed = try HanlinHostNativeUIResult(request: nativeRequest, status: .completed,
            payload: payload, mount: receipt)
        let output = try completed.modelValue(for: nativeRequest, currentContext: context) { value, schema in
            #expect(schema == outputSchema)
            try outputValidator.validate(argumentsJSON: value.canonicalJSONData())
        }
        #expect(output == payload)
        let otherInvocation = HanlinHostInvocation(request: call, session: invocation.session,
            runID: invocation.runID, step: invocation.step, providerCallID: invocation.providerCallID,
            writeGuarantee: invocation.writeGuarantee, resultID: UUID())
        let otherRequest = try HanlinHostNativeUIRequest(invocation: otherInvocation, tool: tool,
            placement: .fullScreen, currentContext: context)
        #expect(throws: HanlinHostError.resultMismatch) {
            try HanlinHostNativeUIResult(request: otherRequest, status: .completed, payload: payload, mount: receipt)
        }

        let close = try #require(findNativeAppElement(identifier: "hanlin-native-app-close",
            button: true, in: controller.view))
        #expect(close.accessibilityActivate())
        #expect(closeCount == 1)
        try await eventuallyNativeApp { mount == nil && unmounted.count == 1 }
        #expect(unmounted == [invocation.resultID])
        #expect(controller.view.window === window && !window.isHidden)
        for _ in 0..<8 { await Task.yield() }
        #expect(mountCount == 1)
    }

    @MainActor
    @Test("Public native app embedding mounts only routes addressed to its factory", arguments: [true, false])
    func publicNativeAppViewRequiresItsOwnInitialRoute(matchingRoute: Bool) async throws {
        let application = try #require(HanlinApplicationContextRegistry.soleContext(),
            "The original application test host must supply its existing context")
        let appID = "nativeapp.textstudio"
        try #require(NativeAppRegistry.shared.module(id: appID) != nil)
        let route = NativeAppRoute(appID: matchingRoute ? appID : "nativeapp.wikipedia",
            screen: "editor", payload: .dictionary(["text": "NativeUI03 route ownership"]))
        let request = NativeAppLaunchRequest(appID: appID, presentationStyle: .fullScreen,
            initialRoute: route)

        let scene = try #require(UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first(where: { $0.activationState == .foregroundActive }))
        let previous = scene.windows.first(where: { $0.isKeyWindow })
        let window = UIWindow(windowScene: scene)
        window.frame = scene.coordinateSpace.bounds

        let conversationID = UUID()
        let context = HanlinHostContext(namespace: try application.configuration.namespace(
            conversationID: conversationID, temporary: true), sceneID: UUID(), generation: UUID())
        let logical = HanlinLogicalToolID(providerInstanceID: try .init(validating: "nativeui03"),
            localToolID: try .init(validating: "original-route-screen"))
        let revision = try HanlinDescriptorRevision(1)
        let schema = try HanlinHostNativeUIComponent.credentialInputSchema
        let descriptor = try HanlinToolDescriptor(logicalID: logical, descriptorRevision: revision, owner: .system,
            title: .init(["en": "Original native app"]), summary: .init(["en": "Host-owned original factory"]),
            inputSchema: schema, outputSchema: schema, risk: .read, presentation: .init())
        let tool = HanlinHostTool(route: .init(alias: "original_route_screen", logicalToolID: logical,
            descriptorRevision: revision), descriptor: descriptor, writeGuarantee: .readOnly,
            nativeUI: .init(kind: .screen, placements: [.fullScreen]))
        let call = try HanlinToolInvocationRequest(id: .init(validating: UUID().uuidString.lowercased()),
            logicalToolID: logical, aliasUsed: tool.route.alias, descriptorRevision: revision,
            routingTableRevision: .init(1), arguments: .object([:]), origin: .assistantModel,
            deadline: .now.addingTimeInterval(60), limits: .init(maximumOutputBytes: 4096))
        let invocation = HanlinHostInvocation(request: call,
            session: .init(conversationID: conversationID, context: context), runID: UUID(), step: 0,
            providerCallID: "original-native-app-route-mount", writeGuarantee: .readOnly)
        let nativeRequest = try HanlinHostNativeUIRequest(invocation: invocation, tool: tool,
            placement: .fullScreen, currentContext: context)
        var mount: HanlinHostNativeUIMount?
        var mountCount = 0
        var unmountCount = 0
        var authorityChecks = 0
        var rejections: [HanlinHostError] = []
        var closeCount = 0
        let observer = HanlinHostNativeUIMountObserver(request: nativeRequest, currentContext: { context },
            isExpectedWindow: { [weak window] candidate in candidate === window },
            validateLiveAuthority: { candidate in
                authorityChecks += 1
                // The route admission must be enforced by the original container itself.
                guard candidate.matches(nativeRequest),
                      NativeAppRegistry.shared.module(id: appID) != nil else { throw HanlinHostError.denied }
            },
            onMounted: { mount = $0; mountCount += 1 },
            onUnmounted: { candidate in
                #expect(candidate.matches(nativeRequest))
                mount = nil
                unmountCount += 1
            },
            onRejected: { _, error in rejections.append(error) })
        let controller = UIHostingController(rootView: HanlinNativeAppView(context: application,
            request: request, mountObserver: observer, onClose: { closeCount += 1 }))
        defer {
            controller.view.endEditing(true)
            window.isHidden = true
            window.rootViewController = nil
            previous?.makeKey()
        }
        window.rootViewController = controller
        window.makeKeyAndVisible()
        controller.view.layoutIfNeeded()
        try #require(controller.view.window === window && !window.isHidden)
        try await eventuallyNativeApp {
            matchingRoute
                ? findNativeAppElement(identifier: "miniapps.textstudio.editor", in: controller.view) != nil
                : findNativeAppElement(label: appID, in: controller.view) != nil
        }
        if matchingRoute {
            try await eventuallyNativeApp { mount != nil }
            #expect(mountCount == 1 && authorityChecks > 0)
        } else {
            for _ in 0..<8 { await Task.yield() }
            #expect(findNativeAppElement(identifier: "miniapps.textstudio.editor", in: controller.view) == nil)
            #expect(mount == nil && mountCount == 0 && authorityChecks == 0 && unmountCount == 0)
        }
        #expect(rejections.isEmpty)

        let close = try #require(findNativeAppElement(identifier: "hanlin-native-app-close",
            button: true, in: controller.view))
        #expect(close.accessibilityActivate())
        #expect(closeCount == 1)
        if matchingRoute {
            try await eventuallyNativeApp { mount == nil && unmountCount == 1 }
        } else {
            for _ in 0..<8 { await Task.yield() }
            #expect(mount == nil && mountCount == 0 && authorityChecks == 0 && unmountCount == 0)
        }
        #expect(controller.view.window === window && !window.isHidden)
    }

    @MainActor
    private func nativeAppAccessibilityIdentifier(of object: NSObject) -> String? {
        if let identifier = (object as? any UIAccessibilityIdentification)?.accessibilityIdentifier {
            return identifier
        }
        let getter = #selector(getter: UIAccessibilityIdentification.accessibilityIdentifier)
        if object.responds(to: getter),
           let identifier = object.perform(getter)?.takeUnretainedValue() as? String { return identifier }
        guard object.responds(to: NSSelectorFromString("accessibilityIdentifierBlock")) else { return nil }
        return object.accessibilityIdentifierBlock?()
    }

    @MainActor
    private func findNativeAppElement(identifier: String? = nil, label: String? = nil,
                                      button: Bool = false, in view: UIView) -> NSObject? {
        var visited: [ObjectIdentifier: NSObject] = [:]
        func find(_ object: NSObject) -> NSObject? {
            let identity = ObjectIdentifier(object)
            guard visited[identity] == nil else { return nil }
            visited[identity] = object
            let matchesID = identifier != nil && nativeAppAccessibilityIdentifier(of: object) == identifier
            let matchesLabel = label != nil && object.accessibilityLabel == label
            if (matchesID || matchesLabel), !button || object.accessibilityTraits.contains(.button) { return object }
            let accessibilityChildren = object.accessibilityElements
                ?? (object.responds(to: NSSelectorFromString("accessibilityElementsBlock")) ? object.accessibilityElementsBlock?() : nil)
                ?? []
            let automationChildren = object.automationElements
                ?? (object.responds(to: NSSelectorFromString("automationElementsBlock")) ? object.automationElementsBlock?() : nil)
                ?? []
            for child in accessibilityChildren + automationChildren {
                if let child = child as? NSObject, let found = find(child) { return found }
            }
            let count = object.accessibilityElementCount()
            if count != NSNotFound, count > 0 {
                for index in 0..<count {
                    if let child = object.accessibilityElement(at: index) as? NSObject,
                       let found = find(child) { return found }
                }
            }
            if let view = object as? UIView {
                for child in view.subviews {
                    if let found = find(child) { return found }
                }
            }
            return nil
        }
        return find(view)
    }

    @MainActor
    @Test("A MiniApp result factory refuses a missing, closed or differently addressed scene", arguments: [0, 1, 2, 3, 4])
    func nativeResultFactoryRequiresItsOriginalOpenScene(scenario: Int) async throws {
        let appID = "nativeapp.textstudio"
        let module = try #require(NativeAppRegistry.shared.module(id: appID))
        let owner = NativeAppSession(appID: scenario == 3 ? "nativeapp.wikipedia" : appID,
            presentationStyle: .largeSheet)
        if scenario == 1 { owner.close() }
        defer { owner.close() }
        let context = NativeAppContext(session: scenario == 0 ? nil : owner,
            initialRoute: scenario == 2 ? NativeAppRoute(appID: "nativeapp.wikipedia", screen: "home", payload: .empty) : nil)
        let root = FileManager.default.temporaryDirectory
            .appending(path: "hanlin-native-result-admission-" + UUID().uuidString)
            .resolvingSymlinksInPath()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = HanlinScriptExtensionStore(root: root)
        let identity = HanlinScriptExtensionIdentity(
            installedPackageID: try .init(validating: "installed.native.result.admission"),
            packageID: try .init(validating: "package.native.result.admission"),
            generation: 1, entrypointID: "panel")
        let request = HanlinNativePresentationRequest(identity: identity, kind: .share,
            actionName: "present", requiresConfirmation: true)
        // A real original catalog row prevents a missing store from masking
        // a removed scene guard. The authority sentinel stops before rendering.
        try store.save(.init(schemaVersion: 2, generatedAt: .now,
            intentEntities: [.init(identity: identity, id: "present",
                displayName: "Native result scene admission",
                appID: try HanlinAppID(validating: appID))]))
        var callbackCount = 0

        do {
            _ = try await module.presentNativePresentation(
                request: request, store: store, context: context,
                mountObserver: {
                    callbackCount += 1
                    throw HanlinNativePresentationError.unavailable
                },
                validateCurrent: {
                    callbackCount += 1
                    throw HanlinNativePresentationError.unavailable
                },
                presenting: { _ in callbackCount += 1 },
                endingInput: { callbackCount += 1 }
            )
            Issue.record("A result callable admitted an unavailable or differently addressed native scene.")
        } catch HanlinNativePresentationError.unavailable {}
        #expect(callbackCount == (scenario == 4 ? 1 : 0))
        #expect(owner.isClosed == (scenario == 1))
    }

    @MainActor
    private func withNativeAppHost<Content: View>(_ content: Content,
        operation: @MainActor (UIHostingController<Content>) async throws -> Void) async throws {
        let scene = try #require(UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first(where: { $0.activationState == .foregroundActive }))
        let previous = scene.windows.first(where: { $0.isKeyWindow })
        let window = UIWindow(windowScene: scene)
        let controller = UIHostingController(rootView: content)
        window.frame = CGRect(x: 0, y: 0, width: 390, height: 760)
        window.rootViewController = controller
        window.makeKeyAndVisible()
        controller.loadViewIfNeeded()
        controller.view.layoutIfNeeded()
        defer {
            controller.view.endEditing(true)
            window.isHidden = true
            window.rootViewController = nil
            previous?.makeKey()
        }
        try #require(window.isKeyWindow && !window.isHidden)
        try #require(controller.view.window === window)
        try await operation(controller)
    }

    @MainActor
    private func eventuallyNativeApp(_ predicate: @MainActor () -> Bool) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(10))
        while !predicate(), ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        try #require(predicate(), "The original native app did not expose its mounted content and Close action")
    }
    #endif

    @MainActor
    @Test("Unknown handler is resolved once per appearance and can recover on a new lifetime")
    func unavailableRendererDoesNotRetryOnBodyEvaluation() {
        let lifetime = HanlinEmbeddedResultLifetime()
        var attempts = 0
        let unavailable: @MainActor () -> (any HanlinEmbeddedResultSession)? = { attempts += 1; return nil }
        lifetime.open(resolve: unavailable)
        lifetime.open(resolve: unavailable)
        #expect(attempts == 1)
        #expect(lifetime.didResolve)
        #expect(lifetime.hasResolvedCurrentLifetime)
        #expect(!lifetime.isActive)
        lifetime.close()
        lifetime.open(resolve: unavailable)
        #expect(attempts == 2)
        lifetime.close()
    }
}
