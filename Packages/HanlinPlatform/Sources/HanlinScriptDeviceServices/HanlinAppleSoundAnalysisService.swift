import Foundation
#if canImport(SoundAnalysis) && canImport(AVFAudio)
@preconcurrency import SoundAnalysis
@preconcurrency import AVFAudio
import CoreMedia
#endif

/// One native SoundAnalysis implementation for authorized files and caller-owned
/// PCM. This service never starts a microphone, an audio engine, or a download.
public struct HanlinAppleSoundAnalysisService: Sendable {
    public typealias ProgressHandler = @Sendable (HanlinAppleSoundProgress) async -> Void
    public init() {}

    @concurrent
    public func execute(_ request: HanlinSoundAnalysisRequest, input: HanlinAppleResourceInput? = nil,
                        progress: ProgressHandler? = nil) async throws -> HanlinSoundAnalysisResult {
        try Task.checkCancellation()
        try request.validate(externalAudioProvided: input != nil)
        #if canImport(SoundAnalysis) && canImport(AVFAudio)
        if request.operation == .analyzePCM {
            let chunks = request.chunks!
            var configuration = request
            configuration.pcmFormat = nil; configuration.chunks = nil
            let sequence = AsyncStream<HanlinSoundPCMChunk> { continuation in
                for chunk in chunks { continuation.yield(chunk) }
                continuation.finish()
            }
            return try await analyzePCMStream(configuration, format: request.pcmFormat!,
                                              chunks: sequence, progress: progress)
        }
        let nativeRequest = try Self.nativeRequest(request)
        let info = try Self.classifierInfo(nativeRequest, request: request)
        if request.operation == .classifierInfo {
            try Task.checkCancellation()
            var result = HanlinSoundAnalysisResult(operation: request.operation)
            result.classifierInfo = info
            return result
        }
        let original = input ?? .data(Data(base64Encoded: request.audioBase64!)!)
        let snapshot = try HanlinAppleResourceAccess.fileSnapshot(original, checkCancellation: { try Task.checkCancellation() })
        defer { snapshot.cleanup() }
        guard case .fileURL(let url) = snapshot.input else {
            throw HanlinAppleDeviceServiceError.invalidRequest("sound_analysis_file_snapshot_required")
        }
        let run = try HanlinSoundNativeInvocation(url: url, request: nativeRequest, configuration: request)
        return try await withTaskCancellationHandler {
            run.startFile()
            do {
                let result = try await Self.collect(run.events, request: request, info: info, progress: progress)
                // Native file cancellation is asynchronous. Keep the immutable
                // snapshot alive until Apple's completion handler has returned.
                await run.waitUntilFinished()
                try Task.checkCancellation()
                return result
            } catch {
                run.cancel()
                await run.waitUntilFinished()
                if Task.isCancelled { throw CancellationError() }
                throw error
            }
        } onCancel: { run.cancel() }
        #else
        throw HanlinAppleSoundAnalysisError.frameworkUnavailable
        #endif
    }

    #if canImport(SoundAnalysis) && canImport(AVFAudio)
    /// The source owns capture and must honor Swift task cancellation. Buffers
    /// are copied values; no realtime buffer or caller pointer escapes its tap.
    /// Native analyze(_:) backpressure occurs on a private, non-realtime queue.
    @concurrent
    public func analyzePCMStream<S: AsyncSequence & Sendable>(
        _ request: HanlinSoundAnalysisRequest, format: HanlinSoundPCMFormat, chunks: S,
        progress: ProgressHandler? = nil
    ) async throws -> HanlinSoundAnalysisResult where S.Element == HanlinSoundPCMChunk {
        try Task.checkCancellation()
        guard request.operation == .analyzePCM else { throw HanlinSoundAnalysisRequest.invalid("pcm_operation_required") }
        try request.validate(externalPCMProvided: true)
        try format.validate()
        let nativeFormat = try format.nativeFormat()
        let nativeRequest = try Self.nativeRequest(request)
        let info = try Self.classifierInfo(nativeRequest, request: request)
        let run = try HanlinSoundNativeInvocation(format: nativeFormat, description: format,
                                                 request: nativeRequest, configuration: request)
        let feeding = Task {
            do {
                for try await chunk in chunks {
                    try Task.checkCancellation()
                    try chunk.validate(format: format)
                    try await run.feed(chunk)
                }
                try Task.checkCancellation()
                try await run.completeInput()
            } catch { run.fail(error) }
        }
        return try await withTaskCancellationHandler {
            do {
                var result = try await Self.collect(run.events, request: request, info: info, progress: progress)
                if result.completionStatus == "partial" { feeding.cancel() }
                await feeding.value
                await run.waitUntilFinished()
                try Task.checkCancellation()
                let statistics = await run.inputStatistics()
                result.inputPCMFormat = format
                result.inputFrameCount = statistics.frameCount
                result.inputDiscontinuityCount = statistics.discontinuities
                try Task.checkCancellation()
                return result
            } catch {
                feeding.cancel(); run.cancel()
                await feeding.value
                await run.waitUntilFinished()
                if Task.isCancelled { throw CancellationError() }
                throw error
            }
        } onCancel: { feeding.cancel(); run.cancel() }
    }

