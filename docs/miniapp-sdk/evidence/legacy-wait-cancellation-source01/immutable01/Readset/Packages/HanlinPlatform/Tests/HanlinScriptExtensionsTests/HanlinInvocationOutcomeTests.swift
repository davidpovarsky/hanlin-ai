import Foundation
import HanlinPlatformContracts
@testable import HanlinScriptExtensions
import Testing

@Suite("Original invocation outcome after cancellation", .serialized)
struct HanlinInvocationOutcomeTests {
    @Test(arguments: [false, true])
    func actualSuccessfulHandlerResultSurvivesCancellationRequest(ownedAdmission: Bool) async throws {
        let root = temporaryRoot()
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = HanlinScriptExtensionStore(root: root)
        let input = try command()
        if !ownedAdmission { try store.enqueue(input) }
        let executor = HanlinInvocationExecutor(store: store)
        let entered = InvocationOutcomeSignal()
        let cancelled = InvocationOutcomeSignal()
        let release = InvocationOutcomeSignal()
        let calls = InvocationOutcomeCounter()
        let effect = root.appendingPathComponent("actual-handler-effect.bin")
        let bytes = Data([0, 255, 128, 10, 42])
        let expected = HanlinValue.object([
            "text": .string("completed after cancellation request"),
            "bytes": .data(bytes), "count": .integer(1)
        ])
        let handler: HanlinInvocationExecutor.Handler = { _ in
            await calls.increment()
            try bytes.write(to: effect, options: .atomic)
            await entered.signal()
            return await withTaskCancellationHandler {
                await release.wait()
                #expect(Task.isCancelled)
                return expected
            } onCancel: {
                Task { await cancelled.signal() }
            }
        }
        let execution = Task {
            if ownedAdmission { return try await executor.execute(input, handler: handler) }
            return try await executor.execute(input.id, handler: handler)
        }
        do {
            try #require(await entered.waitForSignal(timeout: .seconds(5)),
                         "The actual original executor handler must enter.")
            #expect(try Data(contentsOf: effect) == bytes)
            let requested = try store.requestCancellation(input.id)
            #expect(requested.status == .running && requested.cancellationRequested)
            try #require(await cancelled.waitForSignal(timeout: .seconds(5)),
                         "The original cancellation monitor must cancel the entered handler.")
            let draining = try #require(try store.receipt(for: input.id))
            #expect(draining.status == .running && draining.cancellationRequested)
            #expect(draining.value == nil)
            await release.signal()
            let result = try #require(try await execution.value)
            #expect(result.status == .succeeded && result.value == expected && result.failure == nil,
                    "An actual successful handler result must survive a cancellation request.")
            #expect(result.cancellationRequested && result.attempt == 1)
            #expect(result.leaseID == nil && result.leaseExpiresAt == nil)
            #expect(try Data(contentsOf: effect) == bytes)
            let cold = HanlinScriptExtensionStore(root: root)
            #expect(try cold.receipt(for: input.id) == result)
            #expect(try cold.pendingCommands().isEmpty)
            let retry = try await HanlinInvocationExecutor(store: cold).execute(input.id) { _ in
                await calls.increment()
                Issue.record("A terminal successful action replayed")
                return .null
            }
            #expect(retry == result)
            #expect(await calls.value() == 1)
        } catch {
            await release.signal()
            execution.cancel()
            _ = try? await execution.value
            throw error
        }
    }


    @Test(arguments: [false, true], ["cleanup", "dispatch", "cancelled", "notStarted"])
    func actualHandlerFailureAfterCancellationKeepsItsOriginalMapping(
        ownedAdmission: Bool, outcome: String
    ) async throws {
        let root = temporaryRoot()
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = HanlinScriptExtensionStore(root: root)
        let input = try command()
        if !ownedAdmission { try store.enqueue(input) }
        let executor = HanlinInvocationExecutor(store: store)
        let entered = InvocationOutcomeSignal()
        let cancelled = InvocationOutcomeSignal()
        let release = InvocationOutcomeSignal()
        let calls = InvocationOutcomeCounter()
        let privateMarker = "PRIVATE_HANDLER_ERROR_MUST_NOT_BE_PERSISTED"
        let blockedParent = root.appendingPathComponent("owned-file-not-a-directory")
        try Data("retained original file".utf8).write(to: blockedParent)

        let handler: HanlinInvocationExecutor.Handler = { _ in
            await calls.increment()
            await entered.signal()
            return try await withTaskCancellationHandler {
                await release.wait()
                #expect(Task.isCancelled)
                switch outcome {
                case "cleanup":
                    // The actual filesystem rejects a child beneath a regular
                    // file. This is a real handler failure after cancellation.
                    do {
                        try Data("uncommitted state".utf8).write(
                            to: blockedParent.appendingPathComponent(privateMarker), options: .atomic)
                        Issue.record("The filesystem failure fixture unexpectedly wrote a child")
                        return .null
                    } catch {
                        #expect((error as NSError).domain == NSCocoaErrorDomain)
                        #expect(!(error is CancellationError))
                        throw error
                    }
                case "dispatch":
                    throw HanlinInvocationDispatchError(.stale, .staleGeneration)
                case "cancelled":
                    throw CancellationError()
                case "notStarted":
                    // Trusted admission performed no package action.
                    throw HanlinInvocationNotStarted()
                default:
                    Issue.record("Unknown outcome fixture")
                    throw CancellationError()
                }
            } onCancel: {
                Task { await cancelled.signal() }
            }
        }
        let execution = Task {
            if ownedAdmission { return try await executor.execute(input, handler: handler) }
            return try await executor.execute(input.id, handler: handler)
        }
        do {
            try #require(await entered.waitForSignal(timeout: .seconds(5)),
                         "The original executor must enter its handler.")
            let requested = try store.requestCancellation(input.id)
            #expect(requested.status == .running && requested.cancellationRequested)
            try #require(await cancelled.waitForSignal(timeout: .seconds(5)),
                         "The original monitor must win and cancel the blocked handler.")
            let draining = try #require(try store.receipt(for: input.id))
            #expect(draining.status == .running && draining.value == nil && draining.failure == nil)
            await release.signal()
            let result = try #require(try await execution.value)
            let expectedStatus: HanlinInvocationReceipt.Status
            let expectedFailure: HanlinInvocationReceipt.Failure?
            switch outcome {
            case "cleanup": expectedStatus = .failed; expectedFailure = .actionFailed
            case "dispatch": expectedStatus = .stale; expectedFailure = .staleGeneration
            case "notStarted" where ownedAdmission:
                expectedStatus = .needsForeground; expectedFailure = .unavailableHost
            default: expectedStatus = .cancelled; expectedFailure = nil
            }
            #expect(result.status == expectedStatus && result.failure == expectedFailure,
                    "A monitor cancellation must preserve the drained handler's real error mapping.")
            #expect(result.value == nil && result.cancellationRequested)
            #expect(result.attempt == (outcome == "notStarted" && !ownedAdmission ? 0 : 1))
            #expect(result.leaseID == nil && result.leaseExpiresAt == nil)
            #expect(try Data(contentsOf: blockedParent) == Data("retained original file".utf8))
            let cold = HanlinScriptExtensionStore(root: root)
            #expect(try cold.receipt(for: input.id) == result)
            #expect(try cold.pendingCommands().isEmpty)
            let record = root.appendingPathComponent("ResumeQueue/Receipts")
                .appendingPathComponent(input.id.uuidString.lowercased() + ".json")
            let persisted = try Data(contentsOf: record)
            #expect(!String(decoding: persisted, as: UTF8.self).contains(privateMarker),
                    "Arbitrary handler error descriptions and paths must not enter durable receipts.")
            let retry = try await HanlinInvocationExecutor(store: cold).execute(input.id) { _ in
                await calls.increment()
                Issue.record("A terminal failed or cancelled action replayed")
                return .null
            }
            #expect(retry == result)
            #expect(await calls.value() == 1)
            #expect(try Data(contentsOf: record) == persisted)
        } catch {
            await release.signal()
            execution.cancel()
            _ = try? await execution.value
            throw error
        }
    }

    @Test func deadlineRemainsExpiredAfterTheActualHandlerDrains() async throws {
        let root = temporaryRoot()
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = HanlinScriptExtensionStore(root: root)
        let input = try command(lifetime: 1.5)
        let entered = InvocationOutcomeSignal()
        let cancelled = InvocationOutcomeSignal()
        let release = InvocationOutcomeSignal()
        let effect = root.appendingPathComponent("deadline-handler-effect.bin")
        let bytes = Data("entered real handler".utf8)
        let execution = Task {
            try await HanlinInvocationExecutor(store: store).execute(input) { _ in
                try bytes.write(to: effect, options: .atomic)
                await entered.signal()
                return await withTaskCancellationHandler {
                    await release.wait()
                    #expect(Task.isCancelled)
                    return .string("late value must not bypass the original deadline")
                } onCancel: {
                    Task { await cancelled.signal() }
                }
            }
        }
        do {
            try #require(await entered.waitForSignal(timeout: .seconds(5)),
                         "The actual handler must enter before its deadline.")
            try #require(await cancelled.waitForSignal(timeout: .seconds(5)),
                         "The original deadline monitor must cancel the entered handler.")
            let draining = try #require(try store.receipt(for: input.id))
            #expect(draining.status == .running && !draining.cancellationRequested)
            #expect(draining.value == nil)
            await release.signal()
            let result = try #require(try await execution.value)
            #expect(result.status == .expired && result.failure == .deadlineExceeded)
            #expect(result.value == nil && !result.cancellationRequested && result.attempt == 1)
            #expect(result.leaseID == nil && result.leaseExpiresAt == nil)
            #expect(try Data(contentsOf: effect) == bytes)
            let cold = HanlinScriptExtensionStore(root: root)
            #expect(try cold.receipt(for: input.id) == result)
            #expect(try cold.pendingCommands().isEmpty)
        } catch {
            await release.signal()
            execution.cancel()
            _ = try? await execution.value
            throw error
        }
    }

    private func temporaryRoot() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(
            "hanlin-invocation-outcome-" + UUID().uuidString, isDirectory: true)
    }

    private func command(lifetime: TimeInterval = 600) throws -> HanlinScriptResumeCommand {
        let now = Date.now
        return .init(id: UUID(), createdAt: now, invocation: .init(identity: .init(
            installedPackageID: try .init(validating: "installed.outcome-test"),
            packageID: try .init(validating: "package.outcome-test"),
            generation: 7, entrypointID: "intents.main"),
            entityID: "action.run", parameters: .string("original input"),
            delivery: .init(appID: try .init(validating: "app.outcome-test"),
                source: .shortcuts, expiresAt: now.addingTimeInterval(lifetime))))
    }
}

private actor InvocationOutcomeSignal {
    private var signaled = false
    private var waiting: [CheckedContinuation<Void, Never>] = []

    func signal() {
        signaled = true
        let pending = waiting
        waiting.removeAll()
        for continuation in pending { continuation.resume() }
    }

    func wait() async {
        if signaled { return }
        await withCheckedContinuation { waiting.append($0) }
    }

    func waitForSignal(timeout: Duration) async -> Bool {
        let clock = ContinuousClock()
        let deadline = clock.now.advanced(by: timeout)
        while !signaled && clock.now < deadline {
            do { try await Task.sleep(for: .milliseconds(5)) }
            catch { return false }
        }
        return signaled
    }
}

private actor InvocationOutcomeCounter {
    private var count = 0
    func increment() { count += 1 }
    func value() -> Int { count }
}
