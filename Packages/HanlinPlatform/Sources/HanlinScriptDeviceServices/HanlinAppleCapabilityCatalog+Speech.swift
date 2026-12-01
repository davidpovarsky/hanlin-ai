import Foundation

extension HanlinAppleCapabilityCatalog {
    static var speechOperations: [HanlinAppleCapabilityDescriptor] {
        let strings: [String: Any] = ["type": "array", "items": string]
        let range = object(["startSeconds": number, "durationSeconds": number], required: ["startSeconds", "durationSeconds"])
        let word = object([
            "text": string, "utf16Location": integer, "utf16Length": integer, "confidence": number,
            "audioRange": ["$ref": "#/$defs/HanlinAppleSpeechTimeRange"], "alternatives": strings
        ], required: ["text", "utf16Location", "utf16Length", "alternatives"])
        let alternative = object([
            "text": string, "words": ["type": "array", "items": ["$ref": "#/$defs/HanlinAppleSpeechWord"]]
        ], required: ["text", "words"])
        let segment = object([
            "text": string, "isFinal": boolean, "audioRange": ["$ref": "#/$defs/HanlinAppleSpeechTimeRange"],
            "finalizationTimeSeconds": number, "words": ["type": "array", "items": ["$ref": "#/$defs/HanlinAppleSpeechWord"]],
            "alternatives": ["type": "array", "items": ["$ref": "#/$defs/HanlinAppleSpeechAlternative"]]
        ], required: ["text", "isFinal", "words", "alternatives"])
        let activity = object([
            "audioRange": ["$ref": "#/$defs/HanlinAppleSpeechTimeRange"], "isFinal": boolean, "speechDetected": boolean
        ], required: ["isFinal", "speechDetected"])
        let acoustic = object(["frameDurationSeconds": number, "values": ["type": "array", "items": number]],
                              required: ["frameDurationSeconds", "values"])
        let metadata = object([
            "speakingRate": number, "averagePauseDurationSeconds": number, "speechStartSeconds": number,
            "speechDurationSeconds": number,
            "voiceAnalytics": ["type": "object", "additionalProperties": ["$ref": "#/$defs/HanlinAppleSpeechAcousticFeature"]]
        ], required: ["speakingRate", "averagePauseDurationSeconds", "speechStartSeconds", "speechDurationSeconds"])
        var response = object([
            "operation": string, "engine": ["type": "string", "enum": HanlinSpeechEngine.allCases.map(\.rawValue)],
            "requestedLocale": string, "effectiveLocale": string, "authorizationStatus": string,
            "isAvailable": boolean, "supportsOnDeviceRecognition": boolean, "requiresOnDeviceRecognition": boolean,
            "supportedLocales": strings, "installedLocales": strings, "reservedLocales": strings,
            "nativeMaximumReservedLocales": integer, "assetStatus": string, "changed": boolean, "text": string,
            "segments": ["type": "array", "items": ["$ref": "#/$defs/HanlinAppleSpeechTranscriptSegment"]],
            "activity": ["type": "array", "items": ["$ref": "#/$defs/HanlinAppleSpeechActivity"]],
            "metadata": ["$ref": "#/$defs/HanlinAppleSpeechMetadata"], "audioDurationSeconds": number, "warnings": strings
        ], required: ["operation", "segments", "activity", "warnings"])
        response["$defs"] = [
            "HanlinAppleSpeechTimeRange": range, "HanlinAppleSpeechWord": word,
            "HanlinAppleSpeechAlternative": alternative, "HanlinAppleSpeechTranscriptSegment": segment,
            "HanlinAppleSpeechActivity": activity, "HanlinAppleSpeechAcousticFeature": acoustic, "HanlinAppleSpeechMetadata": metadata
        ]
        func choices<T: RawRepresentable & CaseIterable>(_ type: T.Type) -> [String: Any] where T.RawValue == String {
            ["type": "array", "uniqueItems": true, "items": ["type": "string", "enum": T.allCases.map(\.rawValue)]]
        }
        let properties: [String: Any] = [
            "engine": ["type": "string", "enum": HanlinSpeechEngine.allCases.map(\.rawValue), "default": "transcriber"],
            "locale": ["type": "string", "minLength": 1, "description": "Requested locale; SpeechAnalyzer uses Apple's supportedLocale(equivalentTo:) and returns the effective identifier."],
            "audioBase64": ["type": "string", "minLength": 1, "contentEncoding": "base64",
                            "description": "Encoded authorized audio/media file. Native SDK callers may supply HanlinAppleResourceInput instead."],
            "contextualStrings": ["type": "array", "items": ["type": "string", "minLength": 1]],
            "taskHint": ["type": "string", "enum": HanlinSpeechTaskHint.allCases.map(\.rawValue)],
            "requiresOnDeviceRecognition": ["type": "boolean", "default": true,
                                            "description": "Legacy only. False explicitly permits Apple's server-assisted recognition."],
            "addsPunctuation": boolean, "reportPartialResults": ["type": "boolean", "default": true],
            "includeVoiceAnalytics": ["type": "boolean", "default": false],
            "transcriptionOptions": choices(HanlinSpeechTranscriptionOption.self),
            "reportingOptions": choices(HanlinSpeechReportingOption.self),
            "attributeOptions": choices(HanlinSpeechAttributeOption.self), "contentHints": choices(HanlinSpeechContentHint.self),
            "modelRetention": ["type": "string", "enum": HanlinSpeechModelRetention.allCases.map(\.rawValue), "default": "whileInUse"],
            "priority": ["type": "string", "enum": HanlinSpeechPriority.allCases.map(\.rawValue), "default": "userInitiated"],
            "ignoresResourceLimits": ["type": "boolean", "default": false,
                                      "description": "Public SpeechAnalyzer option on OS27; does not remove actual hardware or OS constraints."],
            "audioTrackID": ["type": "integer", "minimum": Int32.min, "maximum": Int32.max, "not": ["const": 0],
                             "description": "Native nonzero CMPersistentTrackID selecting an audio track; requires OS27 AssetInputSequenceProvider."],
            "sensitivity": ["type": "string", "enum": HanlinSpeechSensitivity.allCases.map(\.rawValue), "default": "medium"]
        ]
        let names: [HanlinSpeechOperation: (String, String)] = [
            .authorizationStatus: ("Read legacy speech authorization", "קריאת הרשאת זיהוי הדיבור הוותיק"),
            .requestAuthorization: ("Request legacy speech authorization", "בקשת הרשאת זיהוי הדיבור הוותיק"),
            .supportedLocales: ("Discover native speech locales and installed models", "גילוי שפות דיבור ומודלים מותקנים"),
            .availability: ("Inspect native speech engine availability", "בדיקת זמינות מנוע הדיבור המקורי"),
            .assetStatus: ("Read native speech model asset status", "קריאת מצב נכסי מודל הדיבור"),
            .reservedLocales: ("List the app's native speech locale reservations", "רשימת שפות הדיבור שהיישום שמר"),
            .reserveLocale: ("Reserve native speech model assets for a locale", "שמירת נכסי מודל לשפת דיבור"),
            .releaseLocale: ("Release a native speech locale reservation", "שחרור שמירת שפת דיבור"),
            .installAssets: ("Download and install native speech model assets", "הורדה והתקנה של נכסי זיהוי דיבור מקוריים"),
            .endModelRetention: ("End native speech model retention", "סיום שמירת מודלי דיבור בזיכרון"),
            .transcribeFile: ("Transcribe authorized audio with timestamps and native alternatives", "תמלול קובץ קול מורשה עם חותמות זמן וחלופות"),
            .detectActivity: ("Detect speech activity in authorized audio", "זיהוי פעילות דיבור בקובץ קול מורשה")
        ]
        return HanlinSpeechOperation.allCases.map { operation in
            var request = properties.filter { operation.requestKeys.contains($0.key) }
            request["operation"] = ["type": "string", "const": operation.rawValue]
            var required = ["operation"]
            if operation.requiresAudio { required.append("audioBase64") }
            if [.reserveLocale, .releaseLocale, .transcribeFile].contains(operation) { required.append("locale") }
            if operation == .supportedLocales || operation == .transcribeFile {
                request["engine"] = ["type": "string", "enum": ["legacy", "transcriber", "dictation"], "default": "transcriber"]
            }
            if operation == .assetStatus || operation == .installAssets {
                request["engine"] = ["type": "string", "enum": ["transcriber", "dictation", "detector"], "default": "transcriber"]
            }
            var schema = object(request, required: required)
            if [.availability, .assetStatus, .installAssets].contains(operation) {
                var rule: [String: Any] = [
                    "if": ["properties": ["engine": ["const": "detector"]], "required": ["engine"]],
                    "then": ["not": ["required": ["locale"]]]
                ]
                if operation != .availability { rule["else"] = ["required": ["locale"]] }
                schema["allOf"] = [rule]
            }
            if operation == .transcribeFile {
                let legacyOnly = ["taskHint", "requiresOnDeviceRecognition", "addsPunctuation", "reportPartialResults", "includeVoiceAnalytics"]
                let analyzerOnly = ["transcriptionOptions", "reportingOptions", "attributeOptions", "contentHints",
                                    "modelRetention", "priority", "ignoresResourceLimits", "audioTrackID"]
                func exclude(_ keys: [String]) -> [String: Any] {
                    ["not": ["anyOf": keys.map { ["required": [$0]] }]]
                }
                schema["allOf"] = [
                    ["if": ["properties": ["engine": ["const": "legacy"]], "required": ["engine"]],
                     "then": exclude(analyzerOnly), "else": exclude(legacyOnly)],
                    ["if": ["anyOf": [["not": ["required": ["engine"]]],
                                         ["properties": ["engine": ["const": "transcriber"]], "required": ["engine"]]]],
                     "then": ["not": ["required": ["contentHints"]], "properties": [
                        "transcriptionOptions": ["items": ["enum": ["etiquetteReplacements"]]],
                        "reportingOptions": ["items": ["enum": ["volatileResults", "alternativeTranscriptions", "fastResults"]]]
                     ]]],
                    ["if": ["properties": ["engine": ["const": "dictation"]], "required": ["engine"]],
                     "then": ["properties": [
                        "reportingOptions": ["items": ["enum": ["volatileResults", "alternativeTranscriptions", "frequentFinalization"]]]
                     ]]]
                ] as [[String: Any]]
            }
            let title = names[operation]!
            let mutation = operation.mayChangeSystemState
            var entry = descriptor(operationID: "speech." + operation.rawValue, family: "speech", framework: "Speech",
                english: title.0, hebrew: title.1, request: schema, response: response,
                swiftSymbol: "HanlinAppleSpeechService.execute(_: HanlinSpeechOperationRequest, input: HanlinAppleResourceInput?, progress: ProgressHandler?) async throws -> HanlinSpeechOperationResult",
                sourceFile: "HanlinAppleSpeechService.swift", sideEffect: mutation ? "systemState" : "read",
                usageDescriptions: operation == .requestAuthorization ? ["NSSpeechRecognitionUsageDescription"] : [],
                requiresPermission: operation == .requestAuthorization,
                limitations: [
                    "SpeechAnalyzer transcriber/dictation/detector analysis stays on device. Legacy recognition requires speech authorization; requiresOnDeviceRecognition defaults to true and false explicitly allows Apple's server service.",
                    "Model installation and locale reservations are explicit operations. Availability and catalog discovery never download models or request microphone access.",
                    "AssetInventory.maximumReservedLocales is an actual Apple per-app limit returned by the system. No Hanlin audio-duration, result-count, concurrency or reservation quota is added.",
                    "An explicit engine is never replaced by a network engine. Unsupported hardware/locales, missing models and real provider limits are returned as errors.",
                    "The original chat UI remains the microphone/AVAudioEngine owner. This API analyzes a caller-authorized file; it does not start a hidden recording.",
                    "Analyzer final output contains only native final segments. Progress may include volatile segments that replace the same audio range; appending those as final text would duplicate words.",
                    "Offsets are UTF-16; timestamps are seconds. Analyzer word entries preserve native attributed runs and may include whitespace or multiple tokens; confidence is omitted when unavailable.",
                    "Native permission/reservation/installation/retention acknowledgments survive late Task cancellation. A thrown native mutation error is retained because state may already have changed; query native status to reconcile.",
                    "File cancellation stops the native recognition task or SpeechAnalyzer and suppresses later results. Apple can continue/retry an asset installation after a cancelled initial attempt; query asset_status to reconcile.",
                    "OS27 AssetInputSequenceProvider supports media audio tracks; macOS26 uses the original AVAudioFile input API. audioTrackID and ignoresResourceLimits:true require OS27.",
                    "Legacy taskHint/punctuation/on-device/partial/voice-analytics options and Analyzer transcription/reporting/attribute/content/retention options are engine-specific; incompatible fields are rejected before resource access."
                ])
            entry.frameworks = ["Speech", "AVFoundation", "CoreMedia"]
            entry.allowedContexts = operation == .requestAuthorization ? ["mainApplication"] : ["mainApplication", "appIntent", "backgroundTask"]
            entry.requiresForeground = operation == .requestAuthorization
            entry.presentation = [
                "activity": "native speech analysis; actual partial/final segments; asset download progress; cancellation",
                "result": "transcript with native timing/confidence/alternatives, speech-activity ranges or actual model/permission state",
                "composer": "authorized audio; engine and locale; native engine options; explicit model installation",
                "open": "Host audio/transcript preview and existing artifact sharing."
            ]
            entry.documentationURLs = [
                "https://developer.apple.com/documentation/speech/speechanalyzer",
                "https://developer.apple.com/documentation/speech/sfspeechrecognizer",
                "https://developer.apple.com/documentation/speech/assetinventory",
                "https://developer.apple.com/videos/play/wwdc2025/277/"
            ]
            var example = "var request = HanlinSpeechOperationRequest(operation: ." + String(describing: operation) + ")\n"
            if [.reserveLocale, .releaseLocale, .assetStatus, .installAssets, .transcribeFile, .availability].contains(operation) {
                example += "request.locale = \"en-US\"\n"
            }
            example += operation.requiresAudio ?
                "let result = try await HanlinAppleSpeechService().execute(request, input: .fileURL(authorizedAudioURL))" :
                "let result = try await HanlinAppleSpeechService().execute(request)"
            entry.examples = [.init(consumer: "swift", language: "swift", code: example,
                verification: "sourceReviewed; nativeExecutionNOT_RUN")]
            return entry
        }
    }
}
