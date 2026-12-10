import Foundation

extension HanlinAppleCapabilityCatalog {
    static var shazamOperations: [HanlinAppleCapabilityDescriptor] {
        let encoded: [String: Any] = ["type": "string", "minLength": 1, "contentEncoding": "base64"]
        let signature = object(["dataBase64": encoded, "durationSeconds": ["type": "number", "minimum": 0]],
                               required: ["dataBase64", "durationSeconds"])
        let catalog = object([
            "source": ["type": "string", "enum": ["shazam", "custom"]],
            "minimumQueryDurationSeconds": number, "maximumQueryDurationSeconds": number
        ], required: ["source", "minimumQueryDurationSeconds", "maximumQueryDurationSeconds"])
        let reference = object([
            "identifier": ["type": "string", "minLength": 1], "signatureBase64": encoded,
            "title": string, "subtitle": string, "artist": string
        ], required: ["identifier", "signatureBase64"])
        let item = object([
            "customIdentifier": string, "shazamID": string, "appleMusicID": string,
            "title": string, "subtitle": string, "artist": string,
            "genres": ["type": "array", "items": string], "isrc": string, "explicitContent": boolean,
            "webURL": string, "appleMusicURL": string, "artworkURL": string, "videoURL": string,
            "matchOffsetSeconds": number, "predictedCurrentMatchOffsetSeconds": number,
            "frequencySkew": number, "confidence": ["type": "number", "minimum": 0, "maximum": 1]
        ], required: ["genres", "explicitContent", "matchOffsetSeconds", "predictedCurrentMatchOffsetSeconds", "frequencySkew", "confidence"])
        let match = object([
            "status": ["type": "string", "enum": ["match", "no_match"]], "queryDurationSeconds": number,
            "catalog": catalog, "items": ["type": "array", "items": item]
        ], required: ["status", "queryDurationSeconds", "catalog", "items"])
        let response = object([
            "operation": string, "signature": signature, "slices": ["type": "array", "items": signature],
            "catalogInfo": catalog, "customCatalogBase64": encoded, "match": match,
            "warnings": ["type": "array", "items": string]
        ], required: ["operation", "slices", "warnings"])
        let properties: [String: Any] = [
            "audioBase64": encoded, "signatureBase64": encoded,
            "catalog": ["type": "string", "enum": ["shazam", "custom"],
                "description": "Required explicit choice. shazam sends the signature to Apple's catalog and needs the registered ShazamKit App Service; custom matches only the supplied native catalog."],
            "customCatalogBase64": encoded,
            "references": ["type": "array", "minItems": 1, "items": reference],
            "startSeconds": ["type": "number", "minimum": 0],
            "durationSeconds": ["type": "number", "exclusiveMinimum": 0],
            "strideSeconds": ["type": "number", "exclusiveMinimum": 0],
            "maximumSlices": ["type": "integer", "minimum": 1],
            "timeoutSeconds": ["type": "number", "exclusiveMinimum": 0,
                "exclusiveMaximum": Double(Int64.max),
                "description": "Optional caller-selected match deadline. This service imposes no default duration or concurrency quota."]
        ]
        let titles: [HanlinShazamOperation: (String, String)] = [
            .generateSignature: ("Generate a Shazam signature from authorized audio", "יצירת חתימת Shazam משמע מורשה"),
            .signatureInfo: ("Inspect a native Shazam signature", "בדיקת חתימת Shazam מקורית"),
            .sliceSignature: ("Slice a Shazam signature into native query segments", "חלוקת חתימת Shazam למקטעי שאילתה"),
            .catalogInfo: ("Inspect native Shazam catalog query constraints", "בדיקת מגבלות השאילתה המקוריות של Shazam"),
            .createCatalog: ("Create a native custom audio catalog", "יצירת קטלוג שמע אישי מקורי"),
            .matchSignature: ("Recognize a supplied audio signature", "זיהוי חתימת שמע שסופקה"),
            .matchAudio: ("Recognize an authorized audio recording", "זיהוי הקלטת שמע מורשית")
        ]
        return HanlinShazamOperation.allCases.map { operation in
            var selected = properties.filter { operation.requestKeys.contains($0.key) }
            selected["operation"] = ["type": "string", "const": operation.rawValue]
            var required = ["operation"]
            if [.signatureInfo, .sliceSignature, .matchSignature].contains(operation) { required.append("signatureBase64") }
            if operation.matchesAudio || operation == .catalogInfo { required.append("catalog") }
            if operation == .createCatalog { required.append("references") }
            if operation == .sliceSignature { required += ["startSeconds", "durationSeconds"] }
            var request = object(selected, required: required)
            if operation.matchesAudio || operation == .catalogInfo {
                request["if"] = [
                    "properties": ["catalog": ["const": "custom"]],
                    "required": ["catalog"]
                ]
                request["then"] = ["required": ["customCatalogBase64"]]
                request["else"] = ["not": ["required": ["customCatalogBase64"]]]
            }
            let title = titles[operation]!
            var entry = descriptor(operationID: "shazam." + operation.rawValue, family: "shazam", framework: "ShazamKit",
                english: title.0, hebrew: title.1, request: request, response: response,
                swiftSymbol: "HanlinAppleShazamService.execute(_: HanlinShazamRequest, input: HanlinAppleResourceInput?) async throws -> HanlinShazamResult",
                sourceFile: "HanlinAppleShazamService.swift", sideEffect: "read",
                limitations: [
                    "One original ShazamKit implementation. The service does not create microphone, capture, playback, model, or artifact-store infrastructure.",
                    "Audio is exactly one inline value or a resource already authorized by the original host. Arbitrary paths and remote media URLs are not accepted; native AVAsset reference restrictions forbid external references.",
                    "Shazam matching must explicitly select catalog:shazam. It sends a native signature to Apple and requires the registered ShazamKit App Service. Custom catalogs are caller-supplied opaque native data and do not require Shazam service entitlement.",
                    "No entitlement value or account readiness is inferred. Built-in, SDK, runtime and UI exposure must be supplied by the original host owner and verified separately.",
                    "Native query minimum/maximum durations are reported and enforced. Full-length signatures can be sliced through Apple's native SHSignature API; there is no silent crop, guessed match or synthesized confidence.",
                    "Signature duration is Apple's value and may exclude silence. It is not presented as the exact input asset duration.",
                    "Task cancellation prevents starting a new operation and drops results after cancellation. During async signature generation, snapshots remain alive until native generation completes because Apple exposes no cancel method for that generator.",
                    "For supplied-signature matching, SHSession has no public cancel method. A call-owned delegate supports prompt caller cancellation/deadline, detaches callbacks and disposes the session exactly once; already-submitted server work cannot be recalled.",
                    "No microphone or Music library permission is requested by discovery, signature generation or matching. Optional deadlines and result limits belong to the caller."
                ])
            entry.frameworks = ["ShazamKit", "AVFoundation"]
            entry.allowedContexts = ["mainApplication", "appIntent", "backgroundTask"]
            entry.presentation = [
                "activity": "actual signature-generation/matching lifetime and cancellation; no invented percentage",
                "result": "native matching metadata, identity, offset, frequency skew and confidence; explicit no-match outcome",
                "composer": "authorized audio or signature; explicit local/Shazam catalog; optional query slicing and deadline",
                "open": "Only webURL/appleMusicURL returned by ShazamKit; custom identifiers are not Apple Music or Shazam IDs."
            ]
            entry.documentationURLs = [
                "https://developer.apple.com/documentation/shazamkit/shsession",
                "https://developer.apple.com/documentation/shazamkit/shsignaturegenerator",
                "https://developer.apple.com/documentation/shazamkit/shcustomcatalog",
                "https://developer.apple.com/help/account/configure-app-services/shazamkit"
            ]
            entry.errorSemantics = [
                "Unknown/irrelevant fields, explicit nulls, duplicate custom identities, invalid base64 and ambiguous inputs fail before native processing.",
                "Native signature/catalog/audio validation and matching errors retain their original NSError domain, code and description.",
                "A genuine no-match callback returns status:no_match with an empty item list. It does not become an error or a guessed result.",
                "Cancellation throws CancellationError; an explicit match deadline throws HanlinAppleShazamError.timedOut. Neither is reported as a successful no-match.",
                "Custom catalog creation returns opaque data without writing user files. The original host registers exported artifacts when requested."
            ]
            var example = "var request = HanlinShazamRequest(operation: ." + String(describing: operation) + ")\n"
            switch operation {
            case .generateSignature:
                example += "let result = try await HanlinAppleShazamService().execute(request, input: .fileURL(authorizedAudioURL))"
            case .matchAudio:
                example += "request.catalog = .custom\nrequest.customCatalogBase64 = authorizedCatalogData.base64EncodedString()\n"
                example += "let result = try await HanlinAppleShazamService().execute(request, input: .fileURL(authorizedAudioURL))"
            case .signatureInfo:
                example += "request.signatureBase64 = signatureData.base64EncodedString()\nlet result = try await HanlinAppleShazamService().execute(request)"
            case .sliceSignature:
                example += "request.signatureBase64 = signatureData.base64EncodedString()\nrequest.startSeconds = 0\nrequest.durationSeconds = 5\nlet result = try await HanlinAppleShazamService().execute(request)"
            case .catalogInfo:
                example += "request.catalog = .shazam\nlet result = try await HanlinAppleShazamService().execute(request)"
            case .createCatalog:
                example += "request.references = [.init(identifier: \"clip-1\", signatureBase64: signatureData.base64EncodedString(), title: \"My clip\")]\nlet result = try await HanlinAppleShazamService().execute(request)"
            case .matchSignature:
                example += "request.catalog = .custom\nrequest.customCatalogBase64 = authorizedCatalogData.base64EncodedString()\nrequest.signatureBase64 = signatureData.base64EncodedString()\nlet result = try await HanlinAppleShazamService().execute(request)"
            }
            entry.examples = [.init(consumer: "swift", language: "swift", code: example,
                                    verification: "sourceReviewed; nativeExecutionNOT_RUN")]
            return entry
        }
    }
}
