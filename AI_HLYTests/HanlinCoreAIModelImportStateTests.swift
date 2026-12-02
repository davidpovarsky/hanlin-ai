import Foundation
import SwiftData
import Testing
@testable import AI_Hanlin

@Suite("Core AI import presentation lifetime", .serialized, .timeLimit(.minutes(1)))
@MainActor
struct HanlinCoreAIModelImportStateTests {
    @Test("Only explicit start invokes the original operation, with the original URL and context")
    func explicitStartRetainsInputsAndRejectsOverlap() async throws {
        let container = try makeContainer()
        let context = container.mainContext
        let source = URL(filePath: "/selected/export")
        let gate = SuspendedImport()
        defer { gate.releaseIfNeeded() }
        var calls = 0
        let state = HanlinCoreAIModelImportState { receivedURL, name, receivedContext, progress in
            calls += 1
            #expect(receivedURL == source)
            #expect(name == "  User model name  ")
            #expect(receivedContext === context)
            return try await gate.wait(progress: progress)
        }
        #expect(calls == 0)
        #expect(state.phase == .idle)

        let task = try #require(state.start(from: source, displayName: "  User model name  ", in: context))
        await gate.waitUntilStarted()
        #expect(calls == 1)
        #expect(state.isBusy)
        #expect(state.start(from: URL(filePath: "/different/export"), displayName: nil, in: context) == nil)
        let committed = model("Original returned row")
        gate.succeed(committed)
        await task.value
        #expect(state.phase == .imported(.init(id: committed.id, displayName: committed.presentationName)))
        #expect(!state.isBusy)
        #expect(calls == 1)
    }

