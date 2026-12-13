import Foundation
#if canImport(CoreHaptics) && !os(watchOS)
import CoreHaptics
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif
#endif

extension HanlinAppleSystemService {
    /// Passive hardware discovery. No engine/player, audio session, permission
    /// request, native start or feedback occurs in this operation.
    public static func hapticsCapabilities() throws -> HanlinAppleHapticsCapabilities {
        #if canImport(CoreHaptics) && !os(watchOS)
        let hardware = CHHapticEngine.capabilitiesForHardware()
        let types: [(HanlinAppleHapticEventType, CHHapticEvent.EventType)] = [
            (.transient, .hapticTransient), (.continuous, .hapticContinuous)
        ]
        let parameters: [(String, CHHapticEvent.ParameterID)] = [
            ("intensity", .hapticIntensity), ("sharpness", .hapticSharpness)
        ]
        var values: [HanlinAppleHapticParameterCapability] = []
        for (type, nativeType) in types {
            for (name, parameter) in parameters {
                do {
                    let attributes = try hardware.attributes(forEventParameter: parameter, eventType: nativeType)
                    values.append(.init(eventType: type, parameter: name,
                        range: .init(minimum: attributes.minValue, maximum: attributes.maxValue,
                                     defaultValue: attributes.defaultValue), error: nil))
                } catch {
                    values.append(.init(eventType: type, parameter: name, range: nil,
                                        error: .init(error)))
                }
            }
        }
        return .init(observedAt: Date(), supportsHaptics: hardware.supportsHaptics,
                     supportsAudio: hardware.supportsAudio, parameters: values)
        #else
        throw HanlinAppleHapticsError.unsupportedByPlatform
        #endif
    }

    /// One explicit, finite playback on the original native engine. checkCurrent
    /// is an optional trusted host lifetime check, never a serialized permission.
    /// All effects retain a receipt, including failed or cancelled submissions.
    @MainActor
    public static func playHapticPattern(
        _ request: HanlinAppleHapticPatternRequest,
        budget: HanlinAppleHapticsBudget = .standard,
        checkCurrent: @escaping @MainActor @Sendable () throws -> Void = {}
    ) async throws -> HanlinAppleHapticsPlayResult {
        try request.validate(budget: budget)
        try Task.checkCancellation()
        try checkCurrent()
        #if canImport(CoreHaptics) && !os(watchOS)
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else {
            throw HanlinAppleHapticsError.unsupportedByHardware
        }
        try requireHapticsForeground()
        let pattern = try hapticPattern(request, budget: budget)
        let call = HapticsPlaybackCall(request: request, pattern: pattern, checkCurrent: checkCurrent)
        return await call.run()
        #else
        throw HanlinAppleHapticsError.unsupportedByPlatform
        #endif
    }

    #if canImport(CoreHaptics) && !os(watchOS)
    /// The same real native pattern constructor used by playback and native
    /// export tests. It never creates an engine or starts hardware.
    static func hapticPattern(_ request: HanlinAppleHapticPatternRequest,
                              budget: HanlinAppleHapticsBudget = .standard) throws -> CHHapticPattern {
        try request.validate(budget: budget)
        let events = request.events.map { value -> CHHapticEvent in
            let parameters = [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: value.intensity),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: value.sharpness)
            ]
            switch value.type {
            case .transient:
                return CHHapticEvent(eventType: .hapticTransient, parameters: parameters,
                                     relativeTime: value.relativeTimeSeconds)
            case .continuous:
                // validate above established the finite, nonzero duration.
                return CHHapticEvent(eventType: .hapticContinuous, parameters: parameters,
                    relativeTime: value.relativeTimeSeconds, duration: value.durationSeconds ?? 0)
            }
        }
        return try CHHapticPattern(events: events, parameters: [])
    }

    @MainActor
    fileprivate static func requireHapticsForeground() throws {
        #if canImport(UIKit)
        guard UIApplication.shared.applicationState == .active else {
            throw HanlinAppleHapticsError.foregroundRequired
        }
        #elseif canImport(AppKit)
        guard NSApp?.isActive == true else {
            throw HanlinAppleHapticsError.foregroundRequired
        }
        #else
        throw HanlinAppleHapticsError.unsupportedByPlatform
        #endif
    }
    #endif
}

