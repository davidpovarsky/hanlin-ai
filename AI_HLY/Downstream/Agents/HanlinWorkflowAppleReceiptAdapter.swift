import Foundation
import HanlinAgentCore
import HanlinHostContracts
import HanlinPlatformContracts
import HanlinScriptDeviceServices

/// Interprets the published native response contracts; it never dispatches an API.
enum HanlinWorkflowAppleReceiptAdapter {
    static func outcome(operationID: String, resultJSON: String, invocationID: UUID) throws -> HanlinWorkflowStepOutcome {
        guard let descriptor = HanlinAppleCapabilityCatalog.descriptor(for: operationID) else { throw HanlinHostError.unknownTool }
        let data = Data(resultJSON.utf8)
        let output = try HanlinJSONValue.decodeCanonicalJSON(data, limits: .unbounded)
        // A schema-valid read is evidence that this native read returned; it is
        // never a claim that permission was granted or a future event delivered.
        try HanlinHostSchemaValidation(schemaJSON: Data(descriptor.responseSchemaJSON.utf8))
            .validate(argumentsJSON: data)
        let effect: HanlinHostEffectState
        var reference: String?
        if descriptor.family == "calendar" {
            guard case .object(let values) = output,
                  values["status"] == .string("succeeded"),
                  values["operation"] == .string(String(operationID.dropFirst("calendar.".count))),
                  case .bool(let committed)? = values["committed"] else { throw HanlinHostError.resultMismatch }
            if committed { effect = .confirmedCommitted }
            else if ["read", "requestPermission"].contains(descriptor.sideEffect) { effect = .confirmedNoEffect }
            else { effect = .uncertain }
        } else if let receiptValue = receiptValue(in: output),
                  let receipt = try? JSONDecoder().decode(HanlinAppleMutationReceipt.self,
                    from: receiptValue.canonicalJSONData(limits: .unbounded)) {
            guard receipt.operationID == operationID else { throw HanlinHostError.resultMismatch }
            reference = receipt.ids.isEmpty ? nil : receipt.ids.joined(separator: ",")
            switch receipt.meaning {
            case .acceptedBySystem: effect = .confirmedCommitted
            case .requested: effect = .uncertain
            }
        } else if ["read", "requestPermission"].contains(descriptor.sideEffect) {
            effect = .confirmedNoEffect
        } else {
            // No native acknowledgment means there is no permission to repeat a write.
            effect = .uncertain
        }
        return .init(output: output, receipt: .init(invocationID: invocationID,
            reference: reference, effectState: effect))
    }

    private static func receiptValue(in output: HanlinJSONValue) -> HanlinJSONValue? {
        guard case .object(let values) = output else { return nil }
        if let nested = values["receipt"] { return nested }
        return values["meaning"] == nil ? nil : output
    }
}
