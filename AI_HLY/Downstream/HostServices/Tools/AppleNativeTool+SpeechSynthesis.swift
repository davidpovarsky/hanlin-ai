import Foundation
import CryptoKit
import HanlinLocalization
import HanlinPlatformContracts
import HanlinScriptDeviceServices

extension AppleNativeTool {
    static var speechSynthesisToolDescription: String {
        "List installed standard Apple voices and synthesize bounded plain text into actual CAF or WAV audio with AVSpeechSynthesizer. Use speechSynthesis.capabilities, speechSynthesis.voices or speechSynthesis.synthesize. No input attachment is accepted. Language and voiceIdentifier are mutually exclusive. Native defaults remain in force for omitted rate, pitch, volume, limits and container. Inline bytes are the native default; file mode publishes once through the original scoped FileService and returns hostOutputs. Preserve the native commit receipt when indexing or presentation fails and never automatically repeat a committed synthesis. This operation does not play audio, record a microphone, download voices or request personal-voice authorization."
    }

    static var speechSynthesisComposer: HanlinComposerConfiguration {
        .init(panels: [.init(id: "speech-synthesis-options", title: RuntimeL10n.appleNative("Speech settings"), fields: [
            .init(key: "language", title: RuntimeL10n.appleNative("Voice language"), kind: .text),
            .init(key: "rate", title: RuntimeL10n.appleNative("Speech rate"), kind: .number, minimum: 0, maximum: 1),
            .init(key: "pitchMultiplier", title: RuntimeL10n.appleNative("Voice pitch"), kind: .number, minimum: 0.5, maximum: 2),
            .init(key: "volume", title: RuntimeL10n.appleNative("Speech volume"), kind: .number, minimum: 0, maximum: 1),
            .init(key: "container", title: RuntimeL10n.appleNative("Audio format"), kind: .choice,
                defaultValue: .string("model"), options: [
                    .init(id: "model", title: RuntimeL10n.appleNative("From your message")),
                    .init(id: "caf", title: "CAF"), .init(id: "wav", title: "WAV")
                ]),
            .init(key: "outputMode", title: RuntimeL10n.appleNative("Audio output"), kind: .choice,
                defaultValue: .string("model"), options: [
                    .init(id: "model", title: RuntimeL10n.appleNative("From your message")),
                    .init(id: "inline", title: RuntimeL10n.appleNative("Include audio in the result")),
                    .init(id: "file", title: RuntimeL10n.appleNative("Save an audio file"))
                ])
        ])])
    }

    static func validateSpeechSynthesisInputs(operationID: String,
        parameters: HanlinObject<HanlinJSONValue>, inputCount: Int) throws {
        let json = String(decoding: try HanlinJSONValue.object(parameters)
            .canonicalJSONData(limits: .unbounded), as: UTF8.self)
        _ = try HanlinAppleSpeechSynthesisHostRequest.decode(operationID: operationID,
            parametersJSON: json, inputCount: inputCount)
    }

