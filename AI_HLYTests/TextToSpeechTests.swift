import Foundation
import SwiftData
import Testing
@testable import AI_Hanlin

@MainActor
@Suite("Text-to-speech request ownership", .timeLimit(.minutes(1)))
struct TextToSpeechTests {
    @Test func missingPreferenceRevokesPreviousRemoteSelection() async throws {
        let fixture = Fixture()
        var requests = fixture.transport.requests.makeAsyncIterator()
        fixture.speech.speak(text: "First")
        let previous = try #require(fixture.speech.providerTask)
        _ = await requests.next()
        fixture.speech.updateSelectedModel()
        #expect(fixture.speech.selectedModel == "Siri")
        #expect(previous.isCancelled)
        await fixture.transport.completeNext(with: Data([1]))
        await previous.value
        #expect(fixture.speech.playbackState == .idle)
        #expect(fixture.playerInputs.isEmpty)
    }

    @Test func stoppingWhilePreparingCancelsProviderAndLetsNextRequestPlay() async throws {
        let fixture = Fixture()
        var requests = fixture.transport.requests.makeAsyncIterator()

        fixture.speech.toggleSpeech(text: "First")
        let first = try #require(fixture.speech.providerTask)
        _ = await requests.next()
        #expect(fixture.speech.playbackState == .asking)

        fixture.speech.toggleSpeech(text: "First")
        #expect(fixture.speech.playbackState == .idle)
        #expect(fixture.speech.providerTask == nil)

        fixture.speech.speak(text: "Second")
        let second = try #require(fixture.speech.providerTask)
        _ = await requests.next()
        await fixture.transport.completeNext(with: Data([1]))
        await first.value
        #expect(await fixture.transport.cancellations == [true])
        #expect(fixture.playerInputs.isEmpty)
        #expect(fixture.speech.playbackState == .asking)

        await fixture.transport.completeNext(with: Data([2]))
        await second.value
        #expect(fixture.playerInputs == [Data([2])])
        #expect(fixture.speech.playbackState == .speaking)
    }

    @Test func changingMessageRejectsAnOldCompletionAndCachesOnlyTheNewOwnersAudio() async throws {
        let container = try ModelContainer(for: ChatMessages.self, configurations: .init(isStoredInMemoryOnly: true))
        let firstMessage = ChatMessages(role: "assistant", text: "First")
        let secondMessage = ChatMessages(role: "assistant", text: "Second")
        container.mainContext.insert(firstMessage)
        container.mainContext.insert(secondMessage)

        let fixture = Fixture(context: container.mainContext)
        var requests = fixture.transport.requests.makeAsyncIterator()
        fixture.speech.setMessageId(firstMessage.id)
        fixture.speech.speak(text: "First")
        let first = try #require(fixture.speech.providerTask)
        _ = await requests.next()

        fixture.speech.setMessageId(secondMessage.id)
        #expect(fixture.speech.playbackState == .idle)
        fixture.speech.speak(text: "Second")
        let second = try #require(fixture.speech.providerTask)
        _ = await requests.next()

        await fixture.transport.completeNext(with: Data([1]))
        await first.value
        #expect(firstMessage.audioAssets == nil)
        #expect(secondMessage.audioAssets == nil)
        #expect(fixture.playerInputs.isEmpty)

        await fixture.transport.completeNext(with: Data([2]))
        await second.value
        #expect(firstMessage.audioAssets == nil)
        #expect(secondMessage.audioAssets?.map(\.data) == [Data([2])])
        #expect(fixture.playerInputs == [Data([2])])
    }

    @Test func ephemeralPlaybackUsesTheProviderWithoutChangingStoredMessages() async throws {
        let container = try ModelContainer(for: ChatMessages.self, configurations: .init(isStoredInMemoryOnly: true))
        let stored = ChatMessages(role: "assistant", text: "Saved response")
        container.mainContext.insert(stored)

        let fixture = Fixture(context: container.mainContext)
        var requests = fixture.transport.requests.makeAsyncIterator()
        fixture.speech.speak(text: "Ephemeral response")
        let task = try #require(fixture.speech.providerTask)
        _ = await requests.next()
        await fixture.transport.completeNext(with: Data([3]))
        await task.value

        #expect(fixture.speech.playbackState == .speaking)
        #expect(fixture.playerInputs == [Data([3])])
        #expect(stored.audioAssets == nil)
    }

