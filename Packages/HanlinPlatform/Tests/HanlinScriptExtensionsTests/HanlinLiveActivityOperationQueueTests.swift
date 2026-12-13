import Foundation
@testable import HanlinScriptExtensions
import Testing

@Suite("Live Activity mutation serialization")
struct HanlinLiveActivityOperationQueueTests {
    @Test func sameActivityNeverOverlapsAndFailureDoesNotBlockLaterWork() async throws {
        let queue = HanlinLiveActivityOperationQueue()
        let trace = MutationTrace()
        let key = HanlinLiveActivityOperationQueue.Key(installation: "one", activity: "same")
        await withTaskGroup(of: Void.self) { group in
            for index in 0..<12 {
                group.addTask {
                    do {
                        _ = try await queue.perform(key: key) {
                            await trace.begin()
                            try await Task.sleep(for: .milliseconds(2))
                            await trace.end()
                            if index == 4 { throw MutationFailure.expected }
                            return index
                        }
                    } catch {
                        #expect(index == 4)
                    }
                }
            }
        }
        let values = await trace.snapshot()
        #expect(values.maximum == 1)
        #expect(values.finished == 12)
        #expect(try await queue.perform(key: key) { 42 } == 42)
    }

    @Test func differentActivityCanCompleteWhileFirstActivityIsSuspended() async throws {
        let queue = HanlinLiveActivityOperationQueue()
        let entered = MutationLatch()
        let release = MutationLatch()
        let first = Task {
            try await queue.perform(key: .init(installation: "one", activity: "a")) {
                await entered.open()
                await release.wait()
                return "a"
            }
        }
        await entered.wait()
        let second = try await queue.perform(key: .init(installation: "one", activity: "b")) { "b" }
        #expect(second == "b")
        await release.open()
        #expect(try await first.value == "a")
    }

    @Test func canceledWaiterDoesNotRunOrCancelThePrecedingMutation() async throws {
        let queue = HanlinLiveActivityOperationQueue()
        let entered = MutationLatch()
        let release = MutationLatch()
        let trace = MutationTrace()
        let key = HanlinLiveActivityOperationQueue.Key(installation: "one", activity: "same")
        let first = Task {
            try await queue.perform(key: key) {
                await entered.open()
                await release.wait()
                return 1
            }
        }
        await entered.wait()
        let second = Task {
            try await queue.perform(key: key) {
                await trace.begin()
                await trace.end()
                return 2
            }
        }
        second.cancel()
        await release.open()
        #expect(try await first.value == 1)
        do {
            _ = try await second.value
            Issue.record("Canceled queued mutation executed")
        } catch is CancellationError {
        } catch {
            Issue.record("Unexpected cancellation error: \(error)")
        }
        #expect(await trace.snapshot().finished == 0)
        #expect(try await queue.perform(key: key) { 3 } == 3)
    }

    @Test func queuedCancellationReturnsBeforePrecedingMutationIsReleased() async throws {
        let queue = HanlinLiveActivityOperationQueue()
        let entered = MutationLatch()
        let release = MutationLatch()
        let trace = MutationTrace()
        let key = HanlinLiveActivityOperationQueue.Key(installation: "one", activity: "same")
        let first = Task {
            try await queue.perform(key: key) {
                await trace.begin()
                await entered.open()
                await release.wait()
                #expect(!Task.isCancelled)
                await trace.end()
                return 1
            }
        }
        defer { Task { await release.open() } }
        await entered.wait()
        let firstEntryID = try #require(try await queue.observedTailIDForTesting(key: key))
        let outcome = QueuedMutationOutcomeProbe()
        let waiter = Task {
            do {
                let value = try await queue.perform(key: key) {
                    await trace.begin()
                    await trace.end()
                    return 2
                }
                await outcome.finish(.value(value))
            } catch is CancellationError {
                await outcome.finish(.cancelled)
            } catch {
                await outcome.finish(.failure(String(describing: error)))
            }
        }
        let admissionDeadline = ContinuousClock.now.advanced(by: .seconds(1))
        var tail = try await queue.observedTailIDForTesting(key: key)
        while (tail == nil || tail == firstEntryID), ContinuousClock.now < admissionDeadline {
            try await Task.sleep(for: .milliseconds(5))
            tail = try await queue.observedTailIDForTesting(key: key)
        }
        let admittedID = try #require(tail, "Original actor metadata must show the queued waiter.")
        try #require(admittedID != firstEntryID, "Waiter must be admitted before cancellation.")
        // The unrelated activity remains available while the first is held.
        #expect(try await queue.perform(key: .init(installation: "one", activity: "other")) { 99 } == 99)
        waiter.cancel()
        let beforeRelease = await outcome.waitForResult(timeout: .seconds(1))
        #expect(beforeRelease == .cancelled,
            "A canceled waiting caller must return before its predecessor is released.")

