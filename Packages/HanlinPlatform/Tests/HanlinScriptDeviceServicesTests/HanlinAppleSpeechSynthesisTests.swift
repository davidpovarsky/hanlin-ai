import Foundation
import Testing
@testable import HanlinScriptDeviceServices
#if canImport(AVFoundation) && canImport(Darwin)
@preconcurrency import AVFoundation
import CryptoKit
import Darwin

@Suite("Original Apple speech synthesis", .serialized)
struct HanlinAppleSpeechSynthesisTests {
    @Test @MainActor
    func nativeOwnerUsesItsSerialExecutorAcrossSuspensionFromMainActor() async {
        #expect((pthread_main_np() != 0))
        let owner = HanlinSpeechSynthesisNativeOwner()
        let observations = await owner.executionThreadsForTest()
        #expect(observations == [false, false])
        #expect((pthread_main_np() != 0))
    }

    @Test(arguments: [
        #"{"operation":"synthesize","text":"Hello","outputURL":"/tmp/unauthorized.wav"}"#,
        #"{"operation":"synthesize","text":null}"#,
        #"{"operation":"synthesize","text":"  \n\t"}"#,
        #"{"operation":"synthesize","text":"Hello","language":"en-US","voiceIdentifier":"voice"}"#,
        #"{"operation":"synthesize","text":"Hello","rate":2}"#,
        #"{"operation":"synthesize","text":"Hello","pitchMultiplier":0.25}"#,
        #"{"operation":"synthesize","text":"Hello","volume":-1}"#,
        #"{"operation":"synthesize","text":"Hello","maximumOutputBytes":33554433}"#,
        #"{"operation":"synthesize","text":"Hello","maximumAudioSeconds":121}"#,
        #"{"operation":"synthesize","text":"Hello","timeoutSeconds":0}"#,
        #"{"operation":"capabilities","language":"en-US"}"#,
        #"{"operation":"voices","text":"Hello"}"#,
        #"{"operation":"voices","personalVoiceGrant":"invented"}"#,
        #"{"operation":"synthesize","text":"Hello","container":"mp3"}"#,
        #"{"operation":"synthesize","text":"Hello","ssml":true}"#
    ])
    func requestRejectsUnissuedAuthorityAndUnsupportedFields(_ json: String) {
        #expect(throws: (any Error).self) { try HanlinSpeechSynthesisRequest.decode(json) }
    }

    @Test
    func directRequestsAndUnicodeTextObeySameBounds() throws {
        var request = HanlinSpeechSynthesisRequest(operation: .synthesize)
        request.text = "שלום, Hanlin 👋🏽. שיחה מקומית."; request.language = "he-IL"
        let json = String(decoding: try JSONEncoder().encode(request), as: UTF8.self)
        let decoded = try HanlinSpeechSynthesisRequest.decode(json)
        #expect(decoded.text == request.text && decoded.language == "he-IL")
        request.text = String(repeating: "😀", count: 5_001)
        #expect(throws: (any Error).self) { try request.validate() }
        request = .init(operation: .capabilities); request.volume = 1
        #expect(throws: (any Error).self) { try request.validate() }
    }

    @Test
    func nativeCapabilitiesUseOriginalRateConstants() async throws {
        let result = try await HanlinAppleSpeechSynthesisService().execute(.init(operation: .capabilities))
        let capabilities = try #require(result.capabilities)
        #expect(capabilities.minimumRate == AVSpeechUtteranceMinimumSpeechRate)
        #expect(capabilities.maximumRate == AVSpeechUtteranceMaximumSpeechRate)
        #expect(capabilities.defaultRate == AVSpeechUtteranceDefaultSpeechRate)
        #expect(capabilities.voicePolicy == "installedNonPersonalVoices")
        #expect(result.voices.isEmpty && result.output == nil && result.voice == nil)
    }