    @Test("Loader progress at 100 percent does not publish an imported model")
    func fullProgressStillWaitsForCommit() async throws {
        let container = try makeContainer()
        let gate = SuspendedImport()
        defer { gate.releaseIfNeeded() }
        let state = HanlinCoreAIModelImportState { _, _, _, progress in
            try await gate.wait(progress: progress)
        }
        let task = try #require(state.start(from: URL(filePath: "/selected/export"),
                                           displayName: nil, in: container.mainContext))
        await gate.waitUntilStarted()
        gate.report(1)
        try await waitUntil { state.progress == 1 }
        #expect(state.phase == .importing)
        #expect(!state.hasImportedModel)
        let committed = model("Committed after loading")
        gate.succeed(committed)
        await task.value
        #expect(state.hasImportedModel)
        #expect(state.progress == nil)
        gate.report(0.1)
        try await remainsStable {
            state.phase == .imported(.init(id: committed.id, displayName: committed.presentationName))
                && state.progress == nil
        }
    }

    @Test("Cancellation joins the suspended operation instead of declaring immediate cleanup")
    func cancellationWaitsForOperationAndRejectsProgress() async throws {
        let container = try makeContainer()
        let gate = SuspendedImport()
        defer { gate.releaseIfNeeded() }
        var observedCancellation = false
        let state = HanlinCoreAIModelImportState { _, _, _, progress in
            let row = try await gate.wait(progress: progress)
            observedCancellation = Task.isCancelled
            try Task.checkCancellation()
            return row
        }
        let task = try #require(state.start(from: URL(filePath: "/selected/export"),
                                           displayName: nil, in: container.mainContext))
        await gate.waitUntilStarted()
        gate.report(0.25)
        try await waitUntil { state.progress == 0.25 }
        state.cancel()
        #expect(state.phase == .cancelling)
        #expect(state.isBusy)
        #expect(state.start(from: URL(filePath: "/next/export"), displayName: nil,
                            in: container.mainContext) == nil)
        gate.report(1)
        try await remainsStable { state.phase == .cancelling && state.progress == 0.25 }
        gate.succeed(model("Not committed"))
        await task.value
        #expect(observedCancellation)
        #expect(state.phase == .cancelled)
        #expect(!state.isBusy)
        #expect(!state.hasImportedModel)
        #expect(state.progress == nil)
    }

    @Test("A returned committed row wins a last-moment cancellation request")
    func committedReturnWinsCancellationRace() async throws {
        let container = try makeContainer()
        let gate = SuspendedImport()
        defer { gate.releaseIfNeeded() }
        var returnedWhileCancelled = false
        let state = HanlinCoreAIModelImportState { _, _, _, progress in
            let committed = try await gate.wait(progress: progress)
            returnedWhileCancelled = Task.isCancelled
            // Simulates the original adapter after its synchronous commit:
            // it returns the row and has no further cancellation checkpoint.
            return committed
        }
        let task = try #require(state.start(from: URL(filePath: "/selected/export"),
                                           displayName: nil, in: container.mainContext))
        await gate.waitUntilStarted()
        state.cancel()
        let committed = model("Already saved")
        gate.succeed(committed)
        await task.value
        #expect(returnedWhileCancelled)
        #expect(state.phase == .imported(.init(id: committed.id, displayName: committed.presentationName)))
        state.cancel()
        #expect(state.hasImportedModel)
    }

    @Test("A retired import cannot repopulate a view or overwrite the next request")
    func retiredCompletionAndOldProgressStayRetired() async throws {
        let container = try makeContainer()
        let first = SuspendedImport(), second = SuspendedImport()
        defer { first.releaseIfNeeded(); second.releaseIfNeeded() }
        var calls = 0
        let state = HanlinCoreAIModelImportState { _, _, _, progress in
            calls += 1
            return try await (calls == 1 ? first : second).wait(progress: progress)
        }
        let firstTask = try #require(state.start(from: URL(filePath: "/first/export"),
                                                displayName: nil, in: container.mainContext))
        await first.waitUntilStarted()
        state.retire()
        #expect(state.isBusy)
        #expect(state.start(from: URL(filePath: "/second/export"), displayName: nil,
                            in: container.mainContext) == nil)
        first.succeed(model("Retired committed result"))
        await firstTask.value
        #expect(state.phase == .idle)
        #expect(!state.hasImportedModel)

        let secondTask = try #require(state.start(from: URL(filePath: "/second/export"),
                                                 displayName: nil, in: container.mainContext))
        await second.waitUntilStarted()
        second.report(0.4)
        try await waitUntil { state.progress == 0.4 }
        // Replay the retired callback only after the current value is visible;
        // a valid later update must not hide an incorrectly accepted old value.
        first.report(0.99)
        try await remainsStable { state.phase == .importing && state.progress == 0.4 }
        second.fail(ImportFailure.originalFailure)
        await secondTask.value
        #expect(state.phase == .failed(ImportFailure.originalFailure.localizedDescription))
        #expect(state.progress == nil)
        #expect(calls == 2)
    }

    @Test("The original failure stays visible and a later explicit retry can succeed")
    func failureKeepsOriginalDescriptionAndAllowsRetry() async throws {
        let container = try makeContainer()
        let gate = SuspendedImport()
        defer { gate.releaseIfNeeded() }
        var calls = 0
        let committed = model("Retried model")
        let state = HanlinCoreAIModelImportState { _, _, _, progress in
            calls += 1
            if calls == 1 { return try await gate.wait(progress: progress) }
            return committed
        }
        let first = try #require(state.start(from: URL(filePath: "/selected/export"),
                                            displayName: nil, in: container.mainContext))
        await gate.waitUntilStarted()
        gate.fail(ImportFailure.originalFailure)
        await first.value
        #expect(state.phase == .failed("Original export could not be read."))
        #expect(!state.hasImportedModel)
        let retry = try #require(state.start(from: URL(filePath: "/selected/export"),
                                            displayName: nil, in: container.mainContext))
        await retry.value
        #expect(state.phase == .imported(.init(id: committed.id, displayName: committed.presentationName)))
        #expect(calls == 2)
    }

    @Test("Nonfinite progress is ignored and bounded progress never signals a commit")
    func progressIsFiniteBoundedAndSeparateFromSuccess() async throws {
        let container = try makeContainer()
        let gate = SuspendedImport()
        defer { gate.releaseIfNeeded() }
        let state = HanlinCoreAIModelImportState { _, _, _, progress in
            try await gate.wait(progress: progress)
        }
        let task = try #require(state.start(from: URL(filePath: "/selected/export"),
                                           displayName: nil, in: container.mainContext))
        await gate.waitUntilStarted()
        gate.report(.nan)
        try await remainsStable { state.phase == .importing && state.progress == nil }
        gate.report(-0.5)
        try await waitUntil { state.progress == 0 }
        gate.report(.infinity)
        try await remainsStable { state.phase == .importing && state.progress == 0 }
        gate.report(1.5)
        try await waitUntil { state.progress == 1 }
        #expect(state.phase == .importing)
        gate.succeed(model("Bounded progress"))
        await task.value
        #expect(state.hasImportedModel)
        #expect(state.progress == nil)
    }

    private func makeContainer() throws -> ModelContainer {
        try ModelContainer(for: AllModels.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
    }

    private func model(_ name: String) -> AllModels {
        AllModels(name: "coreai-" + UUID().uuidString.lowercased(), displayName: name,
                  position: 0, company: "COREAI", systemProvision: false)
    }

    private func waitUntil(_ condition: @MainActor () -> Bool) async throws {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .seconds(2))
        while !condition(), clock.now < deadline {
            try await Task.sleep(for: .milliseconds(1))
        }
        #expect(condition())
    }

    /// Negative assertions yield to the actual queued progress tasks instead
    /// of observing state synchronously before those callbacks can run.
    private func remainsStable(_ condition: @MainActor () -> Bool) async throws {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: .milliseconds(50))
        repeat {
            try await Task.sleep(for: .milliseconds(1))
            #expect(condition())
        } while clock.now < deadline
    }

    private enum ImportFailure: LocalizedError {
        case originalFailure
        var errorDescription: String? { "Original export could not be read." }
    }

    @MainActor
    private final class SuspendedImport {
        private var completion: CheckedContinuation<Void, any Error>?
        private var completedRow: AllModels?
        private var startedWaiter: CheckedContinuation<Void, Never>?
        private var started = false
        private var progress: HanlinCoreAIModelImportState.ProgressHandler?

        func wait(progress: @escaping HanlinCoreAIModelImportState.ProgressHandler) async throws -> AllModels {
            self.progress = progress
            completedRow = nil
            defer { completedRow = nil }
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                completion = continuation
                started = true
                startedWaiter?.resume()
                startedWaiter = nil
            }
            return try #require(completedRow, "A successful import retains its original row on MainActor.")
        }

        func waitUntilStarted() async {
            if started { return }
            await withCheckedContinuation { startedWaiter = $0 }
        }

        func report(_ value: Double) { progress?(value) }
        func succeed(_ row: AllModels) {
            guard let completion else { return }
            self.completion = nil
            // Keep the SwiftData row on MainActor; only the wake-up crosses the continuation.
            completedRow = row
            completion.resume()
        }
        func fail(_ error: any Error) {
            guard let completion else { return }
            self.completion = nil
            completedRow = nil
            completion.resume(throwing: error)
        }
        func releaseIfNeeded() { fail(CancellationError()) }
    }
}
