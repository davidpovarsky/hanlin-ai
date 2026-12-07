import Dispatch
import Foundation
import Testing
@testable import HanlinScriptDeviceServices

#if canImport(Photos)
@Suite("Original PhotoKit resource callback lifetime")
struct HanlinApplePhotosStreamLifetimeTests {
    @Test func cancellationRetainsTheRealSinkUntilItsEnteredCallbackReturns() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "hanlin-photos-callback-" + UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        let url = directory.appending(path: "resource.bin")
        let sink = try PhotosLifetimeFileSink(url: url)
        defer {
            sink.close()
            try? FileManager.default.removeItem(at: directory)
        }
        let bytes = Data((0..<256).map { UInt8($0) })

        try await withPhotosLifetimeHarness { h in
            h.startConsumer { sink.close() }
            try await h.requireInstalled()
            let callback = h.startCallback { try sink.append(bytes) }
            try await callback.requireEntered()

            h.consumerCancel()
            #expect(h.pending.isFinished)
            await h.expectStillWaiting()
            #expect(!sink.isClosed)

            callback.release.signal()
            try await callback.requireExited()
            try await h.requireCompleted()
            h.expectCancellation()
            #expect(!h.returnedWhileCallbackWasActive)
            #expect(sink.isClosed && sink.error == nil)
            #expect(try Data(contentsOf: url) == bytes)
        }
    }

    @Test(arguments: ["success", "native-error", "sink-error"])
    func terminalResultWaitsForEveryAlreadyEnteredCallback(_ outcome: String) async throws {
        try await withPhotosLifetimeHarness { h in
            h.startConsumer()
            try await h.requireInstalled()
            let first = h.startCallback()
            let second = h.startCallback()
            try await first.requireEntered()
            try await second.requireEntered()
            switch outcome {
            case "success": h.pending.finish(.success(17))
            case "native-error": h.pending.finish(.failure(PhotosLifetimeFailure.original))
            case "sink-error": h.pending.abort(PhotosLifetimeFailure.original)
            default: Issue.record("Unknown original terminal fixture"); return
            }
            #expect(h.pending.isFinished)
            #expect(!h.pending.withCallback { Issue.record("A terminal request admitted another callback") })
            first.release.signal()
            try await first.requireExited()
            await h.expectStillWaiting()
            second.release.signal()
            try await second.requireExited()
            try await h.requireCompleted()
            if outcome == "success" { h.expectValue(17) }
            else { h.expectFailure(.original) }
            #expect(!h.returnedWhileCallbackWasActive)
        }
    }

    @Test func callbackCanCancelReentrantlyWithoutAdmittingLaterProgress() async throws {
        try await withPhotosLifetimeHarness { h in
            h.startConsumer()
            try await h.requireInstalled()
            let progressCalls = PhotosLifetimeCounter()
            let progressAdmissions = PhotosLifetimeCounter()
            let callback = h.startCallback {
                h.pending.cancel()
                if h.pending.withCallback({ progressCalls.increment() }) {
                    progressAdmissions.increment()
                }
                h.pending.finish(.success(99))
            }
            try await callback.requireEntered()
            callback.release.signal()
            try await callback.requireExited()
            try await h.requireCompleted()
            h.expectCancellation()
            #expect(!h.returnedWhileCallbackWasActive)
            #expect(progressCalls.value == 0)
            #expect(progressAdmissions.value == 0)
        }
    }

    @Test func nativeCancellationMustReturnEvenAfterTheLastSinkDrains() async throws {
        try await withPhotosLifetimeHarness { h in
            h.startConsumer()
            try await h.requireInstalled()
            let callback = h.startCallback()
            try await callback.requireEntered()
            let nativeCancellation = h.installBlockingNativeCancellation()
            h.startWorker { h.pending.cancel() }
            try await nativeCancellation.requireEntered()

            callback.release.signal()
            try await callback.requireExited()
            await h.expectStillWaiting()

            nativeCancellation.release.signal()
            try await nativeCancellation.requireExited()
            try await h.requireCompleted()
            h.expectCancellation()
            #expect(!h.returnedWhileCallbackWasActive)
            #expect(h.nativeCancellationCount == 1)
        }
    }

    @Test(arguments: ["success", "error", "cancel"])
    func installingContinuationAfterTerminalStillWaitsForTheActiveCallback(_ outcome: String) async throws {
        try await withPhotosLifetimeHarness { h in
            let callback = h.startCallback()
            try await callback.requireEntered()
            switch outcome {
            case "success": h.pending.finish(.success(23))
            case "error": h.pending.finish(.failure(PhotosLifetimeFailure.original))
            case "cancel": h.pending.cancel()
            default: Issue.record("Unknown original installation fixture"); return
            }
            h.startConsumer()
            try await h.requireInstalled()
            await h.expectStillWaiting()
            callback.release.signal()
            try await callback.requireExited()
            try await h.requireCompleted()
            switch outcome {
            case "success": h.expectValue(23)
            case "error": h.expectFailure(.original)
            default: h.expectCancellation()
            }
            #expect(!h.returnedWhileCallbackWasActive)
        }
    }

    @Test(arguments: ["cancel-first", "error-first", "success-first"])
    func competingTerminalsKeepTheOriginalFirstResultWhileDraining(_ order: String) async throws {
        try await withPhotosLifetimeHarness { h in
            h.startConsumer()
            try await h.requireInstalled()
            let callback = h.startCallback()
            try await callback.requireEntered()
            switch order {
            case "cancel-first":
                h.pending.cancel()
                h.pending.abort(PhotosLifetimeFailure.later)
                h.pending.finish(.success(1))
            case "error-first":
                h.pending.abort(PhotosLifetimeFailure.original)
                h.pending.cancel()
                h.pending.finish(.success(1))
            case "success-first":
                h.pending.finish(.success(31))
                h.pending.cancel()
                h.pending.abort(PhotosLifetimeFailure.later)
            default: Issue.record("Unknown original result-order fixture"); return
            }
            callback.release.signal()
            try await callback.requireExited()
            try await h.requireCompleted()
            switch order {
            case "cancel-first": h.expectCancellation()
            case "error-first": h.expectFailure(.original)
            default: h.expectValue(31)
            }
            #expect(!h.returnedWhileCallbackWasActive)
        }
    }

    @Test func successfulSynchronousCallbackKeepsValueAndDoesNotCancelNativeRequest() async throws {
        try await withPhotosLifetimeHarness { h in
            h.startConsumer()
            try await h.requireInstalled()
            let count = PhotosLifetimeCounter()
            h.pending.installNativeCancellation { count.increment() }
            let delivered = PhotosLifetimeCounter()
            #expect(h.pending.withCallback { delivered.increment() })
            h.pending.finish(.success(delivered.value))
            h.pending.cancel()
            try await h.requireCompleted()
            h.expectValue(1)
            #expect(count.value == 0)
        }
    }

    @Test func lateNativeIDIsCancelledOnceWithoutReleasingTheEnteredCallback() async throws {
        try await withPhotosLifetimeHarness { h in
            h.startConsumer()
            try await h.requireInstalled()
            let callback = h.startCallback()
            try await callback.requireEntered()
            let count = PhotosLifetimeCounter()
            h.pending.cancel()
            h.pending.installNativeCancellation { count.increment() }
            h.pending.cancel()
            h.pending.finish(.success(100))
            #expect(count.value == 1)
            await h.expectStillWaiting()
            callback.release.signal()
            try await callback.requireExited()
            try await h.requireCompleted()
            h.expectCancellation()
        }
    }
}

