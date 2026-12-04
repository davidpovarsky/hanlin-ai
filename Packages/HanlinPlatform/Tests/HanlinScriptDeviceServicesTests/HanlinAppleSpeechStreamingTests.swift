import Foundation
import Testing
@testable import HanlinScriptDeviceServices
#if canImport(Speech) && canImport(AVFoundation)
import Speech
import AVFoundation
import CoreMedia
import XCTest
#endif

@Suite("Original Speech PCM streaming admission")
struct HanlinAppleSpeechStreamingTests {
    private static let format = HanlinSoundPCMFormat(sampleRate: 16_000, channelCount: 1)
    private static func chunk(_ start: Int64 = 0, frames: Int = 4) -> HanlinSoundPCMChunk {
        .init(framePosition: start, frameCount: frames, planes: [Data(repeating: 0, count: frames * 4)])
    }

    @Test(arguments: [
        #"{"operation":"transcribe_pcm","locale":"en-US"}"#,
        #"{"operation":"stream_format","engine":"legacy","locale":"en-US"}"#,
        #"{"operation":"stream_format"}"#,
        #"{"operation":"stream_format","engine":"detector","locale":"en-US"}"#,
        #"{"operation":"stream_format","locale":"en-US","sensitivity":"high"}"#,
        #"{"operation":"stream_format","engine":"detector","audioBase64":"AA=="}"#,
        #"{"operation":"detect_activity_pcm","pcmFormat":null,"chunks":[]}"#,
        #"{"operation":"detect_activity_pcm","pcmFormat":{"sampleRate":16000,"channelCount":1,"commonFormat":"float32","interleaved":false,"path":"/tmp/never-read"},"chunks":[]}"#,
        #"{"operation":"detect_activity_pcm","pcmFormat":{"sampleRate":16000,"channelCount":1,"commonFormat":"float32","interleaved":false},"chunks":[{"framePosition":"0","frameCount":1,"planes":["AAAAAA=="],"permission":true}]}"#,
        #"{"operation":"detect_activity_pcm","pcmFormat":{"sampleRate":16000,"channelCount":1,"commonFormat":"float32","interleaved":false},"chunks":[{"framePosition":"00","frameCount":1,"planes":["AAAAAA=="]}]}"#,
        #"{"operation":"stream_format","engine":null}"#,
        #"{"operation":"availability","engine":"legacy"}"#
    ])
    func boundedWireRejectsInvalidAndUnrelatedOperations(json: String) {
        #expect(throws: (any Error).self) { try HanlinSpeechOperationRequest.decodePCM(json) }
    }

    @Test
    func sharedPCMAndExactInt64FramesRoundTrip() throws {
        let start: Int64 = 9_007_199_254_740_993
        var request = HanlinSpeechOperationRequest(operation: .transcribePCM)
        request.locale = "en-US"; request.engine = .dictation
        request.pcmFormat = Self.format
        request.chunks = [Self.chunk(start), Self.chunk(start + 4)]
        let decoded = try HanlinSpeechOperationRequest.decodePCM(String(decoding: JSONEncoder().encode(request), as: UTF8.self))
        #expect(decoded.pcmFormat == Self.format)
        #expect(decoded.chunks == request.chunks)
        var admission = try HanlinAppleSpeechPCMAdmission(format: Self.format)
        for chunk in decoded.chunks! { try admission.admit(chunk) }
        #expect(admission.startFrame == start)
        #expect(admission.endFrame == start + 8)
        #expect(admission.frameCount == 8)
        #expect(admission.byteCount == 32)
    }

    @Test(arguments: [-1, 1, 3, 5, 8])
    func discontinuitiesAndOverlapsAreRejected(next: Int64) throws {
        var admission = try HanlinAppleSpeechPCMAdmission(format: Self.format)
        try admission.admit(Self.chunk())
        #expect(throws: (any Error).self) { try admission.admit(Self.chunk(next)) }
        #expect(admission.chunkCount == 1)
        #expect(admission.endFrame == 4)
    }

