//
//  TextToSpeech.swift
//  AI_HLY
//
//  Created by 哆啦好多梦 on 8/2/25.
//

import AVFoundation
import Combine
import HanlinScriptDeviceServices
import Foundation
import SwiftData

@MainActor
final class TextToSpeech: NSObject, ObservableObject {
    enum PlaybackState: Equatable, Sendable {
        case idle, asking, speaking, failed
    }

    struct ProviderRequest {
        let request: URLRequest
        var downloadsAudio = false
    }

    typealias FetchAudio = @Sendable (URLRequest) async throws -> (Data, URLResponse)
    typealias MakeProviderPlayer = @MainActor (
        Data, @escaping @MainActor (Bool) -> Void
    ) throws -> any ProviderSpeechPlayer

    private struct SpeechRequest {
        let id = UUID()
        let text: String
        let model: String
        let messageID: UUID?
    }

    private enum SpeechError: Error {
        case providerUnavailable, unsupportedProvider, invalidResponse
    }

    @Published private(set) var playbackState: PlaybackState = .idle
    var isAsking: Bool { playbackState == .asking }
    var isSpeaking: Bool { playbackState == .speaking }

    private(set) var selectedModel: String
    private var messageId: UUID?
    private var context: ModelContext?
    private var activeRequest: SpeechRequest?
    private let providerRequest: (@MainActor (String, String) throws -> ProviderRequest)?
    private let fetchAudio: FetchAudio
    private let makeProviderPlayer: MakeProviderPlayer
    private(set) var providerTask: Task<Void, Never>?
    private var providerPlayer: (any ProviderSpeechPlayer)?

    // Voice discovery may synchronously wait for the accessibility voice service.
    private static let voiceLookup = DispatchQueue(label: "Hanlin.speech.voiceLookup", qos: .userInitiated)
    private var voiceLookupWork: DispatchWorkItem?
    private var synthesizer: AVSpeechSynthesizer?
    private var siriDelegate: SiriSpeechDelegate?
    private var siriAudioSession: SpeechPlaybackAudioSession?

    init(
        context: ModelContext? = nil,
        selectedModel: String = "Siri",
        providerRequest: (@MainActor (String, String) throws -> ProviderRequest)? = nil,
        fetchAudio: @escaping FetchAudio = { try await URLSession.shared.data(for: $0) },
        makeProviderPlayer: @escaping MakeProviderPlayer = { try NativeProviderSpeechPlayer(data: $0, onFinish: $1) }
    ) {
        self.context = context
        self.selectedModel = selectedModel
        self.providerRequest = providerRequest
        self.fetchAudio = fetchAudio
        self.makeProviderPlayer = makeProviderPlayer
        super.init()
    }

    isolated deinit {
        tearDownSpeech()
    }

    func setMessageId(_ id: UUID) {
        guard messageId != id else { return }
        stopSpeech()
        messageId = id
    }

    func setContextIfNeeded(_ context: ModelContext) {
        guard self.context !== context else { return }
        stopSpeech()
        self.context = context
    }

    func updateSelectedModel() {
        // A missing settings row or failed fetch must not reuse a previously
        // selected remote service for the next message.
        let preference = (try? context?.fetch(FetchDescriptor<UserInfo>()).first)?.textToSpeechModel
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let model = preference.isEmpty ? "Siri" : preference
        guard model != selectedModel else { return }
        stopSpeech()
        selectedModel = model
    }

    func toggleSpeech(text: String) {
        guard activeRequest?.text == text else {
            speak(text: text)
            return
        }
        if isAsking {
            stopSpeech()
        } else if let providerPlayer {
            if isSpeaking {
                providerPlayer.pause()
                updateState(.idle)
            } else {
                playProviderAudio(providerPlayer)
            }
        } else if let synthesizer {
            if synthesizer.isPaused {
                do {
                    try siriAudioSession?.activate()
                    if !synthesizer.continueSpeaking() { finishSpeech(.failed) }
                } catch {
                    finishSpeech(.failed)
                }
            } else {
                synthesizer.pauseSpeaking(at: .immediate)
            }
        }
    }

