import Foundation
import Synchronization
#if canImport(Translation) && (os(iOS) || os(macOS))
@preconcurrency import Translation
#endif

/// Shared public Apple translation implementation. Installed sessions are
/// created per invocation. UI sessions must be supplied by the existing host;
/// this package never creates a window or downloads models during discovery.
public struct HanlinAppleTranslationService: Sendable {
    public typealias ProgressHandler = @Sendable (HanlinAppleTranslationProgress) async -> Void
    public init() {}

    #if canImport(Translation) && (os(iOS) || os(macOS))
    @MainActor
    public func execute(_ request: HanlinTranslationRequest, session suppliedSession: TranslationSession? = nil,
                        progress: ProgressHandler? = nil) async throws -> HanlinTranslationResult {
        try Task.checkCancellation()
        try request.validate()
        if suppliedSession != nil && (!request.operation.usesSession || request.effectiveMode != .interactive) {
            throw HanlinAppleTranslationError.unexpectedSession
        }
        do {
            if !request.operation.usesSession {
                let availability = try Self.availability(preferredStrategy: request.preferredStrategy)
                var result = HanlinTranslationResult(operation: request.operation)
                if #available(iOS 26.4, macOS 26.4, *) {
                    result.preferredStrategy = Self.strategy(availability.preferredStrategy)
                }
                switch request.operation {
                case .supportedLanguages:
                    result.supportedLanguages = await availability.supportedLanguages.map { language in
                        HanlinAppleTranslationLanguage(identifier: language.minimalIdentifier,
                            localizedName: Locale.current.localizedString(forIdentifier: language.minimalIdentifier))
                    }.sorted { $0.identifier < $1.identifier }
                case .languagePairStatus:
                    let source = Locale.Language(identifier: request.sourceLanguage!)
                    let target = request.targetLanguage.map(Locale.Language.init(identifier:))
                    result.sourceLanguage = source.minimalIdentifier
                    result.targetLanguage = target?.minimalIdentifier
                    result.languageAvailability = Self.status(await availability.status(from: source, to: target))
                case .textLanguageStatus:
                    result.targetLanguage = request.targetLanguage.map { Locale.Language(identifier: $0).minimalIdentifier }
                    result.languageAvailability = Self.status(try await availability.status(for: request.text!,
                        to: request.targetLanguage.map(Locale.Language.init(identifier:))))
                default: throw HanlinTranslationRequest.invalid("unexpected_operation")
                }
                try Task.checkCancellation()
                return result
            }

            let session: TranslationSession
            if request.effectiveMode == .interactive {
                guard let suppliedSession, suppliedSession.canRequestDownloads else { throw HanlinAppleTranslationError.interactiveSessionRequired }
                try Self.validate(suppliedSession, for: request)
                session = suppliedSession
            } else {
                let source = Locale.Language(identifier: request.sourceLanguage!)
                let target = request.targetLanguage.map(Locale.Language.init(identifier:))
                if let preferred = request.preferredStrategy {
                    guard #available(iOS 26.4, macOS 26.4, *) else {
                        throw HanlinAppleTranslationError.requiresSystemVersion("preferredStrategy")
                    }
                    session = TranslationSession(installedSource: source, target: target,
                                                 preferredStrategy: Self.nativeStrategy(preferred))
                } else { session = TranslationSession(installedSource: source, target: target) }
            }
            let owner = HanlinTranslationCancellationOwner(session: session)
            return try await owner.withCancellation {
                try Task.checkCancellation()
                return try await Self.perform(request, session: session, owner: owner, progress: progress)
            }
        } catch {
            // Preparation may have installed persistent assets before failing.
            // Preserve the native mutation error unless native cancellation is
            // itself acknowledged. Pure translation still normalizes cancellation.
            if Task.isCancelled && (request.operation != .prepareLanguages || error is CancellationError || TranslationError.alreadyCancelled ~= error) {
                throw CancellationError()
            }
            throw Self.normalized(error)
        }
    }

    /// Used only by the existing SwiftUI host to obtain the system-supplied
    /// session. Configuration construction does not prompt or download anything.
    @MainActor
    public static func interactiveConfiguration(for request: HanlinTranslationRequest) throws -> TranslationSession.Configuration {
        try request.validate()
        guard request.operation.usesSession, request.effectiveMode == .interactive else {
            throw HanlinAppleTranslationError.unexpectedSession
        }
        let source = request.sourceLanguage.map(Locale.Language.init(identifier:))
        let target = request.targetLanguage.map(Locale.Language.init(identifier:))
        if let preferred = request.preferredStrategy {
            guard #available(iOS 26.4, macOS 26.4, *) else {
                throw HanlinAppleTranslationError.requiresSystemVersion("preferredStrategy")
            }
            return .init(source: source, target: target, preferredStrategy: nativeStrategy(preferred))
        }
        return .init(source: source, target: target)
    }

    @MainActor
    private static func perform(_ request: HanlinTranslationRequest, session: TranslationSession,
                                owner: HanlinTranslationCancellationOwner,
                                progress: ProgressHandler?) async throws -> HanlinTranslationResult {
        var result = HanlinTranslationResult(operation: request.operation)
        result.mode = request.effectiveMode
        result.sourceLanguage = session.sourceLanguage?.minimalIdentifier
        result.targetLanguage = session.targetLanguage?.minimalIdentifier
        result.canRequestDownloads = session.canRequestDownloads
        if #available(iOS 26.4, macOS 26.4, *) { result.preferredStrategy = strategy(session.preferredStrategy) }
        if result.preferredStrategy == .highFidelity {
            result.warnings.append("Apple may use low-latency translation when high-fidelity models are unavailable; the framework does not report the actual model used.")
        }
        if request.operation == .sessionReadiness {
            result.isReady = await session.isReady
            try Task.checkCancellation()
            return result
        }
        if request.operation == .prepareLanguages {
            guard session.canRequestDownloads else { throw HanlinAppleTranslationError.interactiveSessionRequired }
            await progress?(.init(stage: "preparingLanguages"))
            try Task.checkCancellation()
            try await session.prepareTranslation()
            // Apple's successful return acknowledges preparation. A later
            // cancellation cannot erase that outcome or undo installed models.
            result.isReady = await session.isReady
            await progress?(.init(stage: result.isReady == true ? "languagesReady" : "languagesNotReady"))
            if Task.isCancelled {
                result.warnings.append("Native language preparation completed before cancellation was observed. Query language-pair availability to reconcile installed assets.")
            }
            return result
        }
        let inputs: [HanlinAppleTranslationInput]
        if request.operation == .translateText {
            inputs = [.init(text: request.text!, clientIdentifier: request.clientIdentifier, spans: request.spans)]
        } else { inputs = request.items! }
        result.totalUnitCount = inputs.count
        result.completedUnitCount = 0
        await progress?(.init(stage: "translating", completedUnitCount: 0, totalUnitCount: inputs.count))
        try Task.checkCancellation()
        if request.operation == .translateText {
            let response: TranslationSession.Response
            if let spans = inputs[0].spans, !spans.isEmpty {
                guard #available(iOS 26.4, macOS 26.4, *) else {
                    throw HanlinAppleTranslationError.requiresSystemVersion("formatted translation")
                }
                response = try await session.translate(makeAttributedText(inputs[0]))
            } else { response = try await session.translate(inputs[0].text) }
            try Task.checkCancellation()
            let mapped = responseValue(response, input: inputs[0], index: 0)
            result.responses = [mapped]; result.completedUnitCount = 1
            await progress?(.init(stage: "translated", completedUnitCount: 1, totalUnitCount: 1, response: mapped))
        } else {
            // Native streaming batches may arrive out of order. A local index is
            // used as native correlation so duplicate caller IDs/text remain valid.
            // The caller's exact identifier is restored in each public response.
            let batch = try inputs.enumerated().map { index, input -> TranslationSession.Request in
                if let spans = input.spans, !spans.isEmpty {
                    guard #available(iOS 26.4, macOS 26.4, *) else {
                        throw HanlinAppleTranslationError.requiresSystemVersion("formatted translation")
                    }
                    return TranslationSession.Request(sourceText: try makeAttributedText(input), clientIdentifier: String(index))
                }
                return TranslationSession.Request(sourceText: input.text, clientIdentifier: String(index))
            }
            var values: [Int: HanlinAppleTranslationResponse] = [:]
            do {
                for try await response in session.translate(batch: batch) {
                    try Task.checkCancellation()
                    guard let identifier = response.clientIdentifier, let index = Int(identifier),
                          String(index) == identifier, inputs.indices.contains(index), values[index] == nil else {
                        throw HanlinAppleTranslationError.invalidNativeCorrelation
                    }
                    let mapped = responseValue(response, input: inputs[index], index: index)
                    values[index] = mapped
                    await progress?(.init(stage: "translated", completedUnitCount: values.count,
                                         totalUnitCount: inputs.count, response: mapped))
                    try Task.checkCancellation()
                }
                guard values.count == inputs.count else { throw HanlinAppleTranslationError.incompleteNativeBatch }
            } catch {
                if Task.isCancelled { throw CancellationError() }
                owner.cancel()
                guard !values.isEmpty else { throw error }
                result.completionStatus = "partial"
                result.failure = failureValue(error)
                result.warnings.append("The native batch ended before every item completed. Responses contain only completed native translations; retry missing requestIndex values explicitly.")
            }
            result.responses = values.keys.sorted().compactMap { values[$0] }
            result.completedUnitCount = result.responses.count
        }
        try Task.checkCancellation()
        result.isReady = await session.isReady
        try Task.checkCancellation()
        await progress?(.init(stage: result.completionStatus == "partial" ? "partial" : "finished",
                             completedUnitCount: result.completedUnitCount, totalUnitCount: result.totalUnitCount))
        try Task.checkCancellation()
        return result
    }

    @MainActor
    private static func validate(_ session: TranslationSession, for request: HanlinTranslationRequest) throws {
        for (key, requested, configured) in [
            ("sourceLanguage", request.sourceLanguage, session.sourceLanguage),
            ("targetLanguage", request.targetLanguage, session.targetLanguage)
        ] {
            if let requested,
               configured?.maximalIdentifier != Locale.Language(identifier: requested).maximalIdentifier {
                throw HanlinAppleTranslationError.sessionConfigurationMismatch(key)
            }
        }
        if let preferred = request.preferredStrategy {
            guard #available(iOS 26.4, macOS 26.4, *) else {
                throw HanlinAppleTranslationError.requiresSystemVersion("preferredStrategy")
            }
            guard strategy(session.preferredStrategy) == preferred else {
                throw HanlinAppleTranslationError.sessionConfigurationMismatch("preferredStrategy")
            }
        }
    }

    @MainActor
    private static func availability(preferredStrategy: HanlinTranslationStrategy?) throws -> LanguageAvailability {
        if let preferredStrategy {
            guard #available(iOS 26.4, macOS 26.4, *) else {
                throw HanlinAppleTranslationError.requiresSystemVersion("preferredStrategy")
            }
            return LanguageAvailability(preferredStrategy: nativeStrategy(preferredStrategy))
        }
        return LanguageAvailability()
    }
    private static func status(_ value: LanguageAvailability.Status) -> String {
        switch value { case .installed: "installed"; case .supported: "supported"; case .unsupported: "unsupported"; @unknown default: "unknown" }
    }
    @available(iOS 26.4, macOS 26.4, *)
    private static func nativeStrategy(_ value: HanlinTranslationStrategy) -> TranslationSession.Strategy {
        value == .highFidelity ? .highFidelity : .lowLatency
    }
    @available(iOS 26.4, macOS 26.4, *)
    private static func strategy(_ value: TranslationSession.Strategy) -> HanlinTranslationStrategy? {
        if value == .highFidelity { return .highFidelity }
        if value == .lowLatency { return .lowLatency }
        return nil
    }

    @available(iOS 26.4, macOS 26.4, *)
    public static func makeAttributedText(_ input: HanlinAppleTranslationInput) throws -> AttributedString {
        try input.validate()
        var result = AttributedString(input.text)
        for span in input.spans ?? [] {
            let textRange = try span.range(in: input.text)
            guard let start = AttributedString.Index(textRange.lowerBound, within: result),
                  let end = AttributedString.Index(textRange.upperBound, within: result) else {
                throw HanlinTranslationRequest.invalid("unrepresentable_attributed_range")
            }
            let range = start..<end
            if let intents = span.inlineIntents {
                let added = intents.reduce(into: InlinePresentationIntent()) { $0.formUnion(nativeIntent($1)) }
                for run in Array(result[range].runs) {
                    result[run.range].inlinePresentationIntent = (run.inlinePresentationIntent ?? []).union(added)
                }
            }
            if let link = span.link { result[range].link = URL(string: link)! }
            if let skip = span.skipsTranslation { result[range][AttributeScopes.TranslationAttributes.SkipTranslationAttribute.self] = skip }
        }
        return result
    }

    @available(iOS 26.4, macOS 26.4, *)
    public static func spanValues(_ text: AttributedString) -> [HanlinAppleTranslationSpan] {
        var offset = 0
        var spans: [HanlinAppleTranslationSpan] = []
        for run in text.runs {
            let runText = String(text[run.range].characters)
            let length = runText.utf16.count
            let intents = run.inlinePresentationIntent.map { value in
                HanlinTranslationInlineIntent.allCases.filter { value.contains(nativeIntent($0)) }
            }
            let link = run.link?.absoluteString
            let skip = run[AttributeScopes.TranslationAttributes.SkipTranslationAttribute.self]
            if length > 0 && (intents != nil || link != nil || skip != nil) {
                spans.append(.init(utf16Location: offset, utf16Length: length, inlineIntents: intents,
                                   link: link, skipsTranslation: skip))
            }
            offset += length
        }
        return spans
    }

    private static func nativeIntent(_ value: HanlinTranslationInlineIntent) -> InlinePresentationIntent {
        switch value {
        case .emphasized: .emphasized; case .stronglyEmphasized: .stronglyEmphasized
        case .code: .code; case .strikethrough: .strikethrough
        case .softBreak: .softBreak; case .lineBreak: .lineBreak
        case .inlineHTML: .inlineHTML; case .blockHTML: .blockHTML
        }
    }

    static func responseValue(_ response: TranslationSession.Response, input: HanlinAppleTranslationInput,
                              index: Int) -> HanlinAppleTranslationResponse {
        var source: [HanlinAppleTranslationSpan] = [], target: [HanlinAppleTranslationSpan] = []
        if #available(iOS 26.4, macOS 26.4, *) {
            source = response.attributedSourceText.map(spanValues) ?? []
            target = response.attributedTargetText.map(spanValues) ?? []
        }
        return .init(requestIndex: index, clientIdentifier: input.clientIdentifier,
                     sourceLanguage: response.sourceLanguage.minimalIdentifier, targetLanguage: response.targetLanguage.minimalIdentifier,
                     sourceText: response.sourceText, targetText: response.targetText, sourceSpans: source, targetSpans: target)
    }

    private static func normalized(_ error: any Error) -> any Error {
        if error is CancellationError || error is HanlinAppleTranslationError || error is HanlinAppleDeviceServiceError { return error }
        let known: [(TranslationError, String)] = [
            (.unsupportedSourceLanguage, "unsupported_source_language"),
            (.unsupportedTargetLanguage, "unsupported_target_language"),
            (.unsupportedLanguagePairing, "unsupported_language_pairing"),
            (.unableToIdentifyLanguage, "unable_to_identify_language"),
            (.nothingToTranslate, "nothing_to_translate"),
            (.alreadyCancelled, "native_session_already_cancelled"),
            (.notInstalled, "language_assets_not_installed"), (.internalError, "native_internal_error")
        ]
        for (match, code) in known where match ~= error {
            return HanlinAppleTranslationError.nativeFailure(code: code, description: error.localizedDescription)
        }
        let value = error as NSError
        return HanlinAppleTranslationError.nativeFailure(code: "native_\(value.domain)_\(value.code)", description: value.localizedDescription)
    }
    private static func failureValue(_ error: any Error) -> HanlinAppleTranslationFailure {
        let value = normalized(error)
        if let typed = value as? HanlinAppleTranslationError, case .nativeFailure(let code, let description) = typed {
            return .init(code: code, description: description)
        }
        return .init(code: "native_batch_incomplete", description: value.localizedDescription)
    }
    #else
    public func execute(_ request: HanlinTranslationRequest, progress: ProgressHandler? = nil) async throws -> HanlinTranslationResult {
        try Task.checkCancellation(); try request.validate()
        throw HanlinAppleTranslationError.frameworkUnavailable
    }
    #endif
}