    private static func collect(_ events: AsyncThrowingStream<HanlinAppleSoundWindow, Error>,
                                request: HanlinSoundAnalysisRequest, info: HanlinAppleSoundClassifierInfo,
                                progress: ProgressHandler?) async throws -> HanlinSoundAnalysisResult {
        var result = HanlinSoundAnalysisResult(operation: request.operation)
        result.classifierInfo = info
        result.windowsIncluded = request.includeWindows ?? true
        if let requested = request.windowDurationSeconds, requested != info.windowDuration.seconds {
            result.warnings.append("Apple adjusted the requested window duration to a supported native value; classifierInfo reports the effective duration.")
        }
        await progress?(.init(stage: "analyzing", observedWindowCount: 0))
        try Task.checkCancellation()
        do {
            for try await window in events {
                try Task.checkCancellation()
                result.observedWindowCount += 1
                if result.windowsIncluded { result.windows.append(window) }
                await progress?(.init(stage: "window", observedWindowCount: result.observedWindowCount, window: window))
                try Task.checkCancellation()
            }
        } catch {
            if error is CancellationError || Task.isCancelled { throw CancellationError() }
            guard result.observedWindowCount > 0 else { throw error }
            let native = error as NSError
            result.completionStatus = "partial"
            result.failure = .init(domain: native.domain, code: native.code, description: native.localizedDescription)
        }
        try Task.checkCancellation()
        await progress?(.init(stage: result.completionStatus == "partial" ? "partial" : "finished",
                              observedWindowCount: result.observedWindowCount))
        try Task.checkCancellation()
        return result
    }

    private static func nativeRequest(_ request: HanlinSoundAnalysisRequest) throws -> SNClassifySoundRequest {
        let native = try SNClassifySoundRequest(classifierIdentifier: .version1)
        if let seconds = request.windowDurationSeconds {
            let duration = CMTime(seconds: seconds, preferredTimescale: 1_000_000_000)
            guard duration.isNumeric, duration.seconds.isFinite, duration.seconds > 0 else {
                throw HanlinSoundAnalysisRequest.invalid("window_duration_not_representable_as_native_time")
            }
            native.windowDuration = duration
        }
        if let overlap = request.overlapFactor { native.overlapFactor = overlap }
        if let identifiers = request.identifiers,
           !Set(identifiers).isSubset(of: Set(native.knownClassifications)) {
            throw HanlinSoundAnalysisRequest.invalid("unknown_native_classification_identifier")
        }
        try Task.checkCancellation()
        return native
    }

    private static func classifierInfo(_ native: SNClassifySoundRequest,
                                       request: HanlinSoundAnalysisRequest) throws -> HanlinAppleSoundClassifierInfo {
        let constraint: HanlinAppleSoundWindowConstraint
        switch native.windowDurationConstraint {
        case .enumeratedDurations(let values):
            constraint = .init(kind: "enumeratedDurations", enumeratedDurations: try values.map(time))
        case .durationRange(let value):
            constraint = .init(kind: "durationRange", durationRange: try timeRange(value))
        @unknown default:
            throw HanlinAppleSoundAnalysisError.invalidNativeResult
        }
        return .init(classifier: request.classifier ?? .version1,
                     nativeClassifierIdentifier: SNClassifierIdentifier.version1.rawValue,
                     knownClassifications: native.knownClassifications,
                     windowDuration: try time(native.windowDuration), windowDurationConstraint: constraint,
                     overlapFactor: native.overlapFactor)
    }

