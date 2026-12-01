import Foundation
import Testing
@testable import HanlinScriptDeviceServices
#if canImport(SoundAnalysis) && canImport(AVFAudio)
@preconcurrency import SoundAnalysis
@preconcurrency import AVFAudio
import CoreMedia
#endif

@Suite(.serialized)
struct HanlinAppleSoundAnalysisTests {
    @Test(arguments: [
        #"{"operation":"classifier_info","overlapFactor":null}"#,
        #"{"operation":"classifier_info","overlapFactor":1}"#,
        #"{"operation":"classifier_info","overlapFactor":-0.1}"#,
        #"{"operation":"classifier_info","windowDurationSeconds":0}"#,
        #"{"operation":"classifier_info","classifier":"invented"}"#,
        #"{"operation":"classifier_info","audioBase64":"AA=="}"#,
        #"{"operation":"classifier_info","includeWindows":false}"#,
        #"{"operation":"analyze_file"}"#,
        #"{"operation":"analyze_file","audioBase64":""}"#,
        #"{"operation":"analyze_file","audioBase64":"invalid"}"#,
        #"{"operation":"analyze_file","audioBase64":"AA==","minimumConfidence":1.1}"#,
        #"{"operation":"analyze_file","audioBase64":"AA==","maximumClassificationsPerWindow":-1}"#,
        #"{"operation":"analyze_file","audioBase64":"AA==","identifiers":[""]}"#,
        #"{"operation":"analyze_file","audioBase64":"AA==","extra":true}"#,
        #"{"operation":"analyze_pcm","pcmFormat":null,"chunks":[]}"#,
        #"{"operation":"analyze_pcm","pcmFormat":{"sampleRate":0,"channelCount":1,"commonFormat":"float32","interleaved":false},"chunks":[]}"#,
        #"{"operation":"analyze_pcm","pcmFormat":{"sampleRate":16000,"channelCount":0,"commonFormat":"float32","interleaved":false},"chunks":[]}"#,
        #"{"operation":"analyze_pcm","pcmFormat":{"sampleRate":16000,"channelCount":1,"commonFormat":"float32","interleaved":null},"chunks":[]}"#,
        #"{"operation":"analyze_pcm","pcmFormat":{"sampleRate":16000,"channelCount":1,"commonFormat":"float32","interleaved":false,"extra":true},"chunks":[]}"#,
        #"{"operation":"analyze_pcm","pcmFormat":{"sampleRate":16000,"channelCount":1,"commonFormat":"float32","interleaved":false},"chunks":[{"framePosition":0,"frameCount":1,"planes":["AAAAAA=="]}]}"#,
        #"{"operation":"analyze_pcm","pcmFormat":{"sampleRate":16000,"channelCount":1,"commonFormat":"float32","interleaved":false},"chunks":[{"framePosition":"00","frameCount":1,"planes":["AAAAAA=="]}]}"#,
        #"{"operation":"analyze_pcm","pcmFormat":{"sampleRate":16000,"channelCount":1,"commonFormat":"float32","interleaved":false},"chunks":[{"framePosition":"-0","frameCount":1,"planes":["AAAAAA=="]}]}"#,
        #"{"operation":"analyze_pcm","pcmFormat":{"sampleRate":16000,"channelCount":1,"commonFormat":"float32","interleaved":false},"chunks":[{"framePosition":"9223372036854775807","frameCount":1,"planes":["AAAAAA=="]}]}"#,
        #"{"operation":"analyze_pcm","pcmFormat":{"sampleRate":16000,"channelCount":1,"commonFormat":"float32","interleaved":false},"chunks":[{"framePosition":"0","frameCount":1,"planes":["AA=="]}]}"#,
        #"{"operation":"analyze_pcm","pcmFormat":{"sampleRate":16000,"channelCount":1,"commonFormat":"float32","interleaved":false},"chunks":[{"framePosition":"0","frameCount":1,"planes":["AAAAAA=="],"extra":true}]}"#,
        #"{"operation":"analyze_pcm","pcmFormat":{"sampleRate":16000,"channelCount":1,"commonFormat":"float32","interleaved":false},"chunks":[{"framePosition":"0","frameCount":1,"planes":["AAAAAA=="]},{"framePosition":"0","frameCount":1,"planes":["AAAAAA=="]}]}"#
    ])
    func malformedRequestsNeverBecomeNativeDefaultAnalysis(_ json: String) {
        #expect(throws: (any Error).self) { try HanlinSoundAnalysisRequest.decode(json) }
    }

