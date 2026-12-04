import Foundation
import Testing
@testable import HanlinScriptDeviceServices
#if canImport(MusicUnderstanding) && canImport(AVFoundation)
import MusicUnderstanding
@preconcurrency import AVFoundation
import CoreMedia
#endif

@Suite(.serialized)
struct HanlinAppleMusicUnderstandingTests {
    @Test(arguments: [
        #"{"operation":"unknown"}"#,
        #"{"operation":"capabilities","audioBase64":"AA=="}"#,
        #"{"operation":"capabilities","analyses":["loudness"]}"#,
        #"{"operation":"analyze","audioBase64":"AA=="}"#,
        #"{"operation":"analyze","audioBase64":"AA==","analyses":[]}"#,
        #"{"operation":"analyze","audioBase64":"AA==","analyses":["loudness","loudness"]}"#,
        #"{"operation":"analyze","audioBase64":"AA==","analyses":["invented"]}"#,
        #"{"operation":"analyze","audioBase64":"AA==","analyses":null}"#,
        #"{"operation":"analyze","audioBase64":"","analyses":["loudness"]}"#,
        #"{"operation":"analyze","audioBase64":"?","analyses":["loudness"]}"#,
        #"{"operation":"analyze","analyses":["loudness"]}"#,
        #"{"operation":"analyze","audioBase64":"AA==","analyses":["loudness"],"url":"https://example.com/song"}"#
    ])
    func invalidPayloadFailsBeforeNativeAccess(_ json: String) {
        #expect(throws: (any Error).self) { try HanlinMusicUnderstandingRequest.decode(json) }
    }

    @Test
    func sourceAuthorityAndExplicitSelectionAreRequired() throws {
        var request = HanlinMusicUnderstandingRequest(operation: .analyze)
        request.analyses = [.loudness, .rhythm]
        try request.validate(externalAudioProvided: true)
        request.audioBase64 = "AA=="
        #expect(throws: (any Error).self) { try request.validate(externalAudioProvided: true) }
        request = .init(operation: .capabilities)
        #expect(throws: (any Error).self) { try request.validate(externalAudioProvided: true) }
    }

    @Test
    func scalarSpecialValuesRoundTripWithoutInventingNumbers() throws {
        let values = [Double.nan, Double.infinity, -Double.infinity, -18.25]
        for value in values {
            let scalar = HanlinMusicAnalysisScalar(value)
            let bytes = try JSONEncoder().encode(scalar)
            #expect(try JSONDecoder().decode(HanlinMusicAnalysisScalar.self, from: bytes) == scalar)
            #expect((scalar.finiteValue != nil) != (scalar.specialValue != nil))
            if value.isFinite { #expect(scalar.finiteValue == value) }
        }
    }

    @Test
    func catalogSeparatesPublicAPIFromModelReadinessAndHostExposure() throws {
        let entries = HanlinAppleCapabilityCatalog.musicUnderstandingOperations
        #expect(entries.count == 2)
        for operation in HanlinMusicUnderstandingOperation.allCases {
            let descriptor = try #require(entries.first { $0.operationID == "music_understanding." + operation.rawValue })
            let properties = try #require(try descriptor.requestSchemaObject()["properties"] as? [String: Any])
            #expect(Set(properties.keys) == HanlinMusicUnderstandingRequest(operation: operation).requestKeys)
            #expect(!descriptor.mayRequestSystemPermission)
            #expect(descriptor.exposure["builtinTool"] == "notExposed")
            #expect(descriptor.requiredEntitlements.isEmpty)
        }
    }

    @Test
    func nativeAPIDiscoveryDoesNotClaimModelReadiness() async throws {
        let result = try await HanlinAppleMusicUnderstandingService().execute(.init(operation: .capabilities))
        let capabilities = try #require(result.capabilities)
        #expect(capabilities.modelReadiness == "notExposedByNativeAPI")
        #expect(result.result == nil && result.requestedAnalyses.isEmpty)
        #if canImport(MusicUnderstanding) && canImport(AVFoundation)
        if #available(macOS 27.0, iOS 27.0, *) {
            #expect(capabilities.apiAvailable)
            #expect(Set(capabilities.declaredAnalyses) == Set(HanlinMusicAnalysis.allCases))
        }
        #endif
    }

    @Test
    func cancellationIsObservedBeforeResourceAndModelAccess() async {
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            var request = HanlinMusicUnderstandingRequest(operation: .analyze); request.analyses = [.loudness]
            return try await HanlinAppleMusicUnderstandingService().execute(request,
                input: .fileURL(URL(fileURLWithPath: "/unavailable-test-resource")))
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }

