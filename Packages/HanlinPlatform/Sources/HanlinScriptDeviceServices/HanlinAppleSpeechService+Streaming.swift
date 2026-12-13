import Foundation
#if canImport(Speech) && canImport(AVFoundation)
@preconcurrency import Speech
@preconcurrency import AVFoundation
import CoreMedia
import Synchronization

extension HanlinAppleSpeechService {
    /// The caller owns capture, conversion and the sequence lifetime. The input
    /// is requested lazily by Apple's analyzer; this service adds no producer
    /// task, unbounded AsyncStream, microphone tap, session or resampler.
    /// The caller's iterator and progress handler must cooperate with Task
    /// cancellation. Their work is joined before this operation returns.
    @concurrent
    public func analyzePCMStream<S: AsyncSequence & Sendable>(
        _ request: HanlinSpeechOperationRequest, format: HanlinSoundPCMFormat,
        chunks: S, progress: ProgressHandler? = nil
    ) async throws -> HanlinSpeechOperationResult where S.Element == HanlinSoundPCMChunk {
        try Task.checkCancellation()
        guard request.operation.requiresPCM else { throw HanlinSpeechOperationRequest.invalid("pcm_operation_required") }
        try request.validate(externalPCMProvided: true)
        try Self.requireSupportedAnalyzerConfiguration(request)
        let owner = try SpeechPCMInputOwner(format: format)
        let selected = try await Self.moduleSet(request, forAnalysis: true)
        let status = await AssetInventory.status(forModules: selected.nativeModules)
        guard status == .installed else { throw HanlinAppleSpeechError.assetsRequired(Self.assetStatus(status)) }
        try Task.checkCancellation()
        let analyzer = SpeechAnalyzer(modules: selected.nativeModules, options: try Self.analyzerOptions(request))
        let inputs = chunks.map { @Sendable chunk in try await owner.input(chunk) }
        let output = try await Self.runAnalyzerSession(analyzer: analyzer, selected: selected,
            progress: progress, boundedPCM: true, prepare: {
                let context = AnalysisContext()
                if let strings = request.contextualStrings { context.contextualStrings[.general] = strings }
                try await analyzer.setContext(context)
                try await owner.prepare(analyzer: analyzer, modules: selected.nativeModules)
            }, input: { try await analyzer.analyzeSequence(inputs) })
        try Task.checkCancellation()
        let input = await owner.receipt()
        guard input.chunkCount > 0 else { throw HanlinSpeechOperationRequest.invalid("audio_contains_no_samples") }
        var result = HanlinSpeechOperationResult(operation: request.operation)
        result.engine = request.effectiveEngine; result.companionEngine = request.companionEngine
        result.requestedLocale = request.locale; result.effectiveLocale = selected.locale
        result.assetStatus = Self.assetStatus(status); result.requiresOnDeviceRecognition = true
        result.pcmFormat = format; result.streamingLimits = .standard
        result.inputStartFrame = input.startFrame.map(String.init)
        result.inputEndFrame = input.endFrame.map(String.init)
        result.inputFrameCount = String(input.frameCount)
        result.inputChunkCount = input.chunkCount; result.inputByteCount = input.byteCount
        result.audioDurationSeconds = Double(input.frameCount) / format.sampleRate
        result.segments = output.segments; result.activity = output.activity
        if request.operation == .transcribePCM { result.text = output.segments.map(\.text).joined() }
        else {
            result.warnings.append("Apple currently documents detector results as VAD error reporting; successful native processing can return no activity rows. Companion transcription is drained without being retained or shown.")
        }
        guard try JSONEncoder().encode(result).count <= HanlinAppleSpeechStreamLimits.standard.maximumResultBytes else {
            throw HanlinSpeechOperationRequest.invalid("pcm_result_byte_limit_exceeded")
        }
        await progress?(.init(stage: "finished", fractionCompleted: 1))
        try Task.checkCancellation()
        return result
    }

