import Foundation
import Synchronization
#if canImport(CoreMotion) && os(iOS)
import CoreMotion

extension HanlinAppleMotionService {
    @MainActor
    func queryPedometer(_ request: HanlinMotionRequest) async throws -> HanlinMotionResult {
        let query = HanlinMotionPedometerQuery()
        let value = try await query.run(from: request.startDate!, to: request.endDate!,
                                       timeoutNanoseconds: HanlinMotionRequest.nanoseconds(request.timeoutSeconds!))
        try Task.checkCancellation()
        var result = HanlinMotionResult(operation: .queryPedometer)
        result.pedometer = value
        if value == nil { result.completionStatus = "noData" }
        return result
    }
}

/// CMPedometer history queries have no public cancel handle. The native callback
/// retains its manager until completion, even when the caller has timed out or
/// cancelled. The completion gate drops late values and resumes a waiter once.
@MainActor
private final class HanlinMotionPedometerQuery {
    private var pedometer: CMPedometer? = CMPedometer()
    private nonisolated let completion = HanlinMotionQueryCompletion()

    func run(from start: Date, to end: Date, timeoutNanoseconds: UInt64) async throws -> HanlinMotionPedometerValue? {
        let deadline = Task { @MainActor [completion] in
            do {
                try await Task.sleep(nanoseconds: timeoutNanoseconds)
                completion.finish(.timedOut)
            } catch { /* Caller or native completion cancelled this timer. */ }
        }
        defer { deadline.cancel() }
        return try await withTaskCancellationHandler {
            try Task.checkCancellation()
            return try await withCheckedThrowingContinuation { continuation in
                completion.install(continuation)
                guard !completion.isFinished, !Task.isCancelled else {
                    completion.finish(.cancelled)
                    pedometer = nil
                    return
                }
                pedometer!.queryPedometerData(from: start, to: end) { [self] value, error in
                    if let error { completion.finish(.failed(.init(error))) }
                    else { completion.finish(.value(value.map(HanlinMotionNativeValues.pedometer))) }
                    // The native callback is serial but not MainActor-isolated.
                    // Retire its actual manager only after the callback returned.
                    Task { @MainActor in self.pedometer = nil }
                }
            }
        } onCancel: { [completion] in completion.finish(.cancelled) }
    }
}

private final class HanlinMotionQueryCompletion: Sendable {
    enum Outcome: Sendable {
        case value(HanlinMotionPedometerValue?)
        case failed(HanlinMotionNativeFailure)
        case cancelled
        case timedOut

        func resume(_ continuation: CheckedContinuation<HanlinMotionPedometerValue?, any Error>) {
            switch self {
            case .value(let value): continuation.resume(returning: value)
            case .failed(let failure): continuation.resume(throwing: HanlinAppleMotionError.nativeFailure(failure))
            case .cancelled: continuation.resume(throwing: CancellationError())
            case .timedOut: continuation.resume(throwing: HanlinAppleMotionError.timedOut)
            }
        }
    }
    private struct State: Sendable {
        var continuation: CheckedContinuation<HanlinMotionPedometerValue?, any Error>?
        var outcome: Outcome?
    }
    private let state = Mutex(State())
    var isFinished: Bool { state.withLock { $0.outcome != nil } }

    func install(_ continuation: CheckedContinuation<HanlinMotionPedometerValue?, any Error>) {
        let outcome = state.withLock { value -> Outcome? in
            if let outcome = value.outcome { return outcome }
            value.continuation = continuation
            return nil
        }
        outcome?.resume(continuation)
    }

    func finish(_ outcome: Outcome) {
        let continuation = state.withLock { value -> CheckedContinuation<HanlinMotionPedometerValue?, any Error>? in
            guard value.outcome == nil else { return nil }
            value.outcome = outcome
            let continuation = value.continuation
            value.continuation = nil
            return continuation
        }
        if let continuation { outcome.resume(continuation) }
    }
}
#endif
