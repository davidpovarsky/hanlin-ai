import Foundation
import HanlinLocalization
import HanlinPlatformContracts
import HanlinScriptDeviceServices

extension AppleNativeTool {
    static var messageComposeToolDescription: String {
        "Inspect actual native mail and message availability, or prepare a request to review in Apple's original composer. A prepare operation returns an action opening the original Mail and Messages screen; it does not present a composer or send, save or deliver a message. The user must explicitly open the native composer, review recipients/content and choose its native action. Attachment metadata only describes files the user must choose again in that screen; this tool accepts no file handles, paths or serialized authority. Native sent means accepted for submission, never recipient delivery. Do not automatically repeat an interrupted or acknowledged composition."
    }

    static var messageComposeComposer: HanlinComposerConfiguration {
        .init(panels: [.init(id: "message-compose-options",
            title: RuntimeL10n.appleNative("messageComposeTool.settings"), fields: [
                .init(key: "messageSubjectMode", title: RuntimeL10n.appleNative("messageComposeTool.subjectMode"),
                    kind: .choice, defaultValue: .string("model"), options: [
                        .init(id: "model", title: RuntimeL10n.appleNative("messageComposeTool.fromMessage")),
                        .init(id: "replace", title: RuntimeL10n.appleNative("messageComposeTool.replaceSubject")),
                        .init(id: "clear", title: RuntimeL10n.appleNative("messageComposeTool.clearSubject"))
                    ]),
                .init(key: "messageSubject", title: RuntimeL10n.appleNative("messageComposeNative.subject"), kind: .text),
                .init(key: "mailBodyFormat", title: RuntimeL10n.appleNative("messageComposeTool.bodyFormat"),
                    kind: .choice, defaultValue: .string("model"), options: [
                        .init(id: "model", title: RuntimeL10n.appleNative("messageComposeTool.fromMessage")),
                        .init(id: "plain", title: RuntimeL10n.appleNative("messageComposeTool.plainText")),
                        .init(id: "html", title: RuntimeL10n.appleNative("messageComposeTool.html"))
                    ])
            ])])
    }

    static func applyMessageComposeComposer(configuration: HanlinObject<HanlinJSONValue>,
        operationID: String, parameters: inout HanlinObject<HanlinJSONValue>) throws {
        guard operationID == "message_compose.prepare_mail" ||
                operationID == "message_compose.prepare_message" else { return }
        if let mode = configuration["messageSubjectMode"], mode != .string("model") {
            switch mode {
            case .string("clear"): parameters["subject"] = .string("")
            case .string("replace"):
                guard case let .string(subject)? = configuration["messageSubject"] else {
                    throw HanlinHostServiceError.invalidRequest("Supply a subject for the explicit subject override.")
                }
                parameters["subject"] = .string(subject)
            default: throw HanlinHostServiceError.invalidRequest("Unsupported composition subject option.")
            }
        }
        if operationID == "message_compose.prepare_mail",
           let format = configuration["mailBodyFormat"], format != .string("model") {
            guard format == .string("plain") || format == .string("html") else {
                throw HanlinHostServiceError.invalidRequest("Unsupported mail body format.")
            }
            parameters["isHTML"] = .bool(format == .string("html"))
        }
    }

    static func messageComposeRequest(operationID: String,
        parameters: HanlinObject<HanlinJSONValue>) throws -> HanlinAppleMessageComposeRequest {
        try HanlinAppleMessageComposeHostRequest.decode(operationID: operationID,
            parametersJSON: String(decoding: try HanlinJSONValue.object(parameters)
                .canonicalJSONData(limits: .unbounded), as: UTF8.self))
    }

    static func messageComposeSessionRequired(_ request: HanlinAppleMessageComposeRequest) throws -> NativeToolResult {
        try request.validate()
        let route = try HanlinAppleMessageComposeRoute.route(request: request)
        let message = RuntimeL10n.appleNative("messageComposeTool.continuation")
        let response: HanlinJSONValue = .object([
            "status": .string("requiresInteractiveSession"),
            "operationID": .string(request.operation.operationID),
            "operationExecuted": .bool(false),
            "submissionOccurred": .bool(false),
            "continuationScope": .string("nativeApplicationSession"),
            "message": .string(message)
        ])
        return NativeToolResult(modelText: String(decoding: try response.canonicalJSONData(limits: .unbounded), as: UTF8.self),
            userText: message,
            uiBlocks: [.init(type: .card, title: RuntimeL10n.appleNative("messageComposeNative.title"),
                body: message, systemImage: "envelope",
                actions: [.init(type: .openAppRoute,
                    title: RuntimeL10n.appleNative("messageComposeTool.openScreen"),
                    systemImage: "envelope", route: route)], allowsExpansion: true)],
            outcome: .rejectedByAvailability,
            diagnostics: .init(backendRoute: "host-services/system-broker", source: "native",
                failureCategory: "interactive-session-required", capabilityDecision: "allowed",
                availabilityDecision: "awaiting-original-ui-session", callerIdentity: "agent"),
            isStoreEligible: true, fullResultMIMEType: "application/json")
    }

    static func messageComposeResultBlocks(json: String) throws -> [NativeUIBlock] {
        let availability = try JSONDecoder().decode(HanlinAppleMessageComposeCapabilities.self, from: Data(json.utf8))
        func row(_ key: String, _ titleKey: String, _ available: Bool) -> NativeUIKeyValue {
            .init(id: key, key: RuntimeL10n.appleNative(titleKey),
                value: RuntimeL10n.appleNative(available ? "messageComposeNative.available" : "messageComposeNative.unavailable"))
        }
        return [.init(type: .card, title: RuntimeL10n.appleNative("messageComposeNative.availability"),
            body: RuntimeL10n.appleNative("messageComposeNative.userActionHint"), systemImage: "envelope",
            keyValues: [
                row("mail", "messageComposeNative.mail", availability.canSendMail),
                row("text", "messageComposeNative.message", availability.canSendText),
                row("subject", "messageComposeNative.subject", availability.canSendSubject),
                row("attachments", "messageComposeTool.attachments", availability.canSendAttachments)
            ], allowsExpansion: true)]
    }
}
