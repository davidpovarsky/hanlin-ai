import Foundation
import Testing
import HanlinScriptDeviceServices
#if canImport(Speech) && canImport(AVFoundation)
@preconcurrency import Speech
@preconcurrency import AVFoundation

/// Hosted, real native speech acceptance. Requires installed en-US transcriber
/// assets and an installed English system synthesis voice. No model is downloaded
/// implicitly and an unmet prerequisite is a failure, never a fabricated pass/skip.
@MainActor
@Suite("Hosted native Speech acceptance", .serialized)
struct HanlinAppleSpeechToolTests {
    @Test
    func actualSynthesizedSpeechTranscribesFromFileAndBytesConcurrently() async throws {
        try await requireInstalledModel()
        let source = try await synthesize("This is a native speech test. The calendar starts on Monday. One, two, three.")
        defer { try? FileManager.default.removeItem(at: source) }
        let original = try Data(contentsOf: source)
        #expect(!original.isEmpty)
        var request = HanlinSpeechOperationRequest(operation: .transcribeFile)
        request.locale = "en-US"; request.engine = .transcriber
        request.attributeOptions = [.audioTimeRange, .transcriptionConfidence]
        request.reportingOptions = [.volatileResults, .alternativeTranscriptions]
        let observed = HanlinSpeechFixtureProgress()
        let service = HanlinAppleSpeechService()
        async let file = service.execute(request, input: .fileURL(source)) { await observed.record($0) }
        async let bytes = service.execute(request, input: .data(original))
        let (fileResult, bytesResult) = try await (file, bytes)
        for result in [fileResult, bytesResult] {
            let text = try #require(result.text?.lowercased())
            #expect(text.contains("native") && text.contains("speech") && text.contains("test"), Testing.Comment(rawValue: text))
            #expect(text.contains("calendar") && text.contains("monday"), Testing.Comment(rawValue: text))
            #expect(result.engine == .transcriber)
            #expect(result.requiresOnDeviceRecognition == true)
            #expect(!result.segments.isEmpty && result.segments.allSatisfy(\.isFinal))
            #expect(result.segments.contains { ($0.audioRange?.durationSeconds ?? 0) > 0 })
            #expect(result.segments.flatMap(\.words).contains { $0.confidence != nil && $0.audioRange != nil })
        }
        #expect(fileResult.effectiveLocale == bytesResult.effectiveLocale)
        let events = await observed.events
        #expect(events.contains { $0.transcript != nil })
        #expect(events.contains { $0.stage == "finished" })
        let unchanged = try Data(contentsOf: source)
        #expect(unchanged == original, "Native analysis must preserve the authorized source bytes.")
    }

    @Test
    func cancellationAfterActualNativeTranscriptSuppressesSuccessfulResult() async throws {
        try await requireInstalledModel()
        let source = try await synthesize(String(repeating:
            "This is a native speech cancellation test. The meeting starts on Monday morning. ", count: 4))
        defer { try? FileManager.default.removeItem(at: source) }
        var request = HanlinSpeechOperationRequest(operation: .transcribeFile)
        request.locale = "en-US"; request.engine = .transcriber
        request.reportingOptions = [.volatileResults]
        let gate = HanlinSpeechFixtureProgress(blockFirstTranscript: true)
        let work = Task {
            do {
                let result = try await HanlinAppleSpeechService().execute(request, input: .fileURL(source)) {
                    await gate.record($0)
                }
                await gate.finished()
                return result
            } catch {
                await gate.finished()
                throw error
            }
        }
        let entered = await withTaskCancellationHandler {
            await gate.waitForTranscript()
        } onCancel: {
            work.cancel()
            Task { await gate.release(); await gate.finished() }
        }
        defer { work.cancel() }
        guard entered else {
            _ = try await work.value
            Issue.record("Real native analysis produced no transcript event for the cancellation fixture.")
            return
        }
        work.cancel()
        await gate.release()
        do {
            _ = try await work.value
            Issue.record("Cancellation after a real native transcript must not publish success.")
        } catch is CancellationError {}
        let events = await gate.events
        #expect(events.contains { $0.transcript != nil })
        #expect(!events.contains { $0.stage == "finished" })
    }

    private func requireInstalledModel() async throws {
        var request = HanlinSpeechOperationRequest(operation: .assetStatus)
        request.engine = .transcriber; request.locale = "en-US"
        let status = try await HanlinAppleSpeechService().execute(request)
        #expect(status.assetStatus == "installed", "Install the actual en-US SpeechTranscriber assets before this acceptance selector.")
        guard status.assetStatus == "installed" else {
            throw HanlinAppleSpeechError.assetsRequired(status.assetStatus ?? "unknown")
        }
    }