    @Test
    func PCMFramePositionsSurviveJSONBeyondJavaScriptExactIntegerRange() throws {
        let position: Int64 = 9_007_199_254_740_993
        var request = HanlinSoundAnalysisRequest(operation: .analyzePCM)
        request.pcmFormat = .init(sampleRate: 16000, channelCount: 1)
        request.chunks = [.init(framePosition: position, frameCount: 1, planes: [Data(repeating: 0, count: 4)])]
        let json = String(decoding: try JSONEncoder().encode(request), as: UTF8.self)
        #expect(json.contains(#""framePosition":"9007199254740993""#))
        let decoded = try HanlinSoundAnalysisRequest.decode(json)
        #expect(decoded.chunks?.first?.nativeFramePosition == position)
        request.maximumClassificationsPerWindow = 0
        request.identifiers = []; request.includeWindows = false
        try request.validate()
        request.chunks?.append(.init(framePosition: position + 100, frameCount: 1, planes: [Data(repeating: 0, count: 4)]))
        // Gaps are an explicit native behavior, not an artificial contiguous-input restriction.
        try request.validate()
        #expect(throws: (any Error).self) { try request.validate(externalAudioProvided: true) }
    }

    @Test
    func fileInputIsExactlyOneAuthorizedResourceOrInlineValue() throws {
        let external = try HanlinSoundAnalysisRequest.decode(#"{"operation":"analyze_file"}"#, externalAudioProvided: true)
        #expect(external.audioBase64 == nil)
        #expect(throws: (any Error).self) {
            try HanlinSoundAnalysisRequest.decode(#"{"operation":"analyze_file","audioBase64":"AA=="}"#, externalAudioProvided: true)
        }
        var stream = HanlinSoundAnalysisRequest(operation: .analyzePCM)
        try stream.validate(externalPCMProvided: true)
        stream.pcmFormat = .init(sampleRate: 16000, channelCount: 1)
        #expect(throws: (any Error).self) { try stream.validate(externalPCMProvided: true) }
    }

    @Test
    func catalogMatchesTypedKeysAndReportsExactTimeAndVerification() throws {
        let entries = HanlinAppleCapabilityCatalog.search(.init(family: "sound_analysis"))
        #expect(Set(entries.map(\.operationID)) == Set(HanlinSoundAnalysisOperation.allCases.map { "sound_analysis." + $0.rawValue }))
        for operation in HanlinSoundAnalysisOperation.allCases {
            let entry = try #require(entries.first { $0.operationID == "sound_analysis." + operation.rawValue })
            let requestObject = try JSONSerialization.jsonObject(with: Data(entry.requestSchemaJSON.utf8))
            let request = try #require(requestObject as? [String: Any])
            let properties = try #require(request["properties"] as? [String: Any])
            #expect(Set(properties.keys) == operation.requestKeys)
            let responseObject = try JSONSerialization.jsonObject(with: Data(entry.responseSchemaJSON.utf8))
            let response = try #require(responseObject as? [String: Any])
            let definitions = try #require(response["$defs"] as? [String: Any])
            let time = try #require(definitions["HanlinAppleSoundTime"] as? [String: Any])
            let timeProperties = try #require(time["properties"] as? [String: Any])
            #expect((timeProperties["value"] as? [String: Any])?["type"] as? String == "string")
            #expect(entry.exposure["swift"] == "exposed")
            #expect(entry.exposure["builtinTool"] == "notExposed")
            #expect(entry.verification["simulator"] == "NOT_RUN")
        }
    }

    #if canImport(SoundAnalysis) && canImport(AVFAudio)
    @Test
    func nativeClassifierLabelsAndEffectiveOptionsMatchApple() async throws {
        var request = HanlinSoundAnalysisRequest(operation: .classifierInfo)
        request.windowDurationSeconds = 0.731; request.overlapFactor = 0.25
        let response = try await HanlinAppleSoundAnalysisService().execute(request)
        let info = try #require(response.classifierInfo)
        let native = try SNClassifySoundRequest(classifierIdentifier: .version1)
        native.windowDuration = CMTime(seconds: 0.731, preferredTimescale: 1_000_000_000)
        native.overlapFactor = 0.25
        #expect(!info.knownClassifications.isEmpty)
        #expect(info.knownClassifications == native.knownClassifications)
        #expect(info.nativeClassifierIdentifier == SNClassifierIdentifier.version1.rawValue)
        #expect(info.windowDuration.value == String(native.windowDuration.value))
        #expect(info.windowDuration.timescale == native.windowDuration.timescale)
        #expect(info.overlapFactor == native.overlapFactor)
        #expect(response.windows.isEmpty)
        var invalid = HanlinSoundAnalysisRequest(operation: .analyzeFile)
        invalid.audioBase64 = "AA=="; invalid.identifiers = ["Hanlin-nonexistent-label-" + UUID().uuidString]
        await #expect(throws: (any Error).self) { try await HanlinAppleSoundAnalysisService().execute(invalid) }
    }

    @Test(arguments: HanlinSoundPCMCommonFormat.allCases, [false, true])
    func actualNativePCMBufferCopiesPreserveLayout(common: HanlinSoundPCMCommonFormat, interleaved: Bool) throws {
        let nativeCommon: AVAudioCommonFormat
        switch common {
        case .float32: nativeCommon = .pcmFormatFloat32; case .float64: nativeCommon = .pcmFormatFloat64
        case .int16: nativeCommon = .pcmFormatInt16; case .int32: nativeCommon = .pcmFormatInt32
        }
        let nativeFormat = try #require(AVAudioFormat(commonFormat: nativeCommon, sampleRate: 16000, channels: 2, interleaved: interleaved))
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: nativeFormat, frameCapacity: 17))
        buffer.frameLength = 17
        let list = UnsafeMutableAudioBufferListPointer(buffer.mutableAudioBufferList)
        for index in list.indices {
            let pointer = try #require(list[index].mData)
            pointer.initializeMemory(as: UInt8.self, repeating: UInt8(index + 1), count: Int(list[index].mDataByteSize))
        }
        let format = try HanlinSoundPCMFormat(nativeFormat: nativeFormat)
        let copy = try HanlinSoundPCMChunk.copying(buffer, atFramePosition: 9_007_199_254_740_993)
        try copy.validate(format: format)
        #expect(copy.planes.count == (interleaved ? 1 : 2))
        #expect(copy.planes.first?.count == 17 * common.bytesPerSample * (interleaved ? 2 : 1))
        for index in copy.planes.indices {
            #expect(copy.planes[index].allSatisfy { $0 == UInt8(index + 1) })
        }
        // Ownership is a copy: a native tap may reuse its memory immediately.
        for part in list { part.mData?.initializeMemory(as: UInt8.self, repeating: 0, count: Int(part.mDataByteSize)) }
        #expect(copy.planes.first?.first == 1)
    }

    @Test
    func actualFileDataAndPCMAnalysisMatchNativeClassificationAndTime() async throws {
        let fixture = try Self.audioFixture()
        defer { try? FileManager.default.removeItem(at: fixture.url) }
        let control = try Self.nativeControl(fixture.url)
        #expect(!control.isEmpty)
        var request = HanlinSoundAnalysisRequest(operation: .analyzeFile)
        request.windowDurationSeconds = 1; request.overlapFactor = 0.5
        let bytes = try Data(contentsOf: fixture.url)
        let service = HanlinAppleSoundAnalysisService()
        let fileRequest = request
        async let fromFile = service.execute(fileRequest, input: .fileURL(fixture.url))
        async let fromData = service.execute(fileRequest, input: .data(bytes))
        let (file, data) = try await (fromFile, fromData)
        Self.expectNativeParity(file, control)
        Self.expectNativeParity(data, control)

        request.operation = .analyzePCM
        request.pcmFormat = fixture.format; request.chunks = fixture.chunks
        let recorder = WindowRecorder()
        let pcm = try await service.execute(request) { progress in
            if let window = progress.window { await recorder.append(window) }
        }
        Self.expectNativeParity(pcm, control)
        #expect(pcm.inputPCMFormat == fixture.format)
        #expect(pcm.inputFrameCount == String(fixture.chunks.reduce(0) { $0 + $1.frameCount }))
        #expect(pcm.inputDiscontinuityCount == 0)
        let emitted = await recorder.windows
        #expect(emitted == pcm.windows)
    }

    @Test
    func actualStreamCanOmitRetainedResultsAndReportNativeDiscontinuities() async throws {
        let fixture = try Self.audioFixture()
        defer { try? FileManager.default.removeItem(at: fixture.url) }
        // Two real audio blocks long enough for native inference, with a gap.
        let first = try Self.joined(fixture.chunks, position: 0, format: fixture.format)
        let second = try Self.joined(fixture.chunks, position: Int64(first.frameCount + 8000), format: fixture.format)
        let stream = AsyncStream<HanlinSoundPCMChunk> { continuation in
            continuation.yield(first); continuation.yield(second); continuation.finish()
        }
        var request = HanlinSoundAnalysisRequest(operation: .analyzePCM)
        request.windowDurationSeconds = 1; request.overlapFactor = 0.5
        request.includeWindows = false; request.maximumClassificationsPerWindow = 0
        let recorder = WindowRecorder()
        let result = try await HanlinAppleSoundAnalysisService().analyzePCMStream(request, format: fixture.format, chunks: stream) {
            if let window = $0.window { await recorder.append(window) }
        }
        #expect(result.completionStatus == "completed")
        #expect(result.observedWindowCount > 0)
        #expect(result.windowsIncluded == false && result.windows.isEmpty)
        #expect(result.inputDiscontinuityCount == 1)
        #expect(result.inputFrameCount == String(first.frameCount + second.frameCount))
        let emitted = await recorder.windows
        #expect(emitted.count == result.observedWindowCount)
        #expect(emitted.allSatisfy { $0.classifications.isEmpty })
    }

    @Test
    func actualFileCancellationAfterNativeWindowWaitsForCleanup() async throws {
        let fixture = try Self.audioFixture()
        defer { try? FileManager.default.removeItem(at: fixture.url) }
        let recorder = WindowRecorder()
        let task = Task {
            var request = HanlinSoundAnalysisRequest(operation: .analyzeFile)
            request.windowDurationSeconds = 1
            return try await HanlinAppleSoundAnalysisService().execute(request, input: .fileURL(fixture.url)) { progress in
                if let window = progress.window {
                    await recorder.append(window)
                    withUnsafeCurrentTask { $0?.cancel() }
                }
            }
        }
        await #expect(throws: CancellationError.self) { try await task.value }
        let observed = await recorder.windows
        #expect(!observed.isEmpty)
        #expect(FileManager.default.fileExists(atPath: fixture.url.path))
        // Cancellation did not mutate or remove the original authorized audio.
        let original = try AVAudioFile(forReading: fixture.url)
        #expect(original.length == AVAudioFramePosition(fixture.chunks.reduce(0) { $0 + $1.frameCount }))
    }

    private struct AudioFixture: Sendable { var url: URL; var format: HanlinSoundPCMFormat; var chunks: [HanlinSoundPCMChunk] }
    private static func audioFixture() throws -> AudioFixture {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Hanlin-SoundAnalysis-\(UUID().uuidString).caf")
        let nativeFormat = try #require(AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 16000, channels: 2, interleaved: false))
        let format = try HanlinSoundPCMFormat(nativeFormat: nativeFormat)
        let native = try SNClassifySoundRequest(classifierIdentifier: .version1)
        native.windowDuration = CMTime(seconds: 1, preferredTimescale: 1_000_000_000)
        let frames = Int(ceil(native.windowDuration.seconds * 3 * nativeFormat.sampleRate))
        var chunks: [HanlinSoundPCMChunk] = []
        do {
            let file = try AVAudioFile(forWriting: url, settings: nativeFormat.settings, commonFormat: .pcmFormatFloat32, interleaved: false)
            var offset = 0
            while offset < frames {
                let count = min(8000, frames - offset)
                let buffer = try #require(AVAudioPCMBuffer(pcmFormat: nativeFormat, frameCapacity: AVAudioFrameCount(count)))
                buffer.frameLength = AVAudioFrameCount(count)
                let channels = try #require(buffer.floatChannelData)
                for index in 0..<count {
                    let absolute = offset + index
                    channels[0][index] = Float(0.35 * sin(2 * Double.pi * 440 * Double(absolute) / 16000))
                    channels[1][index] = Float((absolute % 101) - 50) / 625
                }
                try file.write(from: buffer)
                chunks.append(try .copying(buffer, atFramePosition: AVAudioFramePosition(offset)))
                offset += count
            }
        } catch { try? FileManager.default.removeItem(at: url); throw error }
        return .init(url: url, format: format, chunks: chunks)
    }
    private static func joined(_ chunks: [HanlinSoundPCMChunk], position: Int64,
                               format: HanlinSoundPCMFormat) throws -> HanlinSoundPCMChunk {
        var planes = Array(repeating: Data(), count: format.interleaved ? 1 : format.channelCount)
        for chunk in chunks { for index in planes.indices { planes[index].append(chunk.planes[index]) } }
        let joined = HanlinSoundPCMChunk(framePosition: position, frameCount: chunks.reduce(0) { $0 + $1.frameCount }, planes: planes)
        try joined.validate(format: format)
        return joined
    }
    private struct NativeWindow: Sendable {
        var start: Double; var duration: Double; var identifiers: [String]; var confidence: [Double]
    }
    private final class ControlObserver: NSObject, SNResultsObserving, @unchecked Sendable {
        private let lock = NSLock()
        private var values: [NativeWindow] = []
        private var failure: (any Error)?
        func request(_ request: any SNRequest, didProduce result: any SNResult) {
            guard let result = result as? SNClassificationResult else { return }
            let row = NativeWindow(start: result.timeRange.start.seconds, duration: result.timeRange.duration.seconds,
                                   identifiers: result.classifications.map(\.identifier), confidence: result.classifications.map(\.confidence))
            lock.withLock { values.append(row) }
        }
        func request(_ request: any SNRequest, didFailWithError error: any Error) { lock.withLock { failure = error } }
        func result() throws -> [NativeWindow] { try lock.withLock { if let failure { throw failure }; return values } }
    }
    private static func nativeControl(_ url: URL) throws -> [NativeWindow] {
        let request = try SNClassifySoundRequest(classifierIdentifier: .version1)
        request.windowDuration = CMTime(seconds: 1, preferredTimescale: 1_000_000_000)
        request.overlapFactor = 0.5
        let analyzer = try SNAudioFileAnalyzer(url: url)
        let observer = ControlObserver()
        try analyzer.add(request, withObserver: observer)
        defer { analyzer.removeAllRequests() }
        analyzer.analyze()
        return try observer.result()
    }
    private static func expectNativeParity(_ result: HanlinSoundAnalysisResult, _ native: [NativeWindow]) {
        #expect(result.completionStatus == "completed")
        #expect(result.failure == nil)
        #expect(result.observedWindowCount == native.count)
        #expect(result.windows.count == native.count)
        for (actual, expected) in zip(result.windows, native) {
            #expect(abs(actual.timeRange.start.seconds - expected.start) < 0.000001)
            #expect(abs(actual.timeRange.duration.seconds - expected.duration) < 0.000001)
            #expect(actual.classifications.map(\.identifier) == expected.identifiers)
            for (value, confidence) in zip(actual.classifications, expected.confidence) {
                #expect(abs(value.confidence - confidence) < 0.00001)
            }
        }
    }
    private actor WindowRecorder {
        private(set) var windows: [HanlinAppleSoundWindow] = []
        func append(_ value: HanlinAppleSoundWindow) { windows.append(value) }
    }
    #endif
}
