import Foundation
#if canImport(AVFoundation) && canImport(Darwin)
import Dispatch
@preconcurrency import AVFoundation

/// One call's native lifetime. Apple's synchronous constructor/write/stop may
/// block, so they execute on an original dedicated serial Dispatch executor.
/// Neither the non-Sendable synthesizer nor its utterance leaves this actor.
/// No native object is constructed until the admitted call reaches write().
actor HanlinSpeechSynthesisNativeOwner {
    nonisolated private let executor = DispatchSerialQueue(
        label: "Hanlin.nativeSpeechSynthesis.owner", qos: .userInitiated)

    nonisolated var unownedExecutor: UnownedSerialExecutor {
        executor.asUnownedSerialExecutor()
    }

    func write(_ request: HanlinSpeechSynthesisRequest, voice: AVSpeechSynthesisVoice,
               writer: HanlinSpeechSynthesisWriter) async throws -> HanlinSpeechSynthesisNativeAudio {
        try Task.checkCancellation()
        guard let text = request.text else { throw HanlinSpeechSynthesisRequest.invalid("plain_text_required") }
        let synthesizer = AVSpeechSynthesizer()
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = voice
        utterance.rate = request.rate ?? AVSpeechUtteranceDefaultSpeechRate
        utterance.pitchMultiplier = request.pitchMultiplier ?? 1
        utterance.volume = request.volume ?? 1
        utterance.prefersAssistiveTechnologySettings = false
        do {
            let value = try await withTaskCancellationHandler {
                // A deadline can expire during Apple's synchronous constructor.
                // Recheck before submitting any native utterance in that case.
                try Task.checkCancellation()
                return try await withCheckedThrowingContinuation { continuation in
                    guard writer.install(continuation) else { return }
                    synthesizer.write(utterance) { writer.receive($0) }
                }
            } onCancel: { writer.cancel() }
            withExtendedLifetime(synthesizer) {}
            return value
        } catch {
            // Callback cancellation can run on any thread. Native stop and
            // lifetime teardown resume here, on this same serial executor,
            // before the caller removes its original private staging directory.
            synthesizer.stopSpeaking(at: .immediate)
            throw error
        }
    }

    func chatPlayback(text: String, voiceIdentifier: String) async throws -> (bytes: Data, sampleRate: Int) {
        try Task.checkCancellation()
        guard let voice = AVSpeechSynthesisVoice(identifier: voiceIdentifier) else {
            throw HanlinSpeechPlaybackPCM.Failure.format
        }
        let synthesizer = AVSpeechSynthesizer()
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = voice
        utterance.rate = 0.48
        utterance.pitchMultiplier = 1.1
        utterance.volume = 1
        let sink = HanlinChatSpeechSink()
        do {
            let audio = try await withTaskCancellationHandler {
                try Task.checkCancellation()
                return try await withCheckedThrowingContinuation { continuation in
                    guard sink.gate.install(continuation) else { return }
                    synthesizer.write(utterance) { sink.receive($0) }
                }
            } onCancel: { sink.gate.finish(.failure(CancellationError())) }
            withExtendedLifetime(synthesizer) {}
            try Task.checkCancellation()
            return audio
        } catch {
            synthesizer.stopSpeaking(at: .immediate)
            throw error
        }
    }
}

/// Native buffers never escape this synchronous callback. Only copied PCM
/// crosses executors. The existing gate arbitrates cancellation, EOF and error.
final class HanlinChatSpeechSink: @unchecked Sendable {
    let gate = HanlinSpeechSynthesisLookupGate<(bytes: Data, sampleRate: Int)>()
    private let lock = NSLock()
    private var audio = HanlinSpeechPlaybackPCM()

    func receive(_ buffer: AVAudioBuffer) {
        lock.lock()
        defer { lock.unlock() }
        guard gate.isPending else { return }
        do {
            guard let pcm = buffer as? AVAudioPCMBuffer else { throw HanlinSpeechPlaybackPCM.Failure.format }
            if pcm.frameLength == 0 {
                gate.finish(.success(try audio.result()))
                return
            }
            guard pcm.format.channelCount == 1, pcm.frameLength <= pcm.frameCapacity else {
                throw HanlinSpeechPlaybackPCM.Failure.format
            }
            let count = Int(pcm.frameLength)
            if let samples = pcm.int16ChannelData {
                try audio.append(UnsafeBufferPointer(start: samples[0], count: count), rate: pcm.format.sampleRate)
            } else if let samples = pcm.floatChannelData {
                try audio.append(UnsafeBufferPointer(start: samples[0], count: count), rate: pcm.format.sampleRate)
            } else {
                throw HanlinSpeechPlaybackPCM.Failure.format
            }
        } catch {
            gate.finish(.failure(error))
        }
    }
}
#endif
