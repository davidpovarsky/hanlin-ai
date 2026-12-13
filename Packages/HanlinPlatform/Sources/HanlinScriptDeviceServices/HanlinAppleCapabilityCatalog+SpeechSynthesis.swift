import Foundation

extension HanlinAppleCapabilityCatalog {
    static var speechSynthesisOperations: [HanlinAppleCapabilityDescriptor] {
        let outputMode: [String: Any] = ["type": "string", "enum": ["inline", "file"], "default": "inline"]
        let container: [String: Any] = ["type": "string", "enum": HanlinSpeechSynthesisContainer.allCases.map(\.rawValue), "default": "caf"]
        let nativeVoice = object(["identifier": string, "language": string, "name": string,
            "quality": string, "qualityRawValue": integer, "gender": string, "genderRawValue": integer,
            "isNoveltyVoice": boolean], required: ["identifier", "language", "name", "quality", "qualityRawValue",
                                                   "gender", "genderRawValue", "isNoveltyVoice"])
        let format = object(["sampleRate": number, "channelCount": integer, "commonFormat": string,
            "interleaved": boolean, "formatID": integer, "formatFlags": integer, "bitsPerChannel": integer,
            "bytesPerFrame": integer], required: ["sampleRate", "channelCount", "commonFormat", "interleaved",
                                                 "formatID", "formatFlags", "bitsPerChannel", "bytesPerFrame"])
        let receipt = object(["committed": boolean, "outputMode": outputMode, "container": container,
            "contentType": string, "fileExtension": string, "byteCount": string, "sha256": string,
            "frameCount": string, "pcmByteCount": string, "durationSeconds": number, "format": format,
            "inputPCMFormat": format, "rate": number, "pitchMultiplier": number, "volume": number,
            "data": ["type": "string", "contentEncoding": "base64"]], required: ["committed", "outputMode", "container",
                "contentType", "fileExtension", "byteCount", "sha256", "frameCount", "pcmByteCount", "durationSeconds",
                "format", "inputPCMFormat", "rate", "pitchMultiplier", "volume"])
        let capabilities = object(["minimumRate": number, "maximumRate": number, "defaultRate": number,
            "containers": ["type": "array", "items": container], "maximumTextUTF16Count": integer,
            "maximumTextUTF8Count": integer, "maximumOutputBytes": integer, "maximumAudioSeconds": number,
            "maximumTimeoutSeconds": number, "voicePolicy": string, "downloadsVoicesImplicitly": boolean],
            required: ["minimumRate", "maximumRate", "defaultRate", "containers", "maximumTextUTF16Count",
                "maximumTextUTF8Count", "maximumOutputBytes", "maximumAudioSeconds", "maximumTimeoutSeconds",
                "voicePolicy", "downloadsVoicesImplicitly"])
        let titles: [HanlinSpeechSynthesisOperation: (String, String)] = [
            .capabilities: ("Inspect original Apple speech synthesis capabilities", "בדיקת יכולות יצירת הדיבור המקוריות של Apple"),
            .voices: ("List installed native speech voices", "רשימת קולות הדיבור המקוריים המותקנים"),
            .synthesize: ("Create an audio file with a native speech voice", "יצירת קובץ שמע באמצעות קול דיבור מקורי")
        ]
        return HanlinSpeechSynthesisOperation.allCases.map { operation in
            var properties: [String: Any] = ["operation": ["type": "string", "const": operation.rawValue]]
            var required = ["operation"]
            if operation != .capabilities {
                properties["language"] = ["type": "string", "minLength": 1, "maxLength": 128,
                    "description": "Native language identifier. voices applies exact case-insensitive matching; synthesis uses Apple's native language selection."]
            }
            if operation == .synthesize {
                properties.merge([
                    "text": ["type": "string", "minLength": 1, "maxLength": HanlinSpeechSynthesisRequest.maximumTextUTF16Count,
                        "description": "Plain text only; at most10000 UTF-16 code units and40000 UTF-8 bytes. The service does not interpret SSML."],
                    "voiceIdentifier": ["type": "string", "minLength": 1, "maxLength": 512],
                    "rate": ["type": "number", "minimum": 0, "maximum": 1],
                    "pitchMultiplier": ["type": "number", "minimum": 0.5, "maximum": 2, "default": 1],
                    "volume": ["type": "number", "minimum": 0, "maximum": 1, "default": 1],
                    "outputMode": outputMode, "container": container,
                    "maximumOutputBytes": ["type": "integer", "minimum": 1,
                        "maximum": HanlinSpeechSynthesisRequest.outputByteLimit, "default": 16 * 1024 * 1024],
                    "maximumAudioSeconds": ["type": "number", "minimum": 0.01, "maximum": 120, "default": 60],
                    "timeoutSeconds": ["type": "number", "minimum": 0.01, "maximum": 120, "default": 60]
                ]) { _, value in value }
                required.append("text")
            }
            var request = object(properties, required: required)
            if operation == .synthesize {
                request["not"] = ["required": ["language", "voiceIdentifier"]]
            }
            var responseProperties: [String: Any] = ["operation": ["type": "string", "const": operation.rawValue],
                "voices": ["type": "array", "items": nativeVoice]]
            var responseRequired = ["operation", "voices"]
            if operation == .capabilities {
                responseProperties["capabilities"] = capabilities; responseRequired.append("capabilities")
            }
            if operation == .synthesize {
                responseProperties["voice"] = nativeVoice; responseProperties["output"] = receipt
                responseRequired += ["voice", "output"]
            }
            let title = titles[operation]!
            var entry = descriptor(operationID: "speechSynthesis." + operation.rawValue,
                family: "speechSynthesis", framework: "AVFAudio", english: title.0, hebrew: title.1,
                request: request, response: object(responseProperties, required: responseRequired),
                swiftSymbol: "HanlinAppleSpeechSynthesisService.execute(_: HanlinSpeechSynthesisRequest, outputURL: URL?, progress:) async throws -> HanlinSpeechSynthesisResult",
                sourceFile: "HanlinAppleSpeechSynthesisService.swift", sideEffect: operation == .synthesize ? "write" : "read",
                limitations: [
                    "Apple AVSpeechSynthesizer.write produces real PCM buffers and AVAudioFile writes the actual CAF/WAVE container. There is no custom synthesis, external TTS request, playback engine, microphone, audio-session mutation, implicit voice installation or permission prompt.",
                    "Only currently returned installed non-personal native voices are admitted. Personal voices are excluded even when a process already has personal-voice authorization; an original explicit Host UI grant is not implemented here. An unavailable voice or unsupported language is an error, never a silent default replacement. Without a selector Apple's available system default is used and its actual identity is returned.",
                    "Voice discovery runs on a serial background queue, keeping Apple's synchronous lookup off the UI actor. Each synthesis call owns a native actor on Apple's original DispatchSerialQueue executor; constructor, utterance, write and stop remain there, outside the main actor and the shared cooperative executor. The deadline releases a pending lookup and discards its late read-only result. Cancellation cannot forcibly interrupt synchronous Apple constructor/write/stop calls; teardown completes when those calls return. No synthesis starts from a discarded lookup.",
                    "Plain text is bounded to10000 UTF-16 units and40000 UTF-8 bytes. Native PCM bytes, completed container bytes, generated audio duration and the lookup/synthesis deadline are bounded. A native format change, empty audio, output overflow, timeout or cancellation fails without publishing a partial file.",
                    "File output uses only the typed destination issued by the original Host. JSON paths, URLs and serialized grants are rejected. Original HanlinAppleResourceOutput stages privately and commits with an exclusive native rename; existing destinations are never replaced. Inline output contains the actual completed native bytes. The Host still owns quota and artifact registration.",
                    "Receipts preserve native voice identifiers, effective utterance settings, exact decimal-string frame/PCM/file byte counts, input PCM format, actual reopened file format and SHA256. Duration seconds are explicitly derived from native frame count/sample rate. Native quality/gender raw values are retained.",
                    "Progress reports genuine written frames and duration without estimating a percentage. The host progress callback must return cooperatively. Cancellation before commit removes call-owned staging; cancellation after a successful exclusive commit preserves its acknowledgment. Failed calls are not automatically replayed.",
                    "The original App TextToSpeech lazy initialization and voice lookup fixes remain its playback implementation. Family source/native, iOS compilation, Host/SDK/tool/UI and full-app/device acceptance are recorded separately; this leaf does not globally expose the family."
                ])
            entry.frameworks = ["AVFoundation", "AVFAudio", "Foundation", "UniformTypeIdentifiers"]
            entry.allowedContexts = ["mainApplication", "backgroundTask"]
            entry.presentation = ["activity": "Actual local voice lookup and audio-frame production",
                "result": "Returned native voice, real audio duration and original Host audio artifact",
                "composer": "Plain text and a returned installed voice identity or native language identifier",
                "open": "Only an original issued audio file reference may open or share the completed artifact."]
            entry.errorSemantics = ["Unknown/null/irrelevant fields and invalid bounds fail admission.",
                "Unavailable or personal voices fail explicitly; no silent language or voice substitution.",
                "Native output errors, cancellation and deadlines never become successful empty audio. A completed file acknowledgment survives late cancellation."]
            entry.documentationURLs = ["https://developer.apple.com/documentation/avfaudio/avspeechsynthesizer",
                "https://developer.apple.com/documentation/avfaudio/avspeechsynthesisvoice",
                "https://developer.apple.com/documentation/avfaudio/avaudiofile"]
            entry.examples = [.init(consumer: "swift", language: "swift",
                code: operation == .synthesize ? "let result = try await HanlinAppleSpeechSynthesisService().execute(validatedRequest, outputURL: authorizedNewAudioURL)" :
                    "let result = try await HanlinAppleSpeechSynthesisService().execute(.init(operation: .\(operation.rawValue)))",
                verification: "sourceReviewed;nativeGateNOT_RUN;consumerBindingNOT_RUN")]
            return entry
        }
    }
}
