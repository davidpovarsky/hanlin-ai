import Foundation
import HanlinLocalization
import HanlinPlatformContracts
import HanlinScriptDeviceServices

extension AppleNativeTool {
    static var accessorySetupToolDescription: String {
        "The same Bluetooth screen also presents AccessorySetupKit setup for genuine products configured by the original app host. Read accessory_setup.capabilities for actual configuration facts; passive discovery creates no native session and does not observe radio availability. Active accessory_setup operations prepare an unexecuted request for explicit review in that visible screen. show_picker requires logical profile IDs returned by the actual trusted configuration; rename_accessory and remove_accessory require one exact returned native Bluetooth UUID. JSON cannot supply product images, discovery identities, Bundle declarations, a new name or authority. Apple's system UI performs picker and rename; no automatic pairing, connection or retry. A native acknowledgement, picker dismissal and accessory authorization are distinct facts. An unconfigured or unavailable host cannot perform the request."
    }

    static func accessorySetupRequest(operationID: String,
        parameters: HanlinObject<HanlinJSONValue>) throws -> HanlinAppleAccessorySetupRequest {
        try HanlinSystemServicesBroker.accessorySetupRequest(operationID: operationID,
            parametersJSON: String(decoding: try HanlinJSONValue.object(parameters)
                .canonicalJSONData(limits: .unbounded), as: UTF8.self), inputCount: 0)
    }

    /// This is only an immutable request for the original NativeApp. Opening
    /// the route does not construct a session or submit a native action.
    static func accessorySetupSessionRequired(
        _ request: HanlinAppleAccessorySetupRequest
    ) throws -> NativeToolResult {
        try Task.checkCancellation()
        try request.validate()
        guard request.operation != .capabilities else {
            throw HanlinAppleAccessorySetupError.invalidRequest("capabilities_has_no_interactive_continuation")
        }
        #if os(iOS) && !targetEnvironment(macCatalyst) && canImport(AccessorySetupKit) && canImport(UIKit)
        let route = try HanlinAppleBluetoothRoute.accessorySetupRoute(request: request)
        let message = RuntimeL10n.appleNative("accessorySetupTool.continuation")
        let response: HanlinJSONValue = .object([
            "status": .string("requiresInteractiveSession"),
            "operationID": .string(request.operation.operationID),
            "operationExecuted": .bool(false),
            "sessionCreated": .bool(false),
            "actionSubmitted": .bool(false),
            "requiresExplicitAction": .bool(true),
            "automaticRetryAllowed": .bool(false),
            "continuationScope": .string("nativeApplicationSession"),
            "message": .string(message)
        ])
        return NativeToolResult(
            modelText: String(decoding: try response.canonicalJSONData(limits: .unbounded), as: UTF8.self),
            userText: message,
            uiBlocks: [.init(type: .card, title: RuntimeL10n.appleNative("accessorySetupTool.title"),
                body: message, systemImage: "antenna.radiowaves.left.and.right",
                actions: [.init(type: .openAppRoute,
                    title: RuntimeL10n.appleNative("accessorySetupTool.openScreen"),
                    systemImage: "antenna.radiowaves.left.and.right", route: route)], allowsExpansion: true)],
            outcome: .rejectedByAvailability,
            diagnostics: .init(backendRoute: "host-services/system-broker", source: "native",
                failureCategory: "interactive-session-required", capabilityDecision: "awaiting-original-ui-authority",
                availabilityDecision: "awaiting-original-ui-session", callerIdentity: "agent"),
            isStoreEligible: true, fullResultMIMEType: "application/json")
        #else
        throw HanlinAppleAccessorySetupError.unsupportedPlatform
        #endif
    }

    /// Only actual passive native facts reach this renderer. A configured
    /// product list is not proof that an accessory was selected or connected.
    static func accessorySetupResultBlocks(json: String) throws -> [NativeUIBlock] {
        // This is the original Host's native response, not a caller request.
        // JSON escaping may legitimately exceed admitted raw profile text and
        // request wire bytes. Preserve the complete native capability result.
        let facts = try JSONDecoder().decode(HanlinAppleAccessorySetupCapabilities.self, from: Data(json.utf8))
        func flag(_ id: String, _ key: String, _ value: Bool) -> NativeUIKeyValue {
            .init(id: id, key: RuntimeL10n.appleNative(key),
                value: RuntimeL10n.appleNative(value ? "bluetoothNative.yes" : "bluetoothNative.no"))
        }
        let bodyKey: String
        if !facts.configurationProvided { bodyKey = "accessorySetupTool.unconfigured" }
        else if !facts.configurationValid { bodyKey = "accessorySetupTool.invalidConfiguration" }
        else if !facts.platformSupported { bodyKey = "accessorySetupTool.physicalDeviceRequired" }
        else { bodyKey = "accessorySetupTool.configured" }
        let values: [NativeUIKeyValue] = [
            flag("platformSupported", "accessorySetupTool.platformSupported", facts.platformSupported),
            flag("configurationProvided", "accessorySetupTool.configurationProvided", facts.configurationProvided),
            flag("configurationValid", "accessorySetupTool.configurationValid", facts.configurationValid),
            .init(id: "configuredProfileCount", key: RuntimeL10n.appleNative("accessorySetupTool.profileCount"),
                value: String(facts.configuredProfileCount)),
            flag("nativeSessionCreated", "accessorySetupTool.sessionCreated", facts.nativeSessionCreated),
            flag("hardwareSupportObserved", "accessorySetupTool.hardwareObserved", facts.hardwareSupportObserved)
        ]
        let profiles = facts.configuredProfiles.map {
            NativeUIListItem(id: $0.id, title: $0.displayName, subtitle: $0.id)
        }
        return [.init(type: .card, title: RuntimeL10n.appleNative("accessorySetupTool.title"),
            body: RuntimeL10n.appleNative(bodyKey), systemImage: "antenna.radiowaves.left.and.right",
            items: profiles, keyValues: values, compactItemLimit: 4, allowsExpansion: true)]
    }
}
