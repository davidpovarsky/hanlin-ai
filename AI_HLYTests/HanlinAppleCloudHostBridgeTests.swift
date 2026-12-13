import Foundation
import Testing
import HanlinPlatformContracts
import HanlinScriptDeviceServices

@Suite("CloudKit original typed Host argument boundary")
struct HanlinAppleCloudHostRequestTests {
    @Test(arguments: [
        ("cloudkit.query", #"{"operation":"modify","collectionID":"notes"}"#),
        ("cloudkit.query", #"{"collectionID":"notes","predicate":"TRUEPREDICATE"}"#),
        ("cloudkit.collections", #"{"containerID":"iCloud.unapproved"}"#),
        ("cloudkit.export_asset", #"{"collectionID":"notes","recordName":"one","field":"file","outputResourceID":"claimed"}"#),
        ("cloudkit.export_asset", #"{"collectionID":"notes","recordName":"one","field":"file","fileURL":"/tmp/claimed"}"#),
        ("cloudkit.prepare_share", #"{"collectionID":"notes","recordName":"one","zone":"foreign"}"#),
        ("cloudkit.ensure_subscription", #"{"collectionID":"notes","subscriptionID":"unowned"}"#),
        ("cloudkit.changes", #"{"collectionID":"notes","scope":"public"}"#),
        ("cloudkit.changes", #"{"collectionID":"notes","changeToken":null}"#),
        ("cloudkit.modify", #"{"collectionID":"notes","mutations":[{"kind":"create","recordName":"one","assets":{"file":"/tmp/raw-path"}}]}"#),
        ("cloudkit.delete_zone", #"{"collectionID":"notes"}"#),
        ("other.query", #"{"collectionID":"notes"}"#)
    ])
    func untrustedAuthorityAndMismatchedOperationsFailBeforeResources(operation: String, json: String) {
        #expect(throws: (any Error).self) {
            try HanlinAppleCloudHostRequest.decode(operationID: operation, parametersJSON: json)
        }
    }

    @Test func canonicalHostProjectionRetainsExactNativeValues() throws {
        let json = #"{"collectionID":"notes","mutations":[{"kind":"create","recordName":"one","fields":{"count":{"kind":"integer","value":"9223372036854775807"},"bytes":{"kind":"bytes","value":"AAEC/w=="},"date":{"kind":"date","value":"2026-12-04T03:00:00Z"}}}]}"#
        let projected = try HanlinAppleCloudHostRequest.decode(operationID: "cloudkit.modify", parametersJSON: json)
        guard case .core(let request) = projected else { Issue.record("Expected original typed native request"); return }
        if case .integer(let value) = request.mutations[0].fields["count"] { #expect(value == Int64.max) }
        else { Issue.record("Int64 was not preserved") }
        if case .bytes(let value) = request.mutations[0].fields["bytes"] { #expect(value == Data([0, 1, 2, 255])) }
        else { Issue.record("Native Data was not preserved") }
        if case .date(let value) = request.mutations[0].fields["date"] { #expect(value.timeIntervalSince1970 == 1_796_353_200) }
        else { Issue.record("Native Date was not preserved") }
        #expect(request.operation == .modify && request.scope == .privateDatabase)
        #expect(projected.hasWriteEffect && projected.orderedAssetHandles.isEmpty)
    }

    @Test func assetsBindToOneExactCanonicalHandleSet() throws {
        let json = #"{"collectionID":"notes","mutations":[{"kind":"create","recordName":"one","assets":{"photo":"z-file","audio":"a-file"}},{"kind":"create","recordName":"two","assets":{"photo":"z-file"}}]}"#
        let request = try HanlinAppleCloudHostRequest.decode(operationID: "cloudkit.modify", parametersJSON: json)
        #expect(request.orderedAssetHandles == ["a-file", "z-file"])
        #expect(try request.validateAttachmentHandles(["z-file", "a-file"]) == ["a-file", "z-file"])
        for input in [nil, [], ["a-file"], ["a-file", "a-file"], ["a-file", "z-file", "extra"]] as [[String]?] {
            #expect(throws: (any Error).self) { try request.validateAttachmentHandles(input) }
        }
        let bound = try request.bindAlreadyAuthorizedAssets([.data(Data([1])), .data(Data([2]))])
        if case .data(let bytes) = bound["a-file"] { #expect(bytes == Data([1])) }
        else { Issue.record("Canonical first handle was not bound") }
        if case .data(let bytes) = bound["z-file"] { #expect(bytes == Data([2])) }
        else { Issue.record("Canonical second handle was not bound") }
        #expect(throws: (any Error).self) { try request.bindAlreadyAuthorizedAssets([.data(Data([1]))]) }
    }

    @Test func nonAssetOperationsRejectEveryUnrelatedResource() throws {
        for (operation, json) in [
            ("cloudkit.collections", "{}"),
            ("cloudkit.changes", #"{"collectionID":"notes"}"#),
            ("cloudkit.export_asset", #"{"collectionID":"notes","recordName":"one","field":"file"}"#),
            ("cloudkit.prepare_share", #"{"collectionID":"notes","recordName":"one"}"#),
            ("cloudkit.ensure_zone", #"{"collectionID":"notes"}"#),
            ("cloudkit.remove_subscription", #"{"collectionID":"notes"}"#)
        ] {
            let request = try HanlinAppleCloudHostRequest.decode(operationID: operation, parametersJSON: json)
            #expect(try request.validateAttachmentHandles(nil).isEmpty)
            #expect(throws: (any Error).self) { try request.validateAttachmentHandles(["unexpected"]) }
            #expect(throws: (any Error).self) { try request.bindAlreadyAuthorizedAssets([.data(Data([1]))]) }
        }
    }

    @Test func typedProjectionRemainsSealedWhenOriginalArgumentsChange() throws {
        var values: HanlinObject<HanlinJSONValue> = [
            "collectionID": .string("notes"), "recordName": .string("one"), "field": .string("file")
        ]
        let original = try HanlinJSONValue.object(values).canonicalJSONData(limits: .unbounded)
        let prepared = try HanlinAppleCloudHostRequest.decode(operationID: "cloudkit.export_asset",
            parametersJSON: String(decoding: original, as: UTF8.self))
        values["collectionID"] = .string("other"); values["fileURL"] = .string("/unapproved")
        guard case .exportAsset(let request) = prepared else { Issue.record("Wrong prepared operation"); return }
        #expect(request.collectionID == "notes" && request.scope == .privateDatabase && request.recordName == "one")
        let changed = try HanlinJSONValue.object(values).canonicalJSONData(limits: .unbounded)
        #expect(throws: (any Error).self) {
            try HanlinAppleCloudHostRequest.decode(operationID: "cloudkit.export_asset",
                parametersJSON: String(decoding: changed, as: UTF8.self))
        }
    }
}

#if canImport(AI_Hanlin)
import HanlinHostContracts
@testable import AI_Hanlin

private actor CloudAttachmentReadProbe {
    var count = 0
    func read() -> Data { count += 1; return Data([1]) }
}

@MainActor
private final class CloudPresentationProbe {
    var count = 0
}

/// These tests exercise the original App Host/tool/adapters. They are excluded
/// from the scoped component harness and require the coordinated real App gate.
@Suite("Original CloudKit Host and builtin bindings", .serialized)
@MainActor
struct HanlinAppleCloudHostBridgeTests {
    private func response(_ json: String) throws -> HanlinAppleCloudHostResponse {
        try HanlinSystemServicesBroker.decodeCloudResponse(Data(json.utf8))
    }

    @Test func originalFormatterAndConsumerUseOrdinaryNativeResultsAndNestedReceipts() throws {
        let recordJSON = #"{"collectionID":"notes","recordName":"one","fields":{"max":{"kind":"integer","value":"9223372036854775807"},"min":{"kind":"integer","value":"-9223372036854775808"},"date":{"kind":"date","value":"2026-12-04T00:00:00.123456Z"}},"assets":{}}"#
        let record = try HanlinAppleJSONValueTransport.decodedDTOData(HanlinAppleCloudRecord.self, from: Data(recordJSON.utf8))
        var result = HanlinAppleCloudResult(operation: .query)
        result.items = [.init(recordName: "one", outcome: .fetched, record: record)]
        let expected = try HanlinSystemServicesBroker.cloudValue(result)
        let query = HanlinAppleCloudHostResponse(operationID: "cloudkit.query", nativeResult: expected,
            completionStatus: "completed", hostConfiguration: "configured", automaticRetryAllowed: false)
        let queryJSON = try HanlinSystemServicesBroker.cloudJSON(query)
        let object = try #require(JSONSerialization.jsonObject(with: Data(queryJSON.utf8)) as? [String: Any])
        let native = try #require(object["nativeResult"] as? [String: Any])
        #expect(native["type"] == nil && native["operation"] as? String == "query")
        let items = try #require(native["items"] as? [[String: Any]])
        let fields = try #require((items[0]["record"] as? [String: Any])?["fields"] as? [String: [String: Any]])
        #expect(fields["max"]?["value"] as? String == String(Int64.max))
        #expect(fields["min"]?["value"] as? String == String(Int64.min))
        let dateText = try #require(fields["date"]?["value"] as? String)
        #expect(HanlinComposerTemporalValue.dateTime(dateText) == HanlinComposerTemporalValue.dateTime("2026-12-04T00:00:00.123456Z"))
        #expect(try response(queryJSON).nativeResult == expected)
        #expect(!AppleNativeTool.cloudResultIsIncomplete(queryJSON))

        let receipt: HanlinJSONValue = .object(["collectionID": .string("notes"), "recordName": .string("one"),
            "field": .string("file"), "byteCount": .integer(12), "committed": .bool(true)])
        var export = HanlinAppleCloudHostResponse(operationID: "cloudkit.export_asset", nativeResult: receipt,
            completionStatus: "partial", hostConfiguration: "configured", automaticRetryAllowed: false)
        export.hostOutputs = [.init(nativeReceipt: receipt, file: .init(virtualPath: "AppleOutputs/example/cloud-asset",
            area: .documents, scope: .app, ownerID: "example", fileName: "cloud-asset", mimeType: "application/octet-stream",
            byteCount: 12, sha256: String(repeating: "a", count: 64)), artifactReceipt: nil,
            registrationError: "metadata unavailable", metadataError: nil)]
        let exportJSON = try HanlinSystemServicesBroker.cloudJSON(export)
        let exported = try #require(JSONSerialization.jsonObject(with: Data(exportJSON.utf8)) as? [String: Any])
        let outputs = try #require(exported["hostOutputs"] as? [[String: Any]])
        #expect((outputs[0]["nativeReceipt"] as? [String: Any])?["committed"] as? Bool == true)
        #expect((outputs[0]["nativeReceipt"] as? [String: Any])?["type"] == nil)
        let decoded = try response(exportJSON)
        #expect(decoded.hostOutputs[0].nativeReceipt == receipt && decoded.hostOutputs[0].file?.byteCount == 12)
        let withheld = try #require(AppleNativeTool.cloudWriteReceiptAfterRevocation(exportJSON))
        let retained = try response(withheld)
        #expect(retained.nativeResult == receipt && retained.hostOutputs.isEmpty && retained.payloadWithheldAfterRevocation)
        #expect(!withheld.contains("AppleOutputs/example"))
    }

    @Test func absentAndExplicitlyEmptyServicesReportDifferentConfigurationWithoutAccountAccess() async throws {
        let empty = try HanlinAppleCloudService(containers: [:], collections: [])
        let absent = HanlinSystemServicesBroker()
        let configured = HanlinSystemServicesBroker(cloudService: empty)
        let a = try response(await absent.executeApple(operationID: "cloudkit.collections", context: .forAgent()))
        let b = try response(await configured.executeApple(operationID: "cloudkit.collections", context: .forAgent()))
        #expect(a.hostConfiguration == "notConfigured" && b.hostConfiguration == "configured")
        guard case .object(let av) = a.nativeResult, case .object(let bv) = b.nativeResult else {
            Issue.record("Expected original native collection responses"); return
        }
        #expect(av["collections"] == .array([]) && bv["collections"] == .array([]))
        await #expect(throws: (any Error).self) {
            _ = try await absent.executeApple(operationID: "cloudkit.status",
                parametersJSON: #"{"collectionID":"unconfigured"}"#, context: .forAgent())
        }
    }

    @Test func originalAdaptersShareHonestConfiguredCollectionDiscovery() async throws {
        let expected = try response(await HanlinHostServicesBroker.shared.systemServices.executeApple(
            operationID: "cloudkit.collections", context: .forAgent())).nativeResult
        let appID = try HanlinAppID(validating: "cloud-boundary-" + UUID().uuidString.lowercased())
        let swift = SwiftMiniAppHostServicesAdapter(appID: appID)
        let swiftValue = try response(await swift.invokeApple(operationID: "cloudkit.collections"))
        #expect(swiftValue.nativeResult == expected)
        let expo = ExpoHostServicesAdapter(appID: appID, grantedCapabilities: ["cloud"])
        let expoValue = try response(await expo.invoke(operation: "apple.invoke",
            payloadJSON: #"{"operationID":"cloudkit.collections"}"#))
        #expect(expoValue.nativeResult == expected)
        let native = NativeScriptHostServicesAdapter(appID: appID, grantedCapabilities: ["cloud"])
        let nativeJSON: String = try await withCheckedThrowingContinuation { continuation in
            native.sendRequest("hanlin.host-services", action: "apple.invoke", capability: "cloud",
                payloadJSON: #"{"operationID":"cloudkit.collections"}"#) { value, error in
                if let value { continuation.resume(returning: value) }
                else { continuation.resume(throwing: NSError(domain: "CloudHostBridge", code: 1,
                    userInfo: [NSLocalizedDescriptionKey: error ?? "Missing original host response"])) }
            }
        }
        #expect(try response(nativeJSON).nativeResult == expected)
        let agent = try await AgentHostServicesAdapter.invokeApple(operationID: "cloudkit.collections", context: .forAgent())
        #expect(try response(agent).nativeResult == expected)
    }

    @Test func malformedBuiltinRequestsNeverReadAnAttachment() async throws {
        let reads = CloudAttachmentReadProbe()
        let context = NativeToolExecutionContext(localeIdentifier: "en", chatID: UUID().uuidString,
            requestID: UUID().uuidString, attachmentResolver: { _ in await reads.read() })
        let tool = AppleNativeTool(kind: .cloud)
        for json in [
            #"{"operationID":"cloudkit.collections","inputAttachments":["unrelated"]}"#,
            #"{"operationID":"cloudkit.collections","parameters":{"containerID":"iCloud.forged"}}"#,
            #"{"operationID":"cloudkit.query","parameters":{"operation":"modify","collectionID":"notes"},"inputAttachments":["unrelated"]}"#,
            #"{"operationID":"cloudkit.modify","parameters":{"collectionID":"notes","mutations":[{"kind":"create","recordName":"one","assets":{"file":"allowed"}}]},"inputAttachments":["different"]}"#,
            #"{"operationID":"cloudkit.export_asset","parameters":{"collectionID":"notes","recordName":"one","field":"file","outputResourceID":"forged"}}"#,
            #"{"operationID":"cloudkit.delete_zone","parameters":{"collectionID":"notes"}}"#
        ] {
            #expect(await tool.execute(argumentsJSON: json, context: context).isError)
        }
        #expect(await reads.count == 0)
    }

    @Test func originalOperationRevisionAndResourceGatesRemainInForce() async throws {
        let base = HanlinHostCallContext.forAgent()
        let context = HanlinHostCallContext(subject: base.subject, origin: base.origin, appID: base.appID,
            installedPackageID: base.installedPackageID, appSessionID: base.appSessionID,
            runtimeSessionID: base.runtimeSessionID, effectiveCapabilities: ["cloud"], storageScope: base.storageScope,
            runtimeWorkspaceIdentifier: base.runtimeWorkspaceIdentifier, userGesturePresent: false, canPresentUI: false,
            appleOperationIDs: ["cloudkit.collections"])
        let broker = HanlinSystemServicesBroker()
        _ = try await broker.executeApple(operationID: "cloudkit.collections", context: context)
        await #expect(throws: (any Error).self) {
            _ = try await broker.executeApple(operationID: "cloudkit.status",
                parametersJSON: #"{"collectionID":"notes"}"#, context: context)
        }
        await #expect(throws: (any Error).self) {
            _ = try await broker.executeApple(operationID: "cloudkit.collections", schemaRevision: 99, context: context)
        }
        await #expect(throws: (any Error).self) {
            _ = try await broker.executeApple(operationID: "cloudkit.collections", context: context, inputs: [.data(Data([1]))])
        }
    }

    @Test func absentOrNonUISharingPresenterRejectsBeforeNativeCollectionLookup() async throws {
        let service = try HanlinAppleCloudService(containers: [:], collections: [])
        let probe = CloudPresentationProbe()
        let broker = HanlinSystemServicesBroker(cloudService: service, cloudSharingPresenter: { _, _ in probe.count += 1 })
        do {
            _ = try await broker.executeApple(operationID: "cloudkit.prepare_share",
                parametersJSON: #"{"collectionID":"not-configured","recordName":"one"}"#, context: .forAgent())
            Issue.record("A headless call must not prepare or present sharing")
        } catch HanlinHostServiceError.invalidCallerContext(_) { }
        catch { Issue.record("Presentation context must reject before native collection access: \(error)") }
        #expect(probe.count == 0)
        let absent = HanlinSystemServicesBroker(cloudService: service)
        await #expect(throws: HanlinHostServiceError.self) {
            _ = try await absent.executeApple(operationID: "cloudkit.prepare_share",
                parametersJSON: #"{"collectionID":"not-configured","recordName":"one"}"#, context: .forAgent())
        }
    }

    @Test func revokedInputReceiptKeepsUnknownSeparateFromCommittedAndWithholdsPayloads() throws {
        // Presentation fixtures model native receipt shapes; no CloudKit write is claimed.
        let native: HanlinJSONValue = .object([
            "operation": .string("modify"), "accountChanged": .bool(false), "cancellationRequested": .bool(true),
            "items": .array([
                .object(["recordName": .string("saved-one"), "outcome": .string("saved"),
                         "record": .object(["fields": .object(["private": .string("must-not-leak")])])]),
                .object(["recordName": .string("unknown-two"), "outcome": .string("unknown"),
                         "failure": .object(["code": .string("cloud_write_outcome_unknown_reconcile")])]),
                .object(["recordName": .string("failed-three"), "outcome": .string("failed")])
            ])
        ])
        let result = HanlinAppleCloudHostResponse(operationID: "cloudkit.modify", nativeResult: native,
            completionStatus: "partial", hostConfiguration: "configured", automaticRetryAllowed: false)
        let json = try HanlinSystemServicesBroker.cloudJSON(result)
        let redacted = try #require(AppleNativeTool.cloudWriteReceiptAfterRevocation(json))
        #expect(!redacted.contains("must-not-leak") && !redacted.contains("\"record\":"))
        #expect(redacted.contains("\"saved\"") && redacted.contains("\"unknown\"") && redacted.contains("\"failed\""))
        let value = try response(redacted)
        #expect(value.payloadWithheldAfterRevocation && value.hostOutputs.isEmpty && !value.automaticRetryAllowed)
        #expect(AppleNativeTool.hasCloudWriteReceipt(json) && AppleNativeTool.cloudResultIsIncomplete(redacted))
        let blocks = try AppleNativeTool.cloudResultBlocks(json: redacted)
        #expect(blocks.first?.type == .error)
        #expect(blocks.flatMap(\.actions).allSatisfy { $0.type == .copyText })
    }

    @Test func nativeReadAndObservedControlResultsNeverBecomeWriteReceipts() throws {
        for (operation, native) in [
            ("cloudkit.fetch", HanlinJSONValue.object(["items": .array([
                .object(["recordName": .string("one"), "outcome": .string("fetched")])
            ])])),
            ("cloudkit.ensure_zone", .object(["outcome": .string("observedPresent")])),
            ("cloudkit.remove_subscription", .object(["outcome": .string("observedAbsent")]))
        ] {
            let result = HanlinAppleCloudHostResponse(operationID: operation, nativeResult: native,
                completionStatus: "completed", hostConfiguration: "configured", automaticRetryAllowed: false)
            #expect(AppleNativeTool.cloudWriteReceiptAfterRevocation(try HanlinSystemServicesBroker.cloudJSON(result)) == nil)
        }
    }

    @Test func originalToolDiscoveryAndCloudCardsDoNotInventDriveLinks() async throws {
        let tool = AppleNativeTool(kind: .cloud)
        let result = await tool.execute(argumentsJSON: #"{"operationID":"cloudkit.collections"}"#,
            context: .init(localeIdentifier: "en", chatID: UUID().uuidString, requestID: UUID().uuidString))
        #expect(!result.isError && !result.uiBlocks.isEmpty)
        #expect(result.uiBlocks.flatMap(\.actions).allSatisfy { $0.type == .copyText })
        let schema = String(decoding: try JSONSerialization.data(withJSONObject: tool.openAIToolSchema()), as: UTF8.self)
        #expect(schema.contains("cloudkit.modify") && schema.contains("inputAttachments"))
        #expect(!schema.contains("outputResourceID") && !schema.contains("containerID"))
        let definition = tool.openAIToolSchema()
        let function = (definition["function"] as? [String: Any]) ?? definition
        let envelope = function["parameters"] as? [String: Any]
        let outer = envelope?["properties"] as? [String: Any]
        let parameters = outer?["parameters"] as? [String: Any]
        let properties = parameters?["properties"] as? [String: Any]
        let scope = properties?["scope"] as? [String: Any]
        let scopes = scope?["enum"] as? [String] ?? []
        #expect(Set(scopes) == Set(["private", "public", "shared"]))
    }
}
#endif
