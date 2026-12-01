import Foundation
import Testing
import HanlinPlatformContracts
import HanlinScriptDeviceServices
@testable import AI_Hanlin

private actor HealthAttachmentReadProbe {
    var count = 0
    func read() -> Data { count += 1; return Data([1]) }
}

/// Exercises the original Swift adapters and broker. It does not execute a JS
/// engine, request Health permission, or claim that the store contains records.
@Suite("Original shared Health tool and host bindings", .serialized)
@MainActor
struct HanlinAppleHealthHostBridgeTests {
    private func fingerprint(_ json: String) throws -> [String] {
        let result = try JSONDecoder().decode(HanlinHealthResult.self, from: Data(json.utf8))
        let value = try #require(result.capabilities)
        return [value.platform, value.applicationContext, String(value.healthDataAvailable),
            String(value.readUsageDescriptionPresent), value.readAuthorization] + value.implementedOperations.sorted()
    }

    @Test func originalAdaptersReturnTheSameNativeAvailabilityWithoutQueryingRecords() async throws {
        let context = HanlinHostCallContext.forAgent()
        let broker = HanlinHostServicesBroker.shared.systemServices
        let direct = try await broker.executeApple(operationID: "health.capabilities", context: context)
        let expected = try fingerprint(direct)
        let appID = try HanlinAppID(validating: "health-probe-" + UUID().uuidString.lowercased())
        let swift = SwiftMiniAppHostServicesAdapter(appID: appID)
        let swiftResponse = try await swift.invokeApple(operationID: "health.capabilities")
        #expect(try fingerprint(swiftResponse) == expected)
        let expo = ExpoHostServicesAdapter(appID: appID, grantedCapabilities: ["health"])
        let expoResponse = try await expo.invoke(operation: "apple.invoke",
            payloadJSON: #"{"operationID":"health.capabilities"}"#)
        #expect(try fingerprint(expoResponse) == expected)
        let native = NativeScriptHostServicesAdapter(appID: appID, grantedCapabilities: ["health"])
        let nativeResponse: String = try await withCheckedThrowingContinuation { continuation in
            native.sendRequest("hanlin.host-services", action: "apple.invoke", capability: "health",
                payloadJSON: #"{"operationID":"health.capabilities"}"#) { response, error in
                if let response { continuation.resume(returning: response) }
                else { continuation.resume(throwing: NSError(domain: "HealthHostBridge", code: 1,
                    userInfo: [NSLocalizedDescriptionKey: error ?? "Missing native capability response"])) }
            }
        }
        #expect(try fingerprint(nativeResponse) == expected)
        let agent = try await AgentHostServicesAdapter.invokeApple(operationID: "health.capabilities", context: context)
        #expect(try fingerprint(agent) == expected)
    }

    @Test func originalCatalogAdvertisesOnlyTheThirteenBoundReadOperations() async throws {
        let json = try await HanlinHostServicesBroker.shared.systemServices.invokeApple(operation: "apple.catalog",
            payloadJSON: #"{"family":"health","consumer":"agent"}"#, context: .forAgent())
        let entries = try JSONDecoder().decode([HanlinAppleCapabilityDescriptor].self, from: Data(json.utf8))
        #expect(entries.count == 13)
        #expect(Set(entries.map(\.operationID)) == Set(HanlinHealthOperation.allCases.map { "health." + $0.rawValue }))
        #expect(entries.allSatisfy { $0.toolIDs == ["apple_health"] && $0.exposure["builtinTool"] == "exposed" })
        #expect(entries.allSatisfy { $0.exposure["expo"] == "exposed" && $0.exposure["nativescript"] == "exposed" })
        #expect(entries.allSatisfy { $0.verification["device"] == "NOT_RUN" && $0.verification["E2E"] == "NOT_RUN" })
        #expect(entries.filter(\.mayRequestSystemPermission).map(\.operationID) == ["health.request_authorization"])
    }

    @Test func builtinToolUsesOriginalNativeDiscoveryAndAllQueryShapes() async throws {
        let suiteName = "health-catalog-" + UUID().uuidString.lowercased()
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let catalog = NativeToolCatalog(defaults: defaults, automaticallyRegistersBuiltins: false, trace: { _, _ in })
        catalog.registerAppleTools()
        #expect(catalog.tool(named: "apple_health", enabledOnly: false)?.name == "apple_health")
        let tool = AppleNativeTool(kind: .health)
        #expect(tool.catalogEntry.categories.contains("health"))
        let result = await tool.execute(argumentsJSON: #"{"operationID":"health.capabilities"}"#,
            context: .init(localeIdentifier: "en", chatID: UUID().uuidString, requestID: UUID().uuidString))
        #expect(!result.isError && !result.uiBlocks.isEmpty && result.isStoreEligible)
        let response = try JSONDecoder().decode(HanlinHealthResult.self, from: Data(result.modelText.utf8))
        #expect(response.capabilities != nil && response.samples.isEmpty && response.readAuthorization == "notDisclosed")
        let schema = String(decoding: try JSONSerialization.data(withJSONObject: tool.openAIToolSchema()), as: UTF8.self)
        for name in ["HanlinHealthSampleQuery", "HanlinHealthChangeQuery", "HanlinHealthRangeQuery", "HanlinHealthActivityQuery"] {
            #expect(schema.contains(name))
        }
        #expect(schema.contains("health.query_statistics_collection") && !schema.contains("health.write_samples"))
    }

    @Test func malformedAndUnimplementedRequestsNeverReadAttachments() async throws {
        let reads = HealthAttachmentReadProbe()
        let context = NativeToolExecutionContext(localeIdentifier: "en", chatID: UUID().uuidString,
            requestID: UUID().uuidString, attachmentResolver: { _ in await reads.read() })
        let tool = AppleNativeTool(kind: .health)
        for json in [
            #"{"operationID":"health.capabilities","inputAttachments":["unrelated-file"]}"#,
            #"{"operationID":"health.capabilities","parameters":{"typeIdentifier":"HKQuantityTypeIdentifierStepCount"}}"#,
            #"{"operationID":"health.query_samples","parameters":{"operation":"query_changes"}}"#,
            #"{"operationID":"health.query_samples","parameters":{"typeIdentifier":"HKQuantityTypeIdentifierStepCount","query":{"startDate":"2026-12-01T00:00:00Z","endDate":"2026-12-02T00:00:00Z"}}}"#,
            #"{"operationID":"health.write_samples","parameters":{"samples":[]}}"#,
            #"{"operationID":"health.delete_samples","parameters":{"ids":[]}}"#,
            #"{"operationID":"health.schedule_workout","parameters":{}}"#
        ] {
            #expect(await tool.execute(argumentsJSON: json, context: context).isError)
        }
        #expect(await reads.count == 0)
    }

    @Test func originalOperationRevisionAndTypedResourceGatesRemainEffective() async throws {
        let base = HanlinHostCallContext.forAgent()
        let context = HanlinHostCallContext(subject: base.subject, origin: base.origin, appID: base.appID,
            installedPackageID: base.installedPackageID, appSessionID: base.appSessionID,
            runtimeSessionID: base.runtimeSessionID, effectiveCapabilities: ["health"], storageScope: base.storageScope,
            runtimeWorkspaceIdentifier: base.runtimeWorkspaceIdentifier, userGesturePresent: false, canPresentUI: false,
            appleOperationIDs: ["health.capabilities"])
        let broker = HanlinHostServicesBroker.shared.systemServices
        _ = try await broker.executeApple(operationID: "health.capabilities", context: context)
        await #expect(throws: (any Error).self) {
            _ = try await broker.executeApple(operationID: "health.types", context: context)
        }
        await #expect(throws: (any Error).self) {
            _ = try await broker.executeApple(operationID: "health.capabilities", schemaRevision: 99, context: context)
        }
        await #expect(throws: (any Error).self) {
            _ = try await broker.executeApple(operationID: "health.capabilities", context: context, inputs: [.data(Data([1]))])
        }
        let catalog = try await broker.invokeApple(operation: "apple.catalog", payloadJSON: #"{"family":"health"}"#, context: context)
        let visible = try JSONDecoder().decode([HanlinAppleCapabilityDescriptor].self, from: Data(catalog.utf8))
        #expect(visible.map(\.operationID) == ["health.capabilities"])
    }

