import Foundation
#if canImport(Speech) && canImport(AVFoundation)
@preconcurrency import Speech
@preconcurrency import AVFoundation

extension HanlinAppleSpeechService {
    static func transcribeLegacy(_ options: HanlinSpeechOperationRequest, audioURL: URL,
                                 progress: ProgressHandler?) async throws -> HanlinSpeechOperationResult {
        try Task.checkCancellation()
        let locale = Locale(identifier: options.locale!)
        let requiresOnDevice = options.requiresOnDeviceRecognition ?? true
        let recognizer = try nativeLegacyRecognizer(locale: locale, requiresOnDeviceRecognition: requiresOnDevice)
        defer { withExtendedLifetime(recognizer) {} }
        let request = SFSpeechURLRecognitionRequest(url: audioURL)
        request.requiresOnDeviceRecognition = requiresOnDevice
        request.shouldReportPartialResults = options.reportPartialResults ?? true
        if let values = options.contextualStrings { request.contextualStrings = values }
        if let value = options.addsPunctuation { request.addsPunctuation = value }
        switch options.taskHint ?? .unspecified {
        case .unspecified: request.taskHint = .unspecified
        case .dictation: request.taskHint = .dictation
        case .search: request.taskHint = .search
        case .confirmation: request.taskHint = .confirmation
        }
        let duration = try await AVURLAsset(url: audioURL).load(.duration)
        let pair = AsyncThrowingStream<HanlinAppleSpeechLegacyEvent, Error>.makeStream()
        let call = HanlinAppleSpeechLegacyCall(continuation: pair.continuation)
        pair.continuation.onTermination = { [weak call] termination in
            if case .cancelled = termination { call?.cancel() }
        }
        return try await withTaskCancellationHandler {
            try Task.checkCancellation()
            let task = startNativeLegacyRecognition(recognizer: recognizer, request: request) { result, error in
                if let error { call.fail(error); return }
                guard let result else { return }
                let event = Self.legacyEvent(result, includeVoiceAnalytics: options.includeVoiceAnalytics ?? false)
                call.publish(event)
            }
            call.install(task)
            defer { call.cancel() }
            var final: HanlinAppleSpeechLegacyEvent?
            for try await event in pair.stream {
                try Task.checkCancellation()
                await progress?(.init(stage: "transcribing", transcript: event.transcript))
                if event.transcript.isFinal { final = event }
            }
            try Task.checkCancellation()
            guard let final else { throw HanlinAppleSpeechError.noFinalRecognitionResult }
            var result = HanlinSpeechOperationResult(operation: options.operation)
            result.engine = .legacy; result.requestedLocale = options.locale
            result.effectiveLocale = recognizer.locale.identifier
            result.authorizationStatus = authorizationStatus()
            result.requiresOnDeviceRecognition = requiresOnDevice
            result.supportsOnDeviceRecognition = recognizer.supportsOnDeviceRecognition
            result.audioDurationSeconds = seconds(duration)
            result.text = final.transcript.text; result.segments = [final.transcript]; result.metadata = final.metadata
            if !requiresOnDevice {
                result.warnings.append("Legacy recognition may send audio to Apple's speech service. Network availability and Apple-enforced recognition limits apply.")
            }
            await progress?(.init(stage: "finished", fractionCompleted: 1))
            return result
        } onCancel: { call.cancel() }
    }

    static func legacyEvent(_ result: SFSpeechRecognitionResult, includeVoiceAnalytics: Bool) -> HanlinAppleSpeechLegacyEvent {
        let transcription = result.bestTranscription
        let nativeWords = legacyWords(transcription)
        let start = transcription.segments.first?.timestamp
        let end = transcription.segments.last.map { $0.timestamp + $0.duration }
        let range: HanlinAppleSpeechTimeRange?
        if let start, let end, start.isFinite, end.isFinite, end >= start {
            range = .init(startSeconds: start, durationSeconds: end - start)
        } else { range = nil }
        let transcript = HanlinAppleSpeechTranscriptSegment(text: transcription.formattedString, isFinal: result.isFinal,
            audioRange: range, finalizationTimeSeconds: nil, words: nativeWords,
            alternatives: result.transcriptions.map { .init(text: $0.formattedString, words: legacyWords($0)) })
        let metadata = result.speechRecognitionMetadata.map { value in
            var analytics: [String: HanlinAppleSpeechAcousticFeature]?
            if includeVoiceAnalytics, let voice = value.voiceAnalytics {
                analytics = ["jitter": voice.jitter, "shimmer": voice.shimmer, "pitch": voice.pitch, "voicing": voice.voicing]
                    .mapValues { .init(frameDurationSeconds: $0.frameDuration, values: $0.acousticFeatureValuePerFrame) }
            }
            return HanlinAppleSpeechMetadata(speakingRate: value.speakingRate,
                averagePauseDurationSeconds: value.averagePauseDuration, speechStartSeconds: value.speechStartTimestamp,
                speechDurationSeconds: value.speechDuration, voiceAnalytics: analytics)
        }
        return .init(transcript: transcript, metadata: metadata)
    }

    private static func legacyWords(_ transcription: SFTranscription) -> [HanlinAppleSpeechWord] {
        transcription.segments.map { value in
            let confidence = Double(value.confidence)
            let range: HanlinAppleSpeechTimeRange? = value.timestamp.isFinite && value.duration.isFinite && value.duration >= 0 ?
                .init(startSeconds: value.timestamp, durationSeconds: value.duration) : nil
            return .init(text: value.substring, utf16Location: value.substringRange.location,
                utf16Length: value.substringRange.length, confidence: confidence.isFinite ? confidence : nil,
                audioRange: range, alternatives: value.alternativeSubstrings)
        }
    }
}

struct HanlinAppleSpeechLegacyEvent: Sendable {
    let transcript: HanlinAppleSpeechTranscriptSegment
    let metadata: HanlinAppleSpeechMetadata?
}

/// One call owns one native task and one stream. Cancellation/final/error are
/// terminal under the same lock, including a synchronous completion before task
/// installation. No process-wide recognition registry or microphone engine.
final class HanlinAppleSpeechLegacyCall: @unchecked Sendable {
    typealias Continuation = AsyncThrowingStream<HanlinAppleSpeechLegacyEvent, Error>.Continuation
    private let lock = NSLock()
    private var task: SFSpeechRecognitionTask?
    private var continuation: Continuation?
    private var finished = false
    init(continuation: Continuation) { self.continuation = continuation }

    func install(_ task: SFSpeechRecognitionTask) {
        lock.lock()
        let alreadyFinished = finished
        if !alreadyFinished { self.task = task }
        lock.unlock()
        if alreadyFinished { task.cancel() }
    }

    func publish(_ event: HanlinAppleSpeechLegacyEvent) {
        lock.lock()
        guard !finished, let continuation else { lock.unlock(); return }
        if event.transcript.isFinal { finished = true; self.continuation = nil; task = nil }
        lock.unlock()
        continuation.yield(event)
        if event.transcript.isFinal { continuation.finish() }
    }

    func fail(_ error: Error) {
        lock.lock()
        guard !finished else { lock.unlock(); return }
        finished = true
        let continuation = continuation, task = task
        self.continuation = nil; self.task = nil
        lock.unlock()
        task?.cancel()
        continuation?.finish(throwing: error)
    }

    func cancel() { fail(CancellationError()) }
}
#endif