    @Test
    func nativeVoiceDiscoveryPreservesInstalledIdentitiesAndExactLanguageFiltering() async throws {
        let service = HanlinAppleSpeechSynthesisService()
        let result = try await service.execute(.init(operation: .voices))
        let native = await Self.nativeVoices()
        #expect(Set(result.voices.map(\.identifier)) == Set(native.map(\.identifier)))
        for voice in result.voices {
            let original = try #require(native.first { $0.identifier == voice.identifier })
            #expect(voice.name == original.name && voice.language == original.language)
            #expect(voice.qualityRawValue == original.quality.rawValue)
            #expect(voice.genderRawValue == original.gender.rawValue)
        }
        if let language = result.voices.first?.language {
            var request = HanlinSpeechSynthesisRequest(operation: .voices); request.language = language
            let selected = try await service.execute(request)
            #expect(Set(selected.voices.map(\.identifier)) == Set(result.voices.filter {
                $0.language.caseInsensitiveCompare(language) == .orderedSame
            }.map(\.identifier)))
        }
    }

    @Test(arguments: HanlinSpeechSynthesisContainer.allCases)
    func actualNativeSpeechCreatesDecodableNonSilentFile(_ container: HanlinSpeechSynthesisContainer) async throws {
        let root = try Self.ownedFixtureRoot(); defer { Self.removeOwnedFixture(root) }
        let destination = root.appendingPathComponent("speech." + container.rawValue)
        var request = try await Self.installedVoiceRequest()
        request.outputMode = .file; request.container = container
        request.rate = AVSpeechUtteranceDefaultSpeechRate; request.pitchMultiplier = 1.15; request.volume = 0.8
        let progress = SynthesisObservedProgress()
        let result = try await HanlinAppleSpeechSynthesisService().execute(request, outputURL: destination) {
            await progress.record($0)
        }
        let receipt = try #require(result.output)
        let voice = try #require(result.voice)
        #expect(voice.identifier == request.voiceIdentifier)
        #expect(receipt.committed && receipt.outputMode == .file && receipt.data == nil)
        #expect(receipt.container == container && receipt.fileExtension == container.rawValue)
        #expect(receipt.rate == request.rate && receipt.pitchMultiplier == 1.15 && receipt.volume == 0.8)
        try Self.verifyNativeAudio(destination, receipt: receipt)
        let events = await progress.events
        #expect(events.contains { $0.stage == "writing_audio" && (Int64($0.frameCount ?? "0") ?? 0) > 0 })
        #expect(events.last?.stage == "completed")
        #expect(try FileManager.default.contentsOfDirectory(atPath: root.path) == [destination.lastPathComponent])
    }

    @Test
    func inlineResultContainsActualNativeWaveBytes() async throws {
        let root = try Self.ownedFixtureRoot(); defer { Self.removeOwnedFixture(root) }
        var request = try await Self.installedVoiceRequest(); request.container = .wav
        let result = try await HanlinAppleSpeechSynthesisService().execute(request)
        let receipt = try #require(result.output); let data = try #require(receipt.data)
        #expect(receipt.outputMode == .inline && receipt.committed && !data.isEmpty)
        let local = root.appendingPathComponent("returned.wav")
        try data.write(to: local, options: .withoutOverwriting)
        try Self.verifyNativeAudio(local, receipt: receipt)
    }

    @Test
    func existingDestinationIsPreservedBeforeNativeVoiceLookup() async throws {
        let root = try Self.ownedFixtureRoot(); defer { Self.removeOwnedFixture(root) }
        let destination = root.appendingPathComponent("already-owned.caf")
        let original = Data("original caller bytes".utf8)
        try original.write(to: destination, options: .withoutOverwriting)
        var request = HanlinSpeechSynthesisRequest(operation: .synthesize)
        request.text = "Never overwrite this file."; request.outputMode = .file
        request.voiceIdentifier = "intentionally-unavailable-voice"
        do {
            _ = try await HanlinAppleSpeechSynthesisService().execute(request, outputURL: destination)
            Issue.record("An existing original destination must be refused.")
        } catch let error as CocoaError { #expect(error.code == .fileWriteFileExists) }
        #expect(try Data(contentsOf: destination) == original)
        #expect(try FileManager.default.contentsOfDirectory(atPath: root.path) == [destination.lastPathComponent])
    }

    @Test
    func unavailableVoiceDoesNotSubstituteOrPublishAudio() async throws {
        let root = try Self.ownedFixtureRoot(); defer { Self.removeOwnedFixture(root) }
        let destination = root.appendingPathComponent("absent.caf")
        var request = HanlinSpeechSynthesisRequest(operation: .synthesize)
        request.text = "No replacement voice."; request.outputMode = .file
        request.voiceIdentifier = "hanlin.invalid.voice." + UUID().uuidString
        do {
            _ = try await HanlinAppleSpeechSynthesisService().execute(request, outputURL: destination)
            Issue.record("An unavailable native identity must fail explicitly.")
        } catch let error as HanlinAppleSpeechSynthesisError {
            #expect(error == .voiceUnavailable(request.voiceIdentifier!))
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: root.path).isEmpty)
    }

    @Test
    func cancelledBeforeEntryCreatesNoOutputOrStaging() async throws {
        let root = try Self.ownedFixtureRoot(); defer { Self.removeOwnedFixture(root) }
        let destination = root.appendingPathComponent("cancelled.caf")
        var request = HanlinSpeechSynthesisRequest(operation: .synthesize)
        request.text = "Cancelled before native work."; request.outputMode = .file
        let work = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await HanlinAppleSpeechSynthesisService().execute(request, outputURL: destination)
        }
        do { _ = try await work.value; Issue.record("Cancelled entry must not succeed.") }
        catch is CancellationError {}
        #expect(try FileManager.default.contentsOfDirectory(atPath: root.path).isEmpty)
    }

    @Test
    func cancellationAfterActualPCMRemovesUncommittedOutput() async throws {
        let root = try Self.ownedFixtureRoot(); defer { Self.removeOwnedFixture(root) }
        let destination = root.appendingPathComponent("cancelled-after-pcm.caf")
        var request = try await Self.installedVoiceRequest(); request.outputMode = .file
        request.text = String(repeating: "Native speech cancellation. One, two, three. ", count: 8)
        let progress = SynthesisObservedProgress(blockFirstAudio: true)
        let work = Task {
            do {
                let result = try await HanlinAppleSpeechSynthesisService().execute(request, outputURL: destination) {
                    await progress.record($0)
                }
                await progress.finished(); return result
            } catch { await progress.finished(); throw error }
        }
        let reached = await progress.waitForAudio()
        guard reached else {
            _ = try await work.value
            Issue.record("The cancellation fixture produced no actual PCM progress."); return
        }
        work.cancel(); await progress.release()
        do { _ = try await work.value; Issue.record("Cancellation before publication must not report success.") }
        catch is CancellationError {}
        let events = await progress.events
        #expect(events.contains { $0.stage == "writing_audio" })
        #expect(!events.contains { $0.stage == "completed" })
        #expect(try FileManager.default.contentsOfDirectory(atPath: root.path).isEmpty)
    }

    @Test(arguments: ["before_commit", "after_commit"])
    func cancellationAroundOriginalCommitPreservesRealAcknowledgment(_ boundary: String) async throws {
        let root = try Self.ownedFixtureRoot(); defer { Self.removeOwnedFixture(root) }
        let destination = root.appendingPathComponent("commit.caf")
        var request = try await Self.installedVoiceRequest(); request.outputMode = .file
        let work = Task {
            try await HanlinAppleSpeechSynthesisService().execute(request, outputURL: destination) { event in
                if event.stage == (boundary == "before_commit" ? "committing" : "completed") {
                    withUnsafeCurrentTask { $0?.cancel() }
                }
            }
        }
        if boundary == "before_commit" {
            do { _ = try await work.value; Issue.record("Pre-commit cancellation cannot publish a file.") }
            catch is CancellationError {}
            #expect(try FileManager.default.contentsOfDirectory(atPath: root.path).isEmpty)
        } else {
            let result = try await work.value
            #expect(work.isCancelled)
            let receipt = try #require(result.output)
            #expect(receipt.committed)
            try Self.verifyNativeAudio(destination, receipt: receipt)
        }
    }

    @Test(arguments: ["bytes", "duration", "deadline"])
    func actualNativeWorkRespectsOutputDurationAndDeadlineBounds(_ bound: String) async throws {
        let root = try Self.ownedFixtureRoot(); defer { Self.removeOwnedFixture(root) }
        let destination = root.appendingPathComponent("bounded.caf")
        var request = try await Self.installedVoiceRequest(); request.outputMode = .file
        let expected: HanlinAppleSpeechSynthesisError
        switch bound {
        case "bytes": request.maximumOutputBytes = 16; expected = .outputLimitExceeded
        case "duration": request.maximumAudioSeconds = 0.01; expected = .audioDurationLimitExceeded
        default:
            request.text = String(repeating: "This is a bounded native synthesis request. ", count: 200)
            request.timeoutSeconds = 0.01; expected = .timedOut
        }
        do {
            _ = try await HanlinAppleSpeechSynthesisService().execute(request, outputURL: destination)
            Issue.record("The real native job must exceed the intentionally small fixture bound.")
        } catch let error as HanlinAppleSpeechSynthesisError { #expect(error == expected) }
        #expect(try FileManager.default.contentsOfDirectory(atPath: root.path).isEmpty)
    }

    @Test
    func concurrentNativeCallsRetainDistinctFilesAndVoiceReceipts() async throws {
        let root = try Self.ownedFixtureRoot(); defer { Self.removeOwnedFixture(root) }
        var first = try await Self.installedVoiceRequest(); first.outputMode = .file
        var second = first; second.text = "A separate native audio result. Four, five, six."
        let one = root.appendingPathComponent("one.caf"), two = root.appendingPathComponent("two.caf")
        // Immutable value snapshots do not share mutable test captures with the
        // two child tasks or Swift Testing's deferred assertion autoclosures.
        let requests = (first, second)
        let expectedVoices = (first.voiceIdentifier, second.voiceIdentifier)
        async let resultOne = HanlinAppleSpeechSynthesisService().execute(requests.0, outputURL: one)
        async let resultTwo = HanlinAppleSpeechSynthesisService().execute(requests.1, outputURL: two)
        let results = try await (resultOne, resultTwo)
        let receiptOne = try #require(results.0.output), receiptTwo = try #require(results.1.output)
        try Self.verifyNativeAudio(one, receipt: receiptOne)
        try Self.verifyNativeAudio(two, receipt: receiptTwo)
        #expect(receiptOne.sha256 != receiptTwo.sha256)
        #expect(results.0.voice?.identifier == expectedVoices.0 && results.1.voice?.identifier == expectedVoices.1)
        #expect(Set(try FileManager.default.contentsOfDirectory(atPath: root.path)) == ["one.caf", "two.caf"])
    }

    @Test
    func familyCatalogUsesOriginalSharedSymbolsAndBoundedSchemas() throws {
        let entries = HanlinAppleCapabilityCatalog.speechSynthesisOperations
        #expect(entries.count == HanlinSpeechSynthesisOperation.allCases.count)
        for operation in HanlinSpeechSynthesisOperation.allCases {
            let entry = try #require(entries.first { $0.operationID == "speechSynthesis." + operation.rawValue })
            #expect(entry.family == "speechSynthesis")
            #expect(entry.sourcePath.hasSuffix("/HanlinAppleSpeechSynthesisService.swift"))
            #expect(entry.swiftSymbol.contains("HanlinAppleSpeechSynthesisService.execute"))
        }
    }

    @concurrent
    private static func nativeVoices() async -> [AVSpeechSynthesisVoice] {
        AVSpeechSynthesisVoice.speechVoices().filter { voice in
            !voice.voiceTraits.contains(.isPersonalVoice)
        }.compactMap { AVSpeechSynthesisVoice(identifier: $0.identifier) }
            .filter { !$0.voiceTraits.contains(.isPersonalVoice) }
    }

    private static func installedVoiceRequest() async throws -> HanlinSpeechSynthesisRequest {
        let result = try await HanlinAppleSpeechSynthesisService().execute(.init(operation: .voices))
        let voice = try #require(result.voices.first { $0.language == "en-US" && !$0.isNoveltyVoice },
            "Actual acceptance requires an installed standard English system voice; no download or fabricated pass.")
        var request = HanlinSpeechSynthesisRequest(operation: .synthesize)
        request.text = "Hanlin native speech. One, two, three."; request.voiceIdentifier = voice.identifier
        return request
    }

    private static func ownedFixtureRoot() throws -> URL {
        let parent = FileManager.default.temporaryDirectory.resolvingSymlinksInPath().standardizedFileURL
        let root = parent.appendingPathComponent("hanlin-synthesis-fixture-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        guard root.resolvingSymlinksInPath().standardizedFileURL == root,
              root.deletingLastPathComponent() == parent,
              root.lastPathComponent.hasPrefix("hanlin-synthesis-fixture-") else {
            throw CocoaError(.fileWriteInvalidFileName)
        }
        return root
    }

    private static func removeOwnedFixture(_ root: URL) {
        let parent = FileManager.default.temporaryDirectory.resolvingSymlinksInPath().standardizedFileURL
        guard root.deletingLastPathComponent() == parent, root.resolvingSymlinksInPath().standardizedFileURL == root,
              root.lastPathComponent.hasPrefix("hanlin-synthesis-fixture-") else { return }
        try? FileManager.default.removeItem(at: root)
    }

    private static func verifyNativeAudio(_ url: URL, receipt: HanlinSpeechSynthesisReceipt) throws {
        let data = try Data(contentsOf: url)
        #expect(String(data.count) == receipt.byteCount)
        #expect(SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() == receipt.sha256)
        let file = try AVAudioFile(forReading: url)
        #expect(String(file.length) == receipt.frameCount && file.length > 0)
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
                for frame in 0..<Int(buffer.frameLength) where abs(channels[channel][frame]) > 0.0001 { nonzeroSamples += 1 }
            }
        }
        #expect(nonzeroSamples > 0, "Real synthesized speech must contain actual non-silent native PCM.")
    }
}

