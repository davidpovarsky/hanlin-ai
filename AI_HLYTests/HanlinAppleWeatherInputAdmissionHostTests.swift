import Foundation
import Testing
import HanlinPlatformContracts
import HanlinScriptDeviceServices
@testable import AI_Hanlin

private actor WeatherInputAttachmentReadCounter {
    private(set) var count = 0
    func read() -> Data {
        count += 1
        return Data([1])
    }
}

@Suite("Original Weather Host and Tool raw input admission", .serialized)
@MainActor
struct HanlinAppleWeatherInputAdmissionHostTests {
    private var limit: Int {
        HanlinAppleWeatherInputBudget.standard.maximumRequestJSONBytes
    }

    private func padded(_ json: String, to byteCount: Int) -> String {
        precondition(json.utf8.count <= byteCount)
        return json + String(repeating: " ", count: byteCount - json.utf8.count)
    }

    private func rejection(
        operationID: String = "weather.attribution",
        parametersJSON: String,
        schemaRevision: Int = 1,
        context: HanlinHostCallContext? = nil,
        inputs: [HanlinAppleResourceInput] = [],
        comparisonInput: HanlinAppleResourceInput? = nil
    ) async -> (any Error)? {
        do {
            _ = try await HanlinHostServicesBroker.shared.systemServices.executeApple(
                operationID: operationID, parametersJSON: parametersJSON,
                schemaRevision: schemaRevision, context: context ?? .forAgent(),
                inputs: inputs, comparisonInput: comparisonInput)
            Issue.record("The invalid request unexpectedly reached a successful native result.")
            return nil
        } catch {
            return error
        }
    }

    private func invalidHostReason(_ error: (any Error)?) -> String? {
        guard let error, let hostError = error as? HanlinHostServiceError,
              case .invalidRequest(let reason) = hostError else { return nil }
        return reason
    }

