import Foundation
import Testing
@testable import HanlinScriptDeviceServices

#if canImport(Translation) && (os(iOS) || os(macOS))
@Suite("Original Translation cancellation lifetime")
@MainActor
struct HanlinAppleTranslationCancellationLifetimeTests {
    enum Outcome: String, CaseIterable, Sendable {
        case receipt, nativeError, cancelled
    }

    struct NativeFailure: Error, Equatable, Sendable {
        let identity: UUID
    }

    @MainActor
    final class Observation {
        var events: [String] = []
        var owner: HanlinTranslationCancellationOwner?
        var reentrantRequest: Bool?
        var callerReturned = false
        var lateCancellation = false
    }

    @Test
    func successfulScopeClosesCancellationWithoutTouchingNativeSession() async throws {
        let observation = Observation()
        let owner = HanlinTranslationCancellationOwner {
            observation.events.append("native_cancel")
        }
        let value = try await owner.withCancellation { () async throws -> Int in 37 }
        #expect(value == 37)
        #expect(observation.events.isEmpty)
        #expect(!owner.requestCancellation())
        #expect(observation.events.isEmpty)
    }

    @Test(arguments: Outcome.allCases)
    func admittedCancellationFinishesBeforeOriginalOutcomeEscapes(_ outcome: Outcome) async {
        let observation = Observation()
        let failure = NativeFailure(identity: UUID())
        let owner = HanlinTranslationCancellationOwner {
            observation.events.append("native_cancel")
        }
        let task = Task { @MainActor () -> Result<Int, any Error> in
            do {
                let value = try await owner.withCancellation {
                    withUnsafeCurrentTask { $0?.cancel() }
                    observation.events.append("operation_terminal")
                    switch outcome {
                    case .receipt: return 37
                    case .nativeError: throw failure
                    case .cancelled: throw CancellationError()
                    }
                }
                observation.events.append("caller_value")
                return .success(value)
            } catch {
                observation.events.append("caller_error")
                return .failure(error)
            }
        }
        let result = await task.value
        #expect(observation.events == [
            "operation_terminal", "native_cancel",
            outcome == .receipt ? "caller_value" : "caller_error"
        ])
        #expect(!owner.requestCancellation())
        switch (outcome, result) {
        case (.receipt, .success(let value)): #expect(value == 37)
        case (.nativeError, .failure(let error)):
            #expect((error as? NativeFailure) == failure)
        case (.cancelled, .failure(let error)):
            #expect(error is CancellationError)
        default:
            Issue.record("The original operation outcome was changed: \(outcome), \(result)")
        }
    }

    @Test
    func alreadyCancelledScopeJoinsItsHopBeforeReportingCancellation() async {
        let observation = Observation()
        let owner = HanlinTranslationCancellationOwner {
            observation.events.append("native_cancel")
        }
        let task = Task { @MainActor in
            withUnsafeCurrentTask { $0?.cancel() }
            do {
                _ = try await owner.withCancellation {
                    try Task.checkCancellation()
                    observation.events.append("native_operation")
                    return 37
                }
                Issue.record("An already cancelled operation passed its original cancellation check")
            } catch {
                #expect(error is CancellationError)
                observation.events.append("caller_error")
            }
        }
        await task.value
        #expect(observation.events == ["native_cancel", "caller_error"])
        #expect(!owner.requestCancellation())
    }

    @Test(arguments: [2, 16])
    func concurrentRequestsPublishOnlyOneNativeCancellationHop(_ count: Int) async {
        let observation = Observation()
        let owner = HanlinTranslationCancellationOwner {
            observation.events.append("native_cancel")
        }
        let admitted = await owner.withCancellation {
            await withTaskGroup(of: Bool.self, returning: Int.self) { group in
                for _ in 0..<count {
                    group.addTask { owner.requestCancellation() }
                }
                var admitted = 0
                for await accepted in group { if accepted { admitted += 1 } }
                return admitted
            }
        }
        #expect(admitted == 1)
        #expect(observation.events == ["native_cancel"])
        #expect(!owner.requestCancellation())
    }

    @Test(arguments: [false, true])
    func batchFailureAndTaskCancellationUseTheSameNativeOwner(_ taskFirst: Bool) async {
        let observation = Observation()
        let owner = HanlinTranslationCancellationOwner {
            observation.events.append("native_cancel")
        }
        let task = Task { @MainActor in
            await owner.withCancellation {
                if taskFirst { withUnsafeCurrentTask { $0?.cancel() } }
                owner.cancel() // The original partial-batch failure path.
                if !taskFirst { withUnsafeCurrentTask { $0?.cancel() } }
                return 37 // Acknowledged native results remain authoritative.
            }
        }
        let value = await task.value
        #expect(value == 37)
        #expect(observation.events == ["native_cancel"])
        #expect(!owner.requestCancellation())
    }

    @Test
    func nativeCancellationCanReenterTheHandlerWithoutAnotherHop() async {
        let observation = Observation()
        let owner = HanlinTranslationCancellationOwner {
            observation.events.append("native_cancel")
            observation.reentrantRequest = observation.owner?.requestCancellation()
        }
        observation.owner = owner
        defer { observation.owner = nil }
        await owner.withCancellation {
            #expect(owner.requestCancellation())
        }
        #expect(observation.reentrantRequest == false)
        #expect(observation.events == ["native_cancel"])
        #expect(!owner.requestCancellation())
    }

    @Test
    func independentInvocationsKeepTheirOriginalCancellationOwnership() async {
        let firstObservation = Observation()
        let secondObservation = Observation()
        let first = HanlinTranslationCancellationOwner {
            firstObservation.events.append("native_cancel")
        }
        let second = HanlinTranslationCancellationOwner {
            secondObservation.events.append("native_cancel")
        }
        let cancelled = Task { @MainActor in
            await first.withCancellation {
                #expect(first.requestCancellation())
                return 11
            }
        }
        let untouched = Task { @MainActor in
            await second.withCancellation { 29 }
        }
        #expect(await cancelled.value == 11)
        #expect(await untouched.value == 29)
        #expect(firstObservation.events == ["native_cancel"])
        #expect(secondObservation.events.isEmpty)
        #expect(!first.requestCancellation())
        #expect(!second.requestCancellation())
    }

    @Test
    func aThrownNativeErrorClosesAdmissionWithoutRequestingCancellation() async {
        let observation = Observation()
        let failure = NativeFailure(identity: UUID())
        let owner = HanlinTranslationCancellationOwner {
            observation.events.append("native_cancel")
        }
        do {
            _ = try await owner.withCancellation { () async throws -> Int in throw failure }
            Issue.record("The original native failure was erased")
        } catch {
            #expect((error as? NativeFailure) == failure)
        }
        #expect(!owner.requestCancellation())
        #expect(observation.events.isEmpty)
    }

    @Test
    func completionRacingExternalCancellationLeavesNoUnjoinedNativeCall() async {
        for _ in 0..<16 {
            let observation = Observation()
            let owner = HanlinTranslationCancellationOwner {
                observation.lateCancellation = observation.callerReturned
                observation.events.append("native_cancel")
            }
            // Simulates an onCancel hook arriving from another executor. Its
            // task is retained and joined by this fixture on every path.
            let request = Task.detached { owner.requestCancellation() }
            let value = await owner.withCancellation { 37 }
            observation.callerReturned = true
            let admitted = await request.value
            #expect(value == 37)
            #expect(observation.events.count == (admitted ? 1 : 0))
            #expect(!observation.lateCancellation)
            #expect(!owner.requestCancellation())
        }
    }
}
#endif
