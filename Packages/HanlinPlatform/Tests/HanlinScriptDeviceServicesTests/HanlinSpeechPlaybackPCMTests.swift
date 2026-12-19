import Foundation
import Testing
@testable import HanlinScriptDeviceServices

struct HanlinSpeechPlaybackPCMTests {
    @Test func preservesMonoInt16SamplesAcrossCallbacks() throws {
        var audio = HanlinSpeechPlaybackPCM()
        try [Int16.min, 0].withUnsafeBufferPointer { try audio.append($0, rate: 22050) }
        try [Int16.max].withUnsafeBufferPointer { try audio.append($0, rate: 22050) }
        let result = try audio.result()
        #expect(result.sampleRate == 22050)
        #expect(result.bytes == Data([0, 128, 0, 0, 255, 127]))
    }

    @Test func convertsFloatWithoutOverflow() throws {
        var audio = HanlinSpeechPlaybackPCM()
        try [Float(-2), -0.5, 0, 0.5, 2].withUnsafeBufferPointer { try audio.append($0, rate: 24000) }
        #expect(audio.bytes == Data([1, 128, 0, 192, 0, 0, 0, 64, 255, 127]))
    }

    @Test func rejectsEmptyInvalidAndChangingFormat() throws {
        var audio = HanlinSpeechPlaybackPCM()
        #expect(throws: HanlinSpeechPlaybackPCM.Failure.self) { try audio.result() }
        for rate in [Double.nan, .infinity, 0, 44100.25, 192000] {
            #expect(throws: HanlinSpeechPlaybackPCM.Failure.self) {
                try [Int16(1)].withUnsafeBufferPointer { try audio.append($0, rate: rate) }
            }
        }
        try [Float(1)].withUnsafeBufferPointer { try audio.append($0, rate: 22050) }
        #expect(throws: HanlinSpeechPlaybackPCM.Failure.self) {
            try [Float(1)].withUnsafeBufferPointer { try audio.append($0, rate: 24000) }
        }
        #expect(throws: HanlinSpeechPlaybackPCM.Failure.self) {
            try [Int16(1)].withUnsafeBufferPointer { try audio.append($0, rate: 22050) }
        }
        #expect(throws: HanlinSpeechPlaybackPCM.Failure.self) {
            try [Float.nan].withUnsafeBufferPointer { try audio.append($0, rate: 22050) }
        }
    }

    @Test func capsAudioBeforeCopyingTheNextBuffer() throws {
        var audio = HanlinSpeechPlaybackPCM()
        let samples = Array(repeating: Int16(1), count: 48_000 * 30)
        try samples.withUnsafeBufferPointer { try audio.append($0, rate: 48000) }
        #expect(throws: HanlinSpeechPlaybackPCM.Failure.self) {
            try [Int16(1)].withUnsafeBufferPointer { try audio.append($0, rate: 48000) }
        }
        #expect(audio.bytes.count == 2_880_000)
    }
}

#if canImport(AVFoundation) && canImport(Darwin)
@preconcurrency import AVFoundation

struct HanlinSpeechPlaybackSinkTests {
    @Test func nativeCallbackCopiesSamplesAndIgnoresDuplicateEOF() async throws {
        let sink = HanlinChatSpeechSink()
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 24000, channels: 1))
        let pcm = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 2))
        pcm.frameLength = 2
        let channels = try #require(pcm.floatChannelData)
        channels[0][0] = 0.5
        channels[0][1] = -0.5
        sink.receive(pcm)
        pcm.frameLength = 0
        sink.receive(pcm)
        sink.receive(pcm)
        sink.gate.finish(.failure(CancellationError()))
        let audio: (bytes: Data, sampleRate: Int) = try await withCheckedThrowingContinuation {
            _ = sink.gate.install($0)
        }
        #expect(audio.sampleRate == 24000)
        #expect(audio.bytes == Data([0, 64, 0, 192]))
    }

    @Test func cancelledRequestCannotPublishLatePCM() async throws {
        let sink = HanlinChatSpeechSink()
        sink.gate.finish(.failure(CancellationError()))
        sink.gate.finish(.success((Data([0, 0]), 24000)))
        do {
            let _: (bytes: Data, sampleRate: Int) = try await withCheckedThrowingContinuation {
                _ = sink.gate.install($0)
            }
            Issue.record("Cancelled synthesis returned audio")
        } catch is CancellationError {}
    }
}
#endif
