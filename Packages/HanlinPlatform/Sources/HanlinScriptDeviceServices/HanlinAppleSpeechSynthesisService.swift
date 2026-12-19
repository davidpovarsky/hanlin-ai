import Foundation
#if canImport(AVFoundation) && canImport(Darwin)
@preconcurrency import AVFoundation
import UniformTypeIdentifiers
#endif

/// Original Apple buffer synthesis and native audio-file writing. The existing
/// chat controller remains the playback owner. This service uses the original
/// call-owned resource output helper and never installs a voice or prompts.
public struct HanlinAppleSpeechSynthesisService: Sendable {
    public typealias ProgressHandler = @Sendable (HanlinSpeechSynthesisProgress) async -> Void
    public init() {}

    @concurrent
    public func execute(_ request: HanlinSpeechSynthesisRequest, outputURL: URL? = nil,
                        progress: ProgressHandler? = nil) async throws -> HanlinSpeechSynthesisResult {
        try Task.checkCancellation()
        try request.validate()
        if request.operation == .synthesize {
            guard (request.effectiveOutputMode == .file) == (outputURL != nil) else {
                throw HanlinSpeechSynthesisRequest.invalid("file_mode_requires_exactly_one_typed_output_destination")
            }
        } else if outputURL != nil {
            throw HanlinSpeechSynthesisRequest.invalid("operation_does_not_write_output")
        }
        #if canImport(AVFoundation) && canImport(Darwin)
        var result = HanlinSpeechSynthesisResult(operation: request.operation)
        if request.operation == .capabilities {
            result.capabilities = .init(minimumRate: AVSpeechUtteranceMinimumSpeechRate,
                maximumRate: AVSpeechUtteranceMaximumSpeechRate, defaultRate: AVSpeechUtteranceDefaultSpeechRate)
            return result
        }
        if request.operation == .voices {
            let found = try await Self.withDeadline(seconds: request.effectiveTimeoutSeconds) {
                try await Self.resolveVoices(request)
            }
            try Task.checkCancellation()
            result.voices = found.voices
            return result
        }
        if let rate = request.rate,
           rate < AVSpeechUtteranceMinimumSpeechRate || rate > AVSpeechUtteranceMaximumSpeechRate {
            throw HanlinSpeechSynthesisRequest.invalid("rate_outside_installed_native_range")
        }

        // Validate the host-issued new-file destination before constructing the
        // synthesizer. All native output stays inside this original staging.
        let output = try HanlinAppleResourceOutput(newFileURL: outputURL)
        defer { output.cleanup() }
        let staged = output.fileURL(extension: request.effectiveContainer.rawValue)
        let (events, continuation) = AsyncStream.makeStream(of: HanlinSpeechSynthesisProgress.self,
                                                           bufferingPolicy: .bufferingNewest(1))
        let observer = Task {
            for await event in events {
                if Task.isCancelled { break }
                await progress?(event)
            }
        }
        let native: CompletedSynthesis
        do {
            await progress?(.init(stage: "resolving_voice"))
            native = try await Self.withDeadline(seconds: request.effectiveTimeoutSeconds) {
                let resolved = try await Self.resolveVoices(request)
                try Task.checkCancellation()
                guard let voice = resolved.selected, let description = resolved.selectedDescription else {
                    throw HanlinAppleSpeechSynthesisError.voiceUnavailable(request.voiceIdentifier ?? request.language ?? "systemDefault")
                }
                let writer = HanlinSpeechSynthesisWriter(url: staged,
                    maximumBytes: request.effectiveMaximumOutputBytes,
                    maximumAudioSeconds: request.effectiveMaximumAudioSeconds, events: continuation)
                let owner = HanlinSpeechSynthesisNativeOwner()
                let audio = try await owner.write(request, voice: voice, writer: writer)
                return .init(voice: description, audio: audio)
            }
        } catch {
            continuation.finish(); observer.cancel(); await observer.value
            if Task.isCancelled { throw CancellationError() }
            throw error
        }
        continuation.finish(); await observer.value
        try Task.checkCancellation()

        // Reopen Apple's actual finished file; do not infer a container or a
        // successful write from a callback count alone.
        let file = try AVAudioFile(forReading: staged)
        let actualFormat = Self.format(file.fileFormat)
        guard file.length == native.audio.frames,
              actualFormat.sampleRate == native.audio.inputFormat.sampleRate,
              actualFormat.channelCount == native.audio.inputFormat.channelCount else {
            throw HanlinAppleSpeechSynthesisError.nativeFileMismatch
        }
        let digest = try HanlinAppleMediaService.hashFile(staged)
        guard digest.count <= UInt64(request.effectiveMaximumOutputBytes) else {
            throw HanlinAppleSpeechSynthesisError.outputLimitExceeded
        }
        let fileType: AVFileType = request.effectiveContainer == .caf ? .caf : .wav
        var receipt = HanlinSpeechSynthesisReceipt(committed: false, outputMode: request.effectiveOutputMode,
            container: request.effectiveContainer,
            contentType: UTType(fileType.rawValue)?.preferredMIMEType ?? "application/octet-stream",
            fileExtension: request.effectiveContainer.rawValue, byteCount: String(digest.count), sha256: digest.sha256,
            frameCount: String(file.length), pcmByteCount: String(native.audio.pcmBytes),
            durationSeconds: Double(file.length) / actualFormat.sampleRate, format: actualFormat,
            inputPCMFormat: native.audio.inputFormat,
            rate: request.rate ?? AVSpeechUtteranceDefaultSpeechRate,
            pitchMultiplier: request.pitchMultiplier ?? 1, volume: request.volume ?? 1)
        result.voice = native.voice
        if request.effectiveOutputMode == .inline {
            receipt.data = try Data(contentsOf: staged, options: .mappedIfSafe)
            try Task.checkCancellation()
        } else {
            await progress?(.init(stage: "committing", frameCount: receipt.frameCount,
                pcmByteCount: receipt.pcmByteCount, audioSeconds: receipt.durationSeconds))
            try output.commit(staged, checkCancellation: { try Task.checkCancellation() })
        }
        receipt.committed = true
        result.output = receipt
        // Preserve a completed file acknowledgment if cancellation arrives from
        // this observer after the original exclusive commit has succeeded.
        await progress?(.init(stage: "completed", frameCount: receipt.frameCount,
            pcmByteCount: receipt.pcmByteCount, audioSeconds: receipt.durationSeconds))
        // Inline delivery has no persistent file effect to preserve after cancellation.
        if request.effectiveOutputMode == .inline { try Task.checkCancellation() }
        return result
        #else
        throw HanlinAppleSpeechSynthesisError.frameworkUnavailable
        #endif
    }
}