    @Test(arguments: [0.0, -1.0, 16_000.5, Double(Int32.max) + 1])
    func timestampsRequireExactPositiveNativeTimescale(rate: Double) {
        #expect(throws: (any Error).self) {
            try HanlinAppleSpeechPCMAdmission(format: .init(sampleRate: rate, channelCount: 1))
        }
    }

    @Test
    func nativeLayoutAndPerChunkByteBoundApplyBeforeAllocation() throws {
        var admission = try HanlinAppleSpeechPCMAdmission(format: Self.format)
        let malformed = HanlinSoundPCMChunk(framePosition: 0, frameCount: 2, planes: [Data(count: 4)])
        #expect(throws: (any Error).self) { try admission.admit(malformed) }
        let maximumFrames = HanlinAppleSpeechStreamLimits.standard.maximumChunkBytes / 4
        try admission.admit(Self.chunk(frames: maximumFrames))
        #expect(throws: (any Error).self) { try admission.admit(Self.chunk(Int64(maximumFrames), frames: maximumFrames + 1)) }
        #expect(admission.byteCount == HanlinAppleSpeechStreamLimits.standard.maximumChunkBytes)
    }

    @Test
    func aggregateInputBytesAndChunkCountAreIndependentlyBounded() throws {
        let limits = HanlinAppleSpeechStreamLimits.standard
        var bytes = try HanlinAppleSpeechPCMAdmission(format: Self.format)
        let frames = limits.maximumChunkBytes / 4
        for index in 0..<(limits.maximumInputBytes / limits.maximumChunkBytes) {
            try bytes.admit(Self.chunk(Int64(index * frames), frames: frames))
        }
        #expect(bytes.byteCount == limits.maximumInputBytes)
        #expect(throws: (any Error).self) { try bytes.admit(Self.chunk(bytes.endFrame!, frames: 1)) }
        var chunks = try HanlinAppleSpeechPCMAdmission(format: Self.format)
        for index in 0..<limits.maximumChunks { try chunks.admit(Self.chunk(Int64(index), frames: 1)) }
        #expect(throws: (any Error).self) { try chunks.admit(Self.chunk(Int64(limits.maximumChunks), frames: 1)) }
        #expect(chunks.chunkCount == limits.maximumChunks)
    }

    @Test
    func wireAndContextLimitsAreExplicitForPCMOnly() throws {
        let oversized = String(repeating: " ", count: HanlinAppleSpeechStreamLimits.standard.maximumWireBytes + 1)
        #expect(throws: HanlinSpeechOperationRequest.invalid("pcm_wire_byte_limit_exceeded")) {
            try HanlinSpeechOperationRequest.decodePCM(oversized)
        }
        var request = HanlinSpeechOperationRequest(operation: .transcribePCM)
        request.locale = "en-US"
        request.contextualStrings = [String(repeating: "א", count: HanlinAppleSpeechStreamLimits.standard.maximumContextBytes)]
        #expect(throws: (any Error).self) { try request.validate(externalPCMProvided: true) }
        request.contextualStrings = Array(repeating: "x", count: 1_025)
        #expect(throws: (any Error).self) { try request.validate(externalPCMProvided: true) }
    }

    @Test
    func typedStreamRejectsFilesAndInlineDuplication() throws {
        var request = HanlinSpeechOperationRequest(operation: .detectActivityPCM)
        request.companionEngine = .dictation; request.locale = "en-US"
        try request.validate(externalPCMProvided: true)
        #expect(request.effectiveEngine == .detector)
        #expect(throws: (any Error).self) { try request.validate(externalAudioProvided: true, externalPCMProvided: true) }
        request.pcmFormat = Self.format; request.chunks = [Self.chunk()]
        #expect(throws: (any Error).self) { try request.validate(externalPCMProvided: true) }
        try request.validate()
        var discovery = HanlinSpeechOperationRequest(operation: .streamFormat)
        discovery.engine = .detector
        #expect(throws: (any Error).self) { try discovery.validate(externalAudioProvided: true) }
        #expect(throws: (any Error).self) { try discovery.validate(externalPCMProvided: true) }
    }

    @Test(arguments: [
        #"{"operation":"detect_activity","audioBase64":"AA=="}"#,
        #"{"operation":"detect_activity","audioBase64":"AA==","companionEngine":"legacy","locale":"en-US"}"#,
        #"{"operation":"detect_activity","audioBase64":"AA==","companionEngine":"detector","locale":"en-US"}"#,
        #"{"operation":"detect_activity","audioBase64":"AA==","companionEngine":"dictation"}"#,
        #"{"operation":"stream_format","engine":"detector","companionEngine":"dictation"}"#,
        #"{"operation":"stream_format","engine":"transcriber","companionEngine":"dictation","locale":"en-US"}"#,
        #"{"operation":"availability","engine":"detector","companionEngine":"dictation","locale":" "}"#,
        #"{"operation":"asset_status","engine":"detector","companionEngine":"dictation","locale":"en-US"}"#
    ])
    func explicitCompanionContractRejectsMissingOrReinterpretedConfiguration(json: String) {
        #expect(throws: (any Error).self) { try HanlinSpeechOperationRequest.decode(json) }
    }

    @Test
    func explicitCompanionPreservesDetectorAndActualLocaleConfiguration() throws {
        let request = try HanlinSpeechOperationRequest.decode(
            #"{"operation":"detect_activity","audioBase64":"AA==","companionEngine":"dictation","locale":"en-US"}"#)
        #expect(request.effectiveEngine == .detector)
        #expect(request.engine == nil)
        #expect(request.companionEngine == .dictation)
        #expect(request.locale == "en-US")
        let query = try HanlinSpeechOperationRequest.decodePCM(
            #"{"operation":"stream_format","engine":"detector","companionEngine":"transcriber","locale":"en-US"}"#)
        #expect(query.companionEngine == .transcriber)
        #expect(query.pcmFormat == nil)
    }

    @Test
    func newOperationSchemasAndExistingFileKeysRemainDistinct() throws {
        for operation in HanlinSpeechOperation.allCases {
            let descriptor = try #require(HanlinAppleCapabilityCatalog.speechOperations.first { $0.operationID == "speech." + operation.rawValue })
            let schema = try #require(JSONSerialization.jsonObject(with: Data(descriptor.requestSchemaJSON.utf8)) as? [String: Any])
            let properties = try #require(schema["properties"] as? [String: Any])
            let required = try #require(schema["required"] as? [String])
            #expect(Set(properties.keys) == operation.requestKeys)
            #expect(required.contains("audioBase64") == operation.requiresAudio)
            #expect(required.contains("pcmFormat") == operation.requiresPCM)
            #expect(required.contains("chunks") == operation.requiresPCM)
            #expect(required.contains("companionEngine") == [.detectActivity, .detectActivityPCM].contains(operation))
            #expect(operation.isPCMOperation == (operation.requiresPCM || operation == .streamFormat))
            if operation.isPCMOperation { #expect(!operation.mayChangeSystemState) }
        }
        let declarations = try HanlinAppleCapabilityCatalog.typeScriptDeclarations(for: HanlinAppleCapabilityCatalog.speechOperations)
        #expect(declarations.contains("HanlinSoundPCMFormat"))
        #expect(declarations.contains("HanlinAppleSpeechStreamLimits"))
        if let path = ProcessInfo.processInfo.environment["HANLIN_SPEECH_STREAM_TYPES_OUTPUT"] {
            try Data(declarations.utf8).write(to: URL(fileURLWithPath: path), options: .atomic)
        }
    }

    #if canImport(Speech) && canImport(AVFoundation)
    @Test
    func passiveDiscoveryAdmitsExplicitPCMPreferenceAndNativeLayout() throws {
        let formats: [HanlinSoundPCMFormat] = [
            .init(sampleRate: 16_000, channelCount: 1, commonFormat: .float32, interleaved: false),
            .init(sampleRate: 16_000, channelCount: 1, commonFormat: .int16, interleaved: true),
            .init(sampleRate: 48_000, channelCount: 2, commonFormat: .float32, interleaved: false)]
        for format in formats {
            var request = HanlinSpeechOperationRequest(operation: .streamFormat)
            request.engine = .detector; request.pcmFormat = format
            let decoded = try HanlinSpeechOperationRequest.decodePCM(String(decoding: JSONEncoder().encode(request), as: UTF8.self))
            #expect(decoded.pcmFormat == format)
            let native = try HanlinAppleSpeechService.nativePCMPreference(format)
            #expect(try HanlinSoundPCMFormat(nativeFormat: native) == format)
            #expect(!HanlinAppleSpeechService.isNativeFormatWildcard(native))
            #expect(native.streamDescription.pointee.mChannelsPerFrame == UInt32(format.channelCount))
            #expect(native.isInterleaved == format.interleaved)
        }
    }

    @Test
    func finalAndVolatileEventsShareTheBoundedOriginalCollectorBudget() throws {
        var budget = HanlinAppleSpeechService.StreamingResultBudget()
        let row = HanlinAppleSpeechActivity(audioRange: nil, isFinal: false, speechDetected: false)
        for _ in 0..<HanlinAppleSpeechStreamLimits.standard.maximumResultEvents { try budget.admit(row) }
        #expect(throws: (any Error).self) { try budget.admit(row) }
        #expect(budget.events == HanlinAppleSpeechStreamLimits.standard.maximumResultEvents)
        var bytes = HanlinAppleSpeechService.StreamingResultBudget()
        #expect(throws: (any Error).self) {
            try bytes.admit(String(repeating: "x", count: HanlinAppleSpeechStreamLimits.standard.maximumResultBytes))
        }
        #expect(bytes.events == 0)
        #expect(bytes.bytes == 0)
    }

    @Test
    func finiteSequencePullsOnlyRequestedChunksAndHonorsCancellation() async throws {
        let source = [Self.chunk(), Self.chunk(4)]
        var iterator = SpeechFinitePCMSequence(source).makeAsyncIterator()
        #expect(try await iterator.next() == source[0])
        #expect(try await iterator.next() == source[1])
        #expect(try await iterator.next() == nil)
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            var iterator = SpeechFinitePCMSequence(source).makeAsyncIterator()
            return try await iterator.next()
        }
        do { _ = try await task.value; Issue.record("Cancelled PCM iteration must throw") }
        catch is CancellationError {}
    }

    @Test
    func standaloneDetectorIsRejectedBeforeFilesModelsAndCallerIteration() async throws {
        var file = HanlinSpeechOperationRequest(operation: .detectActivity)
        file.audioBase64 = "AA=="
        #expect(throws: HanlinAppleSpeechError.detectorRequiresTranscriber) { try file.validate() }
        let service = HanlinAppleSpeechService()
        do {
            _ = try await service.execute(.init(operation: .detectActivity), input: .data(Data([0])))
            Issue.record("Detector-only file path must fail before native preparation")
        } catch { #expect(error as? HanlinAppleSpeechError == .detectorRequiresTranscriber) }
        let probe = SpeechStreamingProbe(chunks: [Self.chunk()])
        do {
            _ = try await service.analyzePCMStream(.init(operation: .detectActivityPCM),
                format: Self.format, chunks: SpeechStreamingProbeSequence(probe: probe))
            Issue.record("Detector-only PCM path must fail before native preparation")
        } catch { #expect(error as? HanlinAppleSpeechError == .detectorRequiresTranscriber) }
        #expect(await probe.pulls == 0)
    }

    @Test
    func pairedCollectorsShareOneConcurrentResultBudget() async throws {
        let budget = HanlinAppleSpeechService.StreamingSharedResultBudget()
        let row = HanlinAppleSpeechActivity(audioRange: nil, isFinal: false, speechDetected: false)
        try await withThrowingTaskGroup(of: Void.self) { group in
            for _ in 0..<32 {
                group.addTask { for _ in 0..<128 { try await budget.admit(row) } }
            }
            try await group.waitForAll()
        }
        do { try await budget.admit(row); Issue.record("One shared event budget must include both concurrent collectors") }
        catch { #expect(error as? HanlinAppleDeviceServiceError == HanlinSpeechOperationRequest.invalid("pcm_result_event_limit_exceeded")) }
    }

    @Test
    func cancelledPublicStreamNeverTouchesCallerInputOrModels() async throws {
        let probe = SpeechStreamingProbe(chunks: [Self.chunk()])
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await HanlinAppleSpeechService().analyzePCMStream(.init(operation: .detectActivityPCM),
                format: Self.format, chunks: SpeechStreamingProbeSequence(probe: probe))
        }
        do { _ = try await task.value; Issue.record("Pre-cancelled native stream must throw") }
        catch is CancellationError {}
        #expect(await probe.pulls == 0)
    }
    #endif
}

#if canImport(Speech) && canImport(AVFoundation)
/// XCTest's real runtime skip records unavailable native models separately
/// from contract successes; no fake Speech module/result is substituted.
@MainActor
final class HanlinAppleSpeechStreamingNativeTests: XCTestCase {
    private func pairedRequest(operation: HanlinSpeechOperation = .detectActivityPCM) -> HanlinSpeechOperationRequest {
        var request = HanlinSpeechOperationRequest(operation: operation)
        request.companionEngine = .dictation; request.locale = "en-US"
        if operation == .streamFormat { request.engine = .detector }
        return request
    }

    private func installedDetectorFormat(preference: HanlinSoundPCMFormat = .init(sampleRate: 16_000, channelCount: 1)) async throws -> HanlinSoundPCMFormat {
        var request = pairedRequest(operation: .streamFormat)
        // This is the test fixture's explicit input format, never a service
        // default. Apple's detector may advertise a format-independent ASBD.
        request.pcmFormat = preference
        let before = await AssetInventory.reservedLocales
        let result = try await HanlinAppleSpeechService().execute(request)
        let after = await AssetInventory.reservedLocales
        XCTAssertEqual(before, after)
        XCTAssertNil(result.changed)
        XCTAssertEqual(result.streamingLimits, .standard)
        if result.pcmFormat != nil { XCTAssertEqual(result.requiresPCMFormatPreference, false) }
        XCTAssertEqual(result.companionEngine, .dictation)
        XCTAssertEqual(result.requiresCompanionTranscriber, false)
        print("SPEECH_STREAM_NATIVE_DISCOVERY companion=dictation locale=en-US status=\(result.assetStatus ?? "nil") available=\(result.isAvailable == true)")
        guard result.assetStatus == "installed", let format = result.pcmFormat else {
            throw XCTSkip("Actual paired detector+dictation en-US assets are \(result.assetStatus ?? "unknown"); no reservation or installation was attempted")
        }
        return format
    }

    private func silence(format: HanlinSoundPCMFormat) throws -> [HanlinSoundPCMChunk] {
        let count = Int(format.sampleRate / 4)
        let channels = format.interleaved ? format.channelCount : 1
        let plane = Data(repeating: 0, count: count * channels * format.commonFormat.bytesPerSample)
        let planes = Array(repeating: plane, count: format.interleaved ? 1 : format.channelCount)
        return (0..<8).map { .init(framePosition: Int64($0 * count), frameCount: count, planes: planes) }
    }

    func testActualDetectorWildcardDiscoveryNeedsCallerPreference() async throws {
        var request = HanlinSpeechOperationRequest(operation: .streamFormat)
        request.engine = .detector
        let before = await AssetInventory.reservedLocales
        let result = try await HanlinAppleSpeechService().execute(request)
        let detector = SpeechDetector(detectionOptions: .init(sensitivityLevel: .medium), reportResults: true)
        let actual = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [detector])
        let after = await AssetInventory.reservedLocales
        XCTAssertEqual(before, after)
        guard result.assetStatus == "installed", let actual else {
            throw XCTSkip("Actual native detector assets/format unavailable; no model change attempted")
        }
        if HanlinAppleSpeechService.isNativeFormatWildcard(actual) {
            XCTAssertNil(result.pcmFormat)
            XCTAssertEqual(result.requiresPCMFormatPreference, true)
        } else {
            XCTAssertEqual(result.pcmFormat, try HanlinSoundPCMFormat(nativeFormat: actual))
            XCTAssertEqual(result.requiresPCMFormatPreference, false)
        }
        XCTAssertEqual(result.isAvailable, false)
        XCTAssertEqual(result.requiresCompanionTranscriber, true)
        XCTAssertNil(result.changed)
        print("SPEECH_STREAM_NATIVE_WILDCARD preferenceRequired=\(result.requiresPCMFormatPreference == true)")
    }

    func testActualDetectorAcceptsFiniteAndCallerOwnedLocalPCM() async throws {
        let format = try await installedDetectorFormat()
        let chunks = try silence(format: format)
        let original = chunks
        var request = pairedRequest()
        request.pcmFormat = format; request.chunks = chunks
        let wire = String(decoding: try JSONEncoder().encode(request), as: UTF8.self)
        let finite = try await HanlinAppleSpeechService().execute(HanlinSpeechOperationRequest.decodePCM(wire))
        let probe = SpeechStreamingProbe(chunks: chunks)
        let streamed = try await HanlinAppleSpeechService().analyzePCMStream(pairedRequest(),
            format: format, chunks: SpeechStreamingProbeSequence(probe: probe))
        let pulls = await probe.pulls
        XCTAssertEqual(chunks, original)
        XCTAssertEqual(pulls, chunks.count + 1)
        for result in [finite, streamed] {
            XCTAssertEqual(result.inputChunkCount, chunks.count)
            XCTAssertEqual(result.inputFrameCount, String(chunks.reduce(0) { $0 + $1.frameCount }))
            XCTAssertEqual(result.pcmFormat, format)
            XCTAssertEqual(result.inputStartFrame, "0")
            XCTAssertEqual(result.inputEndFrame, result.inputFrameCount)
            XCTAssertTrue(result.segments.isEmpty)
            XCTAssertNil(result.text)
            XCTAssertEqual(result.requiresOnDeviceRecognition, true)
            XCTAssertTrue(result.activity.allSatisfy(\.isFinal))
        }
        print("SPEECH_STREAM_NATIVE_SILENCE finiteChunks=\(finite.inputChunkCount ?? -1) streamChunks=\(streamed.inputChunkCount ?? -1) pulls=\(pulls) finiteActivity=\(finite.activity.count) streamActivity=\(streamed.activity.count)")
    }

    func testPairedAnalyzerRejectsDifferentFormatBeforePullingInput() async throws {
        var format = try await installedDetectorFormat()
        format.sampleRate += 1
        let probe = SpeechStreamingProbe(chunks: [])
        do {
            _ = try await HanlinAppleSpeechService().analyzePCMStream(pairedRequest(),
                format: format, chunks: SpeechStreamingProbeSequence(probe: probe))
            XCTFail("Caller PCM must match the exact combined native format")
        } catch {
            XCTAssertEqual(error as? HanlinAppleDeviceServiceError,
                HanlinSpeechOperationRequest.invalid("pcm_format_does_not_match_native_stream_format"))
        }
        let pulls = await probe.pulls
        XCTAssertEqual(pulls, 0)
    }

    func testPairedFileAndOriginalModernTranscriptionPreserveLocalPCM() async throws {
        let format = try await installedDetectorFormat()
        let native = try HanlinAppleSpeechService.nativePCMPreference(format)
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("hanlin-speech-paired-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appendingPathComponent("silence.caf")
        let count = AVAudioFrameCount(format.sampleRate * 2)
        let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: native, frameCapacity: count))
        buffer.frameLength = count
        for part in UnsafeMutableAudioBufferListPointer(buffer.mutableAudioBufferList) {
            let pointer = try XCTUnwrap(part.mData)
            pointer.initializeMemory(as: UInt8.self, repeating: 0, count: Int(part.mDataByteSize))
        }
        do {
            let file = try AVAudioFile(forWriting: url, settings: native.settings,
                commonFormat: native.commonFormat, interleaved: native.isInterleaved)
            try file.write(from: buffer)
        }
        let original = try Data(contentsOf: url)
        let activity = try await HanlinAppleSpeechService().execute(pairedRequest(operation: .detectActivity), input: .fileURL(url))
        XCTAssertEqual(activity.companionEngine, .dictation)
        XCTAssertTrue(activity.segments.isEmpty); XCTAssertNil(activity.text)
        var transcription = HanlinSpeechOperationRequest(operation: .transcribeFile)
        transcription.engine = .dictation; transcription.locale = "en-US"
        let result = try await HanlinAppleSpeechService().execute(transcription, input: .fileURL(url))
        XCTAssertEqual(result.engine, .dictation); XCTAssertNil(result.companionEngine)
        XCTAssertEqual(result.text, result.segments.map(\.text).joined())
        XCTAssertEqual(try Data(contentsOf: url), original)
        print("SPEECH_STREAM_NATIVE_FILE bytes=\(original.count) activity=\(activity.activity.count) transcriptSegments=\(result.segments.count) unchanged=true")
    }

    func testNativeCancellationJoinsCooperativeCallerIteration() async throws {
        let format = try await installedDetectorFormat()
        let probe = SpeechStreamingProbe(chunks: [], blockUntilCancellation: true)
        let task = Task {
            try await HanlinAppleSpeechService().analyzePCMStream(pairedRequest(),
                format: format, chunks: SpeechStreamingProbeSequence(probe: probe))
        }
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(30))
        while await probe.pulls == 0, clock.now < deadline { try await Task.sleep(for: .milliseconds(10)) }
        let started = await probe.pulls
        task.cancel()
        do { _ = try await task.value; XCTFail("Cancelled native stream must not complete successfully") }
        catch is CancellationError {}
        catch { XCTFail("Expected CancellationError; received \(error)") }
        let closed = await probe.closed
        XCTAssertGreaterThan(started, 0, "Native analyzer did not start consuming the installed detector input")
        XCTAssertTrue(closed, "The cancelled caller iterator must be joined before return")
        print("SPEECH_STREAM_NATIVE_CANCEL pulls=\(started) joined=\(closed)")
    }
}

private actor SpeechStreamingProbe {
    let chunks: [HanlinSoundPCMChunk]
    let blockUntilCancellation: Bool
    private(set) var pulls = 0
    private(set) var closed = false
    init(chunks: [HanlinSoundPCMChunk], blockUntilCancellation: Bool = false) {
        self.chunks = chunks; self.blockUntilCancellation = blockUntilCancellation
    }
    func next() async throws -> HanlinSoundPCMChunk? {
        try Task.checkCancellation()
        let index = pulls; pulls += 1
        if blockUntilCancellation {
            do { try await Task.sleep(for: .seconds(60)) }
            catch { closed = true; throw error }
            closed = true; return nil
        }
        guard index < chunks.count else { closed = true; return nil }
        return chunks[index]
    }
}
private struct SpeechStreamingProbeSequence: AsyncSequence, Sendable {
    typealias Element = HanlinSoundPCMChunk
    let probe: SpeechStreamingProbe
    struct AsyncIterator: AsyncIteratorProtocol {
        let probe: SpeechStreamingProbe
        mutating func next() async throws -> Element? { try await probe.next() }
    }
    func makeAsyncIterator() -> AsyncIterator { .init(probe: probe) }
}
#endif
