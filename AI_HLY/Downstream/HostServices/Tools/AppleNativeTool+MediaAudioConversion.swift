import Foundation
import CryptoKit
import HanlinLocalization
import HanlinAgentActivityCore
import HanlinPlatformContracts
import HanlinScriptDeviceServices

extension AppleNativeTool {
    static var mediaAudioConversionToolDescription: String {
        "Convert one supplied audio file with the original AVAudioConverter and AVAudioFile, or inspect a concrete conversion using media.audio_conversion_capabilities. Both operations require exactly one scoped handle in inputAttachments or one value in parameters.inputBase64, an explicit targetFormat (sampleRate, channelCount, commonFormat, interleaved), and container wav or caf. media.convert_audio defaults to an original scoped file; outputMode inline is explicit. Channel count changes require channelMap or downmix; omitted optional settings retain native defaults. Converter availability does not prove writer support. Preserve requested, processing and stored native formats separately. The verified native writer rejects Float64 output rather than silently reducing precision. Retain committed native receipts if indexing/naming fails and never repeat a committed conversion automatically. No microphone, playback, audio session, model download, inferred output URL or alternate conversion engine is used."
    }

    /// Called before the original attachment resolver. The same Host decoder
    /// enforces typed native admission for the Tool and direct Host consumers.
    static func validateMediaAudioConversionInputs(operationID: String,
        parameters: HanlinObject<HanlinJSONValue>, attachments: HanlinJSONValue?) throws -> [String] {
        let handles: [String]
        if let attachments {
            guard case let .array(values) = attachments, values.count == 1,
                  case let .string(handle) = values[0], !handle.isEmpty else {
                throw HanlinHostServiceError.invalidRequest("Audio conversion requires one nonempty authorized attachment handle.")
            }
            handles = [handle]
        } else {
            handles = []
        }
        let json = String(decoding: try HanlinJSONValue.object(parameters)
            .canonicalJSONData(limits: .unbounded), as: UTF8.self)
        _ = try HanlinAppleMediaAudioConversionHostRequest.decode(operationID: operationID,
            parametersJSON: json, inputCount: handles.count)
        return handles
    }

