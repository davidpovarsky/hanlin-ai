import Foundation
import HanlinPlatformContracts
import HanlinScriptDeviceServices

extension HanlinSystemServicesBroker {
    /// Static native facts only. This does not create a central manager, scan,
    /// connect to a peripheral, or request authorization.
    @MainActor
    public func bluetoothCapabilities(
        context: HanlinHostCallContext
    ) throws -> HanlinAppleBluetoothCapabilities {
        try requireBluetoothAuthority(operation: .capabilities, context: context)
        return HanlinAppleBluetoothService.capabilities()
    }

    /// The original visible NativeApp supplies its current-session check.
    /// The closure is not Codable and is never reconstructed from request data.
    @MainActor
    public func executeBluetooth(
        _ request: HanlinAppleBluetoothRequest,
        nativeContext: HanlinAppleBluetoothContext,
        context: HanlinHostCallContext
    ) async throws -> HanlinAppleBluetoothResult {
        try request.validate()
        guard request.operation != .capabilities else {
            throw HanlinHostServiceError.invalidRequest("Use passive Bluetooth capability discovery.")
        }
        try requireBluetoothAuthority(operation: request.operation, context: context)
        let admitted = HanlinAppleBluetoothContext(requireCurrent: { [self] in
            try requireBluetoothAuthority(operation: request.operation, context: context)
            try nativeContext.requireCurrent()
        })
        let receipt = try await HanlinAppleBluetoothService.execute(request, context: admitted)
        do {
            try requireBluetoothAuthority(operation: request.operation, context: context)
            try nativeContext.requireCurrent()
            return receipt
        } catch {
            // Cancellation/revocation can arrive after the native write callback.
            // Preserve that observation and the first termination; never retry.
            return Self.bluetoothReceipt(receipt, afterContextFailure: error)
        }
    }

    nonisolated func requireBluetoothAuthority(
        operation: HanlinAppleBluetoothOperation, context: HanlinHostCallContext
    ) throws {
        try Task.checkCancellation()
        try requireCapability("bluetooth", in: context)
        // Keep the original global catalog and operation policy authoritative.
        // Missing original registration remains a failure, not a local bypass.
        try requireAppleOperation(operation.operationID, context: context)
        if operation != .capabilities, !context.canPresentUI {
            throw HanlinHostServiceError.invalidCallerContext(
                "Bluetooth actions require the original current visible user presentation.")
        }
    }

    /// Late Host/UI revocation only changes disclosure. Preserve all native
    /// write/cleanup/error facts, dates and first cause, then use the original
    /// result's read-redaction projection. This cannot grant or replay an action.
    nonisolated static func bluetoothReceipt(
        _ receipt: HanlinAppleBluetoothResult, afterContextFailure error: any Error
    ) -> HanlinAppleBluetoothResult {
        HanlinAppleBluetoothResult(
            operation: receipt.operation, termination: receipt.termination,
            startedAt: receipt.startedAt, finishedAt: receipt.finishedAt,
            managerCreated: receipt.managerCreated, authorization: receipt.authorization,
            managerState: receipt.managerState, peripheralID: receipt.peripheralID,
            connectionRequested: receipt.connectionRequested,
            connectionEstablished: receipt.connectionEstablished,
            disconnectRequested: receipt.disconnectRequested,
            disconnectObserved: receipt.disconnectObserved,
            scanStarted: receipt.scanStarted, scanStopped: receipt.scanStopped,
            notificationEnableRequested: receipt.notificationEnableRequested,
            notificationEnabled: receipt.notificationEnabled,
            notificationDisableRequested: receipt.notificationDisableRequested,
            notificationDisableObserved: receipt.notificationDisableObserved,
            cleanupDeadlineExpired: receipt.cleanupDeadlineExpired,
            peripherals: receipt.peripherals, services: receipt.services, values: receipt.values,
            writeState: receipt.writeState, writeCallbackObserved: receipt.writeCallbackObserved,
            writeByteCount: receipt.writeByteCount,
            nativeMaximumWriteBytes: receipt.nativeMaximumWriteBytes,
            nativeError: receipt.nativeError, disconnectError: receipt.disconnectError,
            contextError: receipt.contextError ?? HanlinAppleBluetoothNativeError(error)
        ).redactingReadAfterContextFailure()
    }
}
