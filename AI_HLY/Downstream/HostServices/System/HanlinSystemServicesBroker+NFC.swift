import Foundation
import HanlinPlatformContracts
import HanlinScriptDeviceServices

extension HanlinSystemServicesBroker {
    /// The Tool and original Host use the same bounded native request binding.
    /// No JSON field can supply presentation, file, session or capability authority.
    nonisolated static func nfcRequest(
        operationID: String, parametersJSON: String, inputCount: Int
    ) throws -> HanlinAppleNFCRequest {
        guard inputCount == 0,
              let operation = HanlinAppleNFCOperation.allCases.first(where: { $0.operationID == operationID }) else {
            throw HanlinHostServiceError.invalidRequest("Unknown NFC operation or unexpected resource inputs.")
        }
        try HanlinAppleNFCRequest.validateWireByteCount(parametersJSON)
        guard case var .object(parameters) = try HanlinJSONValue.decodeCanonicalJSON(
            Data(parametersJSON.utf8), limits: .unbounded) else {
            throw HanlinHostServiceError.invalidRequest("NFC parameters must be an object.")
        }
        if let supplied = parameters["operation"], supplied != .string(operation.rawValue) {
            throw HanlinHostServiceError.invalidRequest("NFC operation does not match its registered operation ID.")
        }
        parameters["operation"] = .string(operation.rawValue)
        let nativeJSON = String(decoding: try HanlinJSONValue.object(parameters)
            .canonicalJSONData(limits: .unbounded), as: UTF8.self)
        return try HanlinAppleNFCRequest.decode(nativeJSON)
    }

    /// Passive discovery does not construct a reader session or request NFC UI.
    @MainActor
    public func nfcCapabilities(context: HanlinHostCallContext) throws -> HanlinAppleNFCCapabilities {
        try requireNFCAuthority(operation: .capabilities, context: context)
        return HanlinAppleNFCService.capabilities()
    }

    /// The original visible NativeApp supplies a non-Codable current-user-action
    /// closure. The exact original context and operation policy are never replaced.
    @MainActor
    public func executeNFC(
        _ request: HanlinAppleNFCRequest,
        presentation: HanlinAppleNFCPresentation,
        context: HanlinHostCallContext
    ) async throws -> HanlinAppleNFCResult {
        try request.validate()
        guard request.operation != .capabilities else {
            throw HanlinHostServiceError.invalidRequest("Use passive NFC capability discovery.")
        }
        try requireNFCAuthority(operation: request.operation, context: context)
        let admitted = HanlinAppleNFCPresentation(requireCurrent: { [self] in
            try requireNFCAuthority(operation: request.operation, context: context)
            try presentation.requireCurrent()
        })
        let receipt = try await HanlinAppleNFCService.execute(request, presentation: admitted)
        do {
            try requireNFCAuthority(operation: request.operation, context: context)
            try presentation.requireCurrent()
            return receipt
        } catch {
            // The native write may already have completed. A late host check
            // annotates its receipt; it must not throw away a committed/unknown effect.
            return Self.nfcReceipt(receipt, afterContextFailure: error)
        }
    }

    nonisolated func requireNFCAuthority(
        operation: HanlinAppleNFCOperation, context: HanlinHostCallContext
    ) throws {
        try Task.checkCancellation()
        try requireCapability("nfc", in: context)
        try requireAppleOperation(operation.operationID, context: context)
        if operation != .capabilities, !context.canPresentUI {
            throw HanlinHostServiceError.invalidCallerContext(
                "NFC scanning requires the original current visible user presentation.")
        }
    }

    /// A thin original-DTO disclosure projection for a later Host/UI revocation.
    /// Native first cause, write observations, errors, timestamps and retry policy
    /// stay intact. This never asserts a new native event or changes tag state.
    nonisolated static func nfcReceipt(
        _ receipt: HanlinAppleNFCResult, afterContextFailure error: any Error
    ) -> HanlinAppleNFCResult {
        let observed = error as NSError
        let context = receipt.contextError ?? .init(domain: observed.domain, code: observed.code)
        let redact = receipt.operation == .readNDEF
        return .init(operation: receipt.operation, termination: receipt.termination,
            startedAt: receipt.startedAt, finishedAt: receipt.finishedAt,
            sessionBegan: receipt.sessionBegan, sessionBecameActive: receipt.sessionBecameActive,
            nativeInvalidationObserved: receipt.nativeInvalidationObserved,
            writeState: receipt.writeState, writeCallbackObserved: receipt.writeCallbackObserved,
            nativeStatusRawValue: redact ? nil : receipt.nativeStatusRawValue,
            capacityBytes: redact ? nil : receipt.capacityBytes,
            tagAvailable: redact ? nil : receipt.tagAvailable, message: redact ? nil : receipt.message,
            nativeMessageLength: redact ? nil : receipt.nativeMessageLength,
            nativeError: receipt.nativeError, nativeInvalidationError: receipt.nativeInvalidationError,
            contextError: context)
    }
}