    /// One native analyzer lifetime for original files and caller PCM. A
    /// detector's explicit companion is a module in this same analyzer, never
    /// a second session. All collectors and input work are cancelled and joined.
    static func runAnalyzerSession(analyzer: SpeechAnalyzer, selected: AnalyzerModuleSet,
        progress: ProgressHandler?, boundedPCM: Bool,
        prepare: @escaping @Sendable () async throws -> Void,
        input: @escaping @Sendable () async throws -> CMTime?
    ) async throws -> AnalyzerOutput {
        let cancellation = SpeechStreamCancellation(analyzer: analyzer)
        let budget = boundedPCM ? StreamingSharedResultBudget() : nil
        do {
            let output = try await withTaskCancellationHandler {
                try Task.checkCancellation()
                try await prepare()
                try Task.checkCancellation()
                await progress?(.init(stage: "analyzing"))
                return try await withThrowingTaskGroup(of: SpeechStreamCompletion.self) { group in
                    group.addTask {
                        let end = try await input()
                        try Task.checkCancellation()
                        guard let end else { throw HanlinSpeechOperationRequest.invalid("audio_contains_no_samples") }
                        try await analyzer.finalizeAndFinish(through: end)
                        return .inputFinished
                    }
                    group.addTask {
                        .output(try await selected.primary.collect(progress: progress, budget: budget))
                    }
                    if let companion = selected.companion {
                        group.addTask {
                            // Native companion errors still fail this session.
                            // No companion words/text enter activity-only UI or
                            // retained output, even when the module emits them.
                            _ = try await companion.collect(progress: nil, budget: budget, retainFinalResults: false)
                            return .companionFinished
                        }
                    }
                    do {
                        var collected: AnalyzerOutput?
                        for try await completion in group {
                            if case .output(let value) = completion { collected = value }
                        }
                        guard let collected else { throw HanlinSpeechOperationRequest.invalid("missing_native_stream_results") }
                        return collected
                    } catch {
                        group.cancelAll()
                        cancellation.request()
                        await cancellation.join()
                        throw error
                    }
                }
            } onCancel: { cancellation.request() }
            await cancellation.join()
            try Task.checkCancellation()
            return output
        } catch {
            cancellation.request()
            await cancellation.join()
            try Task.checkCancellation()
            throw error
        }
    }

    /// Queries only the original module/AssetInventory/format APIs. No model
    /// reservation, installation, preparation, recording or playback occurs.
    @concurrent
    static func streamFormat(_ request: HanlinSpeechOperationRequest) async throws -> HanlinSpeechOperationResult {
        let selected = try await moduleSet(request, forAnalysis: false)
        let status = await AssetInventory.status(forModules: selected.nativeModules)
        let preference = try request.pcmFormat.map(nativePCMPreference)
        let native = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: selected.nativeModules, considering: preference)
        try Task.checkCancellation()
        var result = HanlinSpeechOperationResult(operation: request.operation)
        result.engine = request.effectiveEngine; result.companionEngine = request.companionEngine
        result.requestedLocale = request.locale; result.effectiveLocale = selected.locale
        result.assetStatus = assetStatus(status)
        result.requiresCompanionTranscriber = request.effectiveEngine == .detector && selected.companion == nil
        result.streamingLimits = .standard; result.requiresOnDeviceRecognition = true
        if let native {
            if isNativeFormatWildcard(native) {
                result.requiresPCMFormatPreference = true
            } else {
                let format = try HanlinSoundPCMFormat(nativeFormat: native)
                _ = try HanlinAppleSpeechPCMAdmission(format: format)
                result.pcmFormat = format
                result.requiresPCMFormatPreference = false
            }
        }
        result.isAvailable = status == .installed && native != nil && result.requiresCompanionTranscriber != true
        return result
    }

    /// Apple's format-independent modules may advertise the documented all-
    /// zero ASBD wildcard. It is not a concrete buffer format or missing model.
    static func isNativeFormatWildcard(_ format: AVAudioFormat) -> Bool {
        let value = format.streamDescription.pointee
        return value.mSampleRate == kAudioStreamAnyRate && value.mFormatID == 0 && value.mFormatFlags == 0 &&
            value.mBytesPerPacket == 0 && value.mFramesPerPacket == 0 && value.mBytesPerFrame == 0 &&
            value.mChannelsPerFrame == 0 && value.mBitsPerChannel == 0 && value.mReserved == 0
    }

    /// The existing shared DTO describes sample bytes, not an audio converter.
    /// Materialize that exact preference through Apple's public format API;
    /// SoundAnalysis's file-private bridge remains under its original owner.
    static func nativePCMPreference(_ format: HanlinSoundPCMFormat) throws -> AVAudioFormat {
        _ = try HanlinAppleSpeechPCMAdmission(format: format)
        let common: AVAudioCommonFormat
        switch format.commonFormat {
        case .float32: common = .pcmFormatFloat32
        case .float64: common = .pcmFormatFloat64
        case .int16: common = .pcmFormatInt16
        case .int32: common = .pcmFormatInt32
        }
        guard let native = AVAudioFormat(commonFormat: common, sampleRate: format.sampleRate,
            channels: AVAudioChannelCount(format.channelCount), interleaved: format.interleaved),
            try HanlinSoundPCMFormat(nativeFormat: native) == format else {
            throw HanlinSpeechOperationRequest.invalid("pcm_native_preference_unavailable")
        }
        return native
    }

    /// Both detector and companion events share this single per-call budget.
    actor StreamingSharedResultBudget {
        private var value = StreamingResultBudget()
        func admit<T: Encodable & Sendable>(_ row: T) throws { try value.admit(row) }
    }

    /// Counts every native result event, including volatile revisions. Event
    /// payloads and the final encoded response are bounded independently.
    struct StreamingResultBudget: Sendable {
        private(set) var events = 0
        private(set) var bytes = 0
        mutating func admit<T: Encodable>(_ value: T) throws {
            let limits = HanlinAppleSpeechStreamLimits.standard
            guard events < limits.maximumResultEvents else {
                throw HanlinSpeechOperationRequest.invalid("pcm_result_event_limit_exceeded")
            }
            let size = try JSONEncoder().encode(value).count
            guard size <= limits.maximumResultBytes - bytes else {
                throw HanlinSpeechOperationRequest.invalid("pcm_result_byte_limit_exceeded")
            }
            events += 1; bytes += size
        }
    }
}

