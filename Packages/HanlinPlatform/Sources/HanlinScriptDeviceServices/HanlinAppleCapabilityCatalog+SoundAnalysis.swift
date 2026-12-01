import Foundation

extension HanlinAppleCapabilityCatalog {
    static var soundAnalysisOperations: [HanlinAppleCapabilityDescriptor] {
        let decimalInt64: [String: Any] = ["type": "string", "pattern": "^(0|-?[1-9][0-9]*)$",
            "description": "Canonical decimal Int64; a string preserves all frame/time positions across JavaScript JSON."]
        let time = object(["value": decimalInt64, "timescale": ["type": "integer", "minimum": 1, "maximum": Int32.max],
                           "epoch": decimalInt64, "flags": ["type": "integer", "minimum": 0, "maximum": UInt32.max],
                           "seconds": number], required: ["value", "timescale", "epoch", "flags", "seconds"])
        let range = object(["start": ["$ref": "#/$defs/HanlinAppleSoundTime"],
                            "duration": ["$ref": "#/$defs/HanlinAppleSoundTime"]], required: ["start", "duration"])
        let format = object([
            "sampleRate": ["type": "number", "exclusiveMinimum": 0],
            "channelCount": ["type": "integer", "minimum": 1, "maximum": UInt32.max],
            "commonFormat": ["type": "string", "enum": HanlinSoundPCMCommonFormat.allCases.map(\.rawValue)],
            "interleaved": boolean
        ], required: ["sampleRate", "channelCount", "commonFormat", "interleaved"])
        let chunk = object([
            "framePosition": decimalInt64, "frameCount": ["type": "integer", "minimum": 1, "maximum": UInt32.max],
            "planes": ["type": "array", "minItems": 1, "items": ["type": "string", "contentEncoding": "base64"],
                       "description": "Interleaved: one plane. Non-interleaved: one plane per channel. Each plane must exactly match frameCount, native sample width, and interleaving; native AudioBuffer UInt32 byte capacity is enforced."]
        ], required: ["framePosition", "frameCount", "planes"])
        let classification = object(["identifier": string, "confidence": ["type": "number", "minimum": 0, "maximum": 1]],
                                    required: ["identifier", "confidence"])
        let window = object([
            "timeRange": ["$ref": "#/$defs/HanlinAppleSoundTimeRange"],
            "classifications": ["type": "array", "items": ["$ref": "#/$defs/HanlinAppleSoundClassification"]]
        ], required: ["timeRange", "classifications"])
        let constraint = object([
            "kind": ["type": "string", "enum": ["enumeratedDurations", "durationRange"]],
            "enumeratedDurations": ["type": "array", "items": ["$ref": "#/$defs/HanlinAppleSoundTime"]],
            "durationRange": ["$ref": "#/$defs/HanlinAppleSoundTimeRange"]
        ], required: ["kind", "enumeratedDurations"])
        let info = object([
            "classifier": ["type": "string", "enum": HanlinSoundClassifier.allCases.map(\.rawValue)],
            "nativeClassifierIdentifier": string, "knownClassifications": ["type": "array", "items": string],
            "windowDuration": ["$ref": "#/$defs/HanlinAppleSoundTime"],
            "windowDurationConstraint": ["$ref": "#/$defs/HanlinAppleSoundWindowConstraint"],
            "overlapFactor": ["type": "number", "minimum": 0, "exclusiveMaximum": 1]
        ], required: ["classifier", "nativeClassifierIdentifier", "knownClassifications", "windowDuration", "windowDurationConstraint", "overlapFactor"])
        let failure = object(["domain": string, "code": integer, "description": string],
                             required: ["domain", "code", "description"])
        let definitions: [String: Any] = [
            "HanlinAppleSoundTime": time, "HanlinAppleSoundTimeRange": range, "HanlinSoundPCMFormat": format,
            "HanlinSoundPCMChunk": chunk, "HanlinAppleSoundClassification": classification, "HanlinAppleSoundWindow": window,
            "HanlinAppleSoundWindowConstraint": constraint, "HanlinAppleSoundClassifierInfo": info,
            "HanlinAppleSoundFailure": failure
        ]
        var response = object([
            "operation": string, "completionStatus": ["type": "string", "enum": ["completed", "partial"]],
            "failure": ["$ref": "#/$defs/HanlinAppleSoundFailure"],
            "classifierInfo": ["$ref": "#/$defs/HanlinAppleSoundClassifierInfo"],
            "observedWindowCount": ["type": "integer", "minimum": 0],
            "windows": ["type": "array", "items": ["$ref": "#/$defs/HanlinAppleSoundWindow"]],
            "windowsIncluded": boolean, "inputPCMFormat": ["$ref": "#/$defs/HanlinSoundPCMFormat"],
            "inputFrameCount": ["type": "string", "pattern": "^(0|[1-9][0-9]*)$"],
            "inputDiscontinuityCount": ["type": "integer", "minimum": 0],
            "warnings": ["type": "array", "items": string]
        ], required: ["operation", "completionStatus", "observedWindowCount", "windows", "windowsIncluded", "warnings"])
        response["$defs"] = definitions
        let properties: [String: Any] = [
            "classifier": ["type": "string", "enum": HanlinSoundClassifier.allCases.map(\.rawValue), "default": "version1"],
            "windowDurationSeconds": ["type": "number", "exclusiveMinimum": 0,
                "description": "Apple rounds unsupported window durations according to its native constraint. The response reports the effective CMTime and complete constraint."],
            "overlapFactor": ["type": "number", "minimum": 0, "exclusiveMaximum": 1, "default": 0.5,
                "description": "Installed SDK27 specifies [0,1). Increasing overlap increases native computational work."],
            "identifiers": ["type": "array", "items": ["type": "string", "minLength": 1],
                "description": "Exact identifiers from classifier_info. Omit for all native classifications; an empty list selects none."],
            "minimumConfidence": ["type": "number", "minimum": 0, "maximum": 1],
            "maximumClassificationsPerWindow": ["type": "integer", "minimum": 0,
                "description": "Optional caller-selected count after identifier/confidence filtering. Omit for all; zero retains the real time window with an empty classification list."],
            "includeWindows": ["type": "boolean", "default": true,
                "description": "False streams actual windows through progress without retaining them in the final result; observedWindowCount remains the actual native count."],
            "audioBase64": ["type": "string", "contentEncoding": "base64", "minLength": 1,
                "description": "Exactly one source: inline encoded audio or an authorized resource supplied by the host/Swift SDK. No arbitrary path or remote URL is resolved by this service."],
            "pcmFormat": ["$ref": "#/$defs/HanlinSoundPCMFormat"],
            "chunks": ["type": "array", "items": ["$ref": "#/$defs/HanlinSoundPCMChunk"],
                "description": "Ordered, copied PCM buffers. Positions strictly increase; native gaps/overlaps are allowed and reported as discontinuities. Swift callers can use the same service with an AsyncSequence."]
        ]
        let titles: [HanlinSoundAnalysisOperation: (String, String)] = [
            .classifierInfo: ("Inspect Apple's sound classifier and supported labels", "בדיקת מסווג הצלילים המקורי והתוויות הנתמכות"),
            .analyzeFile: ("Classify sounds in an authorized audio file", "זיהוי צלילים בקובץ שמע מורשה"),
            .analyzePCM: ("Classify sounds in caller-owned PCM buffers", "זיהוי צלילים במאגרי PCM שבבעלות הקורא")
        ]
        return HanlinSoundAnalysisOperation.allCases.map { operation in
            var requestProperties = properties.filter { operation.requestKeys.contains($0.key) }
            requestProperties["operation"] = ["type": "string", "const": operation.rawValue]
            var required = ["operation"]
            if operation == .analyzePCM { required += ["pcmFormat", "chunks"] }
            var request = object(requestProperties, required: required)
            request["$defs"] = definitions
            let title = titles[operation]!
            var entry = descriptor(operationID: "sound_analysis." + operation.rawValue, family: "sound_analysis",
                framework: "SoundAnalysis", english: title.0, hebrew: title.1, request: request, response: response,
                swiftSymbol: "HanlinAppleSoundAnalysisService.execute(_: HanlinSoundAnalysisRequest, input: HanlinAppleResourceInput?, progress: ProgressHandler?) async throws -> HanlinSoundAnalysisResult",
                sourceFile: "HanlinAppleSoundAnalysisService.swift", sideEffect: "read", requiresPermission: false,
                limitations: [
                    "One Apple SNClassifySoundRequest.version1 implementation serves files, finite PCM requests, and the public Swift analyzePCMStream AsyncSequence seam. Custom external CoreML models are not declared by this contract.",
                    "The service analyzes only supplied audio. It never starts a microphone, recording session, AVAudioEngine, or permission prompt. The original authorized capture owner supplies copied PCM values when needed.",
                    "classifier_info returns the actual native knownClassifications, effective window duration, allowed native durations/range, and overlap. Classifier construction and real inference can still fail for native model/hardware/resource reasons.",
                    "Installed SDK27 defines overlap in [0,1), although the online property prose describes an inclusive upper bound. The SDK contract is applied; unsupported window durations are adjusted by Apple and reported.",
                    "Apple's built-in classifier analyzes the first audio channel and performs native resampling when necessary. No fabricated multichannel aggregation or interpretation of unsupported classes is added.",
                    "Frame positions and CMTime value/epoch use decimal strings for lossless Int64 JSON transport. Buffer frame counts, channel counts and per-plane bytes respect actual AVAudio/CoreAudio UInt32 representations.",
                    "Native PCM analysis can block for backpressure and runs on a call-owned non-realtime queue. Callers copy tap buffers before they expire. The AsyncSequence producer must cooperate with Swift task cancellation.",
                    "Cancellation removes the native request. File snapshots are retained until the native asynchronous completion callback confirms analysis stopped; no original file is changed.",
                    "Progress reports actual native windows, their source time ranges and classifications. There is no invented percentage or progress for unobserved audio.",
                    "includeWindows:false reduces final-result retention while preserving streamed windows and counts. The caller selects result filters and limits; Hanlin adds no audio-duration, buffer-count or concurrency quota."
                ])
            entry.allowedContexts = ["mainApplication", "appIntent", "backgroundTask"]
            entry.presentation = [
                "activity": "actual analyzed-window progress, native cancellation and explicit partial failure",
                "result": "interactive audio timeline with source time ranges, native class confidence and effective classifier settings",
                "composer": "authorized audio source; native classifier labels, duration, overlap and caller-selected confidence/count filters",
                "open": "Play the authorized source in the existing native audio preview; no unsupported SoundAnalysis app URL."
            ]
            entry.documentationURLs = [
                "https://developer.apple.com/documentation/soundanalysis/snclassifysoundrequest",
                "https://developer.apple.com/documentation/soundanalysis/snaudiofileanalyzer",
                "https://developer.apple.com/documentation/soundanalysis/snaudiostreamanalyzer",
                "https://developer.apple.com/videos/play/wwdc2021/10036/"
            ]
            entry.errorSemantics = [
                "Unknown fields, explicit nulls, invalid file/PCM sources, malformed base64 and incompatible parameter combinations fail before analysis.",
                "Unknown classification identifiers fail against the actual native classifier's labels. Native model, file, buffer and inference errors retain their NSError domain, code and description.",
                "A native failure after real windows returns completionStatus:partial with those windows/count and explicit failure details. A zero-window failure throws. A completed short/empty input can legitimately produce zero native windows.",
                "Task cancellation throws CancellationError and waits for native request/file lifetime cleanup. A PCM producer that ignores Swift cancellation cannot be forcibly terminated by this service."
            ]
            var example = "var request = HanlinSoundAnalysisRequest(operation: ." + String(describing: operation) + ")\n"
            switch operation {
            case .classifierInfo:
                example += "let result = try await HanlinAppleSoundAnalysisService().execute(request)"
            case .analyzeFile:
                example += "request.minimumConfidence = 0.5\n"
                example += "let result = try await HanlinAppleSoundAnalysisService().execute(request, input: .fileURL(authorizedAudioURL))"
            case .analyzePCM:
                example += "// Copy the caller-owned native tap buffer before returning from its callback.\n"
                example += "let format = try HanlinSoundPCMFormat(nativeFormat: buffer.format)\n"
                example += "let chunk = try HanlinSoundPCMChunk.copying(buffer, atFramePosition: framePosition)\n"
                example += "request.pcmFormat = format\nrequest.chunks = [chunk]\n"
                example += "let result = try await HanlinAppleSoundAnalysisService().execute(request)"
            }
            entry.examples = [.init(consumer: "swift", language: "swift", code: example,
                                    verification: "sourceReviewed; nativeExecutionNOT_RUN")]
            return entry
        }
    }
}