#if canImport(Translation) && (os(iOS) || os(macOS))
/// Owns the native cancellation hop for one invocation. A supplied UI session
/// must not be used by an unobserved task after execute() has returned.
@MainActor
final class HanlinTranslationCancellationOwner {
    nonisolated private let cancellation =
        Mutex<(finished: Bool, task: Task<Void, Never>?)>((false, nil))
    private let cancelNative: @MainActor @Sendable () -> Void
    private var cancelled = false

    init(session: TranslationSession) { cancelNative = { session.cancel() } }
    init(cancelNative: @escaping @MainActor @Sendable () -> Void) {
        self.cancelNative = cancelNative
    }

    func withCancellation<Value: Sendable>(
        _ operation: @MainActor () async throws -> Value
    ) async rethrows -> Value {
        do {
            let value = try await withTaskCancellationHandler {
                try await operation()
            } onCancel: {
                requestCancellation()
            }
            await finish()
            return value
        } catch {
            await finish()
            throw error
        }
    }

    /// Closing admission and publishing the one task share the same lock.
    /// The handler records the hop; native cancellation runs on MainActor.
    @discardableResult
    nonisolated func requestCancellation() -> Bool {
        cancellation.withLock { state in
            guard !state.finished, state.task == nil else { return false }
            state.task = Task { @MainActor [self] in cancel() }
            return true
        }
    }

    private func finish() async {
        let task = cancellation.withLock { state in
            state.finished = true
            return state.task
        }
        await task?.value
        cancellation.withLock { $0.task = nil }
    }

    func cancel() {
        guard !cancelled else { return }
        cancelled = true
        cancelNative()
    }
}
#endif