    #if canImport(MusicUnderstanding) && canImport(AVFoundation)
    @available(macOS 27.0, iOS 27.0, *)
    @Test
    func realNativeLoudnessTracksAudioAmplitudeAndPreservesInput() async throws {
        let loudFile = try makeAudioFixture(amplitude: 0.25)
        let quietFile = try makeAudioFixture(amplitude: 0.125)
        defer { try? FileManager.default.removeItem(at: loudFile); try? FileManager.default.removeItem(at: quietFile) }
        let original = try Data(contentsOf: loudFile)
        var request = HanlinMusicUnderstandingRequest(operation: .analyze); request.analyses = [.loudness]
        let service = HanlinAppleMusicUnderstandingService()
        let loud = try await service.execute(request, input: .fileURL(loudFile))
        let quiet = try await service.execute(request, input: .fileURL(quietFile))
        let loudResult = try #require(loud.result)
        let loudness = try #require(loudResult.loudness)
        let loudLevel = try #require(loudness.integrated.value.finiteValue)
        let quietLevel = try #require(quiet.result?.loudness?.integrated.value.finiteValue)
        #expect(abs((loudLevel - quietLevel) - 6.0206) < 0.25)
        #expect(loudness.integrated.time.timescale > 0)
        #expect(!loudness.momentary.isEmpty)
        #expect(loud.requestedAnalyses == [.loudness])
        #expect(loudResult.instrumentActivity == nil && loudResult.rhythm == nil && loudResult.pace == nil && loudResult.key == nil && loudResult.structure == nil)
        #expect(try Data(contentsOf: loudFile) == original)
        let encoded = try JSONEncoder().encode(loud)
        #expect(try JSONDecoder().decode(HanlinMusicUnderstandingResult.self, from: encoded).result == loudResult)
    }

    @available(macOS 27.0, iOS 27.0, *)
    @Test
    func exactNativeTimingRetainsInvalidAndRationalTimeStates() throws {
        let original = CMTime(value: 1, timescale: 3, flags: [.valid, .hasBeenRounded], epoch: 4)
        let value = HanlinAppleMusicUnderstandingService.time(original)
        #expect(value.value == "1" && value.timescale == 3 && value.epoch == "4")
        #expect(value.flags == original.flags.rawValue && value.seconds == original.seconds)
        let invalid = HanlinAppleMusicUnderstandingService.time(.invalid)
        #expect(invalid.seconds == nil)
        #expect(invalid.flags == CMTime.invalid.flags.rawValue)
        _ = try JSONEncoder().encode(invalid)
        let large = CMTime(value: 9_007_199_254_740_993, timescale: 30, flags: [.valid], epoch: 9_007_199_254_740_995)
        let exact = HanlinAppleMusicUnderstandingService.time(large)
        let json = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(exact)) as? [String: Any])
        #expect(json["value"] as? String == "9007199254740993")
        #expect(json["epoch"] as? String == "9007199254740995")
        #expect(exact == HanlinAppleMediaService.time(large))
    }

    @available(macOS 27.0, iOS 27.0, *)
    @Test(arguments: [HanlinMusicAnalysis.instrumentActivity, .pace, .rhythm, .structure, .key])
    func remainingNativeAnalysesProduceTheirSelectedTypedResults(_ analysis: HanlinMusicAnalysis) async throws {
        let file = try makeAudioFixture(amplitude: 0.25)
        defer { try? FileManager.default.removeItem(at: file) }
        var request = HanlinMusicUnderstandingRequest(operation: .analyze); request.analyses = [analysis]
        let response = try await HanlinAppleMusicUnderstandingService().execute(request, input: .fileURL(file))
        let result = try #require(response.result)
        switch analysis {
        case .instrumentActivity: #expect(result.instrumentActivity != nil)
        case .pace: #expect(result.pace != nil)
        case .rhythm: #expect(result.rhythm != nil)
        case .structure: #expect(result.structure != nil)
        case .key: #expect(result.key != nil)
        case .loudness: Issue.record("Loudness has its own native amplitude-response test.")
        }
        #expect(response.requestedAnalyses == [analysis])
        let bytes = try JSONEncoder().encode(response)
        #expect(try JSONDecoder().decode(HanlinMusicUnderstandingResult.self, from: bytes).result == result)
        print("HANLIN_MUSIC_UNDERSTANDING_NATIVE analysis=\(analysis.rawValue) original_result_bytes=\(bytes.count)")
    }

    private func makeAudioFixture(amplitude: Double) throws -> URL {
        let rate = 48_000.0
        let count = AVAudioFrameCount(rate * 4)
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1))
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: count))
        buffer.frameLength = count
        let samples = try #require(buffer.floatChannelData)[0]
        for i in 0..<Int(count) {
            let time = Double(i) / rate
            samples[i] = Float(amplitude * sin(2 * .pi * 440 * time))
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("hanlin-music-understanding-" + UUID().uuidString + ".wav")
        do {
            let file = try AVAudioFile(forWriting: url, settings: format.settings)
            try file.write(from: buffer)
            return url
        } catch {
            try? FileManager.default.removeItem(at: url)
            throw error
        }
    }
    #endif
}
