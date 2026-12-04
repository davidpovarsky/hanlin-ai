import Foundation

extension HanlinAppleCapabilityCatalog {
    static var musicUnderstandingOperations: [HanlinAppleCapabilityDescriptor] {
        let analysis: [String: Any] = ["type": "string", "enum": HanlinMusicAnalysis.allCases.map(\.rawValue)]
        let scalar = object([
            "finiteValue": number,
            "specialValue": ["type": "string", "enum": ["positive_infinity", "negative_infinity", "not_a_number"]]
        ])
        let time = object([
            "value": string, "timescale": ["type": "integer"], "epoch": string,
            "flags": ["type": "integer", "minimum": 0], "kind": string, "seconds": number
        ], required: ["value", "timescale", "epoch", "flags", "kind"])
        let range = object(["start": time, "duration": time], required: ["start", "duration"])
        let timed = object(["time": time, "value": scalar], required: ["time", "value"])
        let ranged = object(["range": range, "value": scalar], required: ["range", "value"])
        func array(_ item: [String: Any]) -> [String: Any] { ["type": "array", "items": item] }
        let measurements = object([
            "instrumentActivity": object([
                "ranges": ["type": "object", "additionalProperties": array(range)],
                "activity": ["type": "object", "additionalProperties": array(timed)]
            ], required: ["ranges", "activity"]),
            "loudness": object(["integrated": timed, "momentary": array(timed), "shortTerm": array(timed), "peak": timed],
                               required: ["integrated", "momentary", "shortTerm", "peak"]),
            "pace": array(ranged),
            "rhythm": object(["beats": array(time), "bars": array(time), "beatsPerMinute": scalar], required: ["beats", "bars"]),
            "structure": object(["sections": array(range), "segments": array(range), "phrases": array(range)],
                                required: ["sections", "segments", "phrases"]),
            "key": array(object(["range": range, "tonic": string, "mode": string], required: ["range", "tonic", "mode"]))
        ])
        let capabilities = object([
            "apiAvailable": boolean, "declaredAnalyses": array(analysis), "minimumOSVersion": string,
            "modelReadiness": string, "unavailableReason": string
        ], required: ["apiAvailable", "declaredAnalyses", "minimumOSVersion", "modelReadiness"])
        let response = object([
            "operation": string, "capabilities": capabilities, "requestedAnalyses": array(analysis), "result": measurements
        ], required: ["operation", "requestedAnalyses"])
        return HanlinMusicUnderstandingOperation.allCases.map { operation in
            var properties: [String: Any] = ["operation": ["type": "string", "const": operation.rawValue]]
            var required = ["operation"]
            if operation == .analyze {
                properties["audioBase64"] = ["type": "string", "minLength": 1, "contentEncoding": "base64"]
                properties["analyses"] = ["type": "array", "minItems": 1, "uniqueItems": true, "items": analysis,
                    "description": "Explicit native analysis selection. Only these analyses are requested; no expensive analysis is added automatically."]
                required.append("analyses")
            }
            var entry = descriptor(operationID: "music_understanding." + operation.rawValue,
                family: "music_understanding", framework: "MusicUnderstanding",
                english: operation == .capabilities ? "Inspect the public MusicUnderstanding API availability" : "Analyze authorized music with Apple's original session",
                hebrew: operation == .capabilities ? "בדיקת זמינות ממשק MusicUnderstanding המקורי" : "ניתוח מוזיקה מורשית באמצעות השירות המקורי של Apple",
                request: object(properties, required: required), response: response,
                swiftSymbol: "HanlinAppleMusicUnderstandingService.execute(_: HanlinMusicUnderstandingRequest, input: HanlinAppleResourceInput?) async throws -> HanlinMusicUnderstandingResult",
                sourceFile: "HanlinAppleMusicUnderstandingService.swift", sideEffect: "read",
                limitations: [
                    "Public MusicUnderstandingSession API verified in the installed iOS/macOS 27 SDK. Runtime API availability requires OS 27; discovery does not instantiate a model or request permission.",
                    "The declared analysis list is the public SDK surface, not a statement that local models are ready. Apple exposes no readiness probe here; native initialization/analysis errors are preserved.",
                    "Only caller-selected instrument activity, loudness, pace, rhythm, structure and/or key are requested. Native optional outputs remain absent when Apple does not produce them.",
                    "Exactly one inline audio value or original host-authorized resource is required. Original file snapshot coordination, MIME hints and native external-reference restrictions are reused; paths/URLs are not accepted in JSON.",
                    "No microphone, recording, playback engine, model download manager or persistent analysis store is introduced. Protected media is rejected.",
                    "Each request owns its original native MusicUnderstandingSession. Task cancellation invokes native session.cancel(); input snapshots remain alive until actual native completion or failure.",
                    "Original HanlinMediaTime/Range contracts retain exact CMTime value/timescale/epoch/flags/kind; Int64 value and epoch remain JSON strings for Swift/JavaScript parity. Non-finite scalar values such as silent-audio loudness are explicitly tagged; they are never serialized as invalid JSON or replaced with zero.",
                    "This family returns final analysis values. Incremental loudness-event exposure, original host/agent/SDK/UI binding and device-specific model acceptance are separate remaining gates."
                ])
            entry.frameworks = ["MusicUnderstanding", "AVFoundation", "CoreMedia"]
            entry.allowedContexts = ["mainApplication", "appIntent", "backgroundTask"]
            entry.presentation = [
                "activity": "actual selected native analyses and cancellation lifetime; no invented progress percentage",
                "result": "original media timing, instrument intervals, loudness, pace, beats/bars, structural sections and musical key only when returned",
                "composer": "authorized audio and explicit analysis selection",
                "open": "Original host-authorized source media reference; MusicUnderstanding does not supply an Apple item deep link."
            ]
            entry.documentationURLs = ["https://developer.apple.com/documentation/musicunderstanding",
                                       "https://developer.apple.com/documentation/musicunderstanding/musicunderstandingsession"]
            entry.errorSemantics = [
                "Invalid operation/unknown fields/explicit null/ambiguous input/empty or duplicate analyses fail before native access.",
                "Native invalid asset, protected-content, model and analysis errors propagate without fake success or fallback results.",
                "Cancellation throws CancellationError and calls native cancel; it is not an empty successful analysis."
            ]
            let example = operation == .capabilities
                ? "let result = try await HanlinAppleMusicUnderstandingService().execute(.init(operation: .capabilities))"
                : "var request = HanlinMusicUnderstandingRequest(operation: .analyze)\nrequest.analyses = [.loudness]\nlet result = try await HanlinAppleMusicUnderstandingService().execute(request, input: .fileURL(authorizedAudioURL))"
            entry.examples = [.init(consumer: "swift", language: "swift", code: example, verification: "sourceReviewed; nativeExecutionNOT_RUN")]
            return entry
        }
    }
}