private enum PhotosLifetimeFailure: Error, Equatable {
    case original, later, sinkAlreadyClosed
}

private final class PhotosLifetimeEvent: @unchecked Sendable {
    private let semaphore = DispatchSemaphore(value: 0)
    func signal() { semaphore.signal() }
    func waitBlocking(seconds: Double = 10) -> Bool {
        semaphore.wait(timeout: .now() + seconds) == .success
    }
    func wait(seconds: Double = 10) async -> Bool {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                continuation.resume(returning: self.waitBlocking(seconds: seconds))
            }
        }
    }
}

private final class PhotosLifetimeGate: Sendable {
    let entered = PhotosLifetimeEvent()
    let release = PhotosLifetimeEvent()
    let exited = PhotosLifetimeEvent()
    func requireEntered() async throws {
        let observed = await entered.wait()
        try #require(observed, "The actual original pending callback did not enter")
    }
    func requireExited() async throws {
        let observed = await exited.wait()
        try #require(observed, "The actual original pending callback did not exit")
    }
}

/// Owns the real original pending instance, caller task and all fixture workers.
/// No PhotoKit manager, authorization, library or OS delivery is substituted.
private final class PhotosLifetimeHarness: @unchecked Sendable {
    let pending = HanlinPhotosPending<Int>()
    private let lock = NSLock()
    private let installed = PhotosLifetimeEvent()
    private let completed = PhotosLifetimeEvent()
    // These fixture handles are created and drained only by the owning test task.
    // Fields read or written by callback/consumer workers remain under lock.
    private var consumer: Task<Void, Never>?
    private var workers: [PhotosLifetimeEvent] = []
    private var releases: [PhotosLifetimeEvent] = []
    private var activeBodies = 0
    private var prematureReturn = false
    private var timedOutBodies = 0
    private var cancellations = 0
    private var result: Result<Int, Error>?

    var returnedWhileCallbackWasActive: Bool { lock.withLock { prematureReturn } }
    var nativeCancellationCount: Int { lock.withLock { cancellations } }