    fileprivate static func window(_ result: any SNResult, configuration: HanlinSoundAnalysisRequest) throws -> HanlinAppleSoundWindow {
        guard let result = result as? SNClassificationResult else { throw HanlinAppleSoundAnalysisError.invalidNativeResult }
        let requested = configuration.identifiers.map(Set.init)
        var classifications: [HanlinAppleSoundClassification] = []
        for value in result.classifications {
            guard value.confidence.isFinite, (0...1).contains(value.confidence), !value.identifier.isEmpty else {
                throw HanlinAppleSoundAnalysisError.invalidNativeResult
            }
            if let requested, !requested.contains(value.identifier) { continue }
            if let minimum = configuration.minimumConfidence, value.confidence < minimum { continue }
            classifications.append(.init(identifier: value.identifier, confidence: value.confidence))
        }
        if let maximum = configuration.maximumClassificationsPerWindow {
            classifications = Array(classifications.prefix(maximum))
        }
        return .init(timeRange: try timeRange(result.timeRange), classifications: classifications)
    }

    private static func time(_ value: CMTime) throws -> HanlinAppleSoundTime {
        guard value.isNumeric, value.timescale > 0, value.seconds.isFinite else {
            throw HanlinAppleSoundAnalysisError.invalidNativeTime
        }
        return .init(value: String(value.value), timescale: value.timescale, epoch: String(value.epoch),
                     flags: value.flags.rawValue, seconds: value.seconds)
    }
    private static func timeRange(_ value: CMTimeRange) throws -> HanlinAppleSoundTimeRange {
        guard value.isValid, value.duration.seconds >= 0 else { throw HanlinAppleSoundAnalysisError.invalidNativeTime }
        return .init(start: try time(value.start), duration: try time(value.duration))
    }
    #endif
}

#if canImport(SoundAnalysis) && canImport(AVFAudio)
extension HanlinSoundPCMFormat {
    public init(nativeFormat format: AVAudioFormat) throws {
        let common: HanlinSoundPCMCommonFormat
        switch format.commonFormat {
        case .pcmFormatFloat32: common = .float32
        case .pcmFormatFloat64: common = .float64
        case .pcmFormatInt16: common = .int16
        case .pcmFormatInt32: common = .int32
        default: throw HanlinAppleSoundAnalysisError.nativePCMFormatUnavailable
        }
        self.init(sampleRate: format.sampleRate, channelCount: Int(format.channelCount),
                  commonFormat: common, interleaved: format.isInterleaved)
        try validate()
    }
    fileprivate func nativeFormat() throws -> AVAudioFormat {
        try validate()
        let common: AVAudioCommonFormat
        switch commonFormat {
        case .float32: common = .pcmFormatFloat32; case .float64: common = .pcmFormatFloat64
        case .int16: common = .pcmFormatInt16; case .int32: common = .pcmFormatInt32
        }
        guard let result = AVAudioFormat(commonFormat: common, sampleRate: sampleRate,
                                         channels: AVAudioChannelCount(channelCount), interleaved: interleaved) else {
            throw HanlinAppleSoundAnalysisError.nativePCMFormatUnavailable
        }
        return result
    }
}
extension HanlinSoundPCMChunk {
    /// Copy while the producer's native buffer remains valid, then send this
    /// value to the asynchronous analysis operation. The native buffer is not
    /// retained or transferred between executors.
    public static func copying(_ buffer: AVAudioPCMBuffer, atFramePosition position: AVAudioFramePosition) throws -> Self {
        let format = try HanlinSoundPCMFormat(nativeFormat: buffer.format)
        let list = UnsafeMutableAudioBufferListPointer(buffer.mutableAudioBufferList)
        let planes = try list.map { part -> Data in
            guard let bytes = part.mData, part.mDataByteSize > 0 else {
                throw HanlinAppleSoundAnalysisError.nativePCMLayoutMismatch
            }
            return Data(bytes: bytes, count: Int(part.mDataByteSize))
        }
        let value = Self(framePosition: position, frameCount: Int(buffer.frameLength), planes: planes)
        try value.validate(format: format)
        return value
    }
}

