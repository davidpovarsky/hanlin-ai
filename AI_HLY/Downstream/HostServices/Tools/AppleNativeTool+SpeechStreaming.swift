import Foundation
import HanlinLocalization
import HanlinPlatformContracts
import HanlinScriptDeviceServices

extension AppleNativeTool {
    /// The original Speech composer, including explicit supported detector
    /// composition. Capture and model setup remain with their original owners.
    static var speechComposer: HanlinComposerConfiguration {
            .init(panels: [.init(id: "speech-options", title: RuntimeL10n.string("Speech settings"), fields: [
                .init(key: "locale", title: RuntimeL10n.string("Recognition locale"), kind: .text),
                .init(key: "engine", title: RuntimeL10n.string("Speech engine"), kind: .choice,
                    defaultValue: .string("model"), options: [
                        .init(id: "model", title: RuntimeL10n.string("From your message")),
                        .init(id: "transcriber", title: RuntimeL10n.string("Speech transcriber")),
                        .init(id: "dictation", title: RuntimeL10n.string("Speech dictation")),
                        .init(id: "legacy", title: RuntimeL10n.string("Legacy speech recognition")),
                        .init(id: "detector", title: RuntimeL10n.appleNative("speechTool.detector"))
                    ]),
                .init(key: "companionEngine", title: RuntimeL10n.appleNative("speechTool.companionEngine"), kind: .choice,
                    defaultValue: .string("model"), options: [
                        .init(id: "model", title: RuntimeL10n.string("From your message")),
                        .init(id: "transcriber", title: RuntimeL10n.string("Speech transcriber")),
                        .init(id: "dictation", title: RuntimeL10n.string("Speech dictation"))
                    ]),
                .init(key: "requiresOnDeviceRecognition", title: RuntimeL10n.string("Keep legacy recognition on device"), kind: .toggle),
                .init(key: "reportPartialResults", title: RuntimeL10n.string("Show partial transcripts"), kind: .toggle),
                .init(key: "modelRetention", title: RuntimeL10n.string("Speech model retention"), kind: .choice,
                    defaultValue: .string("model"), options: [
                        .init(id: "model", title: RuntimeL10n.string("From your message")),
                        .init(id: "whileInUse", title: RuntimeL10n.string("While analyzing")),
                        .init(id: "lingering", title: RuntimeL10n.string("Keep briefly after analysis")),
                        .init(id: "processLifetime", title: RuntimeL10n.string("Until this app process ends"))
                    ]),
                .init(key: "sensitivity", title: RuntimeL10n.string("Speech detection sensitivity"), kind: .choice,
                    defaultValue: .string("model"), options: [
                        .init(id: "model", title: RuntimeL10n.string("From your message")),
                        .init(id: "low", title: RuntimeL10n.string("Low")),
                        .init(id: "medium", title: RuntimeL10n.string("Medium")),
                        .init(id: "high", title: RuntimeL10n.string("High"))
                    ])
            ])])
    }