    static func applySpeechSynthesisComposer(configuration: HanlinObject<HanlinJSONValue>,
        operationID: String, parameters: inout HanlinObject<HanlinJSONValue>) throws {
        guard operationID.hasPrefix("speechSynthesis."),
              let operation = HanlinSpeechSynthesisOperation(rawValue:
                String(operationID.dropFirst("speechSynthesis.".count))) else {
            throw HanlinHostServiceError.invalidRequest("This operation does not use speech synthesis settings.")
        }
        if operation == .capabilities { return }
        if let value = configuration["language"] {
            guard case let .string(language) = value else {
                throw HanlinHostServiceError.invalidRequest("Choose a native voice language identifier.")
            }
            if !language.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                parameters["language"] = value
                parameters["voiceIdentifier"] = nil
            }
        }
        if operation == .synthesize {
            for key in ["rate", "pitchMultiplier", "volume"] {
                if let value = configuration[key] { parameters[key] = value }
            }
            for (key, choices) in [("container", ["caf", "wav"]), ("outputMode", ["inline", "file"])] {
                guard let value = configuration[key], value != .string("model") else { continue }
                guard case let .string(choice) = value, choices.contains(choice) else {
                    throw HanlinHostServiceError.invalidRequest("Select an available speech output setting.")
                }
                parameters[key] = value
            }
        }
    }

    static func speechSynthesisPresentationBlocks(_ result: HanlinSpeechSynthesisResult) -> [NativeUIBlock] {
        var fields: [NativeUIKeyValue] = []
        var children: [NativeUIBlock] = []
        if let capabilities = result.capabilities {
            fields = [
                .init(key: RuntimeL10n.appleNative("Default speech rate"), value: capabilities.defaultRate.formatted()),
                .init(key: RuntimeL10n.appleNative("Maximum text length"), value: String(capabilities.maximumTextUTF16Count)),
                .init(key: RuntimeL10n.appleNative("Maximum audio duration"), value: capabilities.maximumAudioSeconds.formatted() + " s"),
                .init(key: RuntimeL10n.appleNative("Audio formats"), value: capabilities.containers.map { $0.rawValue.uppercased() }.joined(separator: ", "))
            ]
        }
        if result.operation == .voices {
            let items = result.voices.map { voice in
                NativeUIListItem(id: voice.identifier, title: voice.name, subtitle: voice.language,
                    body: Self.speechVoiceQuality(voice.quality))
            }
            children.append(.init(id: "speech-voices", type: .card,
                title: RuntimeL10n.appleNative("Installed voices"),
                body: items.isEmpty ? RuntimeL10n.appleNative("No installed standard voices match this language.") : nil,
                items: items, compactItemLimit: 4, allowsExpansion: true))
        }
        if let voice = result.voice {
            fields.append(.init(key: RuntimeL10n.appleNative("Voice"), value: voice.name))
            fields.append(.init(key: RuntimeL10n.appleNative("Language"), value: voice.language))
        }
        if let output = result.output {
            fields.append(.init(key: RuntimeL10n.appleNative("Duration"), value: output.durationSeconds.formatted() + " s"))
            fields.append(.init(key: RuntimeL10n.appleNative("Audio format"), value: output.container.rawValue.uppercased()))
            fields.append(.init(key: RuntimeL10n.appleNative("Sample rate"), value: output.format.sampleRate.formatted() + " Hz"))
            fields.append(.init(key: RuntimeL10n.appleNative("Channels"), value: String(output.format.channelCount)))
            fields.append(.init(key: RuntimeL10n.appleNative("Audio frames"), value: output.frameCount))
        }
        return [.init(id: "speech-synthesis-result", type: .card,
            title: RuntimeL10n.appleNative("Speech synthesis"),
            subtitle: RuntimeL10n.appleNative("speechSynthesis.operation." + result.operation.rawValue),
            systemImage: "waveform", keyValues: fields, children: children,
            compactItemLimit: 5, allowsExpansion: true)]
    }

    func speechSynthesisResultBlocks(json: String) async throws -> [NativeUIBlock] {
        let data = Data(json.utf8)
        let result = try HanlinAppleJSONValueTransport.decodedDTOData(HanlinSpeechSynthesisResult.self, from: data)
        guard result.operation != .synthesize || result.output != nil else {
            throw HanlinHostServiceError.invalidRequest("Native speech synthesis returned no output receipt.")
        }
        var blocks = Self.speechSynthesisPresentationBlocks(result)
        guard let native = result.output else { return blocks }
        guard native.committed, let count = Int(native.byteCount), count > 0,
              count <= HanlinSpeechSynthesisRequest.outputByteLimit,
              native.fileExtension == native.container.rawValue,
              native.sha256.count == 64,
              native.sha256.unicodeScalars.allSatisfy({ CharacterSet(charactersIn: "0123456789abcdef").contains($0) }) else {
            throw HanlinHostServiceError.invalidRequest("Native speech output does not contain a complete committed receipt.")
        }
        let file: NativeUIFileReference?
        let publicationFailed: Bool
        if native.outputMode == .inline {
            guard let bytes = native.data, bytes.count == count,
                  SHA256.hash(data: bytes).map({ String(format: "%02x", $0) }).joined() == native.sha256 else {
                throw HanlinHostServiceError.invalidRequest("Native speech bytes do not match their receipt.")
            }
            try Task.checkCancellation()
            file = try await retainArtifact(["dataBase64": bytes.base64EncodedString(), "mimeType": native.contentType],
                fallbackFileName: "speech." + native.fileExtension)
            guard file?.byteCount == count, file?.sha256 == native.sha256 else {
                throw HanlinHostServiceError.invalidRequest("The original file service did not retain the complete native speech output.")
            }
            publicationFailed = false
        } else {
            let fields = try HanlinAppleJSONValueTransport.decodedDTOData(SpeechSynthesisHostFields.self, from: data)
            guard let outputs = fields.hostOutputs, outputs.count == 1, let output = outputs.first,
                  !output.automaticRetryAllowed,
                  try HanlinAppleJSONValueTransport.encodedDTOData(output.nativeReceipt) ==
                    HanlinAppleJSONValueTransport.encodedDTOData(native) else {
                throw HanlinHostServiceError.invalidRequest("The Host publication does not match the original speech receipt.")
            }
            if let issued = output.file {
                guard issued.byteCount == count, issued.sha256 == native.sha256,
                      issued.mimeType == native.contentType,
                      output.artifactReceipt.map({ $0.file == issued }) ?? true else {
                    throw HanlinHostServiceError.invalidRequest("The retained speech file does not match its native receipt.")
                }
            }
            file = output.file
            publicationFailed = output.registrationError != nil || output.file == nil
        }
        blocks.append(.init(id: "speech-audio", type: publicationFailed ? .error : .card,
            title: RuntimeL10n.appleNative("Generated speech"),
            body: publicationFailed
                ? RuntimeL10n.appleNative("The audio was generated, but file publication or indexing did not finish. Its native receipt is retained; do not repeat synthesis automatically.")
                : RuntimeL10n.appleNative("The generated audio is ready to preview or share."),
            systemImage: "waveform", keyValues: [
                .init(key: RuntimeL10n.appleNative("File size"), value: ByteCountFormatter.string(fromByteCount: Int64(count), countStyle: .file))
            ], allowsExpansion: true, file: file))
        return blocks
    }

    static func hasCommittedSpeechSynthesisFile(_ json: String) -> Bool {
        guard let result = try? HanlinAppleJSONValueTransport.decodedDTOData(HanlinSpeechSynthesisResult.self,
            from: Data(json.utf8)) else { return false }
        return result.output?.committed == true && result.output?.outputMode == .file
    }

    static func speechSynthesisResultIsIncomplete(_ json: String) -> Bool {
        guard hasCommittedSpeechSynthesisFile(json) else { return false }
        guard let fields = try? HanlinAppleJSONValueTransport.decodedDTOData(SpeechSynthesisHostFields.self,
            from: Data(json.utf8)), let outputs = fields.hostOutputs, outputs.count == 1 else { return true }
        return outputs.contains { $0.registrationError != nil || $0.file == nil }
    }

    static func deliverSpeechSynthesisProgress(_ json: String, sink: @MainActor @Sendable (String) -> Void) {
        guard let event = try? HanlinAppleJSONValueTransport.decodedDTOData(HanlinSpeechSynthesisProgress.self,
            from: Data(json.utf8)) else { return }
        let message: String
        switch event.stage {
        case "resolving_voice": message = "Preparing the installed voice"
        case "writing_audio": message = "Generating speech audio"
        case "committing": message = "Saving generated speech"
        case "completed": message = "Native speech synthesis completed"
        default: return
        }
        sink(RuntimeL10n.appleNative(message))
    }

    private static func speechVoiceQuality(_ value: String) -> String {
        switch value {
        case "default": RuntimeL10n.appleNative("Standard voice")
        case "enhanced": RuntimeL10n.appleNative("Enhanced voice")
        case "premium": RuntimeL10n.appleNative("Premium voice")
        default: RuntimeL10n.appleNative("Other native voice quality")
        }
    }
}

private struct SpeechSynthesisHostFields: Decodable {
    let hostOutputs: [HanlinAppleSpeechSynthesisHostOutput]?
}