#if canImport(AVFoundation) && canImport(Darwin)
extension HanlinAppleSpeechSynthesisService {
    private struct CompletedSynthesis: Sendable {
        var voice: HanlinSpeechSynthesisVoice
        var audio: HanlinSpeechSynthesisNativeAudio
    }
    private struct ResolvedVoices: Sendable {
        var voices: [HanlinSpeechSynthesisVoice]
        var selected: AVSpeechSynthesisVoice?
        var selectedDescription: HanlinSpeechSynthesisVoice?
    }
    private static let voiceLookup = DispatchQueue(label: "Hanlin.nativeSpeechSynthesis.voiceLookup", qos: .userInitiated)

    /// No file destination, resource staging, cache or remote provider.
    public static func chatPlaybackPCM(text: String, voiceIdentifier: String) async throws
        -> (bytes: Data, sampleRate: Int) {
        guard !text.isEmpty, text.utf8.count <= 1024 else { throw HanlinSpeechPlaybackPCM.Failure.size }
        return try await withDeadline(seconds: 3) {
            try await HanlinSpeechSynthesisNativeOwner().chatPlayback(text: text, voiceIdentifier: voiceIdentifier)
        }
    }

    private static func withDeadline<Value: Sendable>(seconds: Double,
        operation: @escaping @Sendable () async throws -> Value) async throws -> Value {
        try await withThrowingTaskGroup(of: Value.self) { group in
            defer { group.cancelAll() }
            group.addTask { try await operation() }
            group.addTask {
                try await Task.sleep(for: .seconds(seconds))
                throw HanlinAppleSpeechSynthesisError.timedOut
            }
            guard let value = try await group.next() else { throw CancellationError() }
            return value
        }
    }