    private func synthesize(_ text: String) async throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("hanlin-speech-acceptance-" + UUID().uuidString + ".wav")
        guard let voice = AVSpeechSynthesisVoice(language: "en-US") else {
            throw HanlinSpeechFixtureError.noInstalledEnglishVoice
        }
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = voice; utterance.rate = AVSpeechUtteranceDefaultSpeechRate
        let synthesizer = HanlinSpeechFixtureSynthesizer()
        let writer = HanlinSpeechFixtureWriter(url: url)
        defer { withExtendedLifetime(synthesizer) {} }
        do {
            return try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { continuation in
                    writer.install(continuation)
                    synthesizer.value.write(utterance) { writer.receive($0) }
                }
            } onCancel: {
                writer.cancel()
                Task { @MainActor in synthesizer.value.stopSpeaking(at: .immediate) }
            }
        } catch {
            try? FileManager.default.removeItem(at: url)
            throw error
        }
    }
}

@MainActor
private final class HanlinSpeechFixtureSynthesizer {
    let value = AVSpeechSynthesizer()
}

private enum HanlinSpeechFixtureError: Error {
    case noInstalledEnglishVoice, nonPCMBuffer, emptyNativeSynthesis
}

/// Test-only writer for the actual AVSpeechSynthesizer PCM callbacks.
private final class HanlinSpeechFixtureWriter: @unchecked Sendable {
    private let lock = NSLock()
    private let url: URL
    private var file: AVAudioFile?
    private var continuation: CheckedContinuation<URL, Error>?
    private var finished = false
    private var frames: AVAudioFramePosition = 0
    init(url: URL) { self.url = url }

    func install(_ continuation: CheckedContinuation<URL, Error>) {
        lock.lock()
        if finished { lock.unlock(); continuation.resume(throwing: CancellationError()); return }
        self.continuation = continuation
        lock.unlock()
    }
    func receive(_ buffer: AVAudioBuffer) {
        lock.lock()
        guard !finished else { lock.unlock(); return }
        guard let pcm = buffer as? AVAudioPCMBuffer else {
            let continuation = self.continuation; self.continuation = nil; finished = true; file = nil
            lock.unlock(); continuation?.resume(throwing: HanlinSpeechFixtureError.nonPCMBuffer); return
        }
        do {
            if pcm.frameLength == 0 {
                let continuation = self.continuation; self.continuation = nil; finished = true; file = nil
                let hadFrames = frames > 0
                lock.unlock()
                if hadFrames { continuation?.resume(returning: url) }
                else { continuation?.resume(throwing: HanlinSpeechFixtureError.emptyNativeSynthesis) }
                return
            }
            if file == nil {
                file = try AVAudioFile(forWriting: url, settings: pcm.format.settings,
                    commonFormat: pcm.format.commonFormat, interleaved: pcm.format.isInterleaved)
            }
            try file?.write(from: pcm)
            frames += AVAudioFramePosition(pcm.frameLength)
            lock.unlock()
        } catch {
            let continuation = self.continuation; self.continuation = nil; finished = true; file = nil
            lock.unlock(); continuation?.resume(throwing: error)
        }
    }
    func cancel() {
        lock.lock()
        guard !finished else { lock.unlock(); return }
        finished = true; file = nil
        let continuation = self.continuation; self.continuation = nil
        lock.unlock(); continuation?.resume(throwing: CancellationError())
    }
}

private actor HanlinSpeechFixtureProgress {
    private(set) var events: [HanlinAppleSpeechProgress] = []
    private let blockFirstTranscript: Bool
    private var reachedTranscript = false
    private var ended = false
    private var waiters: [CheckedContinuation<Bool, Never>] = []
    private var blocked: CheckedContinuation<Void, Never>?
    private var released = false
    init(blockFirstTranscript: Bool = false) { self.blockFirstTranscript = blockFirstTranscript }

    func record(_ event: HanlinAppleSpeechProgress) async {
        events.append(event)
        if event.transcript != nil && !reachedTranscript {
            reachedTranscript = true
            let continuations = waiters; waiters.removeAll()
            for waiter in continuations { waiter.resume(returning: true) }
            if blockFirstTranscript && !released {
                await withCheckedContinuation { blocked = $0 }
            }
        }
    }
    func waitForTranscript() async -> Bool {
        if reachedTranscript { return true }
        if ended { return false }
        return await withCheckedContinuation { waiters.append($0) }
    }
    func release() {
        released = true
        blocked?.resume(); blocked = nil
    }
    func finished() {
        ended = true
        let continuations = waiters; waiters.removeAll()
        for waiter in continuations { waiter.resume(returning: reachedTranscript) }
    }
}
#endif
