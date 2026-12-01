import Foundation
#if canImport(Speech) && canImport(AVFoundation)
@preconcurrency import Speech
@preconcurrency import AVFoundation
import CoreMedia

extension HanlinAppleSpeechService {
    enum AnalyzerModule: Sendable {
        case transcriber(SpeechTranscriber, String)
        case dictation(DictationTranscriber, String)
        case detector(SpeechDetector)
        var locale: String? {
            switch self { case .transcriber(_, let locale), .dictation(_, let locale): locale; case .detector: nil }
        }
        var native: any SpeechModule {
            switch self { case .transcriber(let module, _): module; case .dictation(let module, _): module; case .detector(let module): module }
        }
        func collect(progress: ProgressHandler?) async throws -> AnalyzerOutput {
            switch self {
            case .transcriber(let module, _):
                let segments = try await HanlinAppleSpeechService.collectTranscriptions(module.results, progress: progress) {
                    .init(text: String($0.text.characters), isFinal: $0.isFinal,
                        audioRange: HanlinAppleSpeechService.timeRange($0.range),
                        finalizationTimeSeconds: HanlinAppleSpeechService.seconds($0.resultsFinalizationTime),
                        words: HanlinAppleSpeechService.words($0.text),
                        alternatives: $0.alternatives.map { .init(text: String($0.characters), words: HanlinAppleSpeechService.words($0)) })
                }
                return .init(segments: segments, activity: [])
            case .dictation(let module, _):
                let segments = try await HanlinAppleSpeechService.collectTranscriptions(module.results, progress: progress) {
                    .init(text: String($0.text.characters), isFinal: $0.isFinal,
                        audioRange: HanlinAppleSpeechService.timeRange($0.range),
                        finalizationTimeSeconds: HanlinAppleSpeechService.seconds($0.resultsFinalizationTime),
                        words: HanlinAppleSpeechService.words($0.text),
                        alternatives: $0.alternatives.map { .init(text: String($0.characters), words: HanlinAppleSpeechService.words($0)) })
                }
                return .init(segments: segments, activity: [])
            case .detector(let module):
                var activity: [HanlinAppleSpeechActivity] = []
                for try await value in module.results {
                    try Task.checkCancellation()
                    let row = HanlinAppleSpeechActivity(audioRange: HanlinAppleSpeechService.timeRange(value.range),
                        isFinal: value.isFinal, speechDetected: value.speechDetected)
                    await progress?(.init(stage: "detectingSpeech", activity: row))
                    if row.isFinal { activity.append(row) }
                }
                return .init(segments: [], activity: activity)
            }
        }
    }

    struct AnalyzerOutput: Sendable {
        let segments: [HanlinAppleSpeechTranscriptSegment]
        let activity: [HanlinAppleSpeechActivity]
    }

