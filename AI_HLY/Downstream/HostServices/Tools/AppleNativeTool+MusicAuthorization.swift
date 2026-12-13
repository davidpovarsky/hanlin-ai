import Foundation
import HanlinLocalization
import HanlinPlatformContracts
import HanlinScriptDeviceServices

extension AppleNativeTool {
    /// This is a navigation result, never an authorization acknowledgment.
    /// The native application creates its own original, visible host session.
    static func musicAuthorizationSessionRequired(operationID: String,
        parameters: HanlinObject<HanlinJSONValue>) throws -> NativeToolResult {
        guard operationID == "music.request_authorization" else {
            throw HanlinHostServiceError.invalidRequest("Unknown native music authorization operation.")
        }
        var effective = parameters
        if let supplied = effective["operation"], supplied != .string("request_authorization") {
            throw HanlinHostServiceError.invalidRequest("Music operationID and operation parameter disagree.")
        }
        effective["operation"] = .string("request_authorization")
        let request = try HanlinMusicRequest.decode(String(decoding:
            try HanlinJSONValue.object(effective).canonicalJSONData(limits: .unbounded), as: UTF8.self))
        guard request.operation == .requestAuthorization else {
            throw HanlinHostServiceError.invalidRequest("An explicit music authorization request is required.")
        }
        try Task.checkCancellation()
        let message = RuntimeL10n.appleNative("Open native Apple Music to review access and choose whether to allow it. No permission request has started.")
        let response: HanlinJSONValue = .object([
            "status": .string("requiresInteractiveSession"),
            "operationID": .string(operationID),
            "operationExecuted": .bool(false),
            "continuationScope": .string("nativeApplicationSession"),
            "message": .string(message)
        ])
        return NativeToolResult(
            modelText: String(decoding: try response.canonicalJSONData(limits: .unbounded), as: UTF8.self),
            userText: message,
            uiBlocks: [.init(type: .card, title: RuntimeL10n.appleNative("Apple Music"),
                body: message, systemImage: "music.note",
                actions: [.init(type: .openAppRoute, title: RuntimeL10n.appleNative("Open native Apple Music"),
                    systemImage: "music.note", route: HanlinAppleMusicRoute.route())],
                allowsExpansion: true)],
            outcome: .rejectedByAvailability,
            diagnostics: .init(backendRoute: "host-services/system-broker", source: "native",
                failureCategory: "interactive-session-required",
                capabilityDecision: "no-music-authorization-requested",
                availabilityDecision: "awaiting-original-ui-session", callerIdentity: "agent"),
            isStoreEligible: true, fullResultMIMEType: "application/json")
    }
}
