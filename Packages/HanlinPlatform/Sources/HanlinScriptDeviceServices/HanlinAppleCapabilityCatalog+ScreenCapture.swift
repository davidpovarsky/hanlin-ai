import Foundation

extension HanlinAppleCapabilityCatalog {
    /// Native family only. The existing host/broker owns permission policy,
    /// resource grants, UI presentation, and consumer registration.
    static var screenCaptureDescriptors: [HanlinAppleCapabilityDescriptor] {
        let definitions = screenCaptureDefinitions
        let properties: [String: Any] = [
            "sessionID": ["type": "string", "format": "uuid"],
            "backend": ["type": "string", "enum": HanlinScreenCaptureBackend.allCases.map(\.rawValue), "default": "automatic"],
            "source": ["type": "string", "enum": HanlinScreenCaptureSource.allCases.map(\.rawValue)],
            "samplingIntervalSeconds": ["type": "number", "minimum": 0, "default": 1],
            "maximumPixelCount": ["type": "integer", "minimum": 1],
            "width": ["type": "integer", "minimum": 1], "height": ["type": "integer", "minimum": 1],
            "capturesAudio": ["type": "boolean", "default": false],
            "showsMicrophoneControl": ["type": "boolean", "default": false],
            "allowsBackgroundCapture": ["type": "boolean", "default": false],
            "previousFrameSHA256": ["type": "string", "pattern": "^[0-9a-f]{64}$"],
            "recognitionLanguages": ["type": "array", "items": ["type": "string", "minLength": 1], "minItems": 1, "uniqueItems": true],
            "recognitionLevel": ["type": "string", "enum": ["accurate", "fast"]], "usesLanguageCorrection": boolean,
            "typeIdentifier": ["type": "string", "minLength": 1], "videoCodec": ["type": "string", "minLength": 1],
            "mixesAudioWithMicrophone": ["type": "boolean", "default": true],
            "durationSeconds": ["type": "number", "exclusiveMinimum": 0, "maximum": 15]
        ]
        let titles: [HanlinScreenCaptureOperation: (String, String)] = [
            .capabilities: ("Inspect installed screen capture capabilities", "בדיקת יכולות לכידת מסך מקוריות"),
            .requestSelection: ("Request explicit native system screen selection", "בקשת בחירה מפורשת בממשק המערכת"),
            .status: ("Read the owned capture session status", "קריאת מצב סשן הלכידה שבבעלות המבקש"),
            .captureFrame: ("Encode the latest complete native frame", "קידוד הפריים המקורי המלא האחרון"),
            .recognizeText: ("Recognize screen text locally with the existing Vision service", "זיהוי טקסט מקומי באמצעות שירות Vision הקיים"),
            .startRecording: ("Record the existing native capture stream", "הקלטת זרם הלכידה המקורי הקיים"),
            .stopRecording: ("Finalize and publish the native recording", "סיום ופרסום ההקלטה המקורית"),
            .startBuffering: ("Start native rolling clip buffering on the same stream", "התחלת מאגר קליפ מתגלגל באותו זרם"),
            .stopBuffering: ("Stop native rolling clip buffering", "עצירת מאגר הקליפ המתגלגל"),
            .exportClip: ("Export an explicitly requested native rolling clip", "ייצוא קליפ מתגלגל לפי בקשה מפורשת"),
            .stop: ("Stop capture and finalize an active recording", "עצירת לכידה וסיום הקלטה פעילה"),
            .cancel: ("Cancel capture and discard unpublished artifacts", "ביטול לכידה ותוצרים שטרם פורסמו")
        ]
        return HanlinScreenCaptureOperation.allCases.map { operation in
            let constant: [String: Any] = ["type": "string", "const": operation.rawValue]
            var fields = properties.filter { operation.requestKeys.contains($0.key) }; fields["operation"] = constant
            var required = ["operation"]
            if operation == .requestSelection { required.append("source") }
            if ![.capabilities, .requestSelection, .status].contains(operation) { required.append("sessionID") }
            if operation == .exportClip { required.append("durationSeconds") }
            var request = object(fields, required: required)
            if operation == .requestSelection {
                request["dependentRequired"] = ["width": ["height"], "height": ["width"]]
                request["if"] = [
                    "properties": ["backend": ["const": "replayKit"]],
                    "required": ["backend"]
                ] as [String: Any]
                request["then"] = [
                    "properties": [
                        "source": ["const": "currentApplication"],
                        "allowsBackgroundCapture": ["const": false],
                        "capturesAudio": ["const": false],
                        "showsMicrophoneControl": ["const": false]
                    ],
                    "not": ["anyOf": [["required": ["width"]], ["required": ["height"]]]]
                ] as [String: Any]
            }
            var responseFields: [String: Any] = ["operation": constant, "status": ["$ref": "#/$defs/HanlinScreenCaptureStatus"]]
            var responseRequired = ["operation", "status"]
            if operation == .capabilities {
                responseFields["capabilities"] = ["$ref": "#/$defs/HanlinScreenCaptureCapabilities"]; responseRequired.append("capabilities")
            }
            if operation == .captureFrame {
                responseFields["frame"] = ["$ref": "#/$defs/HanlinScreenCaptureFrame"]; responseRequired.append("frame")
            }
            if operation == .recognizeText {
                responseFields["recognition"] = ["$ref": "#/$defs/HanlinScreenCaptureVisionResult"]; responseRequired.append("recognition")
            }
            if [.stop, .stopRecording, .exportClip].contains(operation) {
                responseFields["recording"] = ["$ref": "#/$defs/HanlinScreenCaptureRecording"]
                if operation == .exportClip { responseRequired.append("recording") }
            }
            var response = object(responseFields, required: responseRequired)
            response["$defs"] = reachableDefinitions(in: response, definitions: definitions)
            let title = titles[operation]!
            var record = descriptor(operationID: "screen_capture." + operation.rawValue, family: "screen_capture", framework: "ScreenCaptureKit",
                english: title.0, hebrew: title.1, request: request, response: response,
                swiftSymbol: "HanlinAppleScreenCaptureService.shared.execute(_:ownerID:outputURL:prepareBackgroundMicrophone:) async throws -> HanlinScreenCaptureResult",
                sourceFile: "HanlinAppleScreenCaptureService.swift",
                sideEffect: [.capabilities, .status].contains(operation) ? "read" : "capture",
                usageDescriptions: operation == .requestSelection ? ["NSScreenCaptureUsageDescription", "NSMicrophoneUsageDescription (only when microphone control is requested)"] : [],
                requiresPermission: operation == .requestSelection,
                limitations: [
                    "Host owner identity and authorized new-file output URLs are supplied outside JSON. Every session operation checks both owner and session UUID; another owner cannot inspect or stop it.",
                    "Automatic selects ScreenCaptureKit only. ReplayKit requires explicit backend selection and supports foreground currentApplication video frames only; it cannot run a second recording or clip session.",
                    "Request selection returns a pending session. Native system consent starts one SCStream; no display/window filter or silent capture is constructed from model input.",
                    "iOS has no public dismiss-picker API. Cancellation keeps ownership until the native picker cancel/selection callback drains; any late selection is discarded without starting capture.",
                    "One latest CMSampleBuffer plus one active render lease is retained. No task is created per frame. Host sampling defaults to one second; zero explicitly disables throttling. Optional pixel budget rejects oversized frames without hidden resizing.",
                    "Width and height must be supplied together. Blank, suspended, stopped, invalid, and oversized frames invalidate pending private-frame publication. Orientation uses native CGImagePropertyOrientation metadata.",
                    "Frame PNG and exact SHA256 comparison are local. OCR calls the original HanlinAppleVisionService; no automatic remote transmission, visual action, or continuous model stream is implemented.",
                    "Native recording and rolling clips attach to the same SCStream. Native finalization/export callbacks are joined before exclusive publication; cancellation publishes no pending file. Native rolling clip duration is at most 15 seconds.",
                    "Background capture requires host UIBackgroundModes screen-capture. Requested background microphone additionally requires audio mode and an existing host-owned audio lease. This family never changes shared AVAudioSession state.",
                    "Only the main application may present selection. ScreenCaptureKit is absent from the installed Simulator SDK; real system picker, protected-content, recording, microphone, and background behavior require physical-device verification.",
                    "The host owns live cards, artifact display, Photos grants/export, window/workspace disposal, and separate authorization for sending selected artifacts to external AI. Camera overlays are not exposed by this family."
                ])
            record.frameworks = ["ScreenCaptureKit", "ReplayKit", "CoreMedia", "CoreImage", "ImageIO", "Vision"]
            record.allowedContexts = ["mainApplication"]
            record.requiresForeground = operation == .requestSelection
            record.documentationURLs = ["https://developer.apple.com/documentation/screencapturekit/capturing-screen-content-on-ios",
                "https://developer.apple.com/documentation/screencapturekit/sccontentsharingpicker",
                "https://developer.apple.com/documentation/replaykit/rpscreenrecorder"]
            return record
        }
    }