/// Late Host admission is an annotation on the immutable native receipt.
/// It cannot replace the first native/cancellation/deadline/foreground cause.
extension HanlinAppleHapticsPlayResult {
    @MainActor
    func checkingCurrentHapticsContext(_ checkCurrent: @MainActor () throws -> Void) -> Self {
        do {
            try checkCurrent()
            return self
        } catch {
            return .init(outcome: outcome, submission: submission,
                nativeCompletionReceived: nativeCompletionReceived,
                eventCount: eventCount, durationSeconds: durationSeconds,
                acceptedAt: acceptedAt, finishedAt: finishedAt,
                stoppedReasonRawValue: stoppedReasonRawValue,
                error: self.error, contextError: .init(error),
                playerCancellationError: playerCancellationError,
                engineStopOutcome: engineStopOutcome, engineStopError: engineStopError)
        }
    }
}

#if canImport(CoreHaptics) && !os(watchOS)
/// A single invocation owns these native objects. The actor serializes the
/// native completion, cancellation, deadline and foreground callbacks. There is
/// no service registry, reset replay, second engine or AVAudioSession mutation.
@MainActor
private final class HapticsPlaybackCall {
    private enum Phase { case idle, starting, playing, finishing, finished }
    private struct Terminal {
        let outcome: HanlinAppleHapticsOutcome
        let error: HanlinAppleHapticsFailure?
        let stoppedReason: Int?
    }

    private let request: HanlinAppleHapticPatternRequest
    private let pattern: CHHapticPattern
    private let checkCurrent: @MainActor @Sendable () throws -> Void
    private var phase = Phase.idle
    private var terminal: Terminal?
    private var engine: CHHapticEngine?
    private var player: (any CHHapticAdvancedPatternPlayer)?
    private var engineStartResolved = true
    private var submission = HanlinAppleHapticsSubmission.notSubmitted
    private var acceptedAt: Date?
    private var nativeCompletionReceived = false
    private var playerCancellationError: HanlinAppleHapticsFailure?
    private var continuation: CheckedContinuation<HanlinAppleHapticsPlayResult, Never>?
    private var deadline: Task<Void, Never>?
    private var observers: [any NSObjectProtocol] = []
    private var finalizationStarted = false

    init(request: HanlinAppleHapticPatternRequest, pattern: CHHapticPattern,
         checkCurrent: @escaping @MainActor @Sendable () throws -> Void) {
        self.request = request
        self.pattern = pattern
        self.checkCurrent = checkCurrent
    }

