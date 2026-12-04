import Foundation
#if canImport(Speech) && canImport(AVFoundation)
@preconcurrency import Speech
@preconcurrency import AVFoundation
import CoreMedia

/// The single native Speech owner. File consumers share this implementation;
/// existing UI remains the owner of its microphone, AVAudioEngine and audio tap.
public struct HanlinAppleSpeechService: Sendable {
    public typealias ProgressHandler = @Sendable (HanlinAppleSpeechProgress) async -> Void
    public init() {}

    public func execute(_ request: HanlinSpeechOperationRequest, input: HanlinAppleResourceInput? = nil,
                        progress: ProgressHandler? = nil) async throws -> HanlinSpeechOperationResult {
        try await execute(request, input: input, progress: progress,
                          inputBudget: HanlinSpeechOperationRequest.defaultFileInputBudget)
    }

    public func execute(_ request: HanlinSpeechOperationRequest, input: HanlinAppleResourceInput? = nil,
                        progress: ProgressHandler? = nil,
                        inputBudget: HanlinAppleMediaInputBudget) async throws -> HanlinSpeechOperationResult {
        try Task.checkCancellation()
        try request.validate(externalAudioProvided: input != nil, inputBudget: inputBudget)
        var result = HanlinSpeechOperationResult(operation: request.operation)
        var acknowledgedMutation = false
        do {
            switch request.operation {
            case .authorizationStatus:
                result.engine = .legacy; result.authorizationStatus = Self.authorizationStatus()
            case .requestAuthorization:
                guard (Bundle.main.object(forInfoDictionaryKey: "NSSpeechRecognitionUsageDescription") as? String)?.isEmpty == false else {
                    throw HanlinAppleSpeechError.missingUsageDescription
                }
                let status = await withCheckedContinuation { continuation in
                    SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0) }
                }
                result.engine = .legacy; result.authorizationStatus = Self.authorizationStatus(status)
                acknowledgedMutation = true
            case .supportedLocales:
                result.engine = request.effectiveEngine
                switch request.effectiveEngine {
                case .legacy:
                    result.supportedLocales = SFSpeechRecognizer.supportedLocales().map(\.identifier).sorted()
                case .transcriber:
                    result.supportedLocales = await SpeechTranscriber.supportedLocales.map(\.identifier).sorted()
                    result.installedLocales = await SpeechTranscriber.installedLocales.map(\.identifier).sorted()
                    result.isAvailable = SpeechTranscriber.isAvailable
                case .dictation:
                    result.supportedLocales = await DictationTranscriber.supportedLocales.map(\.identifier).sorted()
                    result.installedLocales = await DictationTranscriber.installedLocales.map(\.identifier).sorted()
                case .detector: throw HanlinSpeechOperationRequest.invalid("detector_has_no_locale")
                }
            case .availability:
                result.engine = request.effectiveEngine
                result.requestedLocale = request.locale
                if request.effectiveEngine == .legacy {
                    let locale = Locale(identifier: request.locale ?? Locale.current.identifier)
                    let recognizer = SFSpeechRecognizer(locale: locale)
                    result.effectiveLocale = recognizer?.locale.identifier
                    result.isAvailable = recognizer?.isAvailable ?? false
                    result.supportsOnDeviceRecognition = recognizer?.supportsOnDeviceRecognition ?? false
                    result.authorizationStatus = Self.authorizationStatus()
                } else {
                    do {
                        let selected = try await Self.moduleSet(request, forAnalysis: false)
                        result.effectiveLocale = selected.locale
                        result.companionEngine = request.companionEngine
                        result.requiresCompanionTranscriber = request.effectiveEngine == .detector && selected.companion == nil
                        result.isAvailable = result.requiresCompanionTranscriber != true
                        result.assetStatus = Self.assetStatus(await AssetInventory.status(forModules: selected.nativeModules))
                    } catch HanlinAppleSpeechError.unsupportedLocale(_, _) {
                        result.isAvailable = false
                    } catch HanlinAppleSpeechError.unavailableEngine(_) {
                        result.isAvailable = false
                    }
                }
            case .reservedLocales:
                result.reservedLocales = await AssetInventory.reservedLocales.map(\.identifier).sorted()
                result.nativeMaximumReservedLocales = AssetInventory.maximumReservedLocales
            case .reserveLocale, .releaseLocale:
                let locale = Locale(identifier: request.locale!)
                result.requestedLocale = request.locale; result.effectiveLocale = locale.identifier
                if request.operation == .reserveLocale { result.changed = try await AssetInventory.reserve(locale: locale) }
                else { result.changed = await AssetInventory.release(reservedLocale: locale) }
                acknowledgedMutation = true
                result.reservedLocales = await AssetInventory.reservedLocales.map(\.identifier).sorted()
                result.nativeMaximumReservedLocales = AssetInventory.maximumReservedLocales
            case .assetStatus, .installAssets:
                let selected = try await Self.module(request)
                result.engine = request.effectiveEngine; result.requestedLocale = request.locale
                result.effectiveLocale = selected.locale
                if request.operation == .installAssets {
                    result.changed = try await Self.installAssets(for: selected.native, progress: progress)
                    acknowledgedMutation = true
                    result.warnings.append("Apple consolidates asset downloads and may retry an interrupted download later. Query asset_status for the current installation state.")
                }
                result.assetStatus = Self.assetStatus(await AssetInventory.status(forModules: [selected.native]))
                result.reservedLocales = await AssetInventory.reservedLocales.map(\.identifier).sorted()
                result.nativeMaximumReservedLocales = AssetInventory.maximumReservedLocales
            case .endModelRetention:
                await SpeechModels.endRetention()
                acknowledgedMutation = true
                result.warnings.append("The native request to end model retention completed. Actual memory reclamation remains managed by Apple.")
            case .streamFormat:
                result = try await Self.streamFormat(request)
            case .transcribePCM, .detectActivityPCM:
                // The request validation above rejects external files and
                // admits the entire finite PCM payload before native work.
                guard let format = request.pcmFormat, let chunks = request.chunks else {
                    throw HanlinSpeechOperationRequest.invalid("pcm_format_and_nonempty_chunks_required")
                }
                var streamRequest = request
                streamRequest.pcmFormat = nil; streamRequest.chunks = nil
                result = try await analyzePCMStream(streamRequest, format: format,
                    chunks: SpeechFinitePCMSequence(chunks), progress: progress)
            case .transcribeFile, .detectActivity:
                try Self.requireSupportedAnalyzerConfiguration(request)
                if request.effectiveEngine == .legacy {
                    guard SFSpeechRecognizer.authorizationStatus() == .authorized else {
                        throw HanlinAppleSpeechError.authorizationRequired(Self.authorizationStatus())
                    }
                }
                await progress?(.init(stage: "preparingAudio"))
                let resource = try Self.audioSnapshot(request, input: input, inputBudget: inputBudget)
                defer { resource.cleanup() }
                guard case .fileURL(let url) = resource.input else { throw HanlinAppleSpeechError.audioPreparationFailed }
                if request.effectiveEngine == .legacy {
                    result = try await Self.transcribeLegacy(request, audioURL: url, progress: progress)
                } else {
                    result = try await Self.analyze(request, audioURL: url, progress: progress)
                }
            }
        } catch {
            // A native mutation error can mean that state already changed. Keep
            // Apple's actual error rather than replacing it with a late cancel.
            // Analysis callbacks still normalize cancellation to CancellationError.
            if !request.operation.mayChangeSystemState { try Task.checkCancellation() }
            throw error
        }
        if acknowledgedMutation {
            await progress?(.init(stage: "operationAcknowledged"))
        } else { try Task.checkCancellation() }
        return result
    }

    /// Typed compatibility seam for the original voice-input UI. This method
    /// does not acquire the microphone or alter the caller's audio session.
    public static func nativeLegacyRecognizer(locale: Locale, requiresOnDeviceRecognition: Bool = false,
                                               requiresAvailability: Bool = true) throws -> SFSpeechRecognizer {
        guard let recognizer = SFSpeechRecognizer(locale: locale) else {
            throw HanlinAppleSpeechError.unsupportedLocale(locale.identifier, .legacy)
        }
        if requiresAvailability && !recognizer.isAvailable { throw HanlinAppleSpeechError.unavailableEngine(.legacy) }
        if requiresOnDeviceRecognition && !recognizer.supportsOnDeviceRecognition {
            throw HanlinAppleSpeechError.onDeviceRecognitionUnavailable(locale.identifier)
        }
        return recognizer
    }

    /// Existing UI request/buffer ownership and injected test starters are
    /// retained. File recognition uses the same native task entry point.
    public static func startNativeLegacyRecognition(
        recognizer: SFSpeechRecognizer, request: SFSpeechRecognitionRequest,
        resultHandler: @escaping @Sendable (SFSpeechRecognitionResult?, (any Error)?) -> Void
    ) -> SFSpeechRecognitionTask {
        recognizer.recognitionTask(with: request, resultHandler: resultHandler)
    }

    public static func authorizationStatus() -> String { authorizationStatus(SFSpeechRecognizer.authorizationStatus()) }
    static func authorizationStatus(_ status: SFSpeechRecognizerAuthorizationStatus) -> String {
        switch status {
        case .notDetermined: "notDetermined"
        case .denied: "denied"
        case .restricted: "restricted"
        case .authorized: "authorized"
        @unknown default: "unknown"
        }
    }

    /// Installed Speech SDK27 terminates the process when a detector-only
    /// analyzer allocates its worker. Reject before native construction; asset
    /// discovery alone is not evidence of standalone analysis support.
    static func requireSupportedAnalyzerConfiguration(_ request: HanlinSpeechOperationRequest) throws {
        if request.effectiveEngine == .detector {
            guard let companion = request.companionEngine, [.transcriber, .dictation].contains(companion),
                  let locale = request.locale, !locale.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw HanlinAppleSpeechError.detectorRequiresTranscriber
            }
        }
    }

    static func assetStatus(_ status: AssetInventory.Status) -> String {
        switch status {
        case .unsupported: "unsupported"
        case .downloading: "downloading"
        case .supported: "supported"
        case .installed: "installed"
        @unknown default: "unknown"
        }
    }

    private static func installAssets(for module: any SpeechModule, progress: ProgressHandler?) async throws -> Bool {
        try Task.checkCancellation()
        guard let installation = try await AssetInventory.assetInstallationRequest(supporting: [module]) else { return false }
        let reporter = Task {
            while !Task.isCancelled {
                let value = installation.progress
                await progress?(.init(stage: "installingAssets",
                    fractionCompleted: value.totalUnitCount > 0 ? value.fractionCompleted : nil,
                    completedUnitCount: value.completedUnitCount, totalUnitCount: value.totalUnitCount))
                do { try await Task.sleep(for: .milliseconds(200)) } catch { return }
            }
        }
        do {
            try await withTaskCancellationHandler {
                try await installation.downloadAndInstall()
                // Native successful return is the installation acknowledgment;
                // later cancellation cannot undo or erase that result.
            } onCancel: { installation.progress.cancel() }
            reporter.cancel(); await reporter.value
            let value = installation.progress
            await progress?(.init(stage: "assetsInstalled",
                fractionCompleted: value.totalUnitCount > 0 ? value.fractionCompleted : nil,
                completedUnitCount: value.completedUnitCount, totalUnitCount: value.totalUnitCount))
            return true
        } catch {
            reporter.cancel(); await reporter.value
            throw error
        }
    }

    /// The original preparation boundary, shared by execution and focused native
    /// input tests. It never constructs a recognizer/analyzer or touches assets.
    static func audioSnapshot(_ request: HanlinSpeechOperationRequest,
                              input: HanlinAppleResourceInput?,
                              inputBudget: HanlinAppleMediaInputBudget) throws -> HanlinAppleResourceSnapshot {
        var admission = try HanlinAppleMediaInputAdmission(budget: inputBudget)
        let original: HanlinAppleResourceInput
        if let input { original = input }
        else if let value = request.audioBase64 {
            original = .data(try HanlinSpeechOperationRequest.fileAudioData(value, admission: admission))
        }
        else { throw HanlinSpeechOperationRequest.invalid("invalid_audio_base64") }
        let kind: HanlinAppleMediaInputAdmission.SourceKind
        switch original { case .data: kind = .inline; case .fileURL: kind = .file }
        let resource = try HanlinAppleResourceAccess.fileSnapshot(original,
            maximumByteCount: try admission.maximumNextReadByteCount(for: kind),
            checkCancellation: { try Task.checkCancellation() })
        do {
            guard case .fileURL(let url) = resource.input else { throw HanlinAppleSpeechError.audioPreparationFailed }
            let file = try FileHandle(forReadingFrom: url)
            defer { try? file.close() }
            guard let count = Int(exactly: try file.seekToEnd()) else {
                throw HanlinMediaRequest.invalid("snapshot_byte_count_overflow")
            }
            try admission.recordByteCount(count, kind: kind)
            return resource
        } catch {
            resource.cleanup()
            throw error
        }
    }

    static func timeRange(_ value: CMTimeRange) -> HanlinAppleSpeechTimeRange? {
        let start = value.start.seconds, duration = value.duration.seconds
        guard value.isValid, start.isFinite, duration.isFinite, duration >= 0 else { return nil }
        return .init(startSeconds: start, durationSeconds: duration)
    }

    static func seconds(_ value: CMTime) -> Double? { value.isNumeric && value.seconds.isFinite ? value.seconds : nil }
}
#endif

