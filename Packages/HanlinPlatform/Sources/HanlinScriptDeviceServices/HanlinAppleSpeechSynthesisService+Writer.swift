import Foundation
#if canImport(AVFoundation) && canImport(Darwin)
@preconcurrency import AVFoundation

struct HanlinSpeechSynthesisNativeAudio: Sendable {
    var frames: Int64
    var pcmBytes: UInt64
    var inputFormat: HanlinSpeechSynthesisAudioFormat
}

/// One call's actual native PCM writer. The lock owns AVAudioFile and the
/// continuation. Cancellation/EOF/error wins once; later callbacks are ignored.
/// The URL is the original resource helper's private staging file.
final class HanlinSpeechSynthesisWriter: @unchecked Sendable {
    private let lock = NSLock()
    private let url: URL
    private let maximumBytes: UInt64
    private let maximumAudioSeconds: Double
    private let events: AsyncStream<HanlinSpeechSynthesisProgress>.Continuation
    private var file: AVAudioFile?
    private var firstFormat: AVAudioFormat?
    private var frames: Int64 = 0
    private var pcmBytes: UInt64 = 0
    private var terminal: Result<HanlinSpeechSynthesisNativeAudio, Error>?
    private var continuation: CheckedContinuation<HanlinSpeechSynthesisNativeAudio, Error>?

    init(url: URL, maximumBytes: Int, maximumAudioSeconds: Double,
         events: AsyncStream<HanlinSpeechSynthesisProgress>.Continuation) {
        self.url = url; self.maximumBytes = UInt64(maximumBytes)
        self.maximumAudioSeconds = maximumAudioSeconds; self.events = events
    }

    func install(_ continuation: CheckedContinuation<HanlinSpeechSynthesisNativeAudio, Error>) -> Bool {
        lock.lock()
        if let terminal {
            lock.unlock(); continuation.resume(with: terminal); return false
        }
        self.continuation = continuation
        lock.unlock(); return true
    }

    func cancel() { finish(.failure(CancellationError())) }

    func receive(_ buffer: AVAudioBuffer) {
        lock.lock()
        guard terminal == nil else { lock.unlock(); return }
        var outcome: Result<HanlinSpeechSynthesisNativeAudio, Error>?
        var event: HanlinSpeechSynthesisProgress?
        do {
            guard let pcm = buffer as? AVAudioPCMBuffer else {
                throw HanlinAppleSpeechSynthesisError.nonPCMBuffer
            }
            if pcm.frameLength == 0 {
                guard frames > 0, let firstFormat else {
                    throw HanlinAppleSpeechSynthesisError.emptyNativeSynthesis
                }
                // Closing AVAudioFile flushes the real container before receipt verification.
                file = nil
                outcome = .success(.init(frames: frames, pcmBytes: pcmBytes,
                    inputFormat: HanlinAppleSpeechSynthesisService.format(firstFormat)))
            } else {
                guard pcm.format.sampleRate.isFinite, pcm.format.sampleRate > 0,
                      pcm.format.channelCount > 0 else {
                    throw HanlinAppleSpeechSynthesisError.nativeFormatChanged
                }
                if let firstFormat, !firstFormat.isEqual(pcm.format) {
                    throw HanlinAppleSpeechSynthesisError.nativeFormatChanged
                }
                let next = frames.addingReportingOverflow(Int64(pcm.frameLength))
                guard !next.overflow, Double(next.partialValue) / pcm.format.sampleRate <= maximumAudioSeconds else {
                    throw HanlinAppleSpeechSynthesisError.audioDurationLimitExceeded
                }
                let buffers = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: pcm.audioBufferList))
                var receivedBytes: UInt64 = 0
                for audioBuffer in buffers {
                    let sum = receivedBytes.addingReportingOverflow(UInt64(audioBuffer.mDataByteSize))
                    guard !sum.overflow else { throw HanlinAppleSpeechSynthesisError.outputLimitExceeded }
                    receivedBytes = sum.partialValue
                }
                let total = pcmBytes.addingReportingOverflow(receivedBytes)
                guard !total.overflow, total.partialValue <= maximumBytes else {
                    throw HanlinAppleSpeechSynthesisError.outputLimitExceeded
                }
                if file == nil {
                    file = try AVAudioFile(forWriting: url, settings: pcm.format.settings,
                        commonFormat: pcm.format.commonFormat, interleaved: pcm.format.isInterleaved)
                    firstFormat = pcm.format
                }
                guard let file else { throw HanlinAppleSpeechSynthesisError.nativeFileMismatch }
                try file.write(from: pcm)
                frames = next.partialValue; pcmBytes = total.partialValue
                event = .init(stage: "writing_audio", frameCount: String(frames),
                    pcmByteCount: String(pcmBytes), audioSeconds: Double(frames) / pcm.format.sampleRate)
            }
        } catch { outcome = .failure(error) }

        if let outcome {
            terminal = outcome; file = nil
            let continuation = self.continuation; self.continuation = nil
            lock.unlock()
            continuation?.resume(with: outcome)
        } else {
            if let event { events.yield(event) }
            lock.unlock()
        }
    }

    private func finish(_ result: Result<HanlinSpeechSynthesisNativeAudio, Error>) {
        lock.lock()
        guard terminal == nil else { lock.unlock(); return }
        terminal = result; file = nil
        let continuation = self.continuation; self.continuation = nil
        lock.unlock(); continuation?.resume(with: result)
    }
}

/// Read-only system voice lookup can block inside Apple's synchronous service.
/// Cancellation releases the awaiting caller and discards a late lookup result;
/// it never claims to interrupt Apple's private voice-discovery work.
final class HanlinSpeechSynthesisLookupGate<Value: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var result: Result<Value, Error>?
    private var continuation: CheckedContinuation<Value, Error>?

    var isPending: Bool {
        lock.lock(); defer { lock.unlock() }; return result == nil
    }
    func install(_ continuation: CheckedContinuation<Value, Error>) -> Bool {
        lock.lock()
        if let result { lock.unlock(); continuation.resume(with: result); return false }
        self.continuation = continuation
        lock.unlock(); return true
    }
    func finish(_ result: Result<Value, Error>) {
        lock.lock()
        guard self.result == nil else { lock.unlock(); return }
        self.result = result
        let continuation = self.continuation; self.continuation = nil
        lock.unlock(); continuation?.resume(with: result)
    }
}
#endif