        let successor = Task {
            try await queue.perform(key: key) {
                await trace.begin()
                await trace.end()
                return 3
            }
        }
        // An early return must not erase the still-live serialization barrier.
        try await Task.sleep(for: .milliseconds(100))
        #expect(await trace.snapshot().finished == 0)
        await release.open()
        #expect(try await first.value == 1)
        await waiter.value
        #expect(await outcome.snapshot() == .cancelled)
        #expect(try await successor.value == 3)
        let final = await trace.snapshot()
        #expect(final.maximum == 1)
        #expect(final.finished == 2)
        #expect(try await queue.perform(key: key) { 4 } == 4)
    }

    @Test func cancellationAfterMutationStartsPreservesItsActualResultAndSerialization() async throws {
        let queue = HanlinLiveActivityOperationQueue()
        let entered = MutationLatch()
        let release = MutationLatch()
        let trace = MutationTrace()
        let outcome = QueuedMutationOutcomeProbe()
        let key = HanlinLiveActivityOperationQueue.Key(installation: "one", activity: "same")
        let first = Task {
            do {
                let value = try await queue.perform(key: key) {
                    await trace.begin()
                    await entered.open()
                    // Models an already-entered native mutation that does not
                    // finish merely because cancellation was requested.
                    await release.wait()
                    await trace.end()
                    return 42
                }
                await outcome.finish(.value(value))
            } catch is CancellationError {
                await outcome.finish(.cancelled)
            } catch {
                await outcome.finish(.failure(String(describing: error)))
            }
        }
        await entered.wait()
        first.cancel()
        #expect(await outcome.waitForResult(timeout: .milliseconds(100)) == nil,
            "Cancellation must not fabricate failure after an entered mutation may have committed.")
        let successor = Task {
            try await queue.perform(key: key) {
                await trace.begin()
                await trace.end()
                return 43
            }
        }
        #expect(try await queue.perform(key: .init(installation: "two", activity: "same")) { 99 } == 99)
        try await Task.sleep(for: .milliseconds(100))
        #expect(await trace.snapshot().finished == 0)
        await release.open()
        await first.value
        #expect(await outcome.snapshot() == .value(42))
        #expect(try await successor.value == 43)
        let final = await trace.snapshot()
        #expect(final.maximum == 1)
        #expect(final.finished == 2)
    }
}

private enum MutationFailure: Error { case expected }

private actor MutationTrace {
    private var active = 0
    private var maximum = 0
    private var finished = 0
    func begin() { active += 1; maximum = max(maximum, active) }
    func end() { active -= 1; finished += 1 }
    func snapshot() -> (maximum: Int, finished: Int) { (maximum, finished) }
}

private actor MutationLatch {
    private var opened = false
    private var waiting: [CheckedContinuation<Void, Never>] = []
    func wait() async {
        if opened { return }
        await withCheckedContinuation { waiting.append($0) }
    }
    func open() {
        opened = true
        let pending = waiting
        waiting.removeAll()
        for waiter in pending { waiter.resume() }
    }
}

private enum QueuedMutationOutcome: Equatable, Sendable {
    case value(Int)
    case cancelled
    case failure(String)
}

private actor QueuedMutationOutcomeProbe {
    private var result: QueuedMutationOutcome?
    func finish(_ value: QueuedMutationOutcome) {
        #expect(result == nil)
        result = value
    }
    func snapshot() -> QueuedMutationOutcome? { result }
    func waitForResult(timeout: Duration) async -> QueuedMutationOutcome? {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: timeout)
        while result == nil && clock.now < deadline {
            try? await Task.sleep(for: .milliseconds(5))
        }
        return result
    }
}

private enum QueuedMutationObservationError: Error {
    case missingEntries
    case malformedEntry
}

/// Reads only the original actor's bookkeeping while isolated to that actor.
/// This frozen-source test observation supplies no operation or product hook.
private extension HanlinLiveActivityOperationQueue {
    func observedTailIDForTesting(key: Key) throws -> UUID? {
        guard let stored = Mirror(reflecting: self).children.first(where: { $0.label == "entries" })?.value else {
            throw QueuedMutationObservationError.missingEntries
        }
        for child in Mirror(reflecting: stored).children {
            let pair = Array(Mirror(reflecting: child.value).children)
            guard pair.count == 2, let storedKey = pair[0].value as? Key else {
                throw QueuedMutationObservationError.malformedEntry
            }
            guard storedKey == key else { continue }
            guard let id = Mirror(reflecting: pair[1].value).children
                .first(where: { $0.label == "id" })?.value as? UUID else {
                throw QueuedMutationObservationError.malformedEntry
            }
            return id
        }
        return nil
    }
}
