import AISDKProvider
import Foundation
import HanlinPlatformContracts
import SwiftAISDK

/// A failed durable observer is not a retryable provider error, regardless of its underlying type.
// The original SDK may describe this error in diagnostics. The witness alone retains
// the underlying store/admission cause; do not expose that cause through this marker.
private struct HanlinModelAttemptObservationError: Error {}

actor HanlinModelAttemptSequence {
    private var sequence: UInt64 = 0
    func next() -> UInt64 { sequence += 1; return sequence }
}

/// One witness per candidate in one original run. It observes original SDK retries, not a retry loop.
actor HanlinProviderAcquisitionWitness {
    let candidateID = UUID()
    private let selection: HanlinModelAttemptEvent.Selection
    private let providerKind: String
    private let modelID: String
    private let sequence: HanlinModelAttemptSequence
    private let observer: HanlinAISDKModelAttemptObserver?
    private let emit: @Sendable (HanlinModelAttemptEvent) -> Void
    private var step = 0
    private var acquisitionIndex = 0
    private var enteredProviderCount = 0
    private var active = false
    private var opened = false
    private var sealed = false
    private var failures: [any Error] = []
    private var observationError: (any Error)?

    init(selection: HanlinModelAttemptEvent.Selection, providerKind: String, modelID: String,
         sequence: HanlinModelAttemptSequence, observer: HanlinAISDKModelAttemptObserver?,
         emit: @escaping @Sendable (HanlinModelAttemptEvent) -> Void) {
        self.selection = selection; self.providerKind = providerKind; self.modelID = modelID
        self.sequence = sequence; self.observer = observer; self.emit = emit
    }

    func setStep(_ step: Int) throws {
        guard !sealed, observationError == nil else {
            throw HanlinAISDKError.invalidConversation("The original candidate is no longer active.")
        }
        self.step = step
    }

    func admit() async throws {
        guard !sealed, !active, observationError == nil else {
            throw HanlinAISDKError.invalidConversation("The original model acquisition is no longer admissible.")
        }
        active = true
        acquisitionIndex += 1
        do { try await publish(.admitted) }
        catch { active = false; throw error }
    }

    func enteredProvider() { enteredProviderCount += 1 }

    func acquisitionFailed(_ error: any Error) async throws {
        failures.append(error)
        defer { active = false }
        try await publish(.failed, failure: HanlinProviderAcquisitionFailureClassifier.classify(error))
    }

    func streamReturned() async throws {
        // Irreversible BEFORE the observer suspends. Even an empty stream has crossed the boundary.
        opened = true
        try await publish(.streamOpened)
        active = false
    }

    func abandonAdmission() { active = false }

    func mayConsiderFallback() -> Bool {
        !sealed && !active && !opened && step == 0 && observationError == nil
            && enteredProviderCount > 0 && failures.count == enteredProviderCount
    }

    /// Called after the original result completes. Sealing fences a late SDK callback before
    /// joining the original native producer and resolving another candidate.
    func sealForFallback() -> HanlinProviderAcquisitionFailure? {
        guard !sealed else { return nil }
        sealed = true
        guard !active, !opened, step == 0, observationError == nil,
              enteredProviderCount > 0, failures.count == enteredProviderCount else { return nil }
        var last: HanlinProviderAcquisitionFailure?
        for error in failures {
            guard let failure = HanlinProviderAcquisitionFailureClassifier.classify(error) else { return nil }
            last = failure
        }
        return last
    }

    func originalObservationError() -> (any Error)? { observationError }

    private func publish(_ phase: HanlinModelAttemptEvent.Phase,
                         failure: HanlinProviderAcquisitionFailure? = nil) async throws {
        let event = HanlinModelAttemptEvent(sequence: await sequence.next(), candidateID: candidateID,
            selection: selection, step: step, acquisitionIndex: acquisitionIndex, phase: phase,
            providerKind: providerKind, modelID: modelID, failure: failure)
        do { try await observer?(event) }
        catch {
            if observationError == nil { observationError = error }
            throw HanlinModelAttemptObservationError()
        }
        emit(event)
    }
}

/// Forwards the same original provider. It neither prepares requests nor retries them.
struct HanlinAcquisitionObservedModel: LanguageModelV4 {
    let original: any LanguageModelV4
    let witness: HanlinProviderAcquisitionWitness
    let terminate: @Sendable () -> Void

    var provider: String { original.provider }
    var modelId: String { original.modelId }
    var supportedUrls: [String: [NSRegularExpression]] {
        get async throws { try await original.supportedUrls }
    }

    func doGenerate(options: LanguageModelV4CallOptions) async throws -> LanguageModelV4GenerateResult {
        try await original.doGenerate(options: options)
    }

    func doStream(options: LanguageModelV4CallOptions) async throws -> LanguageModelV4StreamResult {
        try Task.checkCancellation()
        if options.abortSignal?() == true { throw CancellationError() }
        try await witness.admit()
        do {
            try Task.checkCancellation()
            if options.abortSignal?() == true { throw CancellationError() }
        } catch { await witness.abandonAdmission(); throw error }
        await witness.enteredProvider()
        let result: LanguageModelV4StreamResult
        do { result = try await original.doStream(options: options) }
        catch {
            try await witness.acquisitionFailed(error)
            throw error
        }
        do {
            try await witness.streamReturned()
            try Task.checkCancellation()
            if options.abortSignal?() == true { throw CancellationError() }
            return result
        } catch {
            // The provider already owns a stream. Signal its ORIGINAL cancellation and
            // consume/discard that stream, without exposing any tool/output to the SDK.
            // Joining providerDrain remains the owning engine's responsibility.
            terminate()
            do { for try await _ in result.stream {} } catch { /* retain the first admission error */ }
            await witness.abandonAdmission()
            throw error
        }
    }
}

/// Captures the original initial preparation once. A transition does not re-import skills or
/// repeat admission. Later original steps retain their normal callback and event behavior.
actor HanlinInitialStepPreparation {
    private var initial: HanlinAISDKStepPreparation?

    func prepare(step: Int, using callback: HanlinAISDKAgentEngine.StepPreparation)
        async -> (value: HanlinAISDKStepPreparation, shouldEmit: Bool) {
        if step == 0, let initial { return (initial, false) }
        let value = await callback(step)
        if step == 0 { initial = value }
        return (value, true)
    }

    func value() -> HanlinAISDKStepPreparation? { initial }
}

/// Joins each selected native producer exactly once, including failure before target inference.
actor HanlinCandidateDrain {
    private var current: (@Sendable () async -> Void)?
    init(_ current: (@Sendable () async -> Void)?) { self.current = current }
    func replace(with next: (@Sendable () async -> Void)?) { current = next }
    func drain() async {
        let drain = current
        current = nil
        await drain?()
    }
}