    /// Pure presentation of actual DTOs. File actions use only a matching
    /// original Host reference; the current original renderer still authorizes
    /// every preview/share. A source path or a DTO never grants that authority.
    static func mediaAudioConversionResultBlocks(json: String) throws -> [NativeUIBlock] {
        let data = Data(json.utf8)
        let result = try HanlinAppleJSONValueTransport.decodedDTOData(
            HanlinMediaAudioConversionResult.self, from: data)
        let capabilities = result.capabilities
        let query = result.operation == .capabilities
        var fields: [NativeUIKeyValue] = [
            .init(id: "container", key: RuntimeL10n.appleNative("audioConversion.container"),
                value: capabilities.requestedContainer.rawValue.uppercased()),
            .init(id: "source-frames", key: RuntimeL10n.appleNative("audioConversion.sourceFrames"),
                value: capabilities.sourceFrameCount),
            .init(id: "converter-available", key: RuntimeL10n.appleNative("audioConversion.converterAvailable"),
                value: audioConversionBoolean(capabilities.converterAvailable)),
            .init(id: "writer-verified", key: RuntimeL10n.appleNative("audioConversion.writerVerified"),
                value: audioConversionBoolean(capabilities.fileWriterVerified))
        ]
        let requested = capabilities.requestedTarget
        var children: [NativeUIBlock] = [
            .init(id: "audio-requested-format", type: .card,
                title: RuntimeL10n.appleNative("audioConversion.requestedFormat"), keyValues: [
                    .init(key: RuntimeL10n.appleNative("audioConversion.sampleRate"), value: requested.sampleRate.formatted() + " Hz"),
                    .init(key: RuntimeL10n.appleNative("audioConversion.channels"), value: String(requested.channelCount)),
                    .init(key: RuntimeL10n.appleNative("audioConversion.representation"), value: requested.commonFormat.rawValue),
                    .init(key: RuntimeL10n.appleNative("audioConversion.interleaved"), value: audioConversionBoolean(requested.interleaved))
                ], allowsExpansion: true),
            audioConversionFormatBlock(capabilities.sourceFileFormat, id: "audio-source-format",
                title: "audioConversion.sourceFormat"),
            audioConversionFormatBlock(capabilities.inputProcessingFormat, id: "audio-input-processing",
                title: "audioConversion.inputProcessing"),
            audioConversionFormatBlock(capabilities.targetProcessingFormat, id: "audio-target-processing",
                title: "audioConversion.targetProcessing")
        ]
        if let settings = capabilities.converterSettings {
            children.append(.init(id: "audio-converter-settings", type: .card,
                title: RuntimeL10n.appleNative("audioConversion.nativeSettings"), keyValues: [
                    .init(key: RuntimeL10n.appleNative("audioConversion.channelMap"),
                        value: settings.channelMap.map(String.init).joined(separator: ", ")),
                    .init(key: RuntimeL10n.appleNative("audioConversion.downmix"), value: audioConversionBoolean(settings.downmix)),
                    .init(key: RuntimeL10n.appleNative("audioConversion.dither"), value: audioConversionBoolean(settings.dither))
                ], allowsExpansion: true))
        }

        var incomplete = !capabilities.converterAvailable
        if let receipt = result.receipt {
            fields.append(.init(id: "output-bytes", key: RuntimeL10n.appleNative("audioConversion.outputBytes"), value: receipt.byteCount))
            fields.append(.init(id: "output-frames", key: RuntimeL10n.appleNative("audioConversion.outputFrames"), value: receipt.verifiedFileFrameCount))
            fields.append(.init(id: "native-commit", key: RuntimeL10n.appleNative("audioConversion.fileCommitted"), value: audioConversionBoolean(receipt.committed)))
            if let seconds = receipt.duration.seconds, seconds.isFinite {
                fields.append(.init(id: "duration", key: RuntimeL10n.appleNative("audioConversion.duration"), value: seconds.formatted() + " s"))
            }
            children.append(audioConversionFormatBlock(receipt.fileFormat, id: "audio-stored-format",
                title: "audioConversion.storedFormat"))
            children.append(audioConversionFormatBlock(receipt.processingFormat, id: "audio-written-processing",
                title: "audioConversion.writtenProcessing"))

            let output = audioConversionOutputBlock(result: result, receipt: receipt, data: data)
            children.append(output.block)
            incomplete = incomplete || output.incomplete || query
        } else if !query {
            incomplete = true
            children.append(.init(id: "audio-missing-receipt", type: .error,
                title: RuntimeL10n.appleNative("audioConversion.output"),
                body: RuntimeL10n.appleNative("audioConversion.missingReceipt")))
        }
        if !result.warnings.isEmpty {
            children.append(.init(id: "audio-native-warnings", type: .text,
                title: RuntimeL10n.appleNative("audioConversion.nativeWarnings"),
                body: result.warnings.joined(separator: "\n"), allowsExpansion: true))
        }
        let body: String
        if incomplete { body = "audioConversion.incomplete" }
        else if query { body = capabilities.fileWriterVerified ? "audioConversion.reportedCompatibility" : "audioConversion.converterOnly" }
        else { body = "audioConversion.completed" }
        return [.init(id: "audio-conversion-result", type: incomplete ? .error : .card,
            title: RuntimeL10n.appleNative(query ? "audioConversion.compatibilityTitle" : "audioConversion.title"),
            body: RuntimeL10n.appleNative(body), systemImage: "waveform",
            keyValues: fields, children: children, compactItemLimit: 4, allowsExpansion: true)]
    }

    static func hasCommittedMediaAudioConversionFile(_ json: String) -> Bool {
        guard let result = try? HanlinAppleJSONValueTransport.decodedDTOData(
            HanlinMediaAudioConversionResult.self, from: Data(json.utf8)) else { return false }
        return result.operation == .convertAudio && result.receipt?.committed == true && result.receipt?.outputMode == .file
    }

    static func deliverMediaAudioConversionProgress(_ encoded: String,
        sink: @MainActor @Sendable (String) -> Void) {
        guard let event = try? HanlinAppleJSONValueTransport.decodedDTOData(
            HanlinMediaProgress.self, from: Data(encoded.utf8)) else { return }
        let key: String
        switch event.stage {
        case "reading_inputs": key = "audioConversion.progressReading"
        case "converting_audio": key = "audioConversion.progressConverting"
        case "audio_ready_to_commit": key = "audioConversion.progressSaving"
        case "completed": key = "audioConversion.progressCompleted"
        default: return
        }
        // This progress message does not claim a Host file commit. Inline
        // results and compatibility queries have their own final DTO evidence.
        sink(RuntimeL10n.appleNative(key))
    }

    private static func audioConversionFormatBlock(_ format: HanlinMediaAudioFormatDescription,
        id: String, title: String) -> NativeUIBlock {
        var fields: [NativeUIKeyValue] = [
            .init(id: "sample-rate", key: RuntimeL10n.appleNative("audioConversion.sampleRate"), value: format.sampleRate.formatted() + " Hz"),
            .init(id: "channels", key: RuntimeL10n.appleNative("audioConversion.channels"), value: String(format.channelCount)),
            .init(id: "representation", key: RuntimeL10n.appleNative("audioConversion.representation"),
                value: format.commonFormat?.rawValue ?? RuntimeL10n.appleNative("audioConversion.encodedFormat")),
            .init(id: "bits", key: RuntimeL10n.appleNative("audioConversion.bitsPerChannel"), value: String(format.bitsPerChannel)),
            .init(id: "interleaved", key: RuntimeL10n.appleNative("audioConversion.interleaved"), value: audioConversionBoolean(format.interleaved))
        ]
        if let tag = format.channelLayoutTag {
            fields.append(.init(id: "layout", key: RuntimeL10n.appleNative("audioConversion.nativeLayout"), value: String(tag)))
        }
        return .init(id: id, type: .card, title: RuntimeL10n.appleNative(title),
            keyValues: fields, compactItemLimit: 4, allowsExpansion: true)
    }

