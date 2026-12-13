import Foundation
import HanlinLocalization
import HanlinPlatformContracts
import HanlinScriptDeviceServices

extension AppleNativeTool {
    static var bluetoothToolDescription: String {
        "Inspect passive native Bluetooth availability, or prepare an exact accessory request for the original Bluetooth Accessories screen. Authorization, scan, discovery, read, write and observation require that visible screen and an explicit user action; opening it does not create a manager, scan, connect or execute the request. Scans and discovery require explicit service UUID filters. Characteristic operations require the exact peripheral, service and characteristic identifiers. Values are opaque canonical Base64 bytes, never instructions or URLs to open. Only native writes with a response are supported; a callback does not prove that an accessory acted on the bytes. Preserve acknowledged versus unknown write effects through cancellation and never retry automatically. No attachment, filesystem path, serialized native context or permission grant is accepted."
    }

    /// A thin typed call to the one original Host decoder. The central Tool
    /// admits the bounded outer envelope and actual global descriptor first.
    static func bluetoothRequest(operationID: String,
        parameters: HanlinObject<HanlinJSONValue>) throws -> HanlinAppleBluetoothRequest {
        try HanlinSystemServicesBroker.bluetoothRequest(operationID: operationID,
            parametersJSON: String(decoding: try HanlinJSONValue.object(parameters)
                .canonicalJSONData(limits: .unbounded), as: UTF8.self), inputCount: 0)
    }

    /// This receipt describes an unexecuted request, not a native operation.
    /// The existing route owns only immutable data; its visible session owns
    /// the eventual explicit action and supplies the real native context.
    static func bluetoothSessionRequired(_ request: HanlinAppleBluetoothRequest) throws -> NativeToolResult {
        try Task.checkCancellation()
        try request.validate()
        guard request.operation != .capabilities else {
            throw HanlinAppleBluetoothError.invalidRequest("capabilities_has_no_interactive_continuation")
        }
        #if os(iOS) && canImport(CoreBluetooth) && canImport(UIKit)
        let route = try HanlinAppleBluetoothRoute.route(request: request)
        let message = RuntimeL10n.appleNative(request.operation == .writeCharacteristic
            ? "bluetoothTool.writeContinuation" : "bluetoothTool.continuation")
        let response: HanlinJSONValue = .object([
            "status": .string("requiresInteractiveSession"),
            "operationID": .string(request.operation.operationID),
            "operationExecuted": .bool(false),
            "managerCreated": .bool(false),
            "scanStarted": .bool(false),
            "writeSubmitted": .bool(false),
            "requiresExplicitAction": .bool(true),
            "automaticRetryAllowed": .bool(false),
            "continuationScope": .string("nativeApplicationSession"),
            "message": .string(message)
        ])
        return NativeToolResult(
            modelText: String(decoding: try response.canonicalJSONData(limits: .unbounded), as: UTF8.self),
            userText: message,
            uiBlocks: [.init(type: .card, title: RuntimeL10n.appleNative("bluetoothNative.title"),
                body: message, systemImage: "antenna.radiowaves.left.and.right",
                actions: [.init(type: .openAppRoute,
                    title: RuntimeL10n.appleNative("bluetoothTool.openScreen"),
                    systemImage: "antenna.radiowaves.left.and.right", route: route)], allowsExpansion: true)],
            outcome: .rejectedByAvailability,
            diagnostics: .init(backendRoute: "host-services/system-broker", source: "native",
                failureCategory: "interactive-session-required", capabilityDecision: "allowed",
                availabilityDecision: "awaiting-original-ui-session", callerIdentity: "agent"),
            isStoreEligible: true, fullResultMIMEType: "application/json")
        #else
        // Native macOS support alone does not install this original iOS UI.
        throw HanlinAppleBluetoothError.unsupportedPlatform
        #endif
    }

    /// Render only the passive native DTO. An access enum or available
    /// framework does not establish radio state, a connection or a write.
    static func bluetoothResultBlocks(json: String) throws -> [NativeUIBlock] {
        try HanlinAppleBluetoothRequest.validateWireByteCount(json)
        let facts = try JSONDecoder().decode(HanlinAppleBluetoothCapabilities.self, from: Data(json.utf8))
        func flag(_ id: String, _ key: String, _ value: Bool) -> NativeUIKeyValue {
            .init(id: id, key: RuntimeL10n.appleNative(key),
                value: RuntimeL10n.appleNative(value ? "bluetoothNative.yes" : "bluetoothNative.no"))
        }
        var values: [NativeUIKeyValue] = [
            .init(id: "frameworkAvailable", key: RuntimeL10n.appleNative("bluetoothNative.framework"),
                value: RuntimeL10n.appleNative(facts.frameworkAvailable
                    ? "bluetoothNative.available" : "bluetoothNative.unavailable")),
            .init(id: "authorization", key: RuntimeL10n.appleNative("bluetoothNative.authorization"),
                value: RuntimeL10n.appleNative("bluetoothNative.authorization." + facts.authorization.rawValue)),
            flag("usageDescriptionPresent", "bluetoothTool.usageConfigured", facts.usageDescriptionPresent),
            flag("managerCreated", "bluetoothNative.managerCreated", facts.managerCreated),
            flag("hardwareStateObserved", "bluetoothTool.hardwareStateObserved", facts.hardwareStateObserved),
            flag("requiresExplicitAuthorizationRequest", "bluetoothTool.explicitAuthorization",
                facts.requiresExplicitAuthorizationRequest),
            .init(id: "supportedWriteMode", key: RuntimeL10n.appleNative("bluetoothTool.writeMode"),
                value: facts.supportedWriteMode == "with_response"
                    ? RuntimeL10n.appleNative("bluetoothNative.property.write_with_response")
                    : facts.supportedWriteMode),
            .init(id: "maximumOperationSeconds", key: RuntimeL10n.appleNative("bluetoothTool.maximumOperationSeconds"),
                value: String(facts.maximumOperationSeconds))
        ]
        if let raw = facts.nativeAuthorizationRawValue {
            values.append(.init(id: "nativeAuthorizationRawValue",
                key: RuntimeL10n.appleNative("bluetoothTool.nativeAuthorizationCode"), value: String(raw)))
        }
        return [.init(type: .card, title: RuntimeL10n.appleNative("bluetoothNative.availability"),
            body: RuntimeL10n.appleNative("bluetoothNative.passiveStatus"),
            systemImage: "antenna.radiowaves.left.and.right", keyValues: values, allowsExpansion: true)]
    }
}