    static func applySpeechComposer(configuration: HanlinObject<HanlinJSONValue>,
        operationID: String, parameters: inout HanlinObject<HanlinJSONValue>) throws {
        guard operationID.hasPrefix("speech."),
              let operation = HanlinSpeechOperation(rawValue: String(operationID.dropFirst("speech.".count))) else {
            throw HanlinHostServiceError.invalidRequest("This operation does not use Speech settings.")
        }
        var candidate = parameters
        for key in ["engine", "companionEngine", "locale", "modelRetention", "sensitivity"]
            where operation.requestKeys.contains(key) {
            guard let value = configuration[key] else { continue }
            guard case let .string(text) = value else {
                throw HanlinHostServiceError.invalidRequest("Choose a valid Speech setting.")
            }
            if text.isEmpty || text == "model" { continue }
            let valid: Bool
            switch key {
            case "engine": valid = HanlinSpeechEngine(rawValue: text) != nil
            case "companionEngine": valid = ["transcriber", "dictation"].contains(text)
            case "modelRetention": valid = HanlinSpeechModelRetention(rawValue: text) != nil
            case "sensitivity": valid = HanlinSpeechSensitivity(rawValue: text) != nil
            default: valid = true
            }
            guard valid else { throw HanlinHostServiceError.invalidRequest("Choose an available Speech setting.") }
            candidate[key] = value
        }
        let legacy = candidate["engine"] == .string("legacy")
        if operation.isPCMOperation && legacy {
            throw HanlinHostServiceError.invalidRequest("PCM analysis requires a native SpeechAnalyzer engine.")
        }
        if candidate["companionEngine"] != nil,
           ![.detectActivity, .detectActivityPCM].contains(operation),
           candidate["engine"] != .string("detector") {
            throw HanlinHostServiceError.invalidRequest("A companion engine applies only to speech activity detection.")
        }
        if operation == .transcribeFile, legacy,
           let value = configuration["requiresOnDeviceRecognition"] {
            guard case .bool = value else {
                throw HanlinHostServiceError.invalidRequest("Choose a valid on-device recognition setting.")
            }
            candidate["requiresOnDeviceRecognition"] = value
        }
        if [.transcribeFile, .transcribePCM].contains(operation),
           let value = configuration["reportPartialResults"] {
            guard case let .bool(partial) = value else {
                throw HanlinHostServiceError.invalidRequest("Choose a valid partial-transcript setting.")
            }
            if legacy {
                candidate["reportPartialResults"] = .bool(partial)
            } else {
                guard case var .array(options) = candidate["reportingOptions"] ?? .array([]) else {
                    throw HanlinHostServiceError.invalidRequest("Speech reportingOptions must be an array.")
                }
                options.removeAll { $0 == .string("volatileResults") }
                if partial { options.append(.string("volatileResults")) }
                candidate["reportingOptions"] = .array(options)
            }
        }
        // Projection is transactional. The original complete request/Host
        // decoder still validates model parameters and resource applicability.
        parameters = candidate
    }

    /// Present only actual format/limit values returned by the native service.
    /// No format or model readiness is inferred when discovery omits a value.
    static func speechStreamingDetailBlocks(_ result: HanlinSpeechOperationResult) -> [NativeUIBlock] {
        var children: [NativeUIBlock] = []
        if let format = result.pcmFormat {
            children.append(.init(type: .keyValueList,
                title: RuntimeL10n.appleNative("speechTool.pcmFormat"),
                keyValues: [
                    .init(key: RuntimeL10n.appleNative("Sample rate"), value: String(format.sampleRate) + " Hz"),
                    .init(key: RuntimeL10n.appleNative("Channels"), value: String(format.channelCount)),
                    .init(key: RuntimeL10n.appleNative("Audio format"), value: format.commonFormat.rawValue),
                    .init(key: RuntimeL10n.appleNative("speechTool.interleaved"),
                        value: RuntimeL10n.string(format.interleaved ? "Yes" : "No"))
                ], allowsExpansion: true))
        }
        if let limits = result.streamingLimits {
            let values: [(String, Int, Bool)] = [
                ("speechTool.maximumWireBytes", limits.maximumWireBytes, true),
                ("speechTool.maximumInputBytes", limits.maximumInputBytes, true),
                ("speechTool.maximumChunkBytes", limits.maximumChunkBytes, true),
                ("speechTool.maximumChunks", limits.maximumChunks, false),
                ("speechTool.maximumContextBytes", limits.maximumContextBytes, true),
                ("speechTool.maximumResultEvents", limits.maximumResultEvents, false),
                ("speechTool.maximumResultBytes", limits.maximumResultBytes, true)
            ]
            children.append(.init(type: .keyValueList,
                title: RuntimeL10n.appleNative("speechTool.streamingLimits"),
                keyValues: values.map { key, value, bytes in
                    .init(key: RuntimeL10n.appleNative(key), value: String(value) + (bytes ? " B" : ""))
                }, allowsExpansion: true))
        }
        return children
    }
}
