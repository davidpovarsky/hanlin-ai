import Foundation
import Testing
import HanlinPlatformContracts
import HanlinScriptDeviceServices
@testable import AI_Hanlin

private actor MotionAttachmentReadProbe {
    var count = 0
    func read() -> Data { count += 1; return Data([1]) }
}

@Suite("Original Apple motion tool and host bindings", .serialized)
@MainActor
struct HanlinAppleMotionHostBridgeTests {
    private func decoder() -> JSONDecoder {
        let result = JSONDecoder(); result.dateDecodingStrategy = .iso8601; return result
    }

    private func fingerprint(_ json: String) throws -> [String] {
        let result = try decoder().decode(HanlinMotionResult.self, from: Data(json.utf8))
        let capabilities = try #require(result.capabilities)
        return [capabilities.platform, String(capabilities.usageDescriptionPresent)] + capabilities.sensors.map {
            $0.sensor.rawValue + ":" + $0.availability + ":" + $0.authorization.rawValue
        }
    }

    @Test func originalAdaptersReturnTheSameActualNativeCapabilityState() async throws {
        let context = HanlinHostCallContext.forAgent()
        let broker = HanlinHostServicesBroker.shared.systemServices
        let direct = try await broker.executeApple(operationID: "motion.capabilities", context: context)
        let expected = try fingerprint(direct)
        let appID = try HanlinAppID(validating: "motion-probe-" + UUID().uuidString.lowercased())
        let swift = SwiftMiniAppHostServicesAdapter(appID: appID)
        let swiftResponse = try await swift.invokeApple(operationID: "motion.capabilities")
        #expect(try fingerprint(swiftResponse) == expected)
        let expo = ExpoHostServicesAdapter(appID: appID, grantedCapabilities: ["motion"])
        let expoResponse = try await expo.invoke(operation: "apple.invoke",
            payloadJSON: #"{"operationID":"motion.authorization_status"}"#)
        #expect(try fingerprint(expoResponse) == expected)
        let native = NativeScriptHostServicesAdapter(appID: appID, grantedCapabilities: ["motion"])
        let nativeResponse: String = try await withCheckedThrowingContinuation { continuation in
            native.sendRequest("hanlin.host-services", action: "apple.invoke", capability: "motion",
                payloadJSON: #"{"operationID":"motion.capabilities"}"#) { response, error in
                if let response { continuation.resume(returning: response) }
                else { continuation.resume(throwing: NSError(domain: "MotionHostBridge", code: 1,
                    userInfo: [NSLocalizedDescriptionKey: error ?? "Missing native capability response"])) }
            }
        }
        #expect(try fingerprint(nativeResponse) == expected)
        let agent = try await AgentHostServicesAdapter.invokeApple(operationID: "motion.capabilities", context: context)
        #expect(try fingerprint(agent) == expected)
        // These are actual adapter/broker/native discovery calls. They do not
        // claim that a JS engine ran code or that any sensor produced a sample.
    }

    @Test func originalCatalogAdvertisesBoundOperationsWithoutClaimingDeviceTests() async throws {
        let json = try await HanlinHostServicesBroker.shared.systemServices.invokeApple(operation: "apple.catalog",
            payloadJSON: #"{"family":"motion","consumer":"agent"}"#, context: .forAgent())
        let entries = try decoder().decode([HanlinAppleCapabilityDescriptor].self, from: Data(json.utf8))
        #expect(Set(entries.map(\.operationID)) == Set(HanlinMotionOperation.allCases.map { "motion." + $0.rawValue }))
        #expect(entries.allSatisfy { $0.toolIDs == ["apple_motion"] && $0.exposure["builtinTool"] == "exposed" })
        #expect(entries.allSatisfy { $0.exposure["expo"] == "exposed" && $0.exposure["nativescript"] == "exposed" })
        #expect(entries.allSatisfy { $0.verification["device"] == "NOT_RUN" })
        #expect(HanlinHostCapabilityMetadata.allKnown.first { $0.id == "motion" }?.requiresSystemAuthorization == true)
    }

    @Test func builtinToolUsesNativeDiscoveryAndOriginalResultContracts() async throws {
        let suiteName = "motion-catalog-" + UUID().uuidString.lowercased()
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let catalog = NativeToolCatalog(defaults: defaults, automaticallyRegistersBuiltins: false, trace: { _, _ in })
        catalog.registerAppleTools()
        #expect(catalog.tool(named: "apple_motion", enabledOnly: false)?.name == "apple_motion")
        let tool = AppleNativeTool(kind: .motion)
        #expect(tool.name == "apple_motion" && tool.catalogEntry.categories.contains("motion"))
        let result = await tool.execute(argumentsJSON: #"{"operationID":"motion.capabilities"}"#,
            context: .init(localeIdentifier: "en", chatID: UUID().uuidString, requestID: UUID().uuidString))
        #expect(!result.isError)
        let native = try decoder().decode(HanlinMotionResult.self, from: Data(result.modelText.utf8))
        #expect(native.capabilities != nil && native.samples.isEmpty)
        #expect(!result.uiBlocks.isEmpty && result.isStoreEligible)
        let schema = String(decoding: try JSONSerialization.data(withJSONObject: tool.openAIToolSchema()), as: UTF8.self)
        #expect(schema.contains("motion.capture") && schema.contains("durationSeconds") && schema.contains("intervalSeconds"))
    }

    @Test func malformedMotionRequestsNeverReadAttachmentsOrStartSensors() async throws {
        let reads = MotionAttachmentReadProbe()
        let context = NativeToolExecutionContext(localeIdentifier: "en", chatID: UUID().uuidString,
            requestID: UUID().uuidString, attachmentResolver: { _ in await reads.read() })
        let tool = AppleNativeTool(kind: .motion)
        for json in [
            #"{"operationID":"motion.capture","inputAttachments":["unrelated-file"],"parameters":{"sensor":"accelerometer","durationSeconds":1,"intervalSeconds":0.05}}"#,
            #"{"operationID":"motion.capabilities","parameters":{"durationSeconds":1}}"#,
            #"{"operationID":"motion.capture","parameters":{"sensor":"accelerometer","durationSeconds":1}}"#,
            #"{"operationID":"motion.capture","parameters":{"sensor":"accelerometer","durationSeconds":1,"intervalSeconds":0.05,"includeSamples":null}}"#,
            #"{"operationID":"motion.query_pedometer","parameters":{"operation":"capture"}}"#
        ] {
            #expect(await tool.execute(argumentsJSON: json, context: context).isError)
        }
        #expect(await reads.count == 0)
    }

    @Test func originalOperationScopeAndRevisionGatesRemainEffective() async throws {
        let base = HanlinHostCallContext.forAgent()
        let context = HanlinHostCallContext(subject: base.subject, origin: base.origin, appID: base.appID,
            installedPackageID: base.installedPackageID, appSessionID: base.appSessionID,
            runtimeSessionID: base.runtimeSessionID, effectiveCapabilities: ["motion"], storageScope: base.storageScope,
            runtimeWorkspaceIdentifier: base.runtimeWorkspaceIdentifier, userGesturePresent: false, canPresentUI: false,
            appleOperationIDs: ["motion.capabilities"])
        let broker = HanlinHostServicesBroker.shared.systemServices
        _ = try await broker.executeApple(operationID: "motion.capabilities", context: context)
        await #expect(throws: (any Error).self) {
            _ = try await broker.executeApple(operationID: "motion.authorization_status", context: context)
        }
        await #expect(throws: (any Error).self) {
            _ = try await broker.executeApple(operationID: "motion.capabilities", schemaRevision: 99, context: context)
        }
        await #expect(throws: (any Error).self) {
            _ = try await broker.executeApple(operationID: "motion.capabilities", context: context, inputs: [.data(Data([1]))])
        }
        let catalog = try await broker.invokeApple(operation: "apple.catalog", payloadJSON: #"{"family":"motion"}"#, context: context)
        let visible = try decoder().decode([HanlinAppleCapabilityDescriptor].self, from: Data(catalog.utf8))
        #expect(visible.map(\.operationID) == ["motion.capabilities"])
    }

    @Test func originalBrokerObservesCancellationBeforeNativeDiscovery() async throws {
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await HanlinHostServicesBroker.shared.systemServices.executeApple(
                operationID: "motion.capabilities", context: .forAgent())
        }
        do { _ = try await task.value; Issue.record("Cancelled host invocation must not execute") }
        catch is CancellationError {}
    }

    @Test func partialCancelledAndInterruptedWireResultsAreNotPresentedAsSuccess() throws {
        // These are presentation contract fixtures, not native sensor evidence.
        for status in ["partial", "cancelled", "interrupted"] {
            let json = #"{"operation":"capture","completionStatus":"\#(status)","samples":[]}"#
            #expect(AppleNativeTool.motionResultIsIncomplete(json))
            #expect(try AppleNativeTool.motionResultBlocks(json: json).first?.type == .error)
        }
        #expect(!AppleNativeTool.motionResultIsIncomplete(#"{"operation":"capture","completionStatus":"noData","samples":[]}"#))
    }
}