    static var screenCaptureDefinitions: [String: Any] {
        let strings: [String: Any] = ["type": "array", "items": string]
        let nonnegative: [String: Any] = ["type": "number", "minimum": 0]
        let count: [String: Any] = ["type": "integer", "minimum": 0]
        let positive: [String: Any] = ["type": "integer", "minimum": 1]
        let backend: [String: Any] = ["type": "string", "enum": HanlinScreenCaptureBackend.allCases.map(\.rawValue)]
        let outputPhase: [String: Any] = ["type": "string", "enum": ["inactive", "starting", "active", "stopping", "failed"]]
        var definitions = imageDefinitions
        if let source = visionOperations.first(where: { $0.operationID == "vision." + HanlinVisionOperation.recognizeText.rawValue }),
           var schema = try? JSONSerialization.jsonObject(with: Data(source.responseSchemaJSON.utf8)) as? [String: Any] {
            if let shared = schema.removeValue(forKey: "$defs") as? [String: Any] { definitions.merge(shared) { current, _ in current } }
            definitions["HanlinScreenCaptureVisionResult"] = schema
        }
        definitions["HanlinScreenCaptureCapabilities"] = object([
            "screenCaptureKitCompiled": boolean, "screenCaptureKitAvailable": boolean, "replayKitAvailable": boolean,
            "simulator": boolean, "preferredBackend": backend, "recordingTypeIdentifiers": strings,
            "recordingVideoCodecs": strings, "maximumNativeClipSeconds": nonnegative, "backgroundModes": strings, "limitations": strings
        ], required: ["screenCaptureKitCompiled", "screenCaptureKitAvailable", "replayKitAvailable", "simulator", "preferredBackend",
                      "recordingTypeIdentifiers", "recordingVideoCodecs", "backgroundModes", "limitations"])
        definitions["HanlinScreenCaptureFrameStatistics"] = object([
            "accepted": count, "dropped": count, "retainedFrames": ["type": "integer", "minimum": 0, "maximum": 2],
            "retainedBytes": count, "latestPixelWidth": positive, "latestPixelHeight": positive,
            "latestOrientation": ["type": "integer", "minimum": 1, "maximum": 8], "lastDropReason": string
        ], required: ["accepted", "dropped", "retainedFrames", "retainedBytes"])
        definitions["HanlinScreenCaptureStatus"] = object([
            "sessionID": ["type": "string", "format": "uuid"],
            "phase": ["type": "string", "enum": ["idle", "selecting", "starting", "capturing", "stopping", "stopped", "cancelled", "failed", "cancellingSelection"]],
            "backend": backend, "source": ["type": "string", "enum": HanlinScreenCaptureSource.allCases.map(\.rawValue)],
            "microphoneEnabled": boolean, "capturesAudio": boolean, "allowsBackgroundCapture": boolean,
            "recording": outputPhase, "buffering": outputPhase, "elapsedSeconds": nonnegative,
            "recordingDurationSeconds": nonnegative, "recordingBytes": count,
            "frames": ["$ref": "#/$defs/HanlinScreenCaptureFrameStatistics"], "lastError": string, "warnings": strings
        ], required: ["phase", "microphoneEnabled", "capturesAudio", "allowsBackgroundCapture", "recording", "buffering", "elapsedSeconds", "frames", "warnings"])
        definitions["HanlinScreenCaptureFrame"] = object([
            "artifact": ["$ref": "#/$defs/HanlinAppleImageArtifact"], "sequence": count,
            "presentationTimeValue": ["type": "string", "pattern": "^-?(0|[1-9][0-9]*)$"],
            "presentationTimeScale": positive, "sourceOrientation": ["type": "integer", "minimum": 1, "maximum": 8],
            "sha256": ["type": "string", "pattern": "^[0-9a-f]{64}$"], "changedFromPrevious": boolean
        ], required: ["artifact", "sequence", "presentationTimeValue", "presentationTimeScale", "sourceOrientation", "sha256"])
        definitions["HanlinScreenCaptureRecording"] = object([
            "fileURL": ["type": "string", "format": "uri"], "typeIdentifier": string, "mimeType": string,
            "byteCount": positive, "durationSeconds": nonnegative,
            "sha256": ["type": "string", "pattern": "^[0-9a-f]{64}$"]
        ], required: ["fileURL", "typeIdentifier", "byteCount", "durationSeconds"])
        return definitions
    }
}
