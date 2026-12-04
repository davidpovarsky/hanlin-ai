import Foundation
import Testing
@testable import HanlinScriptDeviceServices
#if canImport(AVFoundation) && canImport(Darwin)
@preconcurrency import AVFoundation
import CryptoKit

@Suite("Original speech synthesis completion cancellation", .serialized)
struct HanlinAppleSpeechSynthesisCancellationTests {
    @Test(arguments: HanlinSpeechSynthesisContainer.allCases)
    func inlineCompletionCancellationSuppressesNativePayload(
        _ container: HanlinSpeechSynthesisContainer
    ) async throws {
        let request = try await Self.installedRequest(container: container, outputMode: .inline)
        let parent = FileManager.default.temporaryDirectory.resolvingSymlinksInPath().standardizedFileURL
        let stagingBefore = try Self.nativeStagingNames(in: parent)
        let progress = SpeechCompletionObservedProgress()
        let work = Task {
            try await HanlinAppleSpeechSynthesisService().execute(request) { event in
                await progress.record(event)
                if event.stage == "completed" {
                    withUnsafeCurrentTask { $0?.cancel() }
                }
            }
        }
        do {
            _ = try await work.value
            Issue.record("Inline completion cancellation must suppress the native audio payload.")
        } catch is CancellationError {}

        #expect(work.isCancelled)
        let events = await progress.events
        try Self.verifyCompletedNativeAudio(events)
        let stagingAfter = try Self.nativeStagingNames(in: parent)
        #expect(stagingAfter == stagingBefore,
            "The original inline output helper must remove its unreturned staging.")
    }

    @Test
    func fileCompletionCancellationRetainsActualWaveAcknowledgment() async throws {
        let root = try Self.ownedFixtureRoot()
        defer { Self.removeOwnedFixture(root) }
        let destination = root.appendingPathComponent("completed.wav")
        let request = try await Self.installedRequest(container: .wav, outputMode: .file)
        let progress = SpeechCompletionObservedProgress()
        let work = Task {
            try await HanlinAppleSpeechSynthesisService().execute(request, outputURL: destination) { event in
                await progress.record(event)
                if event.stage == "completed" {
                    withUnsafeCurrentTask { $0?.cancel() }
                }
            }
        }
        let result = try await work.value
        #expect(work.isCancelled)
        let events = await progress.events
        try Self.verifyCompletedNativeAudio(events)
        let receipt = try #require(result.output)
        #expect(receipt.committed && receipt.outputMode == .file && receipt.container == .wav)
        #expect(receipt.data == nil && receipt.fileExtension == "wav")
        #expect(result.voice?.identifier == request.voiceIdentifier)
        try Self.verifyNativeWave(destination, receipt: receipt)
        let remaining = try FileManager.default.contentsOfDirectory(atPath: root.path)
        #expect(remaining == [destination.lastPathComponent],
            "Only the actual committed output remains after original staging cleanup.")
    }

    private static func installedRequest(
        container: HanlinSpeechSynthesisContainer, outputMode: HanlinMediaOutputMode
    ) async throws -> HanlinSpeechSynthesisRequest {
        let result = try await HanlinAppleSpeechSynthesisService().execute(.init(operation: .voices))
        let voice = try #require(result.voices.first { $0.language == "en-US" && !$0.isNoveltyVoice },
            "Actual acceptance requires an installed standard English system voice; no download or fabricated pass.")
        var request = HanlinSpeechSynthesisRequest(operation: .synthesize)
        request.text = "Hanlin completion cancellation. One, two, three."
        request.voiceIdentifier = voice.identifier
        request.container = container
        request.outputMode = outputMode
        return request
    }

    private static func verifyCompletedNativeAudio(_ events: [HanlinSpeechSynthesisProgress]) throws {
        let completed = events.filter { $0.stage == "completed" }
        #expect(completed.count == 1)
        let event = try #require(completed.first)
        let frames = try #require(Int64(event.frameCount ?? ""))
        let bytes = try #require(UInt64(event.pcmByteCount ?? ""))
        let duration = try #require(event.audioSeconds)
        #expect(frames > 0 && bytes > 0 && duration > 0)
        #expect(events.contains { $0.stage == "writing_audio" && (Int64($0.frameCount ?? "") ?? 0) > 0 },
            "Cancellation must occur after actual native PCM, not before voice lookup.")
    }

    private static func nativeStagingNames(in directory: URL) throws -> Set<String> {
        Set(try FileManager.default.contentsOfDirectory(atPath: directory.path)
            .filter { $0.hasPrefix(".hanlin-apple-output-") })
    }

    private static func ownedFixtureRoot() throws -> URL {
        let parent = FileManager.default.temporaryDirectory.resolvingSymlinksInPath().standardizedFileURL
        let root = parent.appendingPathComponent("hanlin-synthesis-completion-" + UUID().uuidString,
            isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        guard root.resolvingSymlinksInPath().standardizedFileURL == root,
              root.deletingLastPathComponent() == parent,
              root.lastPathComponent.hasPrefix("hanlin-synthesis-completion-") else {
            throw CocoaError(.fileWriteInvalidFileName)
        }
        return root
    }

    private static func removeOwnedFixture(_ root: URL) {
        let parent = FileManager.default.temporaryDirectory.resolvingSymlinksInPath().standardizedFileURL
        guard root.deletingLastPathComponent() == parent,
              root.resolvingSymlinksInPath().standardizedFileURL == root,
              root.lastPathComponent.hasPrefix("hanlin-synthesis-completion-") else { return }
        try? FileManager.default.removeItem(at: root)
    }

    private static func verifyNativeWave(_ url: URL, receipt: HanlinSpeechSynthesisReceipt) throws {
        let data = try Data(contentsOf: url)
        let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        #expect(String(data.count) == receipt.byteCount && digest == receipt.sha256)
        let file = try AVAudioFile(forReading: url)
        #expect(file.length > 0 && String(file.length) == receipt.frameCount)
        #expect(file.fileFormat.sampleRate == receipt.format.sampleRate)
        #expect(file.fileFormat.channelCount == receipt.format.channelCount)
        #expect(receipt.durationSeconds == Double(file.length) / file.fileFormat.sampleRate)
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 4_096))
        var nonzeroSamples = 0
        while file.framePosition < file.length {
            try file.read(into: buffer)
            if buffer.frameLength == 0 { break }
            let channels = try #require(buffer.floatChannelData)
            for channel in 0..<Int(buffer.format.channelCount) {
                for frame in 0..<Int(buffer.frameLength) where abs(channels[channel][frame]) > 0.0001 {
                    nonzeroSamples += 1
                }
            }
        }
        #expect(file.framePosition == file.length && nonzeroSamples > 0,
            "The retained receipt must describe a complete, non-silent native audio file.")
    }
}

private actor SpeechCompletionObservedProgress {
    private(set) var events: [HanlinSpeechSynthesisProgress] = []
    func record(_ event: HanlinSpeechSynthesisProgress) { events.append(event) }
}
#endif
