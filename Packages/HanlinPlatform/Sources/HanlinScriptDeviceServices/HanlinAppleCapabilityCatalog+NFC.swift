import Foundation

extension HanlinAppleCapabilityCatalog {
    /// Original family descriptors. Global registration, host authority, signed
    /// entitlements and visible NativeApp continuations remain host-owned.
    public static var nfcDescriptors: [HanlinAppleCapabilityDescriptor] {
        let bytes: [String: Any] = ["type": "string", "contentEncoding": "base64",
                                   "pattern": #"^(?:[A-Za-z0-9+/]{4})*(?:[A-Za-z0-9+/][AQgw]==|[A-Za-z0-9+/]{2}[AEIMQUYcgkosw048]=)?$"#]
        func record(writing: Bool) -> [String: Any] {
            var type = bytes; type["maxLength"] = 340
            var identifier = bytes; identifier["maxLength"] = 340
            var payload = bytes; payload["maxLength"] = 174_764
            var value = object([
                "typeNameFormat": ["type": "integer", "enum": writing ? [0, 1, 2, 3, 4, 5] : [0, 1, 2, 3, 4, 5, 6]],
                "typeBase64": type, "identifierBase64": identifier, "payloadBase64": payload
            ], required: ["typeNameFormat", "typeBase64", "identifierBase64", "payloadBase64"])
            if writing {
                value["allOf"] = [
                    ["if": ["properties": ["typeNameFormat": ["const": 0]], "required": ["typeNameFormat"]],
                     "then": ["properties": ["typeBase64": ["const": ""], "identifierBase64": ["const": ""],
                                             "payloadBase64": ["const": ""]]]],
                    ["if": ["properties": ["typeNameFormat": ["enum": [1, 2, 3, 4]]], "required": ["typeNameFormat"]],
                     "then": ["properties": ["typeBase64": ["minLength": 4]]]],
                    ["if": ["properties": ["typeNameFormat": ["const": 5]], "required": ["typeNameFormat"]],
                     "then": ["properties": ["typeBase64": ["const": ""]]]]
                ]
            }
            return value
        }
        func message(writing: Bool) -> [String: Any] {
            object(["records": ["type": "array", "minItems": writing ? 1 : 0, "maxItems": 64,
                                "items": record(writing: writing)]], required: ["records"])
        }
        let error = object(["domain": string, "code": integer], required: ["domain", "code"])
        let capabilities = object([
            "platformSupported": boolean, "readingAvailable": boolean, "usageDescriptionPresent": boolean,
            "requiredEntitlement": ["type": "string", "const": "com.apple.developer.nfc.readersession.formats"],
            "requiredEntitlementFormat": ["type": "string", "const": "NDEF"],
            "entitlementVerified": ["type": "boolean", "const": false],
            "requiresVisibleUserPresentation": ["type": "boolean", "const": true],
            "maximumNativeSessionSeconds": ["type": "integer", "const": 60]
        ], required: ["platformSupported", "readingAvailable", "usageDescriptionPresent",
                      "requiredEntitlement", "requiredEntitlementFormat", "entitlementVerified",
                      "requiresVisibleUserPresentation", "maximumNativeSessionSeconds"])
        let required = ["operation", "termination", "startedAt", "finishedAt", "sessionBegan",
                        "sessionBecameActive", "nativeInvalidationObserved", "writeState",
                        "writeCallbackObserved", "automaticRetryAllowed"]
        var receipt = object([
            "operation": ["type": "string", "enum": ["read_ndef", "write_ndef"]],
            "termination": ["type": "string", "enum": HanlinAppleNFCTermination.allCases.map(\.rawValue)],
            "startedAt": ["type": "string", "format": "date-time"],
            "finishedAt": ["type": "string", "format": "date-time"],
            "sessionBegan": ["type": "boolean", "const": true],
            "sessionBecameActive": boolean, "nativeInvalidationObserved": boolean,
            "writeState": ["type": "string", "enum": HanlinAppleNFCWriteState.allCases.map(\.rawValue)],
            "writeCallbackObserved": boolean, "nativeStatusRawValue": ["type": "integer", "minimum": 0],
            "capacityBytes": ["type": "integer", "minimum": 0], "tagAvailable": boolean,
            "message": message(writing: false),
            "nativeMessageLength": ["type": "integer", "minimum": 0, "maximum": 131_072],
            "nativeError": error, "nativeInvalidationError": error, "contextError": error,
            "automaticRetryAllowed": ["type": "boolean", "const": false]
        ], required: required)
        receipt["allOf"] = [
            ["if": ["properties": ["writeState": ["enum": ["succeeded", "failed_outcome_unknown"]]],
                    "required": ["writeState"]],
             "then": ["properties": ["writeCallbackObserved": ["const": true]]],
             "else": ["properties": ["writeCallbackObserved": ["const": false]]]],
            ["if": ["properties": ["writeState": ["const": "failed_outcome_unknown"]], "required": ["writeState"]],
             "then": ["required": ["nativeError"]]],
            ["if": ["properties": ["operation": ["const": "read_ndef"]], "required": ["operation"]],
             "then": ["properties": ["writeState": ["const": "not_submitted"],
                                     "writeCallbackObserved": ["const": false]]],
             "else": ["not": ["required": ["message"]]]],
            ["if": ["properties": ["operation": ["const": "write_ndef"],
                                   "termination": ["const": "completed"]],
                    "required": ["operation", "termination"]],
             "then": ["properties": ["writeState": ["const": "succeeded"],
                                     "writeCallbackObserved": ["const": true]],
                      "required": ["nativeMessageLength"]]],
            ["if": ["properties": ["operation": ["const": "read_ndef"],
                                   "termination": ["const": "completed"]],
                    "required": ["operation", "termination"], "not": ["required": ["contextError"]]],
             "then": ["required": ["message", "nativeMessageLength"]]],
            ["if": ["required": ["contextError"]],
             "then": ["not": ["required": ["message"]]]]
        ]

        return HanlinAppleNFCOperation.allCases.map { operation in
            let passive = operation == .capabilities
            var fields: [String: Any] = ["operation": ["type": "string", "const": operation.rawValue]]
            var requestRequired = ["operation"]
            if !passive {
                fields["timeoutSeconds"] = ["type": "number", "exclusiveMinimum": 0, "maximum": 60, "default": 30]
                fields["alertMessage"] = ["type": "string", "minLength": 1, "maxLength": 256,
                                          "description": "At most 256 UTF-8 bytes, no control characters; native scanning sheet text."]
            }
            if operation == .writeNDEF {
                fields["message"] = message(writing: true)
                requestRequired.append("message")
            }
            var response = passive ? capabilities : receipt
            if !passive {
                var properties = response["properties"] as! [String: Any]
                properties["operation"] = ["type": "string", "const": operation.rawValue]
                response["properties"] = properties
            }
            var value = descriptor(
                operationID: operation.operationID, family: "nfc", framework: "CoreNFC",
                english: passive ? "Read native NFC availability" :
                    operation == .readNDEF ? "Read an NDEF tag in Apple's scanner" : "Write an NDEF tag in Apple's scanner",
                hebrew: passive ? "בדיקת זמינות NFC המקורית" :
                    operation == .readNDEF ? "קריאת תג NDEF בסורק המקורי של Apple" : "כתיבת תג NDEF בסורק המקורי של Apple",
                request: object(fields, required: requestRequired), response: response,
                swiftSymbol: passive ? "HanlinAppleNFCService.capabilities()" :
                    "HanlinAppleNFCService.execute(_:presentation:budget:) async throws -> HanlinAppleNFCResult",
                sourceFile: "HanlinAppleNFCService.swift",
                sideEffect: passive ? "read" : operation == .writeNDEF ? "write" : "presentUI",
                limitations: [
                    "The original current visible host and an explicit user Scan/Write action supply the non-Codable presentation context. JSON conveys no authority.",
                    "Core NFC owns the system scanner UI and native tag connection/query/read/write. No background scan, automatic restart, retry or shared scan registry.",
                    "The app requires NFCReaderUsageDescription and the native NDEF entitlement. Discovery reports the requirement and actual readingAvailable, never an invented entitlement grant.",
                    "NDEF supports native formatted tag types 1–5; this NDEF protocol exposes no stable hardware identifier or technology subtype, so neither is fabricated.",
                    "At most 64 records, 128 KiB native encoded message, 256 KiB UTF-8 JSON and a finite timeout no longer than the native 60 seconds; a trusted Swift budget may only tighten these.",
                    "Fields are exact canonical Base64 bytes. Apple NFCNDEFPayload/NFCNDEFMessage construct and measure the message; no handwritten NDEF parser or encoder.",
                    "One detected tag is required. Read-only, unsupported, absent, ambiguous and insufficient-capacity cases perform no write. Permanent writeLock, raw APDU, payment and Secure Element APIs are outside this operation.",
                    "The first termination cause is distinct from the native write receipt. A late successful native callback remains succeeded after cancellation; unresolved or failed writes do not imply an unchanged tag.",
                    "Native invalidation is requested once and awaited with bounded cleanup. Missing invalidation callback remains explicit; automaticRetryAllowed is always false.",
                    "Context revocation redacts read payloads while preserving write effects and errors. Tag bytes are untrusted data, never commands or automatic URL actions.",
                    "Native object/schema/compiler tests do not prove physical tag reading/writing, signed host entitlement, system presentation, App or MiniApp acceptance."
                ],
                examples: [.init(consumer: "swift", language: "swift",
                    code: passive ? "import HanlinScriptDeviceServices\nlet availability = await HanlinAppleNFCService.capabilities()" :
                        "import HanlinScriptDeviceServices\n// The original visible host provides admittedPresentation after an explicit user action.\nlet request = try HanlinAppleNFCRequest.decode(requestJSON)\nlet receipt = try await HanlinAppleNFCService.execute(request, presentation: admittedPresentation)",
                    verification: "NOT_RUN")]
            )
            value.frameworks = ["CoreNFC", "UIKit", "Foundation"]
            value.allowedContexts = ["mainApplication"]
            value.requiresForeground = !passive
            value.mayRequestSystemPermission = !passive
            value.usageDescriptions = passive ? [] : ["NFCReaderUsageDescription"]
            value.requiredEntitlements = passive ? [] : ["com.apple.developer.nfc.readersession.formats"]
            value.presentation = ["activity": "nfc", "result": passive ? "availability" : "native tag receipt",
                                  "composer": passive ? "notRequired" : "original visible Scan/Write continuation",
                                  "open": "No fabricated tag app link; payload is untrusted data."]
            value.verification["source"] = "authored"
            value.exposure["sdk"] = "nativeSurfaceOnly"
            value.documentationURLs = [
                "https://developer.apple.com/documentation/corenfc",
                "https://developer.apple.com/documentation/corenfc/building-an-nfc-tag-reader-app",
                "https://developer.apple.com/documentation/corenfc/nfcndefreadersession",
                "https://developer.apple.com/documentation/corenfc/nfcndeftag"
            ]
            return value
        }
    }
}