/// Call-local native lifetime bridge. All mutable analyzer state stays on its
/// own serial queue. Apple keeps observers weakly; this owner keeps one strongly
/// until removal/completion. No global execution table or capture engine exists.
private final class HanlinSoundNativeInvocation: @unchecked Sendable {
    struct InputStatistics: Sendable { var frameCount: String; var discontinuities: Int }
    private enum NativeAnalyzer {
        case file(SNAudioFileAnalyzer)
        case pcm(SNAudioStreamAnalyzer, AVAudioFormat, HanlinSoundPCMFormat)
        func removeAllRequests() {
            switch self { case .file(let value): value.removeAllRequests(); case .pcm(let value, _, _): value.removeAllRequests() }
        }
    }
    let events: AsyncThrowingStream<HanlinAppleSoundWindow, Error>
    private let continuation: AsyncThrowingStream<HanlinAppleSoundWindow, Error>.Continuation
    private let native: NativeAnalyzer
    private let observer: HanlinSoundNativeObserver
    private let queue = DispatchQueue(label: "ai.hanlin.native-sound." + UUID().uuidString, qos: .userInitiated)
    private var started = false
    private var finished = false
    private var cancelled = false
    private var reachedEOF: Bool?
    private var requestCompleted = false
    private var inputCompleted = false
    private var firstError: (any Error)?
    private var finishWaiters: [CheckedContinuation<Void, Never>] = []
    private var previousPosition: Int64?
    private var expectedNextPosition: Int64?
    private var frameCount: UInt64 = 0
    private var discontinuities = 0