    /// Start a new response without interpreting it as a pause or resume.
    func speak(text: String) {
        tearDownSpeech()
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            updateState(.idle)
            return
        }
        let request = SpeechRequest(text: text, model: selectedModel, messageID: messageId)
        activeRequest = request
        updateState(.asking)
        if request.model.lowercased() == "siri" {
            prepareSiriSpeech(request)
        } else {
            prepareProviderSpeech(request)
        }
    }

    // Only a native player has a meter. AVSpeechSynthesizer delegate
    // events describe activity, never PCM amplitude.
    func samplePlaybackLevel() -> Double? {
        guard playbackState == .speaking else { return nil }
        return (providerPlayer as? NativeProviderSpeechPlayer)?.sampleLevel()
    }

    func stopSpeech() {
        finishSpeech(.idle)
    }

    private func finishSpeech(_ state: PlaybackState) {
        tearDownSpeech()
        updateState(state)
    }

    private func updateState(_ state: PlaybackState) {
        if playbackState != state { playbackState = state }
    }

    private func tearDownSpeech() {
        // Invalidate the owner before cancellation or native delegate callbacks.
        activeRequest = nil
        providerTask?.cancel()
        providerTask = nil
        voiceLookupWork?.cancel()
        voiceLookupWork = nil

        providerPlayer?.stop()
        providerPlayer = nil
        synthesizer?.delegate = nil
        siriDelegate = nil
        synthesizer?.stopSpeaking(at: .immediate)
        synthesizer = nil
        siriAudioSession?.release()
        siriAudioSession = nil
    }

    private func prepareSiriSpeech(_ request: SpeechRequest) {
        let language = Locale.preferredLanguages.first ?? "zh-CN"
        let work = DispatchWorkItem { @Sendable [weak self] in
            let voice = Self.preferredVoice(language)
            DispatchQueue.main.async { [weak self] in
                guard let self, activeRequest?.id == request.id else { return }
                voiceLookupWork = nil
                prepareLocalPlayback(request, voice: voice)
            }
        }
        voiceLookupWork = work
        Self.voiceLookup.async(execute: work)
    }

    nonisolated private static func preferredVoice(_ language: String) -> AVSpeechSynthesisVoice? {
        if language.hasPrefix("zh-Hant") { return AVSpeechSynthesisVoice(language: "zh-TW") }
        if language.hasPrefix("zh") {
            return AVSpeechSynthesisVoice(identifier: "com.apple.ttsbundle.siri_male_zh-CN_premium")
                ?? AVSpeechSynthesisVoice(language: "zh-CN")
        }
        return AVSpeechSynthesisVoice(language: language.hasPrefix("en") ? "en-US" : language)
    }

    private func prepareLocalPlayback(_ request: SpeechRequest, voice: AVSpeechSynthesisVoice?) {
        // Preserve immediate streaming for long answers and system-selected voices.
        guard let voice, request.text.utf8.count <= 1024 else {
            startSiriSpeech(request, voice: voice)
            return
        }
        providerTask = Task { @MainActor [weak self] in
            do {
                let pcm = try await HanlinAppleSpeechSynthesisService.chatPlaybackPCM(
                    text: request.text, voiceIdentifier: voice.identifier)
                guard !Task.isCancelled, let self, activeRequest?.id == request.id else { return }
                providerTask = nil
                let wav = makeWavFile(fromPCM: pcm.bytes, sampleRate: pcm.sampleRate)
                let player = try NativeProviderSpeechPlayer(data: wav, localSpeech: true) { [weak self] success in
                    guard let self, activeRequest?.id == request.id, providerPlayer != nil else { return }
                    finishSpeech(success ? .idle : .failed)
                }
                providerPlayer = player
                let started = player.play()
                guard providerPlayer === player, activeRequest?.id == request.id else { return }
                if started {
                    updateState(.speaking)
                    return
                }
                providerPlayer = nil
                player.stop()
            } catch {
                // An unsupported voice, format, timeout or decoder may fall back
                // only before playback and only for the still-current request.
            }
            guard !Task.isCancelled, let self, activeRequest?.id == request.id else { return }
            providerTask = nil
            startSiriSpeech(request, voice: voice)
        }
    }

    private func startSiriSpeech(_ request: SpeechRequest, voice: AVSpeechSynthesisVoice?) {
        let audioSession = SpeechPlaybackAudioSession(category: .playback, options: [.interruptSpokenAudioAndMixWithOthers])
        do {
            try audioSession.activate()
        } catch {
            finishSpeech(.failed)
            return
        }
        let synthesizer = AVSpeechSynthesizer()
        let utterance = AVSpeechUtterance(string: request.text)
        utterance.voice = voice
        utterance.rate = 0.48
        utterance.pitchMultiplier = 1.1
        utterance.volume = 1.0
        self.siriAudioSession = audioSession
        self.synthesizer = synthesizer
        let delegate = SiriSpeechDelegate { [weak self] event in
            guard let self, activeRequest?.id == request.id else { return }
            handleSiriEvent(event)
        }
        siriDelegate = delegate
        synthesizer.delegate = delegate
        synthesizer.speak(utterance)
    }

    private func prepareProviderSpeech(_ request: SpeechRequest) {
        if let asset = message(for: request)?.audioAssets?.first(where: { matchesModel($0, request: request) }) {
            startProviderPlayback(asset.data, request: request, cache: false)
            return
        }

        do {
            let wireRequest = try providerRequest?(request.text, request.model) ?? makeProviderRequest(request)
            let fetchAudio = self.fetchAudio
            providerTask = Task { [weak self] in
                do {
                    let data = try await Self.fetchProviderSpeech(wireRequest, fetchAudio: fetchAudio)
                    guard let self, !Task.isCancelled, activeRequest?.id == request.id else { return }
                    providerTask = nil
                    startProviderPlayback(data, request: request, cache: true)
                } catch {
                    guard let self, !Task.isCancelled, activeRequest?.id == request.id else { return }
                    providerTask = nil
                    finishSpeech(.failed)
                }
            }
        } catch {
            finishSpeech(.failed)
        }
    }

    private func makeProviderRequest(_ speech: SpeechRequest) throws -> ProviderRequest {
        guard let model = getTTSModelList().first(where: { $0.name == speech.model }),
              let context, let url = URL(string: model.requestURL) else { throw SpeechError.providerUnavailable }
        let company = model.company
        let descriptor = FetchDescriptor<APIKeys>(predicate: #Predicate<APIKeys> { $0.company == company })
        guard let apiKey = try context.fetch(descriptor).first?.resolvedKey else { throw SpeechError.providerUnavailable }

        let body: [String: Any]
        switch company.uppercased() {
        case "OPENAI":
            body = [
                "model": speech.model, "input": speech.text, "voice": "coral",
                "instructions": "Speak in a cheerful and positive tone."
            ]
        case "SILICONCLOUD":
            body = [
                "model": speech.model, "voice": "\(speech.model):anna", "stream": false,
                "input": "Speak in a cheerful and positive tone.<|endofprompt|>\(speech.text)"
            ]
        case "QWEN":
            body = ["input": ["text": speech.text, "voice": "Chelsie"]]
        default:
            throw SpeechError.unsupportedProvider
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        return ProviderRequest(request: request, downloadsAudio: company.uppercased() == "QWEN")
    }

    private static func fetchProviderSpeech(_ provider: ProviderRequest, fetchAudio: FetchAudio) async throws -> Data {
        try Task.checkCancellation()
        let (data, response) = try await fetchAudio(provider.request)
        try Task.checkCancellation()
        try validate(data, response)
        guard provider.downloadsAudio else { return data }

        let metadata = try JSONDecoder().decode(ProviderAudioMetadata.self, from: data)
        var components = URLComponents(url: metadata.output.audio.url, resolvingAgainstBaseURL: false)
        if components?.scheme == "http" { components?.scheme = "https" }
        guard components?.scheme == "https", let url = components?.url else { throw SpeechError.invalidResponse }
        let (audioData, audioResponse) = try await fetchAudio(URLRequest(url: url))
        try Task.checkCancellation()
        try validate(audioData, audioResponse)
        return audioData
    }

    private static func validate(_ data: Data, _ response: URLResponse) throws {
        guard !data.isEmpty, let response = response as? HTTPURLResponse,
              (200..<300).contains(response.statusCode) else { throw SpeechError.invalidResponse }
    }

    private struct ProviderAudioMetadata: Decodable {
        struct Output: Decodable {
            struct Audio: Decodable { let url: URL }
            let audio: Audio
        }
        let output: Output
    }

    private func startProviderPlayback(_ data: Data, request: SpeechRequest, cache: Bool) {
        do {
            let player = try makeProviderPlayer(data) { [weak self] success in
                guard let self, activeRequest?.id == request.id else { return }
                finishSpeech(success ? .idle : .failed)
            }
            guard activeRequest?.id == request.id else {
                player.stop()
                return
            }
            providerPlayer = player
            if playProviderAudio(player), cache { cacheAudio(data, duration: player.duration, request: request) }
        } catch {
            finishSpeech(.failed)
        }
    }

    @discardableResult
    private func playProviderAudio(_ player: any ProviderSpeechPlayer) -> Bool {
        let started = player.play()
        guard providerPlayer === player else { return false }
        guard started else {
            finishSpeech(.failed)
            return false
        }
        updateState(.speaking)
        return true
    }

    private func message(for request: SpeechRequest) -> ChatMessages? {
        guard let id = request.messageID, let context else { return nil }
        let descriptor = FetchDescriptor<ChatMessages>(predicate: #Predicate<ChatMessages> { $0.id == id })
        return try? context.fetch(descriptor).first
    }

    private func matchesModel(_ asset: AudioAsset, request: SpeechRequest) -> Bool {
        asset.modelName == request.model || (request.model == "qwen-tts" && asset.modelName == "Qwen-TTS")
    }

    private func cacheAudio(_ data: Data, duration: TimeInterval, request: SpeechRequest) {
        guard activeRequest?.id == request.id, let message = message(for: request) else { return }
        var assets = message.audioAssets ?? []
        guard !assets.contains(where: { matchesModel($0, request: request) }) else { return }
        let fileName = "\(request.model)_\(UUID().uuidString).m4a"
        assets.append(AudioAsset(data: data, fileName: fileName, fileType: "m4a", modelName: request.model, duration: duration))
        message.audioAssets = assets
    }

    private func handleSiriEvent(_ event: SiriSpeechDelegate.Event) {
        switch event {
        case .speaking:
            if synthesizer?.isPaused == false { updateState(.speaking) }
        case .paused:
            guard synthesizer?.isPaused == true else { return }
            siriAudioSession?.release()
            updateState(.idle)
        case .finished:
            finishSpeech(.idle)
        }
    }
}

@MainActor
private final class SiriSpeechDelegate: NSObject, AVSpeechSynthesizerDelegate {
    enum Event: Sendable { case speaking, paused, finished }
    private let onEvent: @MainActor (Event) -> Void

    init(onEvent: @escaping @MainActor (Event) -> Void) {
        self.onEvent = onEvent
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance) {
        publish(.speaking)
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didContinue utterance: AVSpeechUtterance) {
        publish(.speaking)
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didPause utterance: AVSpeechUtterance) {
        publish(.paused)
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        publish(.finished)
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        publish(.finished)
    }

    nonisolated private func publish(_ event: Event) {
        Task { @MainActor [weak self] in self?.onEvent(event) }
    }
}

@MainActor
protocol ProviderSpeechPlayer: AnyObject {
    var duration: TimeInterval { get }
    func play() -> Bool
    func pause()
    func stop()
}

@MainActor
private final class NativeProviderSpeechPlayer: NSObject, ProviderSpeechPlayer, AVAudioPlayerDelegate {
    private let player: AVAudioPlayer
    private let onFinish: @MainActor (Bool) -> Void
    private let audioSession: SpeechPlaybackAudioSession

    var duration: TimeInterval { player.duration }

    init(data: Data, localSpeech: Bool = false, onFinish: @escaping @MainActor (Bool) -> Void) throws {
        audioSession = localSpeech
            ? SpeechPlaybackAudioSession(category: .playback, options: [.interruptSpokenAudioAndMixWithOthers])
            : SpeechPlaybackAudioSession(category: .ambient)
        player = try AVAudioPlayer(data: data)
        self.onFinish = onFinish
        super.init()
        player.delegate = self
    }

    func sampleLevel() -> Double? {
        guard player.isPlaying, player.numberOfChannels > 0 else { return nil }
        player.isMeteringEnabled = true
        player.updateMeters()
        var power = 0.0
        for channel in 0..<player.numberOfChannels {
            let db = Double(player.averagePower(forChannel: channel))
            if db.isFinite && db > -160 { power += pow(10, min(0, db) / 10) }
        }
        return sqrt(power / Double(player.numberOfChannels))
    }

    func play() -> Bool {
        do {
            try audioSession.activate()
            if player.play() { return true }
        } catch {}
        audioSession.release()
        return false
    }

    func pause() {
        player.pause()
        audioSession.release()
    }

    func stop() {
        player.delegate = nil
        player.stop()
        audioSession.release()
    }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        onFinish(flag)
    }

    func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        onFinish(false)
    }
}

@MainActor
private final class SpeechPlaybackAudioSession {
    private static weak var current: SpeechPlaybackAudioSession?
    private let category: AVAudioSession.Category
    private let options: AVAudioSession.CategoryOptions

    init(category: AVAudioSession.Category, options: AVAudioSession.CategoryOptions = []) {
        self.category = category
        self.options = options
    }

    func activate() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(category, options: options)
        try session.setActive(true)
        Self.current = self
    }

    func release() {
        guard Self.current === self else { return }
        Self.current = nil
        let session = AVAudioSession.sharedInstance()
        guard session.category == category else { return }
        try? session.setActive(false, options: .notifyOthersOnDeactivation)
    }
}
