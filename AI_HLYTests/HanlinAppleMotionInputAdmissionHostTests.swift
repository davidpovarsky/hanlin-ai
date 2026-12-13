import Foundation
import Testing
import HanlinPlatformContracts
import HanlinScriptDeviceServices
@testable import AI_Hanlin

private actor MotionInputAttachmentReadCounter {
    private(set) var count = 0
    func read() -> Data {
        count += 1
        return Data([1])
    }
}

@Suite("Original Motion Host and Tool raw input admission", .serialized)
@MainActor
struct HanlinAppleMotionInputAdmissionHostTests {
    private var limit: Int {
        HanlinAppleMotionInputBudget.standard.maximumRequestJSONBytes
    }

    private func padded(_ json: String, to byteCount: Int) -> String {
        precondition(json.utf8.count <= byteCount)
        return json + String(repeating: " ", count: byteCount - json.utf8.count)
    }

    private func rejection(
        operationID: String = "motion.capabilities",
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

    @Test(arguments: [
        "motion.capabilities", "motion.authorization_status",
        "motion.capture", "motion.query_pedometer"
    ])
    func allRegisteredMotionOperationsAdmitRawBytesBeforeParsing(_ operationID: String) async {
        let error = await rejection(operationID: operationID,
            parametersJSON: String(repeating: " ", count: limit + 1))
        #expect((error as? HanlinAppleMotionError) ==
            HanlinAppleMotionError.invalidRequest("request_json_byte_limit"))
    }

    @Test(arguments: ["é", "א", "😀"])
    func directHostChargesUTF8Bytes(_ token: String) async {
        let json = String(repeating: token, count: limit / token.utf8.count + 1)
        #expect(json.count < limit)
        #expect(json.utf8.count > limit)
        let error = await rejection(parametersJSON: json)
        #expect((error as? HanlinAppleMotionError) ==
            HanlinAppleMotionError.invalidRequest("request_json_byte_limit"))
    }

    @Test
    func exactHostBoundaryRetainsOriginalObjectValidation() async {
        let error = await rejection(parametersJSON: padded("[]", to: limit))
        #expect(invalidHostReason(error) == "Apple API parameters must be a JSON object.")
    }

    @Test
    func exactHostBoundaryRetainsOperationAgreement() async {
        let error = await rejection(
            parametersJSON: padded(#"{"operation":"capture"}"#, to: limit))
        #expect(invalidHostReason(error) ==
            "Motion operationID and operation parameter disagree.")
    }

    @Test
    func admittedHostObjectUsesOriginalMotionValidation() async {
        let error = await rejection(parametersJSON: #"{"unrecognized":true}"#)
        #expect((error as? HanlinAppleMotionError) ==
            HanlinAppleMotionError.invalidRequest("unknown_or_null_operation_parameter"))
    }

    @Test
    func originalOperationScopeDenialPrecedesAdmission() async {
        let base = HanlinHostCallContext.forAgent()
        let context = HanlinHostCallContext(
            subject: base.subject, origin: base.origin, appID: base.appID,
            installedPackageID: base.installedPackageID, appSessionID: base.appSessionID,
            runtimeSessionID: base.runtimeSessionID, effectiveCapabilities: ["motion"],
            storageScope: base.storageScope,
            runtimeWorkspaceIdentifier: base.runtimeWorkspaceIdentifier,
            userGesturePresent: false, canPresentUI: false,
            appleOperationIDs: ["motion.capabilities"])
        let error = await rejection(operationID: "motion.authorization_status",
            parametersJSON: String(repeating: " ", count: limit + 1), context: context)
        guard let hostError = error as? HanlinHostServiceError,
              case .capabilityNotGranted(let operationID) = hostError else {
            Issue.record("The original operation scope must reject before input admission.")
            return
        }
        #expect(operationID == "motion.authorization_status")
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
        let reads = MotionInputAttachmentReadCounter()
        let context = NativeToolExecutionContext(
            localeIdentifier: "en", chatID: UUID().uuidString,
            requestID: UUID().uuidString, attachmentResolver: { _ in await reads.read() })
        let result = await AppleNativeTool(kind: .motion).execute(
            argumentsJSON: String(repeating: token, count: limit + 1), context: context)
        #expect(result.isError)
        #expect(result.modelText.contains("motion_request_json_byte_limit"))
        #expect(await reads.count == 0)
    }

    @Test(arguments: ["é", "😀"])
    func toolEnvelopeChargesUTF8Bytes(_ token: String) async {
        let json = String(repeating: token, count: limit / token.utf8.count + 1)
        #expect(json.count < limit)
        #expect(json.utf8.count > limit)
        let result = await AppleNativeTool(kind: .motion).execute(
            argumentsJSON: json,
            context: .init(localeIdentifier: "en", chatID: UUID().uuidString,
                requestID: UUID().uuidString))
        #expect(result.isError)
        #expect(result.modelText.contains("motion_request_json_byte_limit"))
    }

    @Test
    func exactToolBoundaryRetainsOriginalEnvelopeValidation() async {
        let result = await AppleNativeTool(kind: .motion).execute(
            argumentsJSON: padded("[]", to: limit),
            context: .init(localeIdentifier: "en", chatID: UUID().uuidString,
                requestID: UUID().uuidString))
        #expect(result.isError)
        #expect(result.modelText.contains(
            "Select a supported operationID and provide a parameters object."))
        #expect(!result.modelText.contains("motion_request_json_byte_limit"))
    }

    @Test
    func admittedToolEnvelopeUsesOriginalMotionValidation() async {
        let result = await AppleNativeTool(kind: .motion).execute(
            argumentsJSON: #"{"operationID":"motion.capabilities","parameters":{"durationSeconds":1}}"#,
            context: .init(localeIdentifier: "en", chatID: UUID().uuidString,
                requestID: UUID().uuidString))
        #expect(result.isError)
        #expect(result.modelText.contains("motion_unknown_or_null_operation_parameter"))
        #expect(!result.modelText.contains("motion_request_json_byte_limit"))
    }
}
