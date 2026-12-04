import Foundation

extension HanlinAppleCapabilityCatalog {
    /// The root catalog registers these original native operations. Discovery is
    /// passive; preparation still requires the active visible host continuation.
    public static var messageComposeDescriptors: [HanlinAppleCapabilityDescriptor] {
        let attachment = object([
            "inputIndex": ["type": "integer", "minimum": 0,
                           "maximum": HanlinAppleMessageComposeRequest.maximumAttachments - 1],
            "fileName": ["type": "string", "minLength": 1, "maxLength": 255],
            "typeIdentifier": ["type": "string", "minLength": 1, "maxLength": 255],
            "mimeType": ["type": "string", "maxLength": 255]
        ], required: ["inputIndex", "fileName", "typeIdentifier"])
        let addresses: [String: Any] = [
            "type": "array", "maxItems": HanlinAppleMessageComposeRequest.maximumRecipients,
            "items": ["type": "string", "minLength": 1,
                      "description": "Bounded to 1024 UTF-8 bytes; native composer validates the recipient."]
        ]
        let fields: [String: Any] = [
            "recipients": addresses, "ccRecipients": addresses, "bccRecipients": addresses,
            "subject": ["type": "string", "description": "At most 1024 UTF-8 bytes, without control characters."],
            "body": ["type": "string", "description": "At most 262144 UTF-8 bytes; plain text unless isHTML is true for mail."],
            "isHTML": boolean, "preferredSendingEmailAddress": string,
            "attachments": ["type": "array", "items": attachment,
                            "maxItems": HanlinAppleMessageComposeRequest.maximumAttachments]
        ]
        let capabilities = object([
            "canSendMail": boolean, "canSendText": boolean, "canSendSubject": boolean,
            "canSendAttachments": boolean, "requiresVisibleUserPresentation": ["const": true, "type": "boolean"]
        ], required: ["canSendMail", "canSendText", "canSendSubject", "canSendAttachments",
                      "requiresVisibleUserPresentation"])
        let receipt = object([
            "channel": ["type": "string", "enum": ["mail", "message"]],
            "status": ["type": "string", "enum": HanlinAppleMessageComposeStatus.allCases.map(\.rawValue)],
            "source": ["type": "string", "enum": ["preparation", "nativeDelegate", "hostLifecycle"]],
            "errorDomain": string, "errorCode": integer,
            "recipientDeliveryConfirmed": ["const": false, "type": "boolean"],
            "automaticRetryAllowed": ["const": false, "type": "boolean"]
        ], required: ["channel", "status", "source", "recipientDeliveryConfirmed", "automaticRetryAllowed"])
        return HanlinAppleMessageComposeOperation.allCases.map { operation in
            let passive = operation == .capabilities
            var request = fields.filter { operation.requestKeys.contains($0.key) }
            request["operation"] = ["type": "string", "const": operation.rawValue]
            var entry = descriptor(
                operationID: operation.operationID, family: "message_compose", framework: "MessageUI",
                english: passive ? "Read native mail and message composer availability"
                    : operation == .prepareMail ? "Prepare email in Apple's native composer"
                    : "Prepare a message in Apple's native composer",
                hebrew: passive ? "בדיקת זמינות חלונות הדואר וההודעות המקוריים"
                    : operation == .prepareMail ? "הכנת דואר בממשק המקורי של Apple"
                    : "הכנת הודעה בממשק המקורי של Apple",
                request: object(request, required: ["operation"]),
                response: passive ? capabilities : receipt,
                swiftSymbol: passive
                    ? "HanlinAppleMessageComposeService.capabilities()"
                    : "HanlinAppleMessageComposeService.prepare(_:authorizedInputs:) async throws -> HanlinAppleMessageComposePresentation",
                sourceFile: "HanlinAppleMessageComposeService.swift",
                sideEffect: passive ? "read" : "presentUI",
                limitations: [
                    "Only passive availability is automatic. The original visible NativeApp session and an explicit user action open the native composer.",
                    "There is no programmatic Send, background submission, inbox access or message-history access.",
                    "Native sent means accepted/queued for submission. Recipient delivery is never confirmed by MessageUI.",
                    "Native cancelled/saved/sent/failed remain distinct. Host closure before a native result is interrupted with unknown submission outcome; never automatically retry.",
                    "Attachments name already authorized input indices, never filesystem paths. At most 16 attachments, 10 MiB each and 25 MiB total, using the original coordinated resource reader.",
                    "The current host must authorize file resources. Serialized routes contain neither access grants nor file bytes; native file selection re-establishes the current user's attachment choice.",
                    "Mail configuration, SMS capability, subjects and attachment types are checked against the actual system. Unsupported requested features fail before presentation; they are not silently discarded.",
                    "A maximum of 100 recipients applies across To/Cc/Bcc. Native mail editing may append the user's configured signature.",
                    "Live account, native composer UI, original App and recipient delivery acceptance are not implied by source or component tests."
                ],
                examples: [.init(consumer: "swift", language: "swift",
                    code: passive
                        ? "import HanlinScriptDeviceServices\nlet availability = await HanlinAppleMessageComposeService.capabilities()"
                        : "import HanlinScriptDeviceServices\nlet request = try HanlinAppleMessageComposeRequest(operation: ." +
                            (operation == .prepareMail ? "prepareMail" : "prepareMessage") +
                            ", body: \"Review in the native composer\")\n// Present only from the original active UI after an explicit user action.\nlet presentation = try await HanlinAppleMessageComposeService.prepare(request, authorizedInputs: [])",
                    verification: "NOT_RUN")]
            )
            entry.frameworks = ["MessageUI", "UIKit", "UniformTypeIdentifiers", "Foundation"]
            entry.allowedContexts = passive ? ["mainApplication", "appIntent", "backgroundTask"] : ["mainApplication"]
            entry.requiresForeground = !passive
            entry.presentation = ["activity": "messageCompose", "result": passive ? "availability" : "native composition receipt",
                                  "composer": passive ? "notRequired" : "original Apple mail/message composer",
                                  "open": passive ? "notApplicable" : "explicit native continuation; no automatic send"]
            entry.verification["source"] = "authored"
            entry.exposure["sdk"] = "nativeSurfaceOnly"
            entry.documentationURLs = [
                "https://developer.apple.com/documentation/messageui/mfmailcomposeviewcontroller",
                "https://developer.apple.com/documentation/messageui/mfmessagecomposeviewcontroller",
                "https://developer.apple.com/documentation/messageui/mfmailcomposeresult"
            ]
            return entry
        }
    }
}