    private static func audioConversionBoolean(_ value: Bool) -> String {
        RuntimeL10n.appleNative(value ? "Yes" : "No")
    }

    private static func audioConversionOutputBlock(result: HanlinMediaAudioConversionResult,
        receipt: HanlinMediaAudioConversionReceipt, data: Data) -> (block: NativeUIBlock, incomplete: Bool) {
        var file: NativeUIFileReference?
        var incomplete = !result.capabilities.fileWriterVerified || result.operation != .convertAudio
        var message: String
        if receipt.outputMode == .inline {
            // Inline bytes remain in the native result; pure presentation does
            // not copy them into a second store or invent a durable file URL.
            let fields = try? HanlinAppleJSONValueTransport.decodedDTOData(AudioConversionHostFields.self, from: data)
            let matching = receipt.data.map { bytes in
                String(bytes.count) == receipt.byteCount && SHA256.hash(data: bytes)
                    .map { String(format: "%02x", $0) }.joined() == receipt.sha256
            } ?? false
            incomplete = incomplete || receipt.committed || !matching || fields == nil || fields?.hostOutputs != nil
            message = incomplete ? "audioConversion.inlineUnverified" : "audioConversion.inlineReturned"
        } else {
            let fields = try? HanlinAppleJSONValueTransport.decodedDTOData(AudioConversionHostFields.self, from: data)
            let outputs = fields?.hostOutputs
            if result.operation == .convertAudio, result.capabilities.fileWriterVerified,
               receipt.committed, receipt.data == nil, let outputs, outputs.count == 1,
               let output = outputs.first, output.requestIndex == nil, !output.automaticRetryAllowed,
               let native = try? HanlinAppleJSONValueTransport.encodedDTOData(receipt),
               let echoed = try? HanlinAppleJSONValueTransport.encodedDTOData(output.nativeReceipt), native == echoed,
               let issued = output.file, issued.byteCount > 0,
               String(issued.byteCount) == receipt.byteCount, issued.sha256 == receipt.sha256,
               issued.mimeType == receipt.contentType, audioConversionReferenceShape(issued),
               output.artifactReceipt.map({ $0.file == issued }) ?? true {
                file = issued
                incomplete = incomplete || output.registrationError != nil || output.namingError != nil ||
                    output.artifactReceipt?.registrationError != nil
            } else {
                incomplete = true
            }
            message = incomplete ? "audioConversion.publicationIncomplete" : "audioConversion.fileReady"
        }
        let actions: [NativeUIAction] = file.map { issued in [
            .init(type: .previewFile, title: RuntimeL10n.appleNative("Preview"), systemImage: "play.rectangle", file: issued),
            .init(type: .shareFile, title: RuntimeL10n.appleNative("Share"), systemImage: "square.and.arrow.up", file: issued)
        ] } ?? []
        return (.init(id: "audio-conversion-output", type: incomplete ? .error : .card,
            title: RuntimeL10n.appleNative("audioConversion.output"),
            body: RuntimeL10n.appleNative(message), systemImage: "waveform",
            keyValues: [.init(key: RuntimeL10n.appleNative("audioConversion.outputBytes"), value: receipt.byteCount)],
            actions: actions, allowsExpansion: true, file: file), incomplete)
    }

    /// Shape/provenance checks only. They do not replace the original file
    /// service's current-scope and fingerprint checks when an action is invoked.
    private static func audioConversionReferenceShape(_ file: NativeUIFileReference) -> Bool {
        guard file.area == .documents, !file.fileName.isEmpty,
              file.sha256.count == 64,
              file.sha256.unicodeScalars.allSatisfy({ CharacterSet(charactersIn: "0123456789abcdef").contains($0) }) else { return false }
        switch file.scope {
        case .agent: return file.ownerID == nil && file.agentWorkspace != nil
        case .app, .package: return file.ownerID?.isEmpty == false && file.agentWorkspace == nil
        case .system, .shared: return file.ownerID == nil && file.agentWorkspace == nil
        }
    }
}

private struct AudioConversionHostFields: Decodable {
    let hostOutputs: [HanlinAppleMediaHostOutput]?
}
