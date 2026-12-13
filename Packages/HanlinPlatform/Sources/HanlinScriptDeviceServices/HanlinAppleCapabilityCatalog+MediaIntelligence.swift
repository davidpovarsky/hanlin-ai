import Foundation

extension HanlinAppleCapabilityCatalog {
    static var mediaIntelligenceOperations: [HanlinAppleCapabilityDescriptor] {
        let time = object([
            "value": string, "timescale": ["type": "integer"], "epoch": string,
            "flags": ["type": "integer", "minimum": 0], "kind": string, "seconds": number
        ], required: ["value", "timescale", "epoch", "flags", "kind"])
        let range = object(["start": time, "duration": time], required: ["start", "duration"])
        let level = object(["timeRange": range, "nativeLevel": string, "finiteLevel": number], required: ["timeRange", "nativeLevel"])
        let capabilities = object([
            "apiAvailable": boolean, "declaredVideoAnalyses": ["type": "array", "items": string],
            "minimumOSVersion": string, "modelReadiness": string, "unavailableReason": string
        ], required: ["apiAvailable", "declaredVideoAnalyses", "minimumOSVersion", "modelReadiness"])
        let response = object([
            "operation": string, "capabilities": capabilities, "sourceIdentifier": string, "sourceDuration": time,
            "keyFrame": time, "highlights": ["type": "array", "items": range], "levels": ["type": "array", "items": level]
        ], required: ["operation"])
        return HanlinMediaIntelligenceOperation.allCases.map { operation in
            var properties: [String: Any] = ["operation": ["type": "string", "const": operation.rawValue]]
            var required = ["operation"]
            if operation != .capabilities {
                properties["sourceIdentifier"] = ["type": "string", "minLength": 1,
                    "description": "Correlation identifier of the original host-authorized resource. Not a file path, Photos ID, permission token or content-version key."]
                properties["videoBase64"] = ["type": "string", "minLength": 1, "contentEncoding": "base64"]
                required.append("sourceIdentifier")
            }
            let titles: [HanlinMediaIntelligenceOperation: (String, String)] = [
                .capabilities: ("Inspect the public MediaIntelligence video API", "בדיקת ממשק הווידאו המקורי של MediaIntelligence"),
                .keyFrame: ("Find an original native representative video frame", "איתור פריים וידאו מייצג באמצעות Apple"),
                .highlights: ("Analyze original native video highlights", "ניתוח מקטעים מייצגים בווידאו באמצעות Apple")
            ]
            let title = titles[operation]!
            var entry = descriptor(operationID: "media_intelligence." + operation.rawValue,
                family: "media_intelligence", framework: "MediaIntelligence", english: title.0, hebrew: title.1,
                request: object(properties, required: required), response: response,
                swiftSymbol: "HanlinAppleMediaIntelligenceService.execute(_: HanlinMediaIntelligenceRequest, input: HanlinAppleResourceInput?) async throws -> HanlinMediaIntelligenceResult",
                sourceFile: "HanlinAppleMediaIntelligenceService.swift", sideEffect: "read",
                limitations: [
                    "Public iOS/macOS 27 VideoAnalyzer.shared is the only analyzer. KeyFrameAnalysisRequest and HighlightAnalysisRequest return Apple's actual times/ranges/levels; no new model or frame-ranking algorithm exists.",
                    "Capabilities report runtime API presence only. Model readiness is not exposed by this native API and is not inferred from framework presence.",
                    "Exactly one original host-authorized video resource or inline value is accepted. JSON does not accept a path or remote URL. A sourceIdentifier correlates the output; it grants no resource authority.",
                    "The original restricted AVURLAsset checks protected content and every track's native isSelfContained before invoking the URL-only analyzer. A referenced-media track is rejected because this native API cannot receive AVAsset reference restrictions.",
                    "The original coordinated snapshot is reused. An ephemeral private copy retains the same bytes and a native MIME-derived filename extension for Apple URL consumers. Both copies stay alive through native completion and are cleaned after the call.",
                    "Each snapshot receives a distinct native asset ID; caller IDs do not become shared native cache keys. The caller's sourceIdentifier is returned separately for original host correlation.",
                    "Original HanlinMediaTime/Range contracts and converters preserve exact Int64 values as JSON strings. Apple highlight levels are not labeled as probabilities; native textual and optional finite numeric values are retained.",
                    "VideoAnalyzer exposes no public cancel method. Task cancellation is checked before native admission and after native completion; no early snapshot disposal or artificial cancellation success is claimed.",
                    "FaceGroupAnalyzer, original host/agent/SDK/UI binding, and physical-device/full-app acceptance remain separate. No persistent face database, microphone or capture path is created here."
                ])
            entry.frameworks = ["MediaIntelligence", "AVFoundation", "CoreMedia", "UniformTypeIdentifiers"]
            entry.allowedContexts = ["mainApplication", "appIntent", "backgroundTask"]
            entry.presentation = [
                "activity": "actual native keyframe/highlight request lifetime and cancellation state; no invented percent",
                "result": "native representative timestamp, highlight ranges and native level series linked to the original authorized resource",
                "composer": "authorized self-contained video and source correlation identifier",
                "open": "Use the existing media player/frame extractor with the original authorized source and native time. No Photos or Apple item deep link is synthesized."
            ]
            entry.errorSemantics = [
                "Unknown/irrelevant/null fields, ambiguous resource sets and empty identifiers fail before native access.",
                "Protected content, non-self-contained tracks and missing video tracks are rejected explicitly before URL-only native analysis.",
                "Both native async errors and native per-request Result.failure values propagate; an error is never replaced by a zero timestamp or invented highlights.",
                "A native empty highlight list is returned as empty; it is not described as a fabricated match or classification."
            ]
            entry.documentationURLs = ["https://developer.apple.com/documentation/mediaintelligence",
                                       "https://developer.apple.com/documentation/mediaintelligence/videoanalyzer"]
            let example = operation == .capabilities
                ? "let result = try await HanlinAppleMediaIntelligenceService().execute(.init(operation: .capabilities))"
                : "var request = HanlinMediaIntelligenceRequest(operation: ." + String(describing: operation) + ")\nrequest.sourceIdentifier = authorizedResourceID\nlet result = try await HanlinAppleMediaIntelligenceService().execute(request, input: .fileURL(authorizedVideoURL))"
            entry.examples = [.init(consumer: "swift", language: "swift", code: example, verification: "sourceReviewed; nativeExecutionNOT_RUN")]
            return entry
        }
    }
}