// An actor-isolated extension in the test module exercises the actual owner's
// public Dispatch executor. It neither replaces the native implementation nor
// constructs a speech engine; the real PCM cases verify that separate boundary.
private extension HanlinSpeechSynthesisNativeOwner {
    func executionThreadsForTest() async -> [Bool] {
        let before = (pthread_main_np() != 0)
        await Task.yield()
        return [before, (pthread_main_np() != 0)]
    }
}

private actor SynthesisObservedProgress {
    private(set) var events: [HanlinSpeechSynthesisProgress] = []
    private let blockFirstAudio: Bool
    private var reachedAudio = false
    private var ended = false
    private var waiters: [CheckedContinuation<Bool, Never>] = []
    private var blocked: CheckedContinuation<Void, Never>?
    private var released = false
    init(blockFirstAudio: Bool = false) { self.blockFirstAudio = blockFirstAudio }
    func record(_ event: HanlinSpeechSynthesisProgress) async {
        events.append(event)
        if event.stage == "writing_audio" && !reachedAudio {
            reachedAudio = true
            let waiters = self.waiters; self.waiters.removeAll()
            for waiter in waiters { waiter.resume(returning: true) }
            if blockFirstAudio && !released { await withCheckedContinuation { blocked = $0 } }
        }
    }
    func waitForAudio() async -> Bool {
        if reachedAudio { return true }; if ended { return false }
        return await withCheckedContinuation { waiters.append($0) }
    }
    func release() { released = true; blocked?.resume(); blocked = nil }
    func finished() {
        ended = true
        let waiters = self.waiters; self.waiters.removeAll()
        for waiter in waiters { waiter.resume(returning: reachedAudio) }
    }
}
#endif