    init(url: URL, request: SNClassifySoundRequest, configuration: HanlinSoundAnalysisRequest) throws {
        native = .file(try SNAudioFileAnalyzer(url: url))
        let pair = AsyncThrowingStream<HanlinAppleSoundWindow, Error>.makeStream()
        events = pair.stream; continuation = pair.continuation
        observer = HanlinSoundNativeObserver(configuration: configuration)
        observer.owner = self
        if case .file(let value) = native { try value.add(request, withObserver: observer) }
    }
    init(format: AVAudioFormat, description: HanlinSoundPCMFormat,
         request: SNClassifySoundRequest, configuration: HanlinSoundAnalysisRequest) throws {
        native = .pcm(SNAudioStreamAnalyzer(format: format), format, description)
        let pair = AsyncThrowingStream<HanlinAppleSoundWindow, Error>.makeStream()
        events = pair.stream; continuation = pair.continuation
        observer = HanlinSoundNativeObserver(configuration: configuration)
        observer.owner = self
        if case .pcm(let value, _, _) = native { try value.add(request, withObserver: observer) }
    }
    func startFile() {
        queue.async {
            guard !self.finished, case .file(let analyzer) = self.native else { return }
            self.started = true
            analyzer.analyze { [weak self] reachedEOF in self?.fileEnded(reachedEOF) }
        }
    }
    func feed(_ chunk: HanlinSoundPCMChunk) async throws {
        try await withCheckedThrowingContinuation { (reply: CheckedContinuation<Void, Error>) in
            queue.async {
                do {
                    guard !self.finished, !self.inputCompleted else {
                        throw self.firstError ?? HanlinSoundAnalysisRequest.invalid("pcm_input_already_completed")
                    }
                    guard case .pcm(let analyzer, let format, let description) = self.native else {
                        throw HanlinSoundAnalysisRequest.invalid("pcm_operation_required")
                    }
                    try chunk.validate(format: description)
                    let position = chunk.nativeFramePosition!
                    if let previous = self.previousPosition, position <= previous {
                        throw HanlinSoundAnalysisRequest.invalid("frame_positions_must_increase")
                    }
                    guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(chunk.frameCount)) else {
                        throw HanlinAppleSoundAnalysisError.nativePCMAllocationFailed
                    }
                    buffer.frameLength = AVAudioFrameCount(chunk.frameCount)
                    let list = UnsafeMutableAudioBufferListPointer(buffer.mutableAudioBufferList)
                    guard list.count == chunk.planes.count else { throw HanlinAppleSoundAnalysisError.nativePCMLayoutMismatch }
                    for index in list.indices {
                        guard let destination = list[index].mData,
                              Int(list[index].mDataByteSize) == chunk.planes[index].count else {
                            throw HanlinAppleSoundAnalysisError.nativePCMLayoutMismatch
                        }
                        chunk.planes[index].copyBytes(to: UnsafeMutableRawBufferPointer(start: destination,
                                                                                       count: chunk.planes[index].count))
                    }
                    let sum = self.frameCount.addingReportingOverflow(UInt64(chunk.frameCount))
                    guard !sum.overflow else { throw HanlinSoundAnalysisRequest.invalid("native_frame_count_overflow") }
                    if let expected = self.expectedNextPosition, expected != position { self.discontinuities += 1 }
                    self.previousPosition = position
                    self.expectedNextPosition = position + Int64(chunk.frameCount)
                    self.frameCount = sum.partialValue
                    self.started = true
                    analyzer.analyze(buffer, atAudioFramePosition: position)
                    reply.resume()
                } catch {
                    self.failOnQueue(error)
                    reply.resume(throwing: error)
                }
            }
        }
    }
    func completeInput() async throws {
        try await withCheckedThrowingContinuation { (reply: CheckedContinuation<Void, Error>) in
            queue.async {
                guard !self.finished else { reply.resume(throwing: self.firstError ?? CancellationError()); return }
                guard case .pcm(let analyzer, _, _) = self.native else {
                    reply.resume(throwing: HanlinSoundAnalysisRequest.invalid("pcm_operation_required")); return
                }
                self.inputCompleted = true
                analyzer.completeAnalysis()
                self.maybeFinish()
                reply.resume()
            }
        }
    }
    func receive(_ window: HanlinAppleSoundWindow) {
        queue.async { if !self.finished && !self.cancelled { self.continuation.yield(window) } }
    }
    func completeRequest() {
        queue.async { self.requestCompleted = true; self.maybeFinish() }
    }
    func fail(_ error: any Error) { queue.async { self.failOnQueue(error) } }
    func cancel() {
        queue.async {
            guard !self.finished else { return }
            self.cancelled = true
            self.failOnQueue(CancellationError())
        }
    }
    func waitUntilFinished() async {
        await withCheckedContinuation { reply in
            queue.async { if self.finished { reply.resume() } else { self.finishWaiters.append(reply) } }
        }
    }
    func inputStatistics() async -> InputStatistics {
        await withCheckedContinuation { reply in
            queue.async { reply.resume(returning: .init(frameCount: String(self.frameCount), discontinuities: self.discontinuities)) }
        }
    }
    private func fileEnded(_ eof: Bool) {
        queue.async {
            self.reachedEOF = eof
            if !eof && self.firstError == nil { self.firstError = HanlinAppleSoundAnalysisError.analysisStoppedBeforeEOF }
            self.maybeFinish()
        }
    }
    private func failOnQueue(_ error: any Error) {
        guard !finished else { return }
        if firstError == nil || error is CancellationError { firstError = error }
        switch native {
        case .file(let analyzer):
            if started && reachedEOF == nil { analyzer.cancelAnalysis() } else { finish() }
        case .pcm: finish()
        }
    }
    private func maybeFinish() {
        guard !finished else { return }
        switch native {
        case .file:
            if reachedEOF != nil && (firstError != nil || requestCompleted) { finish() }
        case .pcm:
            if firstError != nil || (inputCompleted && requestCompleted) { finish() }
        }
    }
    private func finish() {
        guard !finished else { return }
        native.removeAllRequests()
        finished = true
        if let firstError { continuation.finish(throwing: firstError) } else { continuation.finish() }
        let waiters = finishWaiters; finishWaiters.removeAll()
        for waiter in waiters { waiter.resume() }
    }
}

private final class HanlinSoundNativeObserver: NSObject, SNResultsObserving, @unchecked Sendable {
    // Assigned exactly once before registration with the native analyzer.
    weak var owner: HanlinSoundNativeInvocation?
    private let configuration: HanlinSoundAnalysisRequest
    init(configuration: HanlinSoundAnalysisRequest) { self.configuration = configuration }
    func request(_ request: any SNRequest, didProduce result: any SNResult) {
        do { owner?.receive(try HanlinAppleSoundAnalysisService.window(result, configuration: configuration)) }
        catch { owner?.fail(error) }
    }
    func request(_ request: any SNRequest, didFailWithError error: any Error) { owner?.fail(error) }
    func requestDidComplete(_ request: any SNRequest) { owner?.completeRequest() }
}
#endif