    static func module(_ request: HanlinSpeechOperationRequest) async throws -> AnalyzerModule {
        try Task.checkCancellation()
        let requested = Locale(identifier: request.locale ?? Locale.current.identifier)
        switch request.effectiveEngine {
        case .legacy: throw HanlinSpeechOperationRequest.invalid("legacy_does_not_use_speech_analyzer")
        case .transcriber:
            guard SpeechTranscriber.isAvailable else { throw HanlinAppleSpeechError.unavailableEngine(.transcriber) }
            guard let locale = await SpeechTranscriber.supportedLocale(equivalentTo: requested) else {
                throw HanlinAppleSpeechError.unsupportedLocale(requested.identifier, .transcriber)
            }
            let transcription: Set<SpeechTranscriber.TranscriptionOption> = try Set((request.transcriptionOptions ?? []).map {
                guard $0 == .etiquetteReplacements else { throw HanlinSpeechOperationRequest.invalid("option_not_supported_by_transcriber") }
                return .etiquetteReplacements
            })
            let reporting: Set<SpeechTranscriber.ReportingOption> = try Set((request.reportingOptions ?? [.volatileResults, .alternativeTranscriptions]).map {
                switch $0 {
                case .volatileResults: return .volatileResults
                case .alternativeTranscriptions: return .alternativeTranscriptions
                case .fastResults: return .fastResults
                case .frequentFinalization: throw HanlinSpeechOperationRequest.invalid("option_not_supported_by_transcriber")
                }
            })
            let attributes: Set<SpeechTranscriber.ResultAttributeOption> = Set((request.attributeOptions ?? [.audioTimeRange, .transcriptionConfidence]).map {
                switch $0 { case .audioTimeRange: .audioTimeRange; case .transcriptionConfidence: .transcriptionConfidence }
            })
            return .transcriber(SpeechTranscriber(locale: locale, transcriptionOptions: transcription,
                reportingOptions: reporting, attributeOptions: attributes), locale.identifier)
        case .dictation:
            guard let locale = await DictationTranscriber.supportedLocale(equivalentTo: requested) else {
                throw HanlinAppleSpeechError.unsupportedLocale(requested.identifier, .dictation)
            }
            let transcription: Set<DictationTranscriber.TranscriptionOption> = Set((request.transcriptionOptions ?? [.punctuation]).map {
                switch $0 { case .punctuation: .punctuation; case .emoji: .emoji; case .etiquetteReplacements: .etiquetteReplacements }
            })
            let reporting: Set<DictationTranscriber.ReportingOption> = try Set((request.reportingOptions ?? [.volatileResults, .alternativeTranscriptions]).map {
                switch $0 {
                case .volatileResults: return .volatileResults
                case .alternativeTranscriptions: return .alternativeTranscriptions
                case .frequentFinalization: return .frequentFinalization
                case .fastResults: throw HanlinSpeechOperationRequest.invalid("option_not_supported_by_dictation")
                }
            })
            let attributes: Set<DictationTranscriber.ResultAttributeOption> = Set((request.attributeOptions ?? [.audioTimeRange, .transcriptionConfidence]).map {
                switch $0 { case .audioTimeRange: .audioTimeRange; case .transcriptionConfidence: .transcriptionConfidence }
            })
            let hints: Set<DictationTranscriber.ContentHint> = Set((request.contentHints ?? []).map {
                switch $0 { case .shortForm: .shortForm; case .farField: .farField; case .atypicalSpeech: .atypicalSpeech }
            })
            return .dictation(DictationTranscriber(locale: locale, contentHints: hints, transcriptionOptions: transcription,
                reportingOptions: reporting, attributeOptions: attributes), locale.identifier)
        case .detector:
            let sensitivity: SpeechDetector.SensitivityLevel
            switch request.sensitivity ?? .medium { case .low: sensitivity = .low; case .medium: sensitivity = .medium; case .high: sensitivity = .high }
            return .detector(SpeechDetector(detectionOptions: .init(sensitivityLevel: sensitivity), reportResults: true))
        }
    }

