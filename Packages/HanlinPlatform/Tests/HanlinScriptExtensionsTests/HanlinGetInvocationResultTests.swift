import AppIntents
import Foundation
import HanlinExtensionContracts
import HanlinPlatformContracts
@testable import HanlinScriptExtensions
import Testing
import UniformTypeIdentifiers

@Suite("Exact background MiniApp result")
struct HanlinGetInvocationResultTests {
    @Test func actionDeclaresBackgroundExecutionAndRetainsTheExactIdentifier() throws {
        #expect(HanlinGetInvocationResultIntent.supportedModes == [.background])
        let id = UUID()
        let intent = HanlinGetInvocationResultIntent(invocationID: id)
        #expect(try HanlinInvocationResultFile.invocationID(from: intent.invocationID) == id)
        #expect(try HanlinInvocationResultFile.invocationID(from: id.uuidString.lowercased()) == id)
        for invalid in ["", "latest", "../ResumeQueue", id.uuidString + "/result"] {
            #expect(throws: HanlinGetInvocationResultError.invalidInvocation) {
                try HanlinInvocationResultFile.invocationID(from: invalid)
            }
        }
    }

    @Test(arguments: [
        HanlinValue.string("שלום MiniApps\nשורה שנייה — exact input"),
        .data(Data([0, 255, 128, 10, 42])),
        .object(["integer": .integer(Int64.max), "boolean": .bool(true),
                 "nothing": .null, "nested": .array([.string("עברית"), .integer(-42)])]),
        .array([.integer(9_007_199_254_740_993), .bool(false), .null]),
    ])
    func originalReceiptReturnsNativeBytesOrLosslessJSON(value: HanlinValue) async throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = HanlinScriptExtensionStore(root: root)
        let input = try command()
        let receipt = try #require(try await HanlinInvocationExecutor(store: store).execute(input) { _ in value })
        #expect(receipt.status == .succeeded)
        let reopened = HanlinScriptExtensionStore(root: root)
        let output = try HanlinInvocationResultFile.read(input.id, from: reopened)
        switch value {
        case .string(let text):
            #expect(output.data == Data(text.utf8))
            #expect(output.type == .plainText && output.filename == "MiniApp Result.txt")
        case .data(let bytes):
            #expect(output.data == bytes)
            #expect(output.type == .data && output.filename == "MiniApp Result")
        default:
            #expect(output.type == .json && output.filename == "MiniApp Result.json")
            #expect(try HanlinShortcutValueCodec.decode(String(decoding: output.data, as: UTF8.self),
                                                       as: .json) == value)
        }
        #expect(try reopened.receipt(for: input.id) == receipt)
        #expect(try reopened.pendingCommands().isEmpty)
    }

    @Test func aSuccessfulEmptyResultIsJSONNullAndNestedBinaryIsNotSilentlyEncoded() throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = HanlinScriptExtensionStore(root: root)
        let empty = try command(), nested = try command()
        let emptyClaim = try store.enqueueAndClaim(empty)
        try store.complete(try #require(emptyClaim), status: .succeeded)
        let output = try HanlinInvocationResultFile.read(empty.id, from: store)
        #expect(output.type == .json && output.data == Data("null".utf8))

        let nestedClaim = try store.enqueueAndClaim(nested)
        try store.complete(try #require(nestedClaim), status: .succeeded,
                           value: .object(["bytes": .data(Data([0, 255]))]))
        let before = try store.receipt(for: nested.id)
        #expect(throws: HanlinContractError.binaryNotRepresentable(destination: "json", path: "/bytes")) {
            try HanlinInvocationResultFile.read(nested.id, from: store)
        }
        #expect(try store.receipt(for: nested.id) == before)
    }

    @Test func pendingAndAcknowledgedInvocationsDoNotBecomeSuccessfulResults() throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = HanlinScriptExtensionStore(root: root)
        let input = try command()
        try store.enqueue(input)
        for status in [HanlinInvocationReceipt.Status.queued, .running] {
            if status == .running { _ = try #require(try store.claim(input.id)) }
            let before = try #require(try store.receipt(for: input.id))
            #expect(before.status == status)
            #expect(throws: HanlinGetInvocationResultError.notFinished) {
                try HanlinInvocationResultFile.read(input.id, from: store)
            }
            #expect(try store.receipt(for: input.id) == before)
        }

        let acknowledged = try command()
        try store.enqueue(acknowledged)
        try store.acknowledge(acknowledged.id)
        let before = try store.receipt(for: acknowledged.id)
        #expect(throws: HanlinGetInvocationResultError.unsuccessful(.acknowledged)) {
            try HanlinInvocationResultFile.read(acknowledged.id, from: store)
        }
        #expect(try store.receipt(for: acknowledged.id) == before)
    }

    @Test(arguments: [HanlinInvocationReceipt.Status.failed, .stale, .expired, .deferred, .needsForeground])
    func terminalFailuresNeverExposeAValue(status: HanlinInvocationReceipt.Status) throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = HanlinScriptExtensionStore(root: root)
        let input = try command()
        let claim = try #require(try store.enqueueAndClaim(input))
        try store.complete(claim, status: status, value: .string("MUST_NOT_BE_RETURNED"), failure: .actionFailed)
        let before = try store.receipt(for: input.id)
        #expect(throws: HanlinGetInvocationResultError.unsuccessful(status)) {
            try HanlinInvocationResultFile.read(input.id, from: store)
        }
        #expect(try store.receipt(for: input.id) == before)
    }

    @Test func realCancellationAndSuccessfulCompletionKeepTheirOriginalOutcomes() throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = HanlinScriptExtensionStore(root: root)
        let cancelled = try command()
        try store.enqueue(cancelled)
        let cancelledReceipt = try store.requestCancellation(cancelled.id)
        #expect(cancelledReceipt.invocationID == cancelled.id)
        #expect(cancelledReceipt.status == .cancelled && cancelledReceipt.cancellationRequested)
        #expect(cancelledReceipt.value == nil && cancelledReceipt.failure == nil)
        #expect(cancelledReceipt.attempt == 0 && cancelledReceipt.leaseID == nil)
        let persistedCancellation = try #require(try store.receipt(for: cancelled.id))
        // The original milliseconds-since-1970 codec can normalize a Date's
        // binary precision. Compare its complete canonical receipt, then prove
        // the lookup leaves both the decoded receipt and exact record bytes unchanged.
        let canonicalCancellation = try HanlinScriptExtensionStore.decoded(
            HanlinInvocationReceipt.self, from: HanlinScriptExtensionStore.encoded(cancelledReceipt))
        #expect(persistedCancellation == canonicalCancellation)
        let cancelledBytes = try recordBytes(in: store)
        #expect(!cancelledBytes.isEmpty)
        #expect(throws: CancellationError.self) {
            try HanlinInvocationResultFile.read(cancelled.id, from: store)
        }
        #expect(try store.receipt(for: cancelled.id) == persistedCancellation)
        #expect(try recordBytes(in: store) == cancelledBytes)

        let completed = try command()
        let claim = try #require(try store.enqueueAndClaim(completed))
        _ = try store.requestCancellation(completed.id)
        try store.complete(claim, status: .succeeded, value: .string("ACTUAL_COMPLETED_RESULT"))
        let before = try #require(try store.receipt(for: completed.id))
        #expect(before.status == .succeeded && before.cancellationRequested)
        let completedBytes = try recordBytes(in: store)
        #expect(try HanlinInvocationResultFile.read(completed.id, from: store).data == Data("ACTUAL_COMPLETED_RESULT".utf8))
        #expect(try store.receipt(for: completed.id) == before)
        #expect(try recordBytes(in: store) == completedBytes)
    }

    @Test func parallelReadsUseOnlyTheirOwnUUIDWithoutReplayOrNamespaceFallback() async throws {
        let root = temporaryRoot(), otherRoot = temporaryRoot()
        defer {
            try? FileManager.default.removeItem(at: root)
            try? FileManager.default.removeItem(at: otherRoot)
        }
        let store = HanlinScriptExtensionStore(root: root)
        let first = try command(), second = try command()
        let executor = HanlinInvocationExecutor(store: store)
        async let one = executor.execute(first) { _ in .string("FIRST_ACTUAL_RESULT") }
        async let two = executor.execute(second) { _ in .string("SECOND_ACTUAL_RESULT") }
        let receipts = try await (one, two)
        #expect(receipts.0?.attempt == 1 && receipts.1?.attempt == 1)
        let cold = HanlinScriptExtensionStore(root: root)
        try await withThrowingTaskGroup(of: Void.self) { group in
            for _ in 0..<8 {
                for (id, expected) in [(first.id, "FIRST_ACTUAL_RESULT"), (second.id, "SECOND_ACTUAL_RESULT")] {
                    group.addTask {
                        let output = try HanlinInvocationResultFile.read(id, from: cold)
                        #expect(output.data == Data(expected.utf8))
                    }
                }
            }
            try await group.waitForAll()
        }
        #expect(try cold.receipt(for: first.id) == receipts.0)
        #expect(try cold.receipt(for: second.id) == receipts.1)
        #expect(try cold.pendingCommands().isEmpty)
        #expect(throws: HanlinGetInvocationResultError.missing) {
            try HanlinInvocationResultFile.read(UUID(), from: cold)
        }
        #expect(throws: HanlinGetInvocationResultError.missing) {
            try HanlinInvocationResultFile.read(first.id, from: HanlinScriptExtensionStore(root: otherRoot))
        }
    }

    @Test func preCancelledReaderTaskPreservesBothInvocationsAndAllowsAnExactRetry() async throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = HanlinScriptExtensionStore(root: root)
        let selected = try command(), other = try command()
        #expect(selected.id != other.id)
        let selectedClaim = try #require(try store.enqueueAndClaim(selected))
        let otherClaim = try #require(try store.enqueueAndClaim(other))
        try store.complete(selectedClaim, status: .succeeded, value: .string("SELECTED_RESULT"))
        try store.complete(otherClaim, status: .succeeded, value: .string("OTHER_RESULT"))
        let selectedBefore = try #require(try store.receipt(for: selected.id))
        let otherBefore = try #require(try store.receipt(for: other.id))
        #expect(selectedBefore.status == .succeeded && otherBefore.status == .succeeded)
        let recordsBefore = try recordBytes(in: store)
        #expect(!recordsBefore.isEmpty)

        let selectedID = selected.id
        let reader = Task<Void, Error> {
            // Self-cancellation precedes the original synchronous read; no scheduling race.
            withUnsafeCurrentTask { $0?.cancel() }
            #expect(Task.isCancelled)
            _ = try HanlinInvocationResultFile.read(selectedID, from: store)
        }
        do {
            try await reader.value
            Issue.record("A pre-cancelled result reader returned a file.")
        } catch is CancellationError {}

        #expect(!Task.isCancelled)
        #expect(try store.receipt(for: selected.id) == selectedBefore)
        #expect(try store.receipt(for: other.id) == otherBefore)
        #expect(try recordBytes(in: store) == recordsBefore)
        #expect(try HanlinInvocationResultFile.read(selected.id, from: store).data == Data("SELECTED_RESULT".utf8))
        #expect(try HanlinInvocationResultFile.read(other.id, from: store).data == Data("OTHER_RESULT".utf8))
        #expect(try store.receipt(for: selected.id) == selectedBefore)
        #expect(try store.receipt(for: other.id) == otherBefore)
        #expect(try recordBytes(in: store) == recordsBefore)
    }

    @Test func legacyWaitPreservesARealCancelledReceiptAndTheOtherInvocation() async throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = HanlinScriptExtensionStore(root: root)
        let cancelled = try command(), other = try command()
        try store.enqueue(cancelled)
        _ = try store.requestCancellation(cancelled.id)
        let otherClaim = try #require(try store.enqueueAndClaim(other))
        try store.complete(otherClaim, status: .succeeded, value: .string("OTHER_WAIT_RESULT"))
        let cancelledBefore = try #require(try store.receipt(for: cancelled.id))
        let otherBefore = try #require(try store.receipt(for: other.id))
        #expect(cancelledBefore.status == .cancelled && cancelledBefore.cancellationRequested)
        #expect(otherBefore.status == .succeeded)
        let beforeBytes = try recordBytes(in: store)
        #expect(!beforeBytes.isEmpty && !Task.isCancelled)

        do {
            _ = try await HanlinAwaitInvocationResultIntent.waitForResult(cancelled.id, from: store)
            Issue.record("A cancelled invocation returned a legacy Wait result.")
        } catch is CancellationError {}
        #expect(try store.receipt(for: cancelled.id) == cancelledBefore)
        #expect(try store.receipt(for: other.id) == otherBefore)
        #expect(try recordBytes(in: store) == beforeBytes)

        let result = try await HanlinAwaitInvocationResultIntent.waitForResult(other.id, from: store)
        #expect(result == "OTHER_WAIT_RESULT")
        #expect(try store.receipt(for: cancelled.id) == cancelledBefore)
        #expect(try store.receipt(for: other.id) == otherBefore)
        #expect(try recordBytes(in: store) == beforeBytes)
    }

    @Test(arguments: ["text", "data", "json"])
    func legacyWaitKeepsSucceededValuesAfterCancellationRequestAndTheOriginalDeadline(format: String) async throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = HanlinScriptExtensionStore(root: root)
        let fixtures: [String: (HanlinValue, String)] = [
            "text": (.string("תוצאה מקורית"), "תוצאה מקורית"),
            "data": (.data(Data([0, 255, 10])), "AP8K"),
            "json": (.object(["a": .integer(7), "b": .bool(true)]), #"{"a":7,"b":true}"#)
        ]
        let (value, expected) = try #require(fixtures[format])
        let original = try command()
        let delivery = try #require(original.invocation.delivery)
        let createdAt = Date(timeIntervalSince1970: 1_700_000_000)
        let expiresAt = createdAt.addingTimeInterval(600)
        let historical = HanlinScriptResumeCommand(
            id: original.id, createdAt: createdAt,
            invocation: .init(identity: original.invocation.identity,
                entityID: original.invocation.entityID, parameters: original.invocation.parameters,
                delivery: .init(appID: delivery.appID, source: .shortcuts, expiresAt: expiresAt)))
        let claim = try #require(try store.enqueueAndClaim(historical, now: createdAt.addingTimeInterval(1)))
        _ = try store.requestCancellation(historical.id, now: createdAt.addingTimeInterval(2))
        try store.complete(claim, status: .succeeded, value: value, now: createdAt.addingTimeInterval(3))
        let before = try #require(try store.receipt(for: historical.id))
        #expect(before.status == .succeeded && before.cancellationRequested)
        #expect(expiresAt < .now && !Task.isCancelled)
        let beforeBytes = try recordBytes(in: store)
        #expect(!beforeBytes.isEmpty)

        let result = try await HanlinAwaitInvocationResultIntent.waitForResult(historical.id, from: store)
        #expect(result == expected)
        #expect(try store.receipt(for: historical.id) == before)
        #expect(try recordBytes(in: store) == beforeBytes)
    }

    @Test func preCancelledPublicGetPreservesUUIDValidationBeforeHostResolution() async throws {
        try #require(!Task.isCancelled)
        // The original package test process has no app-owned host configuration.
        try #require(Bundle.main.object(
            forInfoDictionaryKey: HanlinExtensionHostConfiguration.infoDictionaryKey) == nil)
        let validID = UUID()
        do {
            _ = try await HanlinGetInvocationResultIntent(invocationID: validID).perform()
            Issue.record("An unconfigured package test host unexpectedly returned a public Get result.")
            return
        } catch HanlinExtensionConfigurationError.notConfigured {}

        for invalid in ["", "latest", "../ResumeQueue", validID.uuidString + "/result"] {
            let invalidReader = Task<Void, Error> {
                var intent = HanlinGetInvocationResultIntent()
                intent.invocationID = invalid
                withUnsafeCurrentTask { $0?.cancel() }
                try #require(Task.isCancelled)
                _ = try await intent.perform()
            }
            do {
                try await invalidReader.value
                Issue.record("A pre-cancelled public Get accepted an invalid invocation identifier.")
            } catch HanlinGetInvocationResultError.invalidInvocation {}
            try #require(!Task.isCancelled)
        }

        let reader = Task<Void, Error> {
            let intent = HanlinGetInvocationResultIntent(invocationID: validID)
            // Cancel this task before its first public perform await; no scheduling race.
            withUnsafeCurrentTask { $0?.cancel() }
            try #require(Task.isCancelled)
            _ = try await intent.perform()
        }
        do {
            try await reader.value
            Issue.record("A pre-cancelled public Get returned a file.")
        } catch is CancellationError {}
        #expect(!Task.isCancelled)
    }

    private func recordBytes(in store: HanlinScriptExtensionStore) throws -> [String: Data] {
        let files = try #require(FileManager.default.enumerator(
            at: store.commandRoot, includingPropertiesForKeys: [.isRegularFileKey]))
        var result: [String: Data] = [:]
        for case let file as URL in files {
            if try file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true {
                result[file.path] = try Data(contentsOf: file)
            }
        }
        return result
    }

    private func temporaryRoot() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(
            "hanlin-get-invocation-result-" + UUID().uuidString, isDirectory: true)
    }

    private func command() throws -> HanlinScriptResumeCommand {
        let now = Date.now
        return .init(id: UUID(), createdAt: now, invocation: .init(identity: .init(
            installedPackageID: try .init(validating: "installed.result-test"),
            packageID: try .init(validating: "package.result-test"),
            generation: 7, entrypointID: "intents.main"),
            entityID: "action.run", parameters: .string("original input"),
            delivery: .init(appID: try .init(validating: "app.result-test"),
                            source: .shortcuts, expiresAt: now.addingTimeInterval(600))))
    }
}

