import Foundation
import HanlinPlatformContracts
import HanlinScriptDeviceServices

extension HanlinSystemServicesBroker {
    /// Shared strict binding for the original Host and apple_bluetooth Tool.
    /// Only the registered operation supplies the operation name. Request data
    /// cannot supply a native profile, image, Bundle declaration or UI authority.
    nonisolated static func accessorySetupRequest(
        operationID: String, parametersJSON: String, inputCount: Int,
        budget: HanlinAppleAccessorySetupBudget = .standard
    ) throws -> HanlinAppleAccessorySetupRequest {
        guard inputCount == 0,
              let operation = HanlinAppleAccessorySetupOperation.allCases.first(where: { $0.operationID == operationID }) else {
            throw HanlinHostServiceError.invalidRequest("Unknown accessory setup operation or unexpected resource inputs.")
        }
        try budget.validateWireByteCount(parametersJSON.utf8.count)
        guard case var .object(parameters) = try HanlinJSONValue.decodeCanonicalJSON(
            Data(parametersJSON.utf8), limits: .unbounded) else {
            throw HanlinHostServiceError.invalidRequest("Accessory setup parameters must be an object.")
        }
        if let supplied = parameters["operation"], supplied != .string(operation.rawValue) {
            throw HanlinHostServiceError.invalidRequest("Accessory setup operation does not match its registered operation ID.")
        }
        parameters["operation"] = .string(operation.rawValue)
        let json = String(decoding: try HanlinJSONValue.object(parameters)
            .canonicalJSONData(limits: .unbounded), as: UTF8.self)
        return try HanlinAppleAccessorySetupRequest.decode(json, budget: budget)
    }

    /// Installation of the original visible screen is separate from native
    /// physical-device support and the app's actual trusted configuration.
    nonisolated static var accessorySetupHostIsInstalled: Bool {
        #if os(iOS) && !targetEnvironment(macCatalyst) && canImport(AccessorySetupKit) && canImport(UIKit)
        true
        #else
        false
        #endif
    }

    @MainActor
    public func accessorySetupCapabilities(
        context: HanlinHostCallContext
    ) throws -> HanlinAppleAccessorySetupCapabilities {
        try requireAccessorySetupAuthority(operation: .capabilities, context: context)
        let facts = HanlinAppleBluetoothService.accessorySetupCapabilities(
            configuration: accessorySetupConfiguration, budget: accessorySetupBudget)
        try requireAccessorySetupAuthority(operation: .capabilities, context: context)
        return facts
    }

    /// The original current visible NativeApp supplies its live Swift context.
    /// The stored trusted configuration is never reconstructed from caller JSON.
    @MainActor
    public func executeAccessorySetup(
        _ request: HanlinAppleAccessorySetupRequest,
        nativeContext: HanlinAppleBluetoothContext,
        context: HanlinHostCallContext
    ) async throws -> HanlinAppleAccessorySetupResult {
        try request.validate(budget: accessorySetupBudget)
        guard request.operation != .capabilities else {
            throw HanlinHostServiceError.invalidRequest("Use passive accessory setup capability discovery.")
        }
        try requireAccessorySetupAuthority(operation: request.operation, context: context)
        let admitted = HanlinAppleBluetoothContext(requireCurrent: { [self] in
            try requireAccessorySetupAuthority(operation: request.operation, context: context)
            try nativeContext.requireCurrent()
        })
        try admitted.requireCurrent()
        guard let configuration = accessorySetupConfiguration else {
            throw HanlinAppleAccessorySetupError.invalidConfiguration("configuration_missing")
        }
        let receipt = try await HanlinAppleBluetoothService.executeAccessorySetup(request,
            configuration: configuration, context: admitted, budget: accessorySetupBudget)
        do {
            try admitted.requireCurrent()
            return receipt
        } catch {
            // A late cancellation/revocation cannot erase an observed native
            // acknowledgement or replace the first cause. Use the native DTO's
            // original projection; it removes identities without replaying work.
            return receipt.redactingForContextFailure(error)
        }
    }

    nonisolated func requireAccessorySetupAuthority(
        operation: HanlinAppleAccessorySetupOperation, context: HanlinHostCallContext
    ) throws {
        try Task.checkCancellation()
        try requireCapability("bluetooth", in: context)
        // Preserve original global catalog membership and operation policy.
        // An additive native descriptor array is not a substitute registration.
        try requireAppleOperation(operation.operationID, context: context)
        if operation != .capabilities, !context.canPresentUI {
            throw HanlinHostServiceError.invalidCallerContext(
                "Accessory setup actions require the original current visible user presentation.")
        }
    }
}
