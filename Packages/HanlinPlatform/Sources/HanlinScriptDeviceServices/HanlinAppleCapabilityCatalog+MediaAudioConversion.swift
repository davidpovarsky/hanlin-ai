import Foundation

extension HanlinAppleCapabilityCatalog {
    /// Additive descriptors for the original media family. Composition into the
    /// global catalog remains with its owner; this is not a second registry.
    public static var mediaAudioConversionOperations: [HanlinAppleCapabilityDescriptor] {
        let count: [String: Any] = ["type": "string", "pattern": "^(0|[1-9][0-9]*)$"]
        let uint32: [String: Any] = ["type": "integer", "minimum": 0, "maximum": UInt32.max]
        let binary: [String: Any] = ["type": "string", "contentEncoding": "base64"]
        let pcm = object([
            "sampleRate": ["type": "number", "minimum": 8_000, "maximum": 384_000,
                "description": "Explicit requested rate within Hanlin policy. Actual native conversion support is evaluated on the supplied source."],
            "channelCount": ["type": "integer", "minimum": 1, "maximum": 32],
            "commonFormat": ["type": "string", "enum": HanlinSoundPCMCommonFormat.allCases.map(\.rawValue)],
            "interleaved": boolean
        ], required: ["sampleRate", "channelCount", "commonFormat", "interleaved"])
        let format = object([
            "sampleRate": number, "formatID": uint32, "formatFlags": uint32,
            "bytesPerPacket": uint32, "framesPerPacket": uint32, "bytesPerFrame": uint32,
            "channelCount": uint32, "bitsPerChannel": uint32,
            "commonFormat": ["type": "string", "enum": HanlinSoundPCMCommonFormat.allCases.map(\.rawValue)],
            "interleaved": boolean, "channelLayoutTag": uint32, "channelLayoutChannelCount": uint32,
            "channelLayoutData": binary
        ], required: ["sampleRate", "formatID", "formatFlags", "bytesPerPacket", "framesPerPacket",
            "bytesPerFrame", "channelCount", "bitsPerChannel", "interleaved"])
        let settings = object([
            "channelMap": ["type": "array", "items": integer], "downmix": boolean, "dither": boolean,
            "sampleRateConverterQuality": integer, "sampleRateConverterAlgorithm": string,
            "primeMethod": integer, "leadingPrimeFrames": uint32, "trailingPrimeFrames": uint32
        ], required: ["channelMap", "downmix", "dither", "sampleRateConverterQuality", "primeMethod",
            "leadingPrimeFrames", "trailingPrimeFrames"])
        let capabilities = object([
            "requestedTarget": ["$ref": "#/$defs/HanlinMediaAudioTargetPCMFormat"],
            "requestedContainer": ["type": "string", "enum": HanlinMediaAudioContainer.allCases.map(\.rawValue)],
            "sourceFrameCount": count, "sourceFileFormat": ["$ref": "#/$defs/HanlinMediaAudioFormatDescription"],
            "inputProcessingFormat": ["$ref": "#/$defs/HanlinMediaAudioFormatDescription"],
            "targetProcessingFormat": ["$ref": "#/$defs/HanlinMediaAudioFormatDescription"],
            "converterAvailable": boolean, "fileWriterVerified": boolean,
            "converterSettings": ["$ref": "#/$defs/HanlinMediaAudioConverterSettings"]
        ], required: ["requestedTarget", "requestedContainer", "sourceFrameCount", "sourceFileFormat",
            "inputProcessingFormat", "targetProcessingFormat", "converterAvailable", "fileWriterVerified"])
        let receipt = object([
            "committed": boolean, "outputMode": ["type": "string", "enum": ["file", "inline"]],
            "fileType": string, "contentType": string, "fileExtension": string, "byteCount": count, "sha256": string,
            "inputFramesRead": count, "outputFramesWritten": count, "verifiedFileFrameCount": count,
            "duration": ["$ref": "#/$defs/HanlinMediaTime"],
            "fileFormat": ["$ref": "#/$defs/HanlinMediaAudioFormatDescription"],
            "processingFormat": ["$ref": "#/$defs/HanlinMediaAudioFormatDescription"], "data": binary
        ], required: ["committed", "outputMode", "fileType", "contentType", "fileExtension", "byteCount", "sha256",
            "inputFramesRead", "outputFramesWritten", "verifiedFileFrameCount", "duration", "fileFormat", "processingFormat"])
        // Reuse the original Media time schema without changing its owned
        // catalog file or introducing a second native time representation.
        guard let original = mediaOperations.first,
              let originalResponse = try? JSONSerialization.jsonObject(with: Data(original.responseSchemaJSON.utf8)) as? [String: Any],
              let originalDefinitions = originalResponse["$defs"] as? [String: Any],
              let originalTime = originalDefinitions["HanlinMediaTime"] else {
            preconditionFailure("Original Media time schema is required")
        }
        var definitions: [String: Any] = ["HanlinMediaTime": originalTime]
        // This schema names the bounded projection, not a different Swift PCM
        // type; the unbounded SoundAnalysis schema keeps its original name.
        definitions["HanlinMediaAudioTargetPCMFormat"] = pcm
        definitions["HanlinMediaAudioFormatDescription"] = format
        definitions["HanlinMediaAudioConverterSettings"] = settings
        definitions["HanlinMediaAudioConversionCapabilities"] = capabilities
        definitions["HanlinMediaAudioConversionReceipt"] = receipt
        let fields: [String: Any] = [
            "inputBase64": ["type": "array", "minItems": 1, "maxItems": 1,
                "items": ["type": "string", "minLength": 1, "contentEncoding": "base64"],
                "description": "Exactly one inline input or one original host-authorized typed input. No URL/path/grant is accepted in JSON."],
            "targetFormat": ["$ref": "#/$defs/HanlinMediaAudioTargetPCMFormat"],
            "container": ["type": "string", "enum": HanlinMediaAudioContainer.allCases.map(\.rawValue)],
            "channelMap": ["type": "array", "minItems": 1, "maxItems": 32,
                "items": ["type": "integer", "minimum": -1, "maximum": 31],
                "description": "One source-channel index per target channel. -1 is silence. Native source bounds are checked. Cannot be combined with downmix."],
            "downmix": ["type": "boolean", "description": "Explicit Apple downmix option. A channel-count change requires true or an explicit channelMap."],
            "dither": ["type": "boolean", "description": "Original native dither switch. Omission retains Apple's default."],
            "quality": ["type": "string", "enum": HanlinMediaAudioQuality.allCases.map(\.rawValue)],
            "algorithm": ["type": "string", "enum": HanlinMediaAudioAlgorithm.allCases.map(\.rawValue)],
            "outputMode": ["type": "string", "enum": ["file", "inline"], "default": "file"]
        ]
        return HanlinMediaAudioConversionOperation.allCases.map { operation in
            var requestFields = fields.filter { operation.requestKeys.contains($0.key) }
            requestFields["operation"] = ["type": "string", "const": operation.rawValue]
            var request = object(requestFields, required: ["operation", "targetFormat", "container"])
            request["not"] = ["required": ["channelMap", "downmix"]]
            request["$defs"] = definitions
            var response = object([
                "operation": ["type": "string", "const": operation.rawValue],
                "capabilities": ["$ref": "#/$defs/HanlinMediaAudioConversionCapabilities"],
                "receipt": ["$ref": "#/$defs/HanlinMediaAudioConversionReceipt"],
                "warnings": ["type": "array", "items": string]
            ], required: ["operation", "capabilities", "warnings"])
            response["$defs"] = definitions
            var entry = descriptor(operationID: "media." + operation.rawValue, family: "media", framework: "AVFAudio",
                english: operation == .capabilities ? "Inspect explicit native audio conversion" : "Convert an audio file with native PCM settings",
                hebrew: operation == .capabilities ? "בדיקת המרת שמע מקורית לפורמט מפורש" : "המרת קובץ שמע בהגדרות PCM מקוריות",
                request: request, response: response,
                swiftSymbol: "HanlinAppleMediaService.executeAudioConversion(_: HanlinMediaAudioConversionRequest, inputs: [HanlinAppleResourceInput], outputURL: URL?, progress: ProgressHandler?) async throws -> HanlinMediaAudioConversionResult",
                sourceFile: "HanlinAppleMediaService+AudioConversion.swift",
                sideEffect: operation == .capabilities ? "read" : "writeNewAuthorizedFiles",
                limitations: [
                    "Uses one AVAudioConverter with its original input-block conversion API and AVAudioFile. No capture, playback, audio-session mutation, Speech resampling, model setup, network service or alternative encoder is created.",
                    "One original bounded immutable snapshot must contain exactly one self-contained audio track and no protected content. Apple must accept that file through AVAudioFile; this is not arbitrary audiovisual-track extraction.",
                    "The required target is the unchanged HanlinSoundPCMFormat value type. Rate bounds of 8000...384000 Hz and 1...32 channels are Hanlin admission policy, not a promise that every native conversion exists.",
                    "WAV and CAF PCM output are explicit. Apple stores PCM files interleaved even when processing buffers are deinterleaved; requested target, native processing format, stored ASBD and actual frame counts are separate response fields.",
                    "More than two target channels require the source's actual native channel layout and unchanged channel count. Channel-map indices are checked against that actual source; no speaker layout is inferred.",
                    "Capabilities initializes the actual converter but writes no file. converterAvailable does not prove file-container acceptance; fileWriterVerified remains false until an actual conversion is closed and read back.",
                    "The actual tested AVAudioFile writer stores Float64 WAV/CAF requests as Float32 even while its processing ASBD remains Float64. The service rejects that precision change without publishing. Float64 converter feasibility is not Float64 file-output support.",
                    "Opaque CAF snapshots use a MIME value returned by Apple's AudioFile registry only after native file-type identification. Original restricted AVURLAsset protected-content, single-audio-track and self-contained checks remain mandatory; no metadata error grants admission.",
                    "Trusted Swift limits default to 1 GiB file /32 MiB inline, 1 billion input/output frames, 2 hours, a 600-second cooperative deadline and 8192-frame buffers. The original Media input policy remains unchanged. JSON cannot increase those limits.",
                    "Predicted PCM bytes are checked before each native write; actual staged bytes are checked after every bounded write and native close. One bounded native write/container overhead can precede a failing size check, but no over-limit result is published.",
                    "Cancellation/deadline checks run between native calls and inside input callbacks. An individual synchronous Apple constructor/read/write/convert call cannot be interrupted mid-call.",
                    "The original ResourceOutput primitive owns staging and exclusive commit. The native receipt has no fabricated export preset or arbitrary path. Global catalog, Tool/Host registration and App acceptance are separate composition gates."
                ])
            entry.frameworks = ["AVFAudio", "AVFoundation", "CoreMedia", "AudioToolbox"]
            entry.allowedContexts = ["mainApplication", "appIntent", "backgroundTask"]
            entry.exposure = ["swift": "exposed", "sdk": "notExposed", "agent": "notExposed", "agentFreeCode": "notExposed",
                "expo": "notExposed", "nativescript": "notExposed", "builtinTool": "notExposed"]
            entry.documentationURLs = [
                "https://developer.apple.com/documentation/avfaudio/avaudioconverter",
                "https://developer.apple.com/documentation/avfaudio/avaudiofile",
                "https://developer.apple.com/documentation/avfaudio/avaudioformat",
                "https://developer.apple.com/documentation/avfaudio/avaudioconverterinputblock"
            ]
            entry.errorSemantics = [
                "Unknown/null keys, invalid target values, ambiguous resources and operation-inapplicable fields fail before native input access. Known-operation wire admission uses the original Media policy before Data/JSON allocation.",
                "Native unsupported converter/container/format errors are preserved; no fallback format or synthetic success receipt is returned.",
                "Cancellation, deadline, bounds or native failures before exclusive publication remove call-owned staging. Existing destinations are never overwritten.",
                "After a successful exclusive file commit, its receipt survives late cancellation. The service does not automatically replay an acknowledged or ambiguous write."
            ]
            entry.presentation = ["activity": "actual consumed input frames and native conversion stages",
                "result": "actual file and processing formats, frame counts, duration, byte count, hash and original issued output artifact",
                "composer": "explicit target PCM coordinates/container and optional native conversion settings",
                "open": "only an original Host-issued file reference after successful registration; no invented URL"]
            var example = "var request = HanlinMediaAudioConversionRequest(operation: ." + String(describing: operation) +
                ", targetFormat: .init(sampleRate: 48000, channelCount: 2, commonFormat: .int16, interleaved: false), container: .wav)\n"
            example += "request.channelMap = [0, 1]\n"
            example += "let result = try await HanlinAppleMediaService().executeAudioConversion(request, inputs: [.fileURL(authorizedStereoAudioURL)]"
            if operation == .convertAudio { example += ", outputURL: newAuthorizedOutputURL" }
            example += ")"
            entry.examples = [.init(consumer: "swift", language: "swift", code: example,
                verification: "sourceReviewed; nativeExecutionNOT_RUN")]
            return entry
        }
    }
}