    @Test(arguments: HanlinWeatherOperation.allCases)
    func allRegisteredWeatherOperationsAdmitRawBytesBeforeParsing(_ operation: HanlinWeatherOperation) async {
        let operationID = "weather." + operation.rawValue
        let error = await rejection(operationID: operationID,
            parametersJSON: String(repeating: " ", count: limit + 1))
        #expect((error as? HanlinAppleDeviceServiceError) ==
            HanlinAppleDeviceServiceError.invalidRequest("weather_request_json_byte_limit"))
    }

    @Test(arguments: ["é", "א", "😀"])
    func directHostChargesUTF8Bytes(_ token: String) async {
        let json = String(repeating: token, count: limit / token.utf8.count + 1)
        #expect(json.count < limit)
        #expect(json.utf8.count > limit)
        let error = await rejection(parametersJSON: json)
        #expect((error as? HanlinAppleDeviceServiceError) ==
            HanlinAppleDeviceServiceError.invalidRequest("weather_request_json_byte_limit"))
    }

    @Test
    func exactHostBoundaryRetainsOriginalObjectValidation() async {
        let error = await rejection(parametersJSON: padded("[]", to: limit))
        #expect(invalidHostReason(error) == "Apple API parameters must be a JSON object.")
    }

    @Test
    func exactHostBoundaryRetainsOperationAgreement() async {
        let error = await rejection(
            parametersJSON: padded(#"{"operation":"current"}"#, to: limit))
        #expect(invalidHostReason(error) ==
            "Weather operationID and operation parameter disagree.")
    }

    @Test
    func admittedHostObjectUsesOriginalWeatherValidation() async {
        let error = await rejection(parametersJSON: #"{"unrecognized":true}"#)
        #expect((error as? HanlinAppleDeviceServiceError) ==
            HanlinAppleDeviceServiceError.invalidRequest("unknown_or_nonobject_apple_request"))
    }

    @Test
    func originalOperationScopeDenialPrecedesAdmission() async {
        let base = HanlinHostCallContext.forAgent()
        let context = HanlinHostCallContext(
            subject: base.subject, origin: base.origin, appID: base.appID,
            installedPackageID: base.installedPackageID, appSessionID: base.appSessionID,
            runtimeSessionID: base.runtimeSessionID, effectiveCapabilities: ["weather"],
            storageScope: base.storageScope,
            runtimeWorkspaceIdentifier: base.runtimeWorkspaceIdentifier,
            userGesturePresent: false, canPresentUI: false,
            appleOperationIDs: ["weather.attribution"])
        let error = await rejection(operationID: "weather.current",
            parametersJSON: String(repeating: " ", count: limit + 1), context: context)
        guard let hostError = error as? HanlinHostServiceError,
              case .capabilityNotGranted(let operationID) = hostError else {
            Issue.record("The original operation scope must reject before input admission.")
            return
        }
        #expect(operationID == "weather.current")
    }

    @Test
    func originalPersonalHostCapabilitiesStillEnforceWeatherAdmission() async {
        let base = HanlinHostCallContext.forAgent()
        let context = HanlinHostCallContext(
            subject: base.subject, origin: base.origin, appID: base.appID,
            installedPackageID: base.installedPackageID, appSessionID: base.appSessionID,
            runtimeSessionID: base.runtimeSessionID, effectiveCapabilities: ["motion"],
            storageScope: base.storageScope,
            runtimeWorkspaceIdentifier: base.runtimeWorkspaceIdentifier,
            userGesturePresent: false, canPresentUI: false,
            appleOperationIDs: ["weather.attribution"])
        let error = await rejection(
            parametersJSON: String(repeating: " ", count: limit + 1), context: context)
        // The unchanged personal Host initializer retains declared metadata and
        // adds "all". A declared different family does not deny this operation.
        #expect(context.effectiveCapabilities.contains("motion"))
        #expect(context.effectiveCapabilities.contains("all"))
        #expect((error as? HanlinAppleDeviceServiceError) ==
            HanlinAppleDeviceServiceError.invalidRequest("weather_request_json_byte_limit"))
    }

    @Test
    func originalSchemaRevisionCheckPrecedesAdmission() async {
        let error = await rejection(
            parametersJSON: String(repeating: " ", count: limit + 1), schemaRevision: 99)
        #expect(invalidHostReason(error) == "Unsupported Apple API schema revision: 99")
    }

    @Test(arguments: [false, true])
    func originalTypedResourceCheckPrecedesAdmission(_ comparison: Bool) async {
        let input = HanlinAppleResourceInput.data(Data([1]))
        let error = await rejection(
            parametersJSON: String(repeating: " ", count: limit + 1),
            inputs: comparison ? [] : [input],
            comparisonInput: comparison ? input : nil)
        #expect(invalidHostReason(error) ==
            "Typed resources do not match the selected Apple operation.")
    }

    @Test
    func originalCancellationCheckPrecedesAdmission() async {
        let json = String(repeating: " ", count: limit + 1)
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return await rejection(parametersJSON: json)
        }
        let error = await task.value
        #expect(error is CancellationError)
    }

    @Test(arguments: [" ", "{", "["])
    func toolEnvelopeAdmitsBytesBeforeParsingOrAttachmentLookup(_ token: String) async {
        let reads = WeatherInputAttachmentReadCounter()
        let context = NativeToolExecutionContext(
            localeIdentifier: "en", chatID: UUID().uuidString,
            requestID: UUID().uuidString, attachmentResolver: { _ in await reads.read() })
        let result = await AppleNativeTool(kind: .weather).execute(
            argumentsJSON: String(repeating: token, count: limit + 1), context: context)
        #expect(result.isError)
        // Preserve the original generic DeviceServiceError formatter. Its
        // associated Swift reason is not a promised localized Tool string.
        let expected = HanlinAppleDeviceServiceError.invalidRequest(
            "weather_request_json_byte_limit").localizedDescription
        #expect(result.userText == expected)
        #expect(result.modelText.contains(expected))
        #expect(await reads.count == 0)
    }

    @Test(arguments: ["é", "😀"])
    func toolEnvelopeChargesUTF8Bytes(_ token: String) async {
        let json = String(repeating: token, count: limit / token.utf8.count + 1)
        #expect(json.count < limit)
        #expect(json.utf8.count > limit)
        let result = await AppleNativeTool(kind: .weather).execute(
            argumentsJSON: json,
            context: .init(localeIdentifier: "en", chatID: UUID().uuidString,
                requestID: UUID().uuidString))
        #expect(result.isError)
        // Preserve the original generic DeviceServiceError formatter. Its
        // associated Swift reason is not a promised localized Tool string.
        let expected = HanlinAppleDeviceServiceError.invalidRequest(
            "weather_request_json_byte_limit").localizedDescription
        #expect(result.userText == expected)
        #expect(result.modelText.contains(expected))
    }

    @Test
    func exactToolBoundaryRetainsOriginalEnvelopeValidation() async {
        let result = await AppleNativeTool(kind: .weather).execute(
            argumentsJSON: padded("[]", to: limit),
            context: .init(localeIdentifier: "en", chatID: UUID().uuidString,
                requestID: UUID().uuidString))
        #expect(result.isError)
        #expect(result.modelText.contains(
            "Select a supported operationID and provide a parameters object."))
    }

    @Test
    func admittedToolEnvelopeUsesOriginalWeatherValidation() async {
        let result = await AppleNativeTool(kind: .weather).execute(
            argumentsJSON: #"{"operationID":"weather.attribution","parameters":{"limit":1}}"#,
            context: .init(localeIdentifier: "en", chatID: UUID().uuidString,
                requestID: UUID().uuidString))
        #expect(result.isError)
        let expected = HanlinAppleDeviceServiceError.invalidRequest(
            "unknown_or_nonobject_apple_request").localizedDescription
        #expect(result.userText == expected)
        #expect(result.modelText.contains(expected))
    }
}