    @Test func authorizationInAContextWithoutPresentationFailsBeforeTheSystemFlow() async {
        await #expect(throws: (any Error).self) {
            _ = try await HanlinHostServicesBroker.shared.systemServices.executeApple(operationID: "health.request_authorization",
                parametersJSON: #"{"typeIdentifiers":["HKQuantityTypeIdentifierStepCount"]}"#, context: .forAgent())
        }
    }

    @Test func originalBrokerObservesCancellationBeforeNativeDiscovery() async {
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await HanlinHostServicesBroker.shared.systemServices.executeApple(
                operationID: "health.capabilities", context: .forAgent())
        }
        await #expect(throws: CancellationError.self) { _ = try await task.value }
    }

    @Test func lateAuthorizationReceiptAndNoDataKeepDistinctResultSemantics() throws {
        // Original presentation contract fixtures, not a system authorization result.
        let common = #""readAuthorization":"notDisclosed","types":[],"sources":[],"samples":[],"deletedSampleIDs":[],"buckets":[],"characteristics":[],"activitySummaries":[],"notes":[]"#
        let cancelled = #"{"operation":"request_authorization","completionStatus":"cancelledAfterAuthorizationCompleted",\#(common)}"#
        #expect(AppleNativeTool.healthResultIsIncomplete(cancelled))
        #expect(try AppleNativeTool.healthResultBlocks(json: cancelled).first?.type == .error)
        let empty = #"{"operation":"query_samples","completionStatus":"noData",\#(common)}"#
        #expect(!AppleNativeTool.healthResultIsIncomplete(empty))
        #expect(try AppleNativeTool.healthResultBlocks(json: empty).first?.type == .keyValueList)
    }
}