    static func analyze(_ request: HanlinSpeechOperationRequest, audioURL: URL,
                        progress: ProgressHandler?) async throws -> HanlinSpeechOperationResult {
        let selected = try await module(request)
        let status = await AssetInventory.status(forModules: [selected.native])
        guard status == .installed else { throw HanlinAppleSpeechError.assetsRequired(assetStatus(status)) }
        let analyzer = SpeechAnalyzer(modules: [selected.native], options: try analyzerOptions(request))
        let context = AnalysisContext()
        if let strings = request.contextualStrings { context.contextualStrings[.general] = strings }
        try await analyzer.setContext(context)
        let asset = AVURLAsset(url: audioURL)
        let duration = try await asset.load(.duration)
        var result = HanlinSpeechOperationResult(operation: request.operation)
        result.engine = request.effectiveEngine; result.requestedLocale = request.locale
        result.effectiveLocale = selected.locale; result.assetStatus = assetStatus(status)
        result.audioDurationSeconds = seconds(duration)
        result.requiresOnDeviceRecognition = true
        return try await withTaskCancellationHandler {
            async let collected = selected.collect(progress: progress)
            do {
                await progress?(.init(stage: "analyzing"))
                let end: CMTime?
                if #available(iOS 27.0, macOS 27.0, *) {
                    let provider: AssetInputSequenceProvider
                    if let trackID = request.audioTrackID {
                        let tracks = try await asset.loadTracks(withMediaType: .audio)
                        guard let track = tracks.first(where: { $0.trackID == trackID }) else {
                            throw HanlinSpeechOperationRequest.invalid("audio_track_not_found")
                        }
                        provider = try await AssetInputSequenceProvider.provider(from: asset, track: track,
                            compatibleWith: [selected.native], priority: taskPriority(request.priority))
                    } else {
                        provider = try await AssetInputSequenceProvider.provider(from: asset,
                            compatibleWith: [selected.native], priority: taskPriority(request.priority))
                    }
                    end = try await analyzer.analyzeSequence(provider.analyzerInputs)
                } else {
                    guard request.audioTrackID == nil else { throw HanlinAppleSpeechError.requiresOS27("audioTrackID") }
                    let file = try AVAudioFile(forReading: audioURL)
                    end = try await analyzer.analyzeSequence(from: file)
                }
                guard let end else { throw HanlinSpeechOperationRequest.invalid("audio_contains_no_samples") }
                try await analyzer.finalizeAndFinish(through: end)
                let output = try await collected
                try Task.checkCancellation()
                result.segments = output.segments; result.activity = output.activity
                if request.operation == .transcribeFile {
                    // Native attributed segments already contain their own
                    // language-specific whitespace and punctuation.
                    result.text = output.segments.map(\.text).joined()
                }
                await progress?(.init(stage: "finished", fractionCompleted: 1))
                return result
            } catch {
                await analyzer.cancelAndFinishNow()
                _ = try? await collected
                throw error
            }
        } onCancel: {
            Task { await analyzer.cancelAndFinishNow() }
        }
    }

    private static func analyzerOptions(_ request: HanlinSpeechOperationRequest) throws -> SpeechAnalyzer.Options {
        let retention: SpeechAnalyzer.Options.ModelRetention
        switch request.modelRetention ?? .whileInUse {
        case .whileInUse: retention = .whileInUse
        case .lingering: retention = .lingering
        case .processLifetime: retention = .processLifetime
        }
        if #available(iOS 27.0, macOS 27.0, *) {
            return .init(priority: taskPriority(request.priority), modelRetention: retention,
                         ignoresResourceLimits: request.ignoresResourceLimits ?? false)
        }
        guard request.ignoresResourceLimits == nil || request.ignoresResourceLimits == false else {
            throw HanlinAppleSpeechError.requiresOS27("ignoresResourceLimits")
        }
        return .init(priority: taskPriority(request.priority), modelRetention: retention)
    }

    private static func taskPriority(_ requested: HanlinSpeechPriority?) -> TaskPriority {
        switch requested ?? .userInitiated { case .background: .background; case .utility: .utility; case .userInitiated: .userInitiated }
    }

    private static func collectTranscriptions<S: AsyncSequence & Sendable>(
        _ sequence: S, progress: ProgressHandler?,
        transform: @Sendable (S.Element) -> HanlinAppleSpeechTranscriptSegment
    ) async throws -> [HanlinAppleSpeechTranscriptSegment] where S.Element: Sendable {
        var final: [HanlinAppleSpeechTranscriptSegment] = []
        for try await item in sequence {
            try Task.checkCancellation()
            let value = transform(item)
            await progress?(.init(stage: "transcribing", transcript: value))
            // A volatile result revises its time range. Only native final
            // segments enter the final transcript, avoiding duplicated words.
            if value.isFinal { final.append(value) }
        }
        return final
    }

    /// Speech's native attributed runs, including whitespace, are retained.
    /// A run need not correspond to a single dictionary word.
    static func words(_ text: AttributedString) -> [HanlinAppleSpeechWord] {
        var location = 0
        return text.runs.map { run in
            let value = String(text[run.range].characters)
            let length = value.utf16.count
            let result = HanlinAppleSpeechWord(text: value, utf16Location: location, utf16Length: length,
                confidence: run[AttributeScopes.SpeechAttributes.ConfidenceAttribute.self],
                audioRange: run[AttributeScopes.SpeechAttributes.TimeRangeAttribute.self].flatMap(timeRange),
                alternatives: [])
            location += length
            return result
        }
    }
}
#endif