public enum HanlinAppleSpeechError: Error, Equatable, Sendable, LocalizedError {
    case missingUsageDescription
    case authorizationRequired(String)
    case unsupportedLocale(String, HanlinSpeechEngine)
    case unavailableEngine(HanlinSpeechEngine)
    case onDeviceRecognitionUnavailable(String)
    case assetsRequired(String)
    case audioPreparationFailed
    case noFinalRecognitionResult
    case requiresOS27(String)
    case detectorRequiresTranscriber

    public var errorDescription: String? {
        switch self {
        case .missingUsageDescription: "NSSpeechRecognitionUsageDescription is required before requesting Apple's speech authorization."
        case .authorizationRequired(let status): "Legacy speech authorization is \(status). Request authorization explicitly before recognition."
        case .unsupportedLocale(let locale, let engine): "Speech locale \(locale) is not supported by the native \(engine.rawValue) engine."
        case .unavailableEngine(let engine): "The native \(engine.rawValue) speech engine is currently unavailable."
        case .onDeviceRecognitionUnavailable(let locale): "The installed legacy recognizer does not support on-device recognition for \(locale)."
        case .assetsRequired(let status): "Speech model assets are \(status). Use install_assets explicitly before analysis."
        case .audioPreparationFailed: "The authorized audio could not be prepared for native analysis."
        case .noFinalRecognitionResult: "Native speech recognition finished without a final result."
        case .requiresOS27(let option): "The \(option) option requires iOS 27 or macOS 27."
        case .detectorRequiresTranscriber: "The native SpeechDetector requires an explicit companion transcriber and locale; a detector-only analyzer cannot be constructed."
        }
    }
}