/// Finite JSON batches use exactly the same pull-based native path. The caller
/// already owns this bounded array; no eager producer or extra queue is made.
struct SpeechFinitePCMSequence: AsyncSequence, Sendable {
    typealias Element = HanlinSoundPCMChunk
    let chunks: [Element]
    init(_ chunks: [Element]) { self.chunks = chunks }
    struct AsyncIterator: AsyncIteratorProtocol {
        let chunks: [Element]
        var index = 0
        mutating func next() async throws -> Element? {
            try Task.checkCancellation()
            guard index < chunks.count else { return nil }
            defer { index += 1 }
            return chunks[index]
        }
    }
    func makeAsyncIterator() -> AsyncIterator { .init(chunks: chunks) }
}

private enum SpeechStreamCompletion: Sendable {
    case inputFinished
    case companionFinished
    case output(HanlinAppleSpeechService.AnalyzerOutput)
}

/// Native buffer allocation is serial within this one call. It copies bytes
/// into the actual compatible AVAudioFormat; it never converts samples.
private actor SpeechPCMInputOwner {
    private var admission: HanlinAppleSpeechPCMAdmission
    private var nativeFormat: AVAudioFormat?
    init(format: HanlinSoundPCMFormat) throws { admission = try .init(format: format) }

    func prepare(analyzer: SpeechAnalyzer, modules: [any SpeechModule]) async throws {
        let preference = try HanlinAppleSpeechService.nativePCMPreference(admission.format)
        guard let native = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: modules, considering: preference) else {
            throw HanlinSpeechOperationRequest.invalid("native_stream_format_unavailable")
        }
        guard !HanlinAppleSpeechService.isNativeFormatWildcard(native),
              try HanlinSoundPCMFormat(nativeFormat: native) == admission.format,
              native.isEqual(preference) else {
            throw HanlinSpeechOperationRequest.invalid("pcm_format_does_not_match_native_stream_format")
        }
        try Task.checkCancellation()
        try await analyzer.prepareToAnalyze(in: native)
        nativeFormat = native
    }

    func input(_ chunk: HanlinSoundPCMChunk) throws -> AnalyzerInput {
        try Task.checkCancellation()
        guard let nativeFormat else { throw HanlinSpeechOperationRequest.invalid("pcm_native_input_not_prepared") }
        try admission.admit(chunk)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: nativeFormat, frameCapacity: AVAudioFrameCount(chunk.frameCount)) else {
            throw HanlinSpeechOperationRequest.invalid("pcm_native_buffer_allocation_failed")
        }
        buffer.frameLength = AVAudioFrameCount(chunk.frameCount)
        let buffers = UnsafeMutableAudioBufferListPointer(buffer.mutableAudioBufferList)
        guard buffers.count == chunk.planes.count else { throw HanlinSpeechOperationRequest.invalid("pcm_native_buffer_layout_mismatch") }
        for (index, plane) in chunk.planes.enumerated() {
            guard let destination = buffers[index].mData, Int(buffers[index].mDataByteSize) == plane.count else {
                throw HanlinSpeechOperationRequest.invalid("pcm_native_buffer_layout_mismatch")
            }
            plane.withUnsafeBytes { source in destination.copyMemory(from: source.baseAddress!, byteCount: source.count) }
        }
        try Task.checkCancellation()
        // Admission guarantees an exact nonnegative Int64 position and exact
        // positive Int32 sample rate; no Double timestamp rounding is used.
        return AnalyzerInput(buffer: buffer,
            bufferStartTime: CMTime(value: chunk.nativeFramePosition!, timescale: admission.timescale))
    }

    func receipt() -> HanlinAppleSpeechPCMAdmission { admission }
}

/// The synchronous cancellation hook may create one cancellation task. All
/// success/error exits join it; no unobserved cancellation task is left behind.
private final class SpeechStreamCancellation: Sendable {
    private let analyzer: SpeechAnalyzer
    private let task = Mutex<Task<Void, Never>?>(nil)
    init(analyzer: SpeechAnalyzer) { self.analyzer = analyzer }
    func request() {
        task.withLock { task in
            guard task == nil else { return }
            task = Task { [analyzer] in await analyzer.cancelAndFinishNow() }
        }
    }
    func join() async { await task.withLock { $0 }?.value }
}
#endif
