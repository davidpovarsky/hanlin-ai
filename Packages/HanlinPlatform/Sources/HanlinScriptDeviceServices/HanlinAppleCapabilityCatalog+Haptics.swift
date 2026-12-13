import Foundation

extension HanlinAppleCapabilityCatalog {
    /// Family descriptors only. The original global catalog and Host remain the
    /// sole owners of registration, foreground/session admission and dispatch.
    public static var hapticsDescriptors: [HanlinAppleCapabilityDescriptor] {
        let number: [String: Any] = ["type": "number"]
        let failure = object([
            "domain": string, "code": ["type": "integer"], "message": string
        ], required: ["domain", "code", "message"])
        let eventType: [String: Any] = ["type": "string", "enum": HanlinAppleHapticEventType.allCases.map(\.rawValue)]
        let range = object(["minimum": number, "maximum": number, "defaultValue": number],
                           required: ["minimum", "maximum", "defaultValue"])
        var parameter = object([
            "eventType": eventType, "parameter": ["type": "string", "enum": ["intensity", "sharpness"]],
            "range": range, "error": failure
        ], required: ["eventType", "parameter"])
        parameter["oneOf"] = [
            ["required": ["range"], "not": ["required": ["error"]]],
            ["required": ["error"], "not": ["required": ["range"]]]
        ]
        let capabilities = object([
            "observedAt": ["type": "string", "format": "date-time"],
            "supportsHaptics": boolean, "supportsAudio": boolean,
            "parameters": ["type": "array", "minItems": 4, "maxItems": 4, "items": parameter]
        ], required: ["observedAt", "supportsHaptics", "supportsAudio", "parameters"])
        let time: [String: Any] = ["type": "number", "minimum": 0, "maximum": 10]
        let unit: [String: Any] = ["type": "number", "minimum": 0, "maximum": 1]
        var event = object([
            "type": eventType, "relativeTimeSeconds": time,
            "durationSeconds": ["type": "number", "exclusiveMinimum": 0, "maximum": 10],
            "intensity": unit, "sharpness": unit
        ], required: ["type", "intensity", "sharpness"])
        event["allOf"] = [[
            "if": ["properties": ["type": ["const": "haptic_continuous"]], "required": ["type"]],
            "then": ["required": ["durationSeconds"]],
            "else": ["not": ["required": ["durationSeconds"]]]
        ]]
        let request = object([
            "events": ["type": "array", "minItems": 1, "maxItems": 128, "items": event],
            "timeoutSeconds": ["type": "number", "exclusiveMinimum": 0, "maximum": 30, "default": 15]
        ], required: ["events"])
        var result = object([
            "outcome": ["type": "string", "enum": HanlinAppleHapticsOutcome.allCases.map(\.rawValue)],
            "submission": ["type": "string", "enum": HanlinAppleHapticsSubmission.allCases.map(\.rawValue)],
            "nativeCompletionReceived": boolean,
            "eventCount": ["type": "integer", "minimum": 1, "maximum": 128],
            "durationSeconds": ["type": "number", "minimum": 0, "maximum": 10],
            "acceptedAt": ["type": "string", "format": "date-time"],
            "finishedAt": ["type": "string", "format": "date-time"],
            "stoppedReasonRawValue": ["type": "integer"],
            "error": failure, "contextError": failure, "playerCancellationError": failure,
            "engineStopOutcome": ["type": "string", "enum": ["not_required", "completed", "failed"]],
            "engineStopError": failure,
            "automaticRetryAllowed": ["type": "boolean", "const": false]
        ], required: ["outcome", "submission", "nativeCompletionReceived", "eventCount",
            "durationSeconds", "finishedAt", "engineStopOutcome", "automaticRetryAllowed"])
        result["allOf"] = [
            [
                "if": ["properties": ["submission": ["const": "accepted"]], "required": ["submission"]],
                "then": ["required": ["acceptedAt"]],
                "else": ["not": ["required": ["acceptedAt"]]]
            ],
            [
                "if": ["properties": ["outcome": ["const": "completed"]], "required": ["outcome"]],
                "then": ["properties": [
                    "submission": ["const": "accepted"], "nativeCompletionReceived": ["const": true]
                ]]
            ],
            [
                "if": ["properties": ["engineStopOutcome": ["const": "failed"]], "required": ["engineStopOutcome"]],
                "then": ["required": ["engineStopError"]],
                "else": ["not": ["required": ["engineStopError"]]]
            ]
        ]
        var passive = descriptor(
            operationID: "system.haptics_capabilities", family: "system", framework: "CoreHaptics",
            english: "Inspect actual native haptic hardware capabilities",
            hebrew: "בדיקת יכולות משוב מישושי מקוריות",
            request: object([:]), response: capabilities,
            swiftSymbol: "HanlinAppleSystemService.hapticsCapabilities() throws -> HanlinAppleHapticsCapabilities",
            sourceFile: "HanlinAppleSystemService+Haptics.swift", sideEffect: "read",
            limitations: [
                "Passive native hardware discovery never creates an engine/player, starts feedback, changes an audio session or requests permission.",
                "Native supportsHaptics/supportsAudio are reported independently. This API plays no audio.",
                "Every transient/continuous intensity/sharpness query preserves actual native minimum, maximum and default, or its actual query error."
            ], examples: [.init(consumer: "swift", language: "swift",
                code: "let capabilities = try HanlinAppleSystemService.hapticsCapabilities()",
                verification: "sourceReviewed;nativeGateRecordedSeparately")])
        passive.allowedContexts = ["mainApplication", "backgroundTask", "appIntent"]
        passive.presentation = ["activity": "system", "result": "Native haptic hardware capabilities",
            "composer": "notApplicable", "open": "notApplicable"]
        var play = descriptor(
            operationID: "system.play_haptic_pattern", family: "system", framework: "CoreHaptics",
            english: "Play one explicit finite native haptic pattern",
            hebrew: "הפעלת דפוס משוב מישושי מקורי ומפורש",
            request: request, response: result,
            swiftSymbol: "HanlinAppleSystemService.playHapticPattern(_:budget:checkCurrent:) async throws -> HanlinAppleHapticsPlayResult",
            sourceFile: "HanlinAppleSystemService+Haptics.swift", sideEffect: "hardwareFeedback",
            limitations: [
                "Explicit foreground invocation only. The original Host owns current session, permission and user-interaction authority; JSON never supplies it.",
                "Only haptic transient and finite continuous events are accepted. No audio, AHAP/file path, loop, background playback, reset replay or automatic retry is implemented.",
                "The original native advanced-player completion handler is installed before start. A successful start acknowledges native submission; completion never proves the user perceived physical feedback.",
                "The immutable request is bounded to65536 UTF-8 bytes,128 events,10 seconds of timeline and a finite timeout at most30 seconds(default15). Swift-only budgets may tighten these limits. Native validation also enforces relativeTimeSeconds+durationSeconds<=10, which JSON Schema cannot express as arithmetic.",
                "A single invocation owns its native engine/player. Haptics-only mode is set before start, automatic shutdown/restart is disabled, and the existing application audio-session configuration is never changed.",
                "Cancellation, timeout, native interruption/reset and foreground loss retain the first terminal cause. Cancellation during native start waits for its guaranteed callback before cleanup; player cancellation and engine stop are joined before returning, followed by the deadline task.",
                "A failed start is recorded as attempted, with an uncertain effect. Accepted submission, actual completion, native error/stopped reason and cleanup errors remain distinct. A late Host failure cannot erase an earlier native error.",
                "Physical haptic playback, system interruption and App/Host integration require separate exact device acceptance. Capability/pattern/schema tests and simulator compilation do not prove physical feedback."
            ], examples: [.init(consumer: "swift", language: "swift",
                code: "let request = HanlinAppleHapticPatternRequest(events: [.init(type: .transient, intensity: 0.6, sharpness: 0.4)]); let receipt = try await HanlinAppleSystemService.playHapticPattern(request)",
                verification: "sourceReviewed;physicalPlaybackNotRun")])
        play.allowedContexts = ["mainApplication"]
        play.requiresForeground = true
        play.presentation = ["activity": "system", "result": "Native haptic execution receipt",
            "composer": "Explicit bounded haptic pattern", "open": "notApplicable"]
        play.errorSemantics = [
            "Invalid request, pre-start cancellation, unavailable platform/hardware and inactive application remain errors before submission.",
            "Once native engine work begins, terminal and cleanup receipts preserve attempted or accepted effects. Never automatically replay a failed, cancelled or uncertain pattern."
        ]
        let docs = [
            "https://developer.apple.com/documentation/corehaptics/chhapticengine",
            "https://developer.apple.com/documentation/corehaptics/chhapticadvancedpatternplayer",
            "https://developer.apple.com/documentation/corehaptics/chhapticpattern"
        ]
        passive.documentationURLs = docs
        play.documentationURLs = docs
        return [passive, play]
    }
}
