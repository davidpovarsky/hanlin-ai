import Foundation

extension HanlinAppleCapabilityCatalog {
    static var speechOperations: [HanlinAppleCapabilityDescriptor] {
        let strings: [String: Any] = ["type": "array", "items": string]
        let decimalInt64: [String: Any] = ["type": "string", "pattern": "^(0|-?[1-9][0-9]*)$",
            "description": "Canonical decimal Int64; a string preserves all frame/time positions across JavaScript JSON."]
        // These definitions describe the original shared PCM value types.
        // Speech's stricter contiguous/nonnegative/exact-format admission is
        // documented on its operations and enforced before native allocation.
        let pcmFormat = object([
            "sampleRate": ["type": "number", "exclusiveMinimum": 0],
            "channelCount": ["type": "integer", "minimum": 1, "maximum": UInt32.max],
            "commonFormat": ["type": "string", "enum": HanlinSoundPCMCommonFormat.allCases.map(\.rawValue)],
            "interleaved": boolean
        ], required: ["sampleRate", "channelCount", "commonFormat", "interleaved"])
        let pcmChunk = object([
            "framePosition": decimalInt64, "frameCount": ["type": "integer", "minimum": 1, "maximum": UInt32.max],
            "planes": ["type": "array", "minItems": 1, "items": ["type": "string", "contentEncoding": "base64"],
                       "description": "Interleaved: one plane. Non-interleaved: one plane per channel. Each plane must exactly match frameCount, native sample width, and interleaving; native AudioBuffer UInt32 byte capacity is enforced."]
        ], required: ["framePosition", "frameCount", "planes"])
        let limits = HanlinAppleSpeechStreamLimits.standard
        let limitNames = ["maximumWireBytes", "maximumInputBytes", "maximumChunkBytes", "maximumChunks",
                          "maximumContextBytes", "maximumResultEvents", "maximumResultBytes"]
        let streamLimits = object(Dictionary(uniqueKeysWithValues: limitNames.map { ($0, integer) }), required: limitNames)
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
            "companionEngine": ["type": "string", "enum": ["transcriber", "dictation"]],
            "requiresCompanionTranscriber": boolean,
            "isAvailable": boolean, "supportsOnDeviceRecognition": boolean, "requiresOnDeviceRecognition": boolean,
            "supportedLocales": strings, "installedLocales": strings, "reservedLocales": strings,
            "nativeMaximumReservedLocales": integer, "assetStatus": string, "changed": boolean, "text": string,
            "segments": ["type": "array", "items": ["$ref": "#/$defs/HanlinAppleSpeechTranscriptSegment"]],
            "activity": ["type": "array", "items": ["$ref": "#/$defs/HanlinAppleSpeechActivity"]],
            "metadata": ["$ref": "#/$defs/HanlinAppleSpeechMetadata"], "audioDurationSeconds": number, "warnings": strings,
            "pcmFormat": ["$ref": "#/$defs/HanlinSoundPCMFormat"],
            "streamingLimits": ["$ref": "#/$defs/HanlinAppleSpeechStreamLimits"], "requiresPCMFormatPreference": boolean,
            "inputStartFrame": decimalInt64, "inputEndFrame": decimalInt64, "inputFrameCount": decimalInt64,
            "inputChunkCount": integer, "inputByteCount": integer
        ], required: ["operation", "segments", "activity", "warnings"])
        response["$defs"] = [
            "HanlinAppleSpeechTimeRange": range, "HanlinAppleSpeechWord": word,
            "HanlinAppleSpeechAlternative": alternative, "HanlinAppleSpeechTranscriptSegment": segment,
            "HanlinAppleSpeechActivity": activity, "HanlinAppleSpeechAcousticFeature": acoustic, "HanlinAppleSpeechMetadata": metadata,
            "HanlinSoundPCMFormat": pcmFormat, "HanlinSoundPCMChunk": pcmChunk, "HanlinAppleSpeechStreamLimits": streamLimits
        ]
        func choices<T: RawRepresentable & CaseIterable>(_ type: T.Type) -> [String: Any] where T.RawValue == String {
            ["type": "array", "uniqueItems": true, "items": ["type": "string", "enum": T.allCases.map(\.rawValue)]]
        }
        let properties: [String: Any] = [
            "engine": ["type": "string", "enum": HanlinSpeechEngine.allCases.map(\.rawValue), "default": "transcriber"],
            "companionEngine": ["type": "string", "enum": ["transcriber", "dictation"],
                "description": "Explicit native companion for detector analysis. Required with locale by detect_activity/detect_activity_pcm; optional for paired detector availability/stream_format queries. No engine or locale is guessed."],
            "locale": ["type": "string", "minLength": 1, "description": "Requested transcriber locale, including an explicit detector companion; Apple supportedLocale(equivalentTo:) returns the effective identifier."],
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
            "sensitivity": ["type": "string", "enum": HanlinSpeechSensitivity.allCases.map(\.rawValue), "default": "medium"],
            "pcmFormat": ["$ref": "#/$defs/HanlinSoundPCMFormat",
                "description": "Optional caller format preference for stream_format; required exact input format for PCM analysis. Apple negotiates considering this natural format, and analysis requires exact returned native equality. Sample rate is a positive exact Int32 integer; no resampling/channel conversion."],
            "chunks": ["type": "array", "minItems": 1, "maxItems": limits.maximumChunks,
                "items": ["$ref": "#/$defs/HanlinSoundPCMChunk"],
                "description": "Finite ordered PCM batch. Frames must be nonnegative and contiguous. At most 256 KiB decoded bytes per chunk and 16 MiB total. Native Swift callers can supply a cooperative AsyncSequence through analyzePCMStream instead."]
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
            .detectActivity: ("Detect speech activity in authorized audio", "זיהוי פעילות דיבור בקובץ קול מורשה"),
            .streamFormat: ("Inspect the native speech PCM format and streaming limits", "בדיקת פורמט PCM מקורי ומגבלות הזרמת דיבור"),
            .transcribePCM: ("Transcribe an ordered caller-owned PCM stream", "תמלול זרם PCM מסודר שבבעלות הקורא"),
            .detectActivityPCM: ("Detect speech activity in caller-owned PCM", "זיהוי פעילות דיבור ב־PCM שבבעלות הקורא")
        ]
        return HanlinSpeechOperation.allCases.map { operation in
            var request = properties.filter { operation.requestKeys.contains($0.key) }
            request["operation"] = ["type": "string", "const": operation.rawValue]
            var required = ["operation"]
            if operation.requiresAudio { required.append("audioBase64") }
            if operation.requiresPCM { required += ["pcmFormat", "chunks"] }
            if [.detectActivity, .detectActivityPCM].contains(operation) { required += ["companionEngine", "locale"] }
            if [.reserveLocale, .releaseLocale, .transcribeFile, .transcribePCM].contains(operation) { required.append("locale") }
            if operation == .supportedLocales || operation == .transcribeFile {
                request["engine"] = ["type": "string", "enum": ["legacy", "transcriber", "dictation"], "default": "transcriber"]
            }
            if operation == .assetStatus || operation == .installAssets {
                request["engine"] = ["type": "string", "enum": ["transcriber", "dictation", "detector"], "default": "transcriber"]
            }
            if operation == .transcribePCM {
                request["engine"] = ["type": "string", "enum": ["transcriber", "dictation"], "default": "transcriber"]
            }
            if operation == .streamFormat {
                request["engine"] = ["type": "string", "enum": ["transcriber", "dictation", "detector"], "default": "transcriber"]
            }
            var schema = object(request, required: required)
            if operation.isPCMOperation {
                schema["$defs"] = ["HanlinSoundPCMFormat": pcmFormat, "HanlinSoundPCMChunk": pcmChunk]
            }
            if [.availability, .assetStatus, .installAssets, .streamFormat].contains(operation) {
                var rule: [String: Any] = [
                    "if": ["properties": ["engine": ["const": "detector"]], "required": ["engine"]],
                    "then": ["not": ["required": ["locale"]]]
                ]
                if [.availability, .streamFormat].contains(operation) {
                    rule["then"] = ["if": ["required": ["companionEngine"]],
                        "then": ["required": ["locale"]], "else": ["not": ["required": ["locale"]]]]
                    var other: [String: Any] = ["not": ["required": ["companionEngine"]]]
                    if operation == .streamFormat { other["required"] = ["locale"] }
                    rule["else"] = other
                } else { rule["else"] = ["required": ["locale"]] }
                schema["allOf"] = [rule]
            }
            if operation == .transcribeFile || operation == .transcribePCM {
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
            if operation == .streamFormat {
                var rules = schema["allOf"] as? [[String: Any]] ?? []
                rules.append(["if": ["anyOf": [["not": ["required": ["engine"]]],
                    ["properties": ["engine": ["enum": ["transcriber", "dictation"]]], "required": ["engine"]]]],
                    "then": ["not": ["required": ["sensitivity"]]]])
                schema["allOf"] = rules
            }
            if operation.isPCMOperation {
                var rules = schema["allOf"] as? [[String: Any]] ?? []
                rules.append(["properties": ["pcmFormat": ["properties": [
                    "sampleRate": ["type": "integer", "minimum": 1, "maximum": Int32.max]
                ]]]])
                schema["allOf"] = rules
            }
            let title = names[operation]!
            let mutation = operation.mayChangeSystemState
            var entry = descriptor(operationID: "speech." + operation.rawValue, family: "speech", framework: "Speech",
                english: title.0, hebrew: title.1, request: schema, response: response,
                swiftSymbol: "HanlinAppleSpeechService.execute(_: HanlinSpeechOperationRequest, input: HanlinAppleResourceInput?, progress: ProgressHandler?) async throws -> HanlinSpeechOperationResult",
                sourceFile: operation.isPCMOperation ? "HanlinAppleSpeechService+Streaming.swift" : "HanlinAppleSpeechService.swift", sideEffect: mutation ? "systemState" : "read",
                usageDescriptions: operation == .requestAuthorization ? ["NSSpeechRecognitionUsageDescription"] : [],
                requiresPermission: operation == .requestAuthorization,
                limitations: [
                    "SpeechAnalyzer transcriber/dictation/detector analysis stays on device. Legacy recognition requires speech authorization; requiresOnDeviceRecognition defaults to true and false explicitly allows Apple's server service.",
                    "Model installation and locale reservations are explicit operations. Availability and catalog discovery never download models or request microphone access.",
                    "AssetInventory.maximumReservedLocales is the actual Apple per-app limit. Existing file operations retain their original behavior; the new PCM transport has explicit Hanlin input/result bounds reported by stream_format.",
                    "An explicit engine is never replaced by a network engine. Unsupported hardware/locales, missing models and real provider limits are returned as errors.",
                    "The original chat UI remains the microphone/AVAudioEngine owner. File operations analyze an authorized file; PCM operations consume caller-owned buffers without starting recording or changing an audio session.",
                    "Analyzer final output contains only native final segments. Progress may include volatile segments that replace the same audio range; appending those as final text would duplicate words.",
                    "SpeechDetector only works with SpeechTranscriber or DictationTranscriber. detect_activity and detect_activity_pcm require explicit companionEngine and locale before resource access/analyzer construction. One analyzer owns both modules; actual companion results are drained without retention or display in activity-only requests.",
                    "Combined AssetInventory status must be installed. Installed locale listings or detector-only assets do not prove the paired configuration is ready; supported is not installed. Existing explicit install_assets is separate and analysis never downloads models.",
                    "Apple currently documents SpeechDetector results as VAD model error reporting. Successful analysis can yield no activity rows; no synthetic timestamps, voice activity or positive VAD claim is generated.",
                    "Offsets are UTF-16; timestamps are seconds. Analyzer word entries preserve native attributed runs and may include whitespace or multiple tokens; confidence is omitted when unavailable.",
                    "Native permission/reservation/installation/retention acknowledgments survive late Task cancellation. A thrown native mutation error is retained because state may already have changed; query native status to reconcile.",
                    "Cancellation stops the native recognition task or SpeechAnalyzer. PCM input/result children and the native cancellation task are joined; callers must supply cancellation-cooperative iterators and progress handlers. Apple can continue/retry an asset installation after cancellation; query asset_status to reconcile.",
                    "OS27 AssetInputSequenceProvider supports media audio tracks; macOS26 uses the original AVAudioFile input API. audioTrackID and ignoresResourceLimits:true require OS27.",
                    "Legacy taskHint/punctuation/on-device/partial/voice-analytics options and Analyzer transcription/reporting/attribute/content/retention options are engine-specific; incompatible fields are rejected before resource access.",
                    "stream_format passively queries module/AssetInventory/compatible-format state. Optional pcmFormat is the caller natural-format preference. A native all-zero wildcard returns requiresPCMFormatPreference:true and no fabricated format; caller supplies their format. Analysis requires installed assets and never implicitly reserves/installs/downloads models.",
                    "PCM uses the original HanlinSoundPCMFormat/Chunk types. Sample rate must be an exact positive Int32 integer and the format must equal the selected native module format. Frames must be contiguous and nonnegative; positions/counts remain exact decimal Int64 strings. No resampling, dropped chunks or implicit gap filling occurs.",
                    "PCM wire requests use decodePCM before JSON allocation: maximum 24 MiB wire, 16 MiB decoded input, 256 KiB per chunk, 2048 chunks, 64 KiB locale/context strings and 1024 contextual strings. Stream-format/PCM operations reject file inputs.",
                    "PCM has one shared budget across primary/companion collectors: at most 4096 native result events including volatile revisions, 4 MiB combined encoded event payloads and 4 MiB final response. Exceeding any bound fails the call and cancels/joins native work; previously emitted progress remains actual and no completed partial transcript is invented."
                ])
            entry.frameworks = ["Speech", "AVFoundation", "CoreMedia"]
            entry.allowedContexts = operation == .requestAuthorization ? ["mainApplication"] : ["mainApplication", "appIntent", "backgroundTask"]
            entry.requiresForeground = operation == .requestAuthorization
            entry.presentation = [
                "activity": "native speech analysis; actual partial/final segments; asset download progress; cancellation",
                "result": "actual transcript/timing/confidence/alternatives, native detector events when provided (possibly empty), or actual model/permission state",
                "composer": "authorized audio or caller PCM; engine/locale; explicit detector companion; original native options and model installation",
                "open": "Host audio/transcript preview and existing artifact sharing."
            ]
            entry.documentationURLs = [
                "https://developer.apple.com/documentation/speech/speechanalyzer",
                "https://developer.apple.com/documentation/speech/sfspeechrecognizer",
                "https://developer.apple.com/documentation/speech/assetinventory",
                "https://developer.apple.com/documentation/speech/speechdetector",
                "https://developer.apple.com/documentation/speech/speechanalyzer/bestavailableaudioformat(compatiblewith:considering:)",
                "https://developer.apple.com/documentation/speech/speechmodule/availablecompatibleaudioformats",
                "https://developer.apple.com/videos/play/wwdc2025/277/"
            ]
            var example = "var request = HanlinSpeechOperationRequest(operation: ." + String(describing: operation) + ")\n"
            if [.reserveLocale, .releaseLocale, .assetStatus, .installAssets, .transcribeFile, .availability, .streamFormat, .transcribePCM].contains(operation) {
                example += "request.locale = \"en-US\"\n"
            }
            if [.detectActivity, .detectActivityPCM].contains(operation) {
                example += "request.companionEngine = .dictation\nrequest.locale = \"en-US\"\n"
            }
            if operation.requiresPCM {
                example += "// Discover the native format first; capture/conversion stays with the caller.\n"
                example += "let result = try await HanlinAppleSpeechService().analyzePCMStream(request, format: nativePCMFormat, chunks: callerOwnedChunks)"
            } else { example += operation.requiresAudio ?
                "let result = try await HanlinAppleSpeechService().execute(request, input: .fileURL(authorizedAudioURL))" :
                "let result = try await HanlinAppleSpeechService().execute(request)" }
            entry.examples = [.init(consumer: "swift", language: "swift", code: example,
                verification: "sourceReviewed; nativeExecutionNOT_RUN")]
            return entry
        }
    }
}
