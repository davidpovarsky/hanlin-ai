import Foundation
import HanlinPlatformContracts
import HanlinScriptDeviceServices

extension AppleNativeTool {
    static var mediaToolDescription: String {
        "Inspect actual audio/video assets, metadata, tracks and export compatibility; trim/convert media, extract audio or ordered frames, and compose supplied clips through Apple's existing AVFoundation service. Use ordered scoped inputAttachments or parameters.inputBase64. File output is the default and returns original-host file references and native commit receipts; inline bytes are an explicit choice. Source files remain unchanged. Native times, presets, formats, metadata and progress are preserved. Failed or cancelled frame batches contain only observed per-index results. A committed output remains committed if indexing or naming fails afterward: preserve hostOutputs and never automatically repeat the native operation. No recording, microphone, playback session or download starts implicitly."
    }

    /// Validate the actual native contract before resolving any attachment. The
    /// envelope cannot smuggle a URL, destination, workspace or permission grant.
    static func validateMediaInputs(operationID: String, parameters: HanlinObject<HanlinJSONValue>,
                                    attachments: HanlinJSONValue?) throws -> [String] {
        var handles: [String] = []
        if let attachments {
            guard case let .array(values) = attachments, !values.isEmpty else {
                throw HanlinHostServiceError.invalidRequest("Media inputAttachments must contain authorized attachment handles.")
            }
            handles = try values.map { value in
                guard case let .string(handle) = value, !handle.isEmpty else {
                    throw HanlinHostServiceError.invalidRequest("Media attachment handles must be nonempty strings.")
                }
                return handle
            }
        }
        var effective = parameters
        let operation = String(operationID.dropFirst("media.".count))
        if let supplied = effective["operation"], supplied != .string(operation) {
            throw HanlinHostServiceError.invalidRequest("Media operationID and operation parameter disagree.")
        }
        effective["operation"] = .string(operation)
        let json = String(decoding: try HanlinJSONValue.object(effective).canonicalJSONData(limits: .unbounded), as: UTF8.self)
        let request = try HanlinMediaRequest.decode(json, externalInputCount: attachments == nil ? nil : handles.count)
        #if !os(macOS)
        if request.allowsParallelizedExport != nil {
            throw HanlinHostServiceError.invalidRequest("parallelized_export_is_a_macos_only_native_property")
        }
        #endif
        return handles
    }

    /// Reuse the original verified-file preview/share actions. This changes no
    /// renderer, navigation, chat SDK contract or media playback ownership.
    static func mediaResultBlocks(json: String) throws -> [NativeUIBlock] {
        let data = Data(json.utf8)
        let result = try JSONDecoder().decode(HanlinMediaResult.self, from: data)
        struct HostFields: Decodable { var hostOutputs: [HanlinAppleMediaHostOutput]? }
        let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601
        let outputs = try decoder.decode(HostFields.self, from: data).hostOutputs ?? []
        var fields: [NativeUIKeyValue] = [
            .init(key: RuntimeL10n.string("Operation"), value: "media." + result.operation.rawValue),
            .init(key: RuntimeL10n.string("Status"), value: result.completionStatus)
        ]
        if let asset = result.asset {
            if let seconds = asset.duration.seconds {
                fields.append(.init(key: RuntimeL10n.string("Duration"), value: seconds.formatted() + " s"))
            }
            fields.append(.init(key: RuntimeL10n.string("Tracks"), value: String(asset.trackCount)))
        }
        if let requested = result.requestedFrameCount {
            fields.append(.init(key: RuntimeL10n.string("Requested frames"), value: String(requested)))
            fields.append(.init(key: RuntimeL10n.string("Completed frames"), value: String(result.frames.filter(\.committed).count)))
        }
        let copy = NativeUIAction(type: .copyText, title: RuntimeL10n.string("Copy response"),
            systemImage: "doc.on.doc", text: json)
        var children: [NativeUIBlock] = []
        for output in outputs {
            let warnings = [output.registrationError, output.namingError].compactMap { $0 }
            let actions: [NativeUIAction]
            if let file = output.file {
                actions = [
                    .init(type: .previewFile, title: RuntimeL10n.string("Preview"), systemImage: "play.rectangle", file: file),
                    .init(type: .shareFile, title: RuntimeL10n.string("Share"), systemImage: "square.and.arrow.up", file: file)
                ]
            } else { actions = [] }
            children.append(.init(type: .card,
                title: output.file?.fileName ?? RuntimeL10n.string("Committed media output"),
                body: warnings.isEmpty ? RuntimeL10n.string("The native output is saved.") : warnings.joined(separator: "\n"),
                systemImage: output.requestIndex == nil ? "film" : "photo",
                keyValues: output.file.map { [
                    .init(key: RuntimeL10n.string("Type"), value: $0.mimeType),
                    .init(key: RuntimeL10n.string("Bytes"), value: String($0.byteCount))
                ] } ?? [], actions: actions, allowsExpansion: true))
        }
        let frameFailures = result.frames.compactMap { frame -> NativeUIListItem? in
            guard let failure = frame.failure else { return nil }
            return .init(id: String(frame.requestIndex),
                title: RuntimeL10n.format("Frame %lld", Int64(frame.requestIndex)),
                body: failure.description)
        }
        if !frameFailures.isEmpty {
            children.append(.init(type: .error, title: RuntimeL10n.string("Frame extraction errors"),
                items: frameFailures, allowsExpansion: true))
        }
        if !result.warnings.isEmpty {
            children.append(.init(type: .text, title: RuntimeL10n.string("Native warnings"),
                body: result.warnings.joined(separator: "\n"), allowsExpansion: true))
        }
        let completed = result.completionStatus == "completed"
        return [.init(type: completed ? .card : .error, title: RuntimeL10n.string("Audio and video"),
            body: RuntimeL10n.string(completed ? "Native media operation completed." : "The media operation did not complete every requested output. Published files are retained."),
            systemImage: "film.stack", keyValues: fields, actions: [copy],
            children: children, allowsExpansion: true)]
    }

    static func hasCommittedMediaFile(_ json: String) -> Bool {
        guard let result = try? JSONDecoder().decode(HanlinMediaResult.self, from: Data(json.utf8)) else { return false }
        return (result.export?.committed == true && result.export?.outputMode == .file) ||
            result.frames.contains { $0.committed && $0.outputMode == .file }
    }

    static func deliverMediaProgress(_ encoded: String, sink: @MainActor @Sendable (String) -> Void) {
        guard let event = try? JSONDecoder().decode(HanlinMediaProgress.self, from: Data(encoded.utf8)) else { return }
        if event.stage == "completed" {
            sink(RuntimeL10n.string("Native media output saved"))
            return
        }
        if let frame = event.frame {
            sink(RuntimeL10n.format(frame.committed ? "Saved frame %lld" : "Processed frame %lld", Int64(frame.requestIndex)))
        } else if let completed = event.completedUnitCount, let total = event.totalUnitCount {
            sink(RuntimeL10n.format("Processed %lld of %lld media items", Int64(completed), Int64(total)))
        } else if let fraction = event.fractionCompleted, fraction.isFinite {
            sink(RuntimeL10n.format("Native media progress: %.0f%%", fraction * 100))
        } else {
            let message: String
            switch event.stage {
            case "reading_inputs": message = "Reading media inputs"
            case "committing": message = "Saving native media output"
            case "completed": message = "Native media output saved"
            case "waiting", "pending": message = "Waiting for native media export"
            default: message = "Processing media"
            }
            sink(RuntimeL10n.string(message))
        }
    }
}