    func run() async -> HanlinAppleHapticsPlayResult {
        await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                self.continuation = continuation
                if Task.isCancelled {
                    requestFinish(.cancelled)
                } else {
                    begin()
                }
            }
        } onCancel: {
            // Core Haptics callbacks and Swift cancellation may arrive off actor.
            Task { @MainActor [weak self] in self?.requestFinish(.cancelled) }
        }
    }

    private func begin() {
        do {
            try checkCurrent()
            try HanlinAppleSystemService.requireHapticsForeground()
            let engine = try CHHapticEngine()
            self.engine = engine
            engine.playsHapticsOnly = true
            engine.isAutoShutdownEnabled = false
            engine.resetHandler = { [weak self] in
                Task { @MainActor in self?.requestFinish(.engineReset) }
            }
            engine.stoppedHandler = { [weak self] reason in
                let raw = reason.rawValue
                Task { @MainActor in self?.requestFinish(.interrupted, stoppedReason: raw) }
            }
            let player = try engine.makeAdvancedPlayer(with: pattern)
            self.player = player
            player.loopEnabled = false
            // This is installed BEFORE start. notifyWhenPlayersFinished would
            // report immediate completion before a player is active.
            player.completionHandler = { [weak self] error in
                let failure = error.map(HanlinAppleHapticsFailure.init)
                Task { @MainActor in
                    guard let self else { return }
                    self.nativeCompletionReceived = true
                    self.requestFinish(failure == nil ? .completed : .failed, error: failure)
                }
            }
            observeForeground()
            deadline = Task { [weak self, timeout = request.timeoutSeconds] in
                do { try await Task.sleep(for: .seconds(timeout)) }
                catch { return }
                self?.requestFinish(.timedOut)
            }
            phase = .starting
            engineStartResolved = false
            // The documented native start callback is guaranteed on success or
            // error. Cancellation during start waits for it, then joins stop;
            // stop cannot race a still-pending start into later playback.
            engine.start { [weak self] error in
                let failure = error.map(HanlinAppleHapticsFailure.init)
                Task { @MainActor in self?.engineDidStart(error: failure) }
            }
        } catch {
            requestFinish(.failed, error: .init(error))
        }
    }

    private func engineDidStart(error: HanlinAppleHapticsFailure?) {
        guard phase == .starting else { return }
        engineStartResolved = true
        if terminal != nil { finishNativeObjects(); return }
        if let error { requestFinish(.failed, error: error); return }
        do {
            try checkCurrent()
            try HanlinAppleSystemService.requireHapticsForeground()
            guard let player else {
                requestFinish(.failed, error: .init(HanlinAppleHapticsError.invalidRequest("missing_native_player")))
                return
            }
            submission = .attempted
            try player.start(atTime: CHHapticTimeImmediate)
            submission = .accepted
            acceptedAt = Date()
            phase = .playing
        } catch {
            requestFinish(.failed, error: .init(error))
        }
    }

    private func requestFinish(_ outcome: HanlinAppleHapticsOutcome,
                               error: HanlinAppleHapticsFailure? = nil, stoppedReason: Int? = nil) {
        guard phase != .finished, phase != .finishing, terminal == nil else { return }
        terminal = .init(outcome: outcome, error: error, stoppedReason: stoppedReason)
        // The first terminal cause wins; later callbacks never trigger a replay.
        guard engineStartResolved else { return }
        finishNativeObjects()
    }

    private func finishNativeObjects() {
        guard phase != .finishing, phase != .finished, terminal != nil else { return }
        phase = .finishing
        deadline?.cancel()
        for observer in observers { NotificationCenter.default.removeObserver(observer) }
        observers.removeAll()
        // Detach callbacks before cancelling; cleanup responses cannot replace
        // the already recorded native completion or cancellation reason.
        player?.completionHandler = { _ in }
        engine?.resetHandler = {}
        engine?.stoppedHandler = { _ in }
        if submission != .notSubmitted {
            do { try player?.cancel() }
            catch { playerCancellationError = .init(error) }
        }
        guard let engine else {
            finalize(stopOutcome: .notRequired, error: nil)
            return
        }
        engine.stop { [weak self] error in
            let failure = error.map(HanlinAppleHapticsFailure.init)
            Task { @MainActor in
                self?.finalize(stopOutcome: failure == nil ? .completed : .failed, error: failure)
            }
        }
    }

    private func finalize(stopOutcome: HanlinAppleHapticsEngineStopOutcome,
                          error stopError: HanlinAppleHapticsFailure?) {
        guard phase == .finishing, !finalizationStarted else { return }
        finalizationStarted = true
        let deadline = self.deadline
        // Join our cancelled deadline before returning. The deadline itself
        // calls requestFinish synchronously and exits, so there is no cycle.
        Task { [self] in
            if let deadline { await deadline.value }
            guard let terminal, let continuation else { return }
            let result = HanlinAppleHapticsPlayResult(
                outcome: terminal.outcome, submission: submission,
                nativeCompletionReceived: nativeCompletionReceived,
                eventCount: request.events.count, durationSeconds: pattern.duration,
                acceptedAt: acceptedAt, finishedAt: Date(), stoppedReasonRawValue: terminal.stoppedReason,
                error: terminal.error, contextError: nil,
                playerCancellationError: playerCancellationError,
                engineStopOutcome: stopOutcome, engineStopError: stopError)
            let checkedResult = result.checkingCurrentHapticsContext(checkCurrent)
            self.continuation = nil
            self.deadline = nil
            player = nil
            engine = nil
            phase = .finished
            continuation.resume(returning: checkedResult)
        }
    }

    private func observeForeground() {
        #if canImport(UIKit)
        let name = UIApplication.willResignActiveNotification
        #elseif canImport(AppKit)
        let name = NSApplication.didResignActiveNotification
        #else
        return
        #endif
        #if canImport(UIKit) || canImport(AppKit)
        observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) {
            [weak self] _ in
            Task { @MainActor in
                self?.requestFinish(.contextInvalidated, error: .init(HanlinAppleHapticsError.foregroundRequired))
            }
        })
        #endif
    }
}
#endif