extension HanlinGetInvocationResultTests {
    @Test func preCancelledPublicWaitStopsBeforeHostResolution() async throws {
        try #require(!Task.isCancelled)
        #expect(HanlinAwaitInvocationResultIntent.openAppWhenRun)
        // The original package test process has no app-owned host configuration.
        try #require(Bundle.main.object(
            forInfoDictionaryKey: HanlinExtensionHostConfiguration.infoDictionaryKey) == nil)
        let id = UUID().uuidString
        var ordinary = HanlinAwaitInvocationResultIntent()
        ordinary.invocationID = id
        do {
            _ = try await ordinary.perform()
            Issue.record("An unconfigured package test host unexpectedly returned a public wait result.")
            return
        } catch HanlinExtensionConfigurationError.notConfigured {}

        let request = Task<Void, Error> {
            var intent = HanlinAwaitInvocationResultIntent()
            intent.invocationID = id
            // Cancel before the public perform await; no scheduling race or host injection.
            withUnsafeCurrentTask { $0?.cancel() }
            try #require(Task.isCancelled)
            _ = try await intent.perform()
        }
        do {
            try await request.value
            Issue.record("A pre-cancelled public wait returned a result.")
        } catch is CancellationError {}
        #expect(!Task.isCancelled)
    }
}
