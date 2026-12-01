import Foundation

extension HanlinAppleCapabilityCatalog {
    static var translationOperations: [HanlinAppleCapabilityDescriptor] {
        let strings: [String: Any] = ["type": "array", "items": string]
        var span = object([
            "utf16Location": ["type": "integer", "minimum": 0],
            "utf16Length": ["type": "integer", "minimum": 1],
            "inlineIntents": ["type": "array", "uniqueItems": true,
                             "items": ["type": "string", "enum": HanlinTranslationInlineIntent.allCases.map(\.rawValue)]],
            "link": ["type": "string", "minLength": 1, "format": "uri-reference"],
            "skipsTranslation": boolean
        ], required: ["utf16Location", "utf16Length"])
        span["anyOf"] = ["inlineIntents", "link", "skipsTranslation"].map { ["required": [$0]] }
        let input = object([
            "text": ["type": "string", "minLength": 1], "clientIdentifier": string,
            "spans": ["type": "array", "items": ["$ref": "#/$defs/HanlinAppleTranslationSpan"]]
        ], required: ["text"])
        let language = object(["identifier": string, "localizedName": string], required: ["identifier"])
        let responseValue = object([
            "requestIndex": ["type": "integer", "minimum": 0], "clientIdentifier": string,
            "sourceLanguage": string, "targetLanguage": string, "sourceText": string, "targetText": string,
            "sourceSpans": ["type": "array", "items": ["$ref": "#/$defs/HanlinAppleTranslationSpan"]],
            "targetSpans": ["type": "array", "items": ["$ref": "#/$defs/HanlinAppleTranslationSpan"]]
        ], required: ["requestIndex", "sourceLanguage", "targetLanguage", "sourceText", "targetText", "sourceSpans", "targetSpans"])
        let failure = object(["code": string, "description": string], required: ["code", "description"])
        let definitions: [String: Any] = [
            "HanlinAppleTranslationSpan": span, "HanlinAppleTranslationInput": input,
            "HanlinAppleTranslationLanguage": language, "HanlinAppleTranslationResponse": responseValue,
            "HanlinAppleTranslationFailure": failure
        ]
        var response = object([
            "operation": string, "completionStatus": ["type": "string", "enum": ["completed", "partial"]],
            "failure": ["$ref": "#/$defs/HanlinAppleTranslationFailure"],
            "mode": ["type": "string", "enum": HanlinTranslationMode.allCases.map(\.rawValue)],
            "preferredStrategy": ["type": "string", "enum": HanlinTranslationStrategy.allCases.map(\.rawValue)],
            "sourceLanguage": string, "targetLanguage": string,
            "supportedLanguages": ["type": "array", "items": ["$ref": "#/$defs/HanlinAppleTranslationLanguage"]],
            "languageAvailability": ["type": "string", "enum": ["installed", "supported", "unsupported", "unknown"]],
            "canRequestDownloads": boolean, "isReady": boolean,
            "completedUnitCount": ["type": "integer", "minimum": 0], "totalUnitCount": ["type": "integer", "minimum": 0],
            "responses": ["type": "array", "items": ["$ref": "#/$defs/HanlinAppleTranslationResponse"]],
            "warnings": strings
        ], required: ["operation", "completionStatus", "responses", "warnings"])
        response["$defs"] = definitions
        let properties: [String: Any] = [
            "sourceLanguage": ["type": "string", "minLength": 1,
                               "description": "Requested BCP-47/Locale language identifier; required for an installed headless session. Interactive sessions may use Apple's source-language detection."],
            "targetLanguage": ["type": "string", "minLength": 1,
                               "description": "Omit to use Apple's selection from the person's preferred languages. Each native response returns the actual target language."],
            "preferredStrategy": ["type": "string", "enum": HanlinTranslationStrategy.allCases.map(\.rawValue),
                                  "description": "Requires OS26.4. Omit to preserve Apple's default. highFidelity can fall back internally to lowLatency; the actual model is not exposed."],
            "mode": ["type": "string", "enum": HanlinTranslationMode.allCases.map(\.rawValue), "default": "installed"],
            "text": ["type": "string", "minLength": 1], "clientIdentifier": string,
            "spans": ["type": "array", "items": ["$ref": "#/$defs/HanlinAppleTranslationSpan"],
                      "description": "OS26.4 formatted translation. UTF-16 ranges must not split a Unicode scalar; overlapping inline intents merge. Later link/skip properties take precedence."],
            "items": ["type": "array", "minItems": 1, "items": ["$ref": "#/$defs/HanlinAppleTranslationInput"]]
        ]
        let titles: [HanlinTranslationOperation: (String, String)] = [
            .supportedLanguages: ("List supported native translation languages", "רשימת שפות התרגום המקוריות הנתמכות"),
            .languagePairStatus: ("Check installed or downloadable translation language pairs", "בדיקת זוג שפות לתרגום ולהורדה"),
            .textLanguageStatus: ("Check translation availability for detected source text", "בדיקת זמינות תרגום לפי שפת הטקסט"),
            .sessionReadiness: ("Inspect native translation session readiness", "בדיקת מוכנות הפעלת התרגום המקורית"),
            .translateText: ("Translate text and formatting with native Apple models", "תרגום טקסט ועיצוב במודלים המקוריים של Apple"),
            .translateBatch: ("Translate a batch with native per-item progress", "תרגום קבוצת טקסטים עם התקדמות לכל פריט"),
            .prepareLanguages: ("Prepare translation languages through the native system interface", "הכנת שפות תרגום באמצעות ממשק המערכת")
        ]
        return HanlinTranslationOperation.allCases.map { operation in
            var properties = properties.filter { operation.requestKeys.contains($0.key) }
            properties["operation"] = ["type": "string", "const": operation.rawValue]
            var required = ["operation"]
            if operation == .languagePairStatus { required.append("sourceLanguage") }
            if operation == .textLanguageStatus || operation == .translateText { required.append("text") }
            if operation == .translateBatch { required.append("items") }
            if operation == .prepareLanguages {
                properties["mode"] = ["type": "string", "const": "interactive", "default": "interactive"]
            }
            var request = object(properties, required: required)
            request["$defs"] = definitions
            if operation.usesSession && operation != .prepareLanguages {
                request["allOf"] = [
                    ["if": ["anyOf": [["not": ["required": ["mode"]]],
                                         ["properties": ["mode": ["const": "installed"]], "required": ["mode"]]]],
                     "then": ["required": ["sourceLanguage"]]]
                ] as [[String: Any]]
            }
            let title = titles[operation]!
            var entry = descriptor(operationID: "translation." + operation.rawValue, family: "translation",
                framework: "Translation", english: title.0, hebrew: title.1, request: request, response: response,
                swiftSymbol: "HanlinAppleTranslationService.execute(_: HanlinTranslationRequest, session: TranslationSession?, progress: ProgressHandler?) async throws -> HanlinTranslationResult",
                sourceFile: "HanlinAppleTranslationService.swift",
                sideEffect: operation == .prepareLanguages ? "systemState" : "read",
                requiresPermission: [.translateText, .translateBatch, .prepareLanguages].contains(operation),
                limitations: [
                    "The package targets iOS27/macOS26. Installed-language headless TranslationSession requires native OS26; preferred strategy and formatted translation require OS26.4 and are checked at runtime.",
                    "Installed mode never creates UI or downloads missing languages. Missing native assets return language_assets_not_installed. Interactive mode requires the actual session supplied by an authorized SwiftUI translationTask.",
                    "prepare_languages is explicit and requires a native UI session that canRequestDownloads. The service does not bypass Apple's language download consent. Downloads have no fabricated byte/percent progress.",
                    "Language discovery and pair status do not install models. Supported languages, installed assets, device support and user preferences remain native runtime facts; no language, including Hebrew, is promised without native availability.",
                    "All translation content is processed on device by Apple's Translation framework. highFidelity is a preferred strategy, not proof of the actual model used; Apple may fall back internally.",
                    "All entries in a native batch use the same source language. Duplicate caller identifiers and duplicate text remain supported; requestIndex identifies the exact input position and final responses retain input order.",
                    "Native batch responses arrive independently and supply actual progress. A later native failure returns completionStatus:partial, explicit failure details and only completed responses; retry missing items explicitly.",
                    "Task cancellation calls native session.cancel and suppresses completion. A supplied UI session must belong to this invocation because Apple's cancellation affects that session's ongoing work. A cancelled session cannot be reused.",
                    "Text spans use UTF-16 scalar boundaries and preserve Apple-aligned inline formatting, links and skip-translation attributes. Custom arbitrary native AttributedString attributes are not represented by this JSON span contract.",
                    "There is no Hanlin text-length, batch-size or concurrency quota. Real OS resources, model availability and native errors are preserved."
                ])
            entry.requiresForeground = operation == .prepareLanguages
            entry.allowedContexts = operation == .prepareLanguages ? ["mainApplication"] : ["mainApplication", "appIntent", "backgroundTask"]
            entry.presentation = [
                "activity": "native translation progress from actual completed items; indeterminate native language preparation; cancellation and partial failure",
                "result": "aligned original and translated text, preserved formatting, native languages, per-item identity and explicit partial status",
                "composer": "supported source/target languages; installed or interactive mode; native strategy; optional formatting and skipped spans",
                "open": "Host translation preview, copy or artifact sharing; language installation uses Apple's supported translationTask interface."
            ]
            entry.documentationURLs = [
                "https://developer.apple.com/documentation/translation/translationsession",
                "https://developer.apple.com/documentation/translation/translationsession/init(installedsource:target:)",
                "https://developer.apple.com/documentation/translation/languageavailability",
                "https://developer.apple.com/documentation/translation/translating-text-within-your-app"
            ]
            entry.errorSemantics = [
                "Unknown keys, explicit nulls, invalid spans and incompatible operation fields fail before native execution.",
                "Interactive mode without the system-supplied session returns interactive_session_required; the host may present its existing authorized native UI and retry with that exact session.",
                "Unsupported languages/pairs, unidentified source language, absent models, cancelled native sessions and native internal errors retain distinct codes.",
                "Nonempty partial native batches are explicit partial results with failure details; zero-result native failures throw. Translation cancellation throws CancellationError. A successful native prepare_languages acknowledgment survives late cancellation; native preparation errors are preserved unless Apple acknowledges cancellation.",
                "A completed prepare call reports actual readiness, not a promise that models remain installed. Model installation may persist after cancellation; query native language status to reconcile."
            ]
            var example = "var request = HanlinTranslationRequest(operation: ." + String(describing: operation) + ")\n"
            if operation == .languagePairStatus || (operation.usesSession && operation != .prepareLanguages) {
                example += "request.sourceLanguage = \"en\"\n"
            }
            if operation != .supportedLanguages { example += "request.targetLanguage = \"es\"\n" }
            if operation == .textLanguageStatus || operation == .translateText { example += "request.text = \"Hello, world.\"\n" }
            if operation == .translateBatch { example += "request.items = [.init(text: \"Hello.\"), .init(text: \"Thank you.\")]\n" }
            if operation == .prepareLanguages {
                example += "let configuration = try HanlinAppleTranslationService.interactiveConfiguration(for: request)\n"
                example += "// In the existing view's .translationTask(configuration) { session in ... }\n"
                example += "let result = try await HanlinAppleTranslationService().execute(request, session: session)"
            } else { example += "let result = try await HanlinAppleTranslationService().execute(request)" }
            entry.examples = [.init(consumer: "swift", language: "swift", code: example,
                verification: "sourceReviewed; nativeExecutionNOT_RUN")]
            return entry
        }
    }
}