    @Test(arguments: [false, true])
    func stoppingCoversBothStagesOfTheQwenRequest(downloadingAudio: Bool) async throws {
        let fixture = Fixture(downloadsAudio: true)
        var requests = fixture.transport.requests.makeAsyncIterator()
        fixture.speech.speak(text: "Qwen response")
        let task = try #require(fixture.speech.providerTask)
        _ = await requests.next()

        let metadata = Data(#"{"output":{"audio":{"url":"http://example.invalid/audio"}}}"#.utf8)
        if downloadingAudio {
            await fixture.transport.completeNext(with: metadata)
            let download = await requests.next()
            #expect(download?.url?.absoluteString == "https://example.invalid/audio")
        }
        fixture.speech.stopSpeech()
        await fixture.transport.completeNext(with: downloadingAudio ? Data([1]) : metadata)
        await task.value

        #expect(await fixture.transport.cancellations.last == true)
        #expect(await fixture.transport.requestCount == (downloadingAudio ? 2 : 1))
        #expect(fixture.playerInputs.isEmpty)
        #expect(fixture.speech.playbackState == .idle)
    }

    @Test func stoppingPausedPlaybackAndStartingAgainRejectsOldDelegateEvents() async throws {
        let fixture = Fixture()
        var requests = fixture.transport.requests.makeAsyncIterator()
        fixture.speech.speak(text: "First")
        let firstRequest = try #require(fixture.speech.providerTask)
        _ = await requests.next()
        await fixture.transport.completeNext(with: Data([1]))
        await firstRequest.value
        let firstPlayer = try #require(fixture.players.first)

        fixture.speech.toggleSpeech(text: "First")
        #expect(firstPlayer.pauses == 1)
        #expect(fixture.speech.playbackState == .idle)
        fixture.speech.toggleSpeech(text: "First")
        #expect(firstPlayer.plays == 2)
        #expect(fixture.speech.playbackState == .speaking)
        fixture.speech.toggleSpeech(text: "First")
        fixture.speech.stopSpeech()
        #expect(firstPlayer.stops == 1)
        #expect(fixture.speech.playbackState == .idle)

        fixture.speech.speak(text: "Second")
        let secondRequest = try #require(fixture.speech.providerTask)
        _ = await requests.next()
        firstPlayer.finish(false)
        #expect(fixture.speech.playbackState == .asking)
        await fixture.transport.completeNext(with: Data([2]))
        await secondRequest.value
        firstPlayer.finish(true)
        #expect(fixture.speech.playbackState == .speaking)
        fixture.players.last?.finish(true)
        #expect(fixture.speech.playbackState == .idle)
    }

    @Test func providerFailureAndPlaybackRefusalPublishFailureWithoutSpeaking() async throws {
        let fixture = Fixture(canPlay: false)
        var requests = fixture.transport.requests.makeAsyncIterator()

        fixture.speech.speak(text: "HTTP failure")
        let first = try #require(fixture.speech.providerTask)
        _ = await requests.next()
        await fixture.transport.completeNext(with: Data([1]), statusCode: 500)
        await first.value
        #expect(fixture.speech.playbackState == .failed)
        #expect(fixture.playerInputs.isEmpty)

        fixture.speech.speak(text: "Playback failure")
        let second = try #require(fixture.speech.providerTask)
        _ = await requests.next()
        await fixture.transport.completeNext(with: Data([2]))
        await second.value
        #expect(fixture.speech.playbackState == .failed)
        #expect(fixture.players.first?.stops == 1)
    }

    @Test func missingProviderConfigurationClearsPreparationSynchronously() {
        let speech = TextToSpeech(selectedModel: "gpt-4o-mini-tts")
        speech.speak(text: "No provider configuration")
        #expect(speech.playbackState == .failed)
        #expect(!speech.isAsking)
        #expect(!speech.isSpeaking)
        #expect(speech.providerTask == nil)
    }

    @MainActor
    private final class Fixture {
        let transport: Transport
        let speech: TextToSpeech
        private let output: PlayerRecorder
        var playerInputs: [Data] { output.inputs }
        var players: [Player] { output.players }

        init(context: ModelContext? = nil, downloadsAudio: Bool = false, canPlay: Bool = true) {
            let transport = Transport()
            let output = PlayerRecorder(canPlay: canPlay)
            self.transport = transport
            self.output = output
            speech = TextToSpeech(
                context: context,
                selectedModel: downloadsAudio ? "qwen-tts" : "gpt-4o-mini-tts",
                providerRequest: { _, _ in
                    TextToSpeech.ProviderRequest(
                        request: URLRequest(url: URL(string: "https://example.invalid/speech")!),
                        downloadsAudio: downloadsAudio
                    )
                },
                fetchAudio: { try await transport.fetch($0) },
                makeProviderPlayer: { data, finish in output.makePlayer(data, finish: finish) }
            )
        }
    }

    @MainActor
    private final class PlayerRecorder {
        private let canPlay: Bool
        private(set) var inputs: [Data] = []
        private(set) var players: [Player] = []

        init(canPlay: Bool) { self.canPlay = canPlay }

        func makePlayer(_ data: Data, finish: @escaping @MainActor (Bool) -> Void) -> Player {
            inputs.append(data)
            let player = Player(canPlay: canPlay, finish: finish)
            players.append(player)
            return player
        }
    }

    private final class Player: ProviderSpeechPlayer {
        let duration: TimeInterval = 1
        let canPlay: Bool
        let finish: @MainActor (Bool) -> Void
        var plays = 0
        var pauses = 0
        var stops = 0

        init(canPlay: Bool, finish: @escaping @MainActor (Bool) -> Void) {
            self.canPlay = canPlay
            self.finish = finish
        }

        func play() -> Bool {
            plays += 1
            return canPlay
        }
        func pause() { pauses += 1 }
        func stop() { stops += 1 }
    }

    private actor Transport {
        private typealias Response = (Data, URLResponse)
        private let started = AsyncStream<URLRequest>.makeStream()
        nonisolated var requests: AsyncStream<URLRequest> { started.stream }
        private var pending: [(URLRequest, CheckedContinuation<Response, Never>)] = []
        private(set) var requestCount = 0
        private(set) var cancellations: [Bool] = []

        func fetch(_ request: URLRequest) async throws -> (Data, URLResponse) {
            let response = await withCheckedContinuation { continuation in
                requestCount += 1
                pending.append((request, continuation))
                started.continuation.yield(request)
            }
            // Deliberately deliver a response even after cancellation.
            cancellations.append(Task.isCancelled)
            return response
        }

        func completeNext(with data: Data, statusCode: Int = 200) {
            let (request, continuation) = pending.removeFirst()
            let response = HTTPURLResponse(
                url: request.url!, statusCode: statusCode, httpVersion: nil, headerFields: nil
            )!
            continuation.resume(returning: (data, response))
        }
    }
}
