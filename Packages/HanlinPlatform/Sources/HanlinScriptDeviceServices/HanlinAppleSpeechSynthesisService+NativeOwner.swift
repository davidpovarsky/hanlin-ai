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
}
#endif
