import Foundation

extension HanlinAppleCapabilityCatalog {
    static var dataDetectionOperations: [HanlinAppleCapabilityDescriptor] {
        let kind: [String: Any] = ["type": "string", "enum": HanlinDataDetectionType.allCases.map(\.rawValue)]
        let kinds: [String: Any] = ["type": "array", "minItems": 1, "maxItems": 5,
            "uniqueItems": true, "items": kind]
        let nonnegative: [String: Any] = ["type": "integer", "minimum": 0]
        let range = object(["location": nonnegative, "length": nonnegative], required: ["location", "length"])
        let match = object([
            "type": kind, "rangeUTF16": range, "text": string,
            "url": ["type": "string", "format": "uri",
                "description": "The actual NSDataDetector URL value, without navigation, fetching or normalization by Hanlin."],
            "date": ["type": "string", "format": "date-time",
                "description": "The original native Date through the shared temporal DTO codec; no caller locale/reference-date override is available."],
            "timeZoneIdentifier": string, "durationSeconds": number, "phoneNumber": string,
            "components": ["type": "object", "additionalProperties": string]
        ], required: ["type", "rangeUTF16", "text"])
        let capability = object([
            "checkingTypes": kinds, "rangeEncoding": ["type": "string", "const": "utf16"],
            "maximumTextUTF16Count": integer, "maximumTextUTF8Count": integer,
            "maximumRequestBytes": integer, "maximumMatchLimit": integer,
            "minimumOutputBytes": integer, "maximumOutputBytes": integer,
            "supportsLocaleOverride": boolean, "supportsReferenceDateOverride": boolean,
            "opensDetectedValues": boolean
        ], required: ["checkingTypes", "rangeEncoding", "maximumTextUTF16Count", "maximumTextUTF8Count",
            "maximumRequestBytes", "maximumMatchLimit", "minimumOutputBytes", "maximumOutputBytes",
            "supportsLocaleOverride", "supportsReferenceDateOverride", "opensDetectedValues"])

        return HanlinDataDetectionOperation.allCases.map { operation in
            var properties: [String: Any] = ["operation": ["type": "string", "const": operation.rawValue]]
            var required = ["operation"]
            var output: [String: Any] = ["operation": ["type": "string", "const": operation.rawValue],
                "matches": ["type": "array", "items": match]]
            var outputRequired = ["operation", "matches"]
            if operation == .detect {
                properties.merge([
                    "text": ["type": "string", "maxLength": HanlinDataDetectionRequest.maximumTextUTF16Count,
                        "description": "Caller-supplied natural-language text; empty text is valid. At most65536 UTF-16 code units and131072 UTF-8 bytes. This is not a machine-format parser."],
                    "types": kinds, "rangeUTF16": range,
                    "offset": ["type": "integer", "minimum": 0, "default": 0,
                        "description": "Number of native matches to skip inside the selected UTF-16 range, not a text offset."],
                    "limit": ["type": "integer", "minimum": 1,
                        "maximum": HanlinDataDetectionRequest.maximumMatchLimit, "default": 100],
                    "maximumResultBytes": ["type": "integer", "minimum": HanlinDataDetectionRequest.minimumOutputBytes,
                        "maximum": HanlinDataDetectionRequest.maximumOutputBytes, "default": 262_144]
                ]) { _, value in value }
                required.append("text")
                output.merge([
                    "inputUTF16Length": nonnegative, "searchedRangeUTF16": range, "checkingTypes": kinds,
                    "offset": nonnegative, "limit": integer, "maximumResultBytes": integer, "hasMore": boolean,
                    "nextOffset": nonnegative, "stopReason": ["type": "string", "enum": ["match_limit", "output_bytes"]]
                ]) { _, value in value }
                outputRequired += ["inputUTF16Length", "searchedRangeUTF16", "checkingTypes", "offset", "limit",
                    "maximumResultBytes", "hasMore"]
            } else {
                output["capabilities"] = capability
                outputRequired.append("capabilities")
            }
            var entry = descriptor(operationID: "dataDetection." + operation.rawValue, family: "dataDetection",
                framework: "Foundation",
                english: operation == .detect ? "Detect native dates, addresses, links, phone and transit information" : "Inspect native data detection capabilities",
                hebrew: operation == .detect ? "זיהוי מקורי של תאריכים, כתובות, קישורים, טלפון ופרטי טיסה" : "בדיקת יכולות זיהוי נתונים מקוריות",
                request: object(properties, required: required), response: object(output, required: outputRequired),
                swiftSymbol: "HanlinAppleDataDetectionService.execute(_: HanlinDataDetectionRequest) async throws -> HanlinDataDetectionResult",
                sourceFile: "HanlinAppleDataDetectionService.swift", sideEffect: "read",
                limitations: [
                    "Only Foundation NSDataDetector's five public checking types are exposed. There is no custom parser, downloaded model, text rewrite, URL opening, network fetch, calendar creation, contact access or phone call.",
                    "Native ranges are UTF-16 positions in the unchanged original text, including mixed RTL/LTR, combining characters and emoji. The original HanlinNaturalLanguageRange validates requested boundaries; byte, scalar and grapheme counts are not substituted for UTF-16 offsets.",
                    "Apple chooses recognition rules and the environment used for ambiguous or relative dates. This API offers no public locale, time-zone or reference-date configuration. Unsupported language patterns can yield no matches; an empty finding is not an unavailable API or fabricated answer.",
                    "Actual native Date, optional time-zone identifier, date duration including zero, URL, phone and raw address/transit components are preserved. Missing fields remain absent. The original shared temporal DTO codec preserves the represented Date precision; the detector may itself return a coarser value.",
                    "The request is bounded before JSON allocation to524288 UTF-8 bytes; text is bounded to65536 UTF-16 units and131072 UTF-8 bytes. A page has at most1000 matches and a configured serialized result bound of1024...1048576 bytes.",
                    "Offset skips native matches within the requested range. A limit or output-budget stop records an actually observed extra match, hasMore and the next unreturned offset, but no total native count. Byte accounting conservatively reserves stop metadata; it does not promise optimal packing. If the first remaining match cannot fit, nextOffset is unchanged and the caller must increase its budget or narrow the request.",
                    "A fresh actor owns each synchronous native detector invocation away from the UI actor. Cancellation is checked before and after native construction and during native progress/match callbacks. Foundation supplies no API to forcibly interrupt a constructor or a synchronous interval without a callback; cancellation is acknowledged when it returns.",
                    "The native service and no-resource Host decoder are separate from root-owned global registration, built-in cards/Composer and runtime consumers. Source, Apple compile, actual native fixtures and App/device acceptance remain separately qualified."
                ])
            entry.frameworks = ["Foundation"]
            entry.allowedContexts = ["mainApplication", "backgroundTask"]
            entry.presentation = ["activity": "Native text data detection", "result": "Actual native values and original UTF-16 ranges",
                "composer": "Caller text, selected checking types and optional original text range",
                "open": "Not performed by this service. Any later action requires the original Host's separate authorization."]
            entry.errorSemantics = ["Unknown/null/irrelevant fields, unsupported types, invalid UTF-16 ranges and invalid limits fail admission.",
                "Native errors and cancellation remain errors; empty native findings remain valid empty arrays.",
                "Partial pages are explicit; no complete-result or total-count claim follows a budget stop."]
            entry.documentationURLs = ["https://developer.apple.com/documentation/foundation/nsdatadetector",
                "https://developer.apple.com/documentation/foundation/nstextcheckingresult"]
            entry.examples = [.init(consumer: "swift", language: "swift",
                code: operation == .detect
                    ? "let request = try HanlinDataDetectionRequest.decode(#\"{\"operation\":\"detect\",\"text\":\"שלום https://example.com/\",\"types\":[\"link\"]}\"#)\nlet result = try await HanlinAppleDataDetectionService().execute(request)"
                    : "let result = try await HanlinAppleDataDetectionService().execute(.init(operation: .capabilities))",
                verification: "sourceReviewed;nativeAcceptanceRecordedSeparately;hostConsumersPending")]
            return entry
        }
    }
}