    private static func resolveVoices(_ request: HanlinSpeechSynthesisRequest) async throws -> ResolvedVoices {
        let gate = HanlinSpeechSynthesisLookupGate<ResolvedVoices>()
        return try await withTaskCancellationHandler {
            try Task.checkCancellation()
            return try await withCheckedThrowingContinuation { continuation in
                guard gate.install(continuation) else { return }
                voiceLookup.async {
                    guard gate.isPending else { return }
                    gate.finish(Result {
                        let native = AVSpeechSynthesisVoice.speechVoices()
                        // Apple's identifier initializer explicitly returns nil
                        // when a known voice is not available on this device.
                        // Merely appearing in an advertised list is insufficient.
                        let admitted = native.filter { !isPersonal($0) }.compactMap {
                            AVSpeechSynthesisVoice(identifier: $0.identifier)
                        }.filter { !isPersonal($0) }
                        if request.operation == .voices {
                            // Exact native language identifiers are deliberately
                            // filtered below without guessing supported dialects.
                            let voices = admitted.filter { voice in
                                request.language.map { $0.caseInsensitiveCompare(voice.language) == .orderedSame } ?? true
                            }.map(describe).sorted { $0.identifier < $1.identifier }
                            return ResolvedVoices(voices: voices, selected: nil, selectedDescription: nil)
                        }
                        let selected: AVSpeechSynthesisVoice?
                        if let id = request.voiceIdentifier {
                            if native.contains(where: { $0.identifier == id && isPersonal($0) }) {
                                throw HanlinAppleSpeechSynthesisError.personalVoiceRequiresOriginalHostGrant
                            }
                            selected = admitted.first { $0.identifier == id }
                        }
                        else { selected = AVSpeechSynthesisVoice(language: request.language) }
                        guard let selected else {
                            throw HanlinAppleSpeechSynthesisError.voiceUnavailable(request.voiceIdentifier ?? request.language ?? "systemDefault")
                        }
                        guard !isPersonal(selected) else {
                            throw HanlinAppleSpeechSynthesisError.personalVoiceRequiresOriginalHostGrant
                        }
                        guard admitted.contains(where: { $0.identifier == selected.identifier }) else {
                            throw HanlinAppleSpeechSynthesisError.voiceUnavailable(selected.identifier)
                        }
                        return ResolvedVoices(voices: [], selected: selected, selectedDescription: describe(selected))
                    })
                }
            }
        } onCancel: { gate.finish(.failure(CancellationError())) }
    }

    private static func isPersonal(_ voice: AVSpeechSynthesisVoice) -> Bool {
        voice.voiceTraits.contains(.isPersonalVoice)
    }

    private static func describe(_ voice: AVSpeechSynthesisVoice) -> HanlinSpeechSynthesisVoice {
        let quality: String
        switch voice.quality {
        case .default: quality = "default"
        case .enhanced: quality = "enhanced"
        case .premium: quality = "premium"
        @unknown default: quality = "unknown"
        }
        let gender: String
        switch voice.gender {
        case .unspecified: gender = "unspecified"
        case .male: gender = "male"
        case .female: gender = "female"
        @unknown default: gender = "unknown"
        }
        return .init(identifier: voice.identifier, language: voice.language, name: voice.name,
            quality: quality, qualityRawValue: voice.quality.rawValue, gender: gender,
            genderRawValue: voice.gender.rawValue, isNoveltyVoice: voice.voiceTraits.contains(.isNoveltyVoice))
    }

    static func format(_ format: AVAudioFormat) -> HanlinSpeechSynthesisAudioFormat {
        let common: String
        switch format.commonFormat {
        case .otherFormat: common = "other"
        case .pcmFormatFloat32: common = "float32"
        case .pcmFormatFloat64: common = "float64"
        case .pcmFormatInt16: common = "int16"
        case .pcmFormatInt32: common = "int32"
        @unknown default: common = "unknown"
        }
        let asbd = format.streamDescription.pointee
        return .init(sampleRate: format.sampleRate, channelCount: format.channelCount,
            commonFormat: common, interleaved: format.isInterleaved, formatID: asbd.mFormatID,
            formatFlags: asbd.mFormatFlags, bitsPerChannel: asbd.mBitsPerChannel, bytesPerFrame: asbd.mBytesPerFrame)
    }
}
#endif