    func startConsumer(onReturn: @escaping @Sendable () -> Void = {}) {
        precondition(consumer == nil)
        consumer = Task.detached {
            let result: Result<Int, Error>
            do {
                let value = try await withTaskCancellationHandler {
                    try await withCheckedThrowingContinuation { continuation in
                        self.pending.install(continuation)
                        self.installed.signal()
                    }
                } onCancel: { self.pending.cancel() }
                result = .success(value)
            } catch { result = .failure(error) }
            self.lock.withLock { self.prematureReturn = self.activeBodies != 0 }
            onReturn()
            self.lock.withLock { self.result = result }
            self.completed.signal()
        }
    }

    func consumerCancel() { consumer?.cancel() }

    @discardableResult
    func startCallback(_ body: @escaping @Sendable () throws -> Void = {}) -> PhotosLifetimeGate {
        let gate = PhotosLifetimeGate()
        releases.append(gate.release)
        startWorker {
            self.pending.withCallback {
                self.lock.withLock { self.activeBodies += 1 }
                gate.entered.signal()
                let released = gate.release.waitBlocking()
                if !released { self.lock.withLock { self.timedOutBodies += 1 } }
                do { try body() } catch { self.pending.abort(error) }
                self.lock.withLock { self.activeBodies -= 1 }
            }
            gate.exited.signal()
        }
        return gate
    }

    func installBlockingNativeCancellation() -> PhotosLifetimeGate {
        let gate = PhotosLifetimeGate()
        releases.append(gate.release)
        pending.installNativeCancellation {
            self.lock.withLock { self.activeBodies += 1; self.cancellations += 1 }
            gate.entered.signal()
            let released = gate.release.waitBlocking()
            if !released { self.lock.withLock { self.timedOutBodies += 1 } }
            self.lock.withLock { self.activeBodies -= 1 }
            gate.exited.signal()
        }
        return gate
    }

    func startWorker(_ body: @escaping @Sendable () -> Void) {
        let finished = PhotosLifetimeEvent()
        workers.append(finished)
        DispatchQueue.global(qos: .userInitiated).async {
            body()
            finished.signal()
        }
    }

    func requireInstalled() async throws {
        let observed = await installed.wait()
        try #require(observed)
    }

    func requireCompleted() async throws {
        let alreadyCompleted = lock.withLock { result != nil }
        let observed: Bool
        if alreadyCompleted { observed = true }
        else { observed = await completed.wait() }
        try #require(observed, "The original continuation did not return after every callback drained")
        await consumer?.value
    }

    func expectStillWaiting() async {
        let returned = await completed.wait(seconds: 0.2)
        #expect(!returned, "The caller regained its sink while an admitted native callback was held")
        #expect(lock.withLock { result == nil })
    }

    func expectValue(_ expected: Int) {
        guard let observed = lock.withLock({ result }),
              case let .success(value) = observed else {
            Issue.record("Original continuation did not preserve successful completion")
            return
        }
        #expect(value == expected)
    }

    func expectCancellation() {
        guard let observed = lock.withLock({ result }),
              case let .failure(error) = observed else {
            Issue.record("Original continuation did not return cancellation")
            return
        }
        #expect(error is CancellationError)
    }

    func expectFailure(_ expected: PhotosLifetimeFailure) {
        guard let observed = lock.withLock({ result }),
              case let .failure(error) = observed else {
            Issue.record("Original continuation did not preserve its error")
            return
        }
        #expect(error as? PhotosLifetimeFailure == expected)
    }

    func close() async {
        releases.forEach { $0.signal() }
        pending.cancel()
        for worker in workers {
            let joined = await worker.wait()
            #expect(joined, "A fixture callback worker did not join before cleanup")
        }
        if consumer != nil { try? await requireCompleted() }
        #expect(lock.withLock { timedOutBodies == 0 })
    }
}

private func withPhotosLifetimeHarness(_ body: (PhotosLifetimeHarness) async throws -> Void) async throws {
    let harness = PhotosLifetimeHarness()
    do { try await body(harness) }
    catch {
        await harness.close()
        throw error
    }
    await harness.close()
}

private final class PhotosLifetimeCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0
    var value: Int { lock.withLock { count } }
    func increment() { lock.withLock { count += 1 } }
}

private final class PhotosLifetimeFileSink: @unchecked Sendable {
    private let lock = NSLock()
    private let handle: FileHandle
    private var closed = false
    private var closeError: Error?
    var isClosed: Bool { lock.withLock { closed } }
    var error: Error? { lock.withLock { closeError } }

    init(url: URL) throws {
        guard FileManager.default.createFile(atPath: url.path, contents: nil) else {
            throw PhotosLifetimeFailure.original
        }
        handle = try FileHandle(forWritingTo: url)
    }
    func append(_ bytes: Data) throws {
        try lock.withLock {
            guard !closed else { throw PhotosLifetimeFailure.sinkAlreadyClosed }
            try handle.write(contentsOf: bytes)
        }
    }
    func close() {
        lock.withLock {
            guard !closed else { return }
            do { try handle.close() } catch { closeError = error }
            closed = true
        }
    }
}
#endif
