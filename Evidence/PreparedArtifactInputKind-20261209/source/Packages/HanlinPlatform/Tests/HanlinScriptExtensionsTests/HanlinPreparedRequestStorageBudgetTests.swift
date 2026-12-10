import AppIntents
import CryptoKit
import Darwin
import Foundation
import HanlinPlatformContracts
import HanlinScriptContracts
@testable import HanlinScriptExtensions
import Testing

@Suite("Original prepared-request artifact admission budget")
struct HanlinPreparedRequestStorageBudgetTests {
    private typealias Fixture = HanlinSharedMiniAppRequestTests.Fixture

    @Test func defaultsComeFromTheOriginalAppIntentAndCanonicalMapPolicies() throws {
        let budget = try HanlinPreparedRequestStorageBudget.appIntent()
        let policy = try HanlinScriptExecutionPolicy.standard(for: .appIntent)
        #expect(budget.maximumStorageBytes == policy.maximumStorageBytes)
        #expect(budget.maximumStorageBytes == 1_048_576)
        #expect(budget.maximumArtifacts == HanlinValueLimits.canonical.maximumObjectMembers)
        #expect(budget.maximumArtifacts == 4_096)
    }

    @Test(arguments: ["negativeBytes", "negativeCount", "tooManyMembers"])
    func invalidHostBudgetsAreRejected(reason: String) {
        let bytes: Int64 = reason == "negativeBytes" ? -1 : 1
        let count = reason == "negativeCount" ? -1 :
            (reason == "tooManyMembers" ? HanlinValueLimits.canonical.maximumObjectMembers + 1 : 1)
        #expect(throws: HanlinScriptExtensionStoreError.invalidPreparedRequestBudget) {
            try HanlinPreparedRequestStorageBudget(maximumStorageBytes: bytes, maximumArtifacts: count)
        }
    }

    @Test func independentStoreInstancesKeepOneChargeAndRejectNewGrowthWithoutTouchingGenericArtifacts() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let first = try fixture.request(text: "first request")
        let bytes = try first.encoded()
        let budget = try HanlinPreparedRequestStorageBudget(maximumStorageBytes: Int64(bytes.count), maximumArtifacts: 1)
        let file = try make(first, fixture, budget: budget)
        let url = try #require(file.fileURL)
        let beforeLedger = try Data(contentsOf: ledgerURL(fixture))
        let genericRef = try fixture.store.storeArtifact(data: Data("unrelated original program resource".utf8),
            installedPackageID: fixture.identity.installedPackageID, generation: fixture.identity.generation)
        let genericBytes = try fixture.store.loadVerifiedArtifact(ref: genericRef.ref, sha256: genericRef.sha256,
            installedPackageID: fixture.identity.installedPackageID, generation: fixture.identity.generation)

        let reopened = HanlinScriptExtensionStore(root: fixture.root)
        let reuse = try HanlinSharedMiniAppRequestFile.make(first, store: reopened, now: fixture.now,
            storageBudget: .init(maximumStorageBytes: 0, maximumArtifacts: 0))
        #expect(reuse.fileURL == url)
        let next = try fixture.request(text: "new request")
        #expect(throws: HanlinScriptExtensionStoreError.preparedRequestBudgetExceeded) {
            try HanlinSharedMiniAppRequestFile.make(next, store: reopened, now: fixture.now, storageBudget: budget)
        }
        #expect(try Data(contentsOf: url) == bytes)
        #expect(try Data(contentsOf: ledgerURL(fixture)) == beforeLedger)
        let map = try reservations(fixture)
        let firstReference = try reference(first, fixture)
        #expect(map == [firstReference: Int64(bytes.count)])
        let genericAfter = try reopened.loadVerifiedArtifact(ref: genericRef.ref, sha256: genericRef.sha256,
            installedPackageID: fixture.identity.installedPackageID, generation: fixture.identity.generation)
        #expect(genericAfter == genericBytes)
        let nextURL = try artifactURL(next, fixture)
        #expect(!FileManager.default.fileExists(atPath: nextURL.path))
        #expect(try reopened.pendingCommands().isEmpty)
        #expect(try reopened.receipt(for: first.invocationID) == nil)
        #expect(try reopened.receipt(for: next.invocationID) == nil)
    }

    @Test func concurrentNewRequestsCannotBothSpendTheLastAdmission() async throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let requests = try [fixture.request(text: "one"), fixture.request(text: "two")]
        let sizes = try requests.map { try $0.encoded().count }
        let budget = try HanlinPreparedRequestStorageBudget(maximumStorageBytes: Int64(try #require(sizes.max())), maximumArtifacts: 1)
        let root = fixture.root
        let now = fixture.now
        let gate = PairGate()
        let outcomes = try await withThrowingTaskGroup(of: Outcome.self) { group in
            for request in requests {
                group.addTask {
                    await gate.arrive()
                    let store = HanlinScriptExtensionStore(root: root)
                    do {
                        let file = try HanlinSharedMiniAppRequestFile.make(request, store: store, now: now, storageBudget: budget)
                        return .admitted(request.invocationID, try #require(file.fileURL))
                    } catch let error as HanlinScriptExtensionStoreError {
                        return .rejected(request.invocationID, error)
                    }
                }
            }
            var outcomes: [Outcome] = []
            for try await outcome in group { outcomes.append(outcome) }
            return outcomes
        }
        var accepted = 0
        var rejected = 0
        for outcome in outcomes {
            switch outcome {
            case let .admitted(id, url):
                accepted += 1
                let request = try #require(requests.first { $0.invocationID == id })
                let expected = try request.encoded()
                let actual = try Data(contentsOf: url)
                #expect(actual == expected)
            case let .rejected(id, error):
                rejected += 1
                #expect(error == .preparedRequestBudgetExceeded)
                let request = try #require(requests.first { $0.invocationID == id })
                let rejectedURL = try artifactURL(request, fixture)
                #expect(!FileManager.default.fileExists(atPath: rejectedURL.path))
            }
        }
        #expect(accepted == 1 && rejected == 1)
        #expect(try reservations(fixture).count == 1)
        #expect(try fixture.store.pendingCommands().isEmpty)
    }

    @Test func concurrentIdenticalBytesAreMaterializedOnceAcrossStoreInstances() async throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let request = try fixture.request(text: "same immutable request")
        let bytes = try request.encoded()
        let budget = try HanlinPreparedRequestStorageBudget(maximumStorageBytes: Int64(bytes.count), maximumArtifacts: 1)
        let root = fixture.root
        let now = fixture.now
        let gate = PairGate()
        let urls = try await withThrowingTaskGroup(of: URL.self) { group in
            for _ in 0..<2 {
                group.addTask {
                    await gate.arrive()
                    let file = try HanlinSharedMiniAppRequestFile.make(request,
                        store: HanlinScriptExtensionStore(root: root), now: now, storageBudget: budget)
                    return try #require(file.fileURL)
                }
            }
            var urls: [URL] = []
            for try await url in group { urls.append(url) }
            return urls
        }
        #expect(urls.count == 2 && urls[0] == urls[1])
        #expect(try Data(contentsOf: urls[0]) == bytes)
        let expectedReference = try reference(request, fixture)
        #expect(try reservations(fixture) == [expectedReference: Int64(bytes.count)])
    }

    @Test func aVerifiedLegacyArtifactIsFreeWithoutCreatingAccountingMetadata() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let request = try fixture.request(text: "existing before prepared admission")
        let bytes = try request.encoded()
        let legacy = try fixture.store.materializeResources(
            [HanlinSharedMiniAppRequest.filename: bytes], identity: fixture.identity)
        let file = try make(request, fixture,
            budget: .init(maximumStorageBytes: 0, maximumArtifacts: 0))
        #expect(file.fileURL == legacy[HanlinSharedMiniAppRequest.filename])
        #expect(!FileManager.default.fileExists(atPath: ledgerURL(fixture).deletingLastPathComponent().path))
        #expect(!FileManager.default.fileExists(atPath: markerURL(fixture).path))
        #expect(try fixture.store.pendingCommands().isEmpty)
    }

    @Test func changingGenerationDoesNotResetTheInstalledPackageBudget() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let first = try fixture.request(text: "generation one")
        let bytes = try first.encoded()
        let budget = try HanlinPreparedRequestStorageBudget(maximumStorageBytes: Int64(bytes.count), maximumArtifacts: 1)
        let original = try #require(make(first, fixture, budget: budget).fileURL)
        let before = try Data(contentsOf: ledgerURL(fixture))
        try fixture.publish(generation: 2)
        let identity = HanlinScriptExtensionIdentity(installedPackageID: fixture.identity.installedPackageID,
            packageID: fixture.identity.packageID, generation: 2, entrypointID: fixture.identity.entrypointID)
        let second = try HanlinSharedMiniAppRequest.prepare(identity: identity, actionID: Fixture.actionID,
            inputText: "generation two", store: fixture.store, now: fixture.now,
            expiresAt: fixture.now.addingTimeInterval(600))
        #expect(throws: HanlinScriptExtensionStoreError.preparedRequestBudgetExceeded) {
            try make(second, fixture, budget: budget)
        }
        #expect(try Data(contentsOf: ledgerURL(fixture)) == before)
        #expect(try Data(contentsOf: original) == bytes)
        #expect(try fixture.store.receipt(for: second.invocationID) == nil)
    }

    @Test func anotherInstalledPackageHasItsOwnPreparedAdmissionBudget() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let first = try fixture.request(text: "first installation")
        let firstBytes = try first.encoded()
        _ = try make(first, fixture,
            budget: .init(maximumStorageBytes: Int64(firstBytes.count), maximumArtifacts: 1))
        let firstLedger = try Data(contentsOf: ledgerURL(fixture))

        let identity = HanlinScriptExtensionIdentity(
            installedPackageID: try .init(validating: "installed.second-budget"),
            packageID: try .init(validating: "package.second-budget"),
            generation: 1, entrypointID: fixture.identity.entrypointID)
        let artifact = try fixture.store.storeArtifact(data: fixture.programData,
            installedPackageID: identity.installedPackageID, generation: identity.generation)
        try fixture.store.save(.init(schemaVersion: 2, generatedAt: fixture.now,
            intentEntities: [.init(identity: identity, id: Fixture.actionID, displayName: "Second installed fixture",
                appID: try .init(validating: "app.second-budget"),
                nativePresentation: .init(engine: .expo, programRef: artifact.ref, programSHA256: artifact.sha256))]))
        let second = try HanlinSharedMiniAppRequest.prepare(identity: identity, actionID: Fixture.actionID,
            inputText: "second installation", store: fixture.store, now: fixture.now,
            expiresAt: fixture.now.addingTimeInterval(600))
        let secondBytes = try second.encoded()
        let file = try make(second, fixture,
            budget: .init(maximumStorageBytes: Int64(secondBytes.count), maximumArtifacts: 1))
        let url = try #require(file.fileURL)
        #expect(try Data(contentsOf: url) == secondBytes)
        #expect(try Data(contentsOf: ledgerURL(fixture)) == firstLedger)
        let secondLedger = fixture.root.appending(
            path: "Packages/\(identity.installedPackageID.rawValue)/PreparedShareAdmission/reservations-v1.json")
        let raw = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: secondLedger)) as? [String: Any])
        let map = try #require(raw["artifacts"] as? [String: NSNumber])
        let ref = try reference(second, fixture)
        #expect(map.count == 1 && map[ref]?.int64Value == Int64(secondBytes.count))
        #expect(try fixture.store.pendingCommands().isEmpty)
    }

    @Test func theCountLimitCanRejectGrowthBeforeTheByteLimit() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let first = try fixture.request(text: "count one")
        let second = try fixture.request(text: "count two")
        let budget = try HanlinPreparedRequestStorageBudget(maximumStorageBytes: 1_048_576, maximumArtifacts: 1)
        _ = try make(first, fixture, budget: budget)
        let before = try Data(contentsOf: ledgerURL(fixture))
        #expect(throws: HanlinScriptExtensionStoreError.preparedRequestBudgetExceeded) {
            try make(second, fixture, budget: budget)
        }
        #expect(try Data(contentsOf: ledgerURL(fixture)) == before)
        let rejectedURL = try artifactURL(second, fixture)
        #expect(!FileManager.default.fileExists(atPath: rejectedURL.path))
    }

    @Test(arguments: [false, true])
    func anOversizedExpectedArtifactFailsBeforeReadingOrChangingAccounting(alreadyCharged: Bool) throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let request = try fixture.request(text: "bounded existing artifact read")
        let expected = try request.encoded()
        let url: URL
        if alreadyCharged {
            let file = try make(request, fixture, budget: .appIntent())
            url = try #require(file.fileURL)
        } else {
            let stored = try fixture.store.storeArtifact(data: expected,
                installedPackageID: fixture.identity.installedPackageID,
                generation: fixture.identity.generation)
            url = fixture.root.appending(path: stored.ref)
        }
        let accountingURLs = [markerURL(fixture), ledgerURL(fixture)]
        let before = try accountingURLs.map { path -> Data? in
            if FileManager.default.fileExists(atPath: path.path) { return try Data(contentsOf: path) }
            return nil
        }
        let oversized = Data(repeating: 0x61, count: expected.count + 1)
        try oversized.write(to: url, options: .atomic)
        // Public legacy behavior remains unbounded and reports digest mismatch.
        // The new prepared path has the stricter expected-byte read bound.
        #expect(throws: HanlinScriptExtensionStoreError.integrityMismatch) {
            try fixture.store.storeArtifact(data: expected,
                installedPackageID: fixture.identity.installedPackageID,
                generation: fixture.identity.generation)
        }
        #expect(throws: HanlinScriptExtensionStoreError.artifactTooLarge) {
            try make(request, fixture, budget: .appIntent())
        }
        let after = try accountingURLs.map { path -> Data? in
            if FileManager.default.fileExists(atPath: path.path) { return try Data(contentsOf: path) }
            return nil
        }
        #expect(after == before)
        let retainedCorruptBytes = try Data(contentsOf: url)
        #expect(retainedCorruptBytes == oversized)
        #expect(try fixture.store.pendingCommands().isEmpty)
        #expect(try fixture.store.receipt(for: request.invocationID) == nil)
    }

    @Test(arguments: ["ledger", "directory", "marker"])
    func aPartiallyRemovedAccountingWitnessCannotResetAnExistingCharge(missing: String) throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let request = try fixture.request(text: "retained existing request")
        let file = try make(request, fixture, budget: .appIntent())
        let url = try #require(file.fileURL)
        let expected = try Data(contentsOf: url)
        let removed = missing == "marker" ? markerURL(fixture) :
            (missing == "directory" ? ledgerURL(fixture).deletingLastPathComponent() : ledgerURL(fixture))
        try FileManager.default.removeItem(at: removed)
        #expect(throws: HanlinScriptExtensionStoreError.invalidPreparedRequestAccounting) {
            try make(request, fixture, budget: .appIntent())
        }
        #expect(!FileManager.default.fileExists(atPath: removed.path))
        #expect(try Data(contentsOf: url) == expected)
        // Removing ALL witnesses externally cannot be distinguished from first
        // use. This test does not claim tamper-proof accounting or recovery.
    }

    @Test(arguments: ["duplicateKey", "schema", "foreignReference", "negativeBytes",
                      "sumOverflow", "oversized", "wrongExistingCount", "noncanonical"])
    func malformedAccountingFailsClosedEvenForVerifiedExistingBytes(change: String) throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let request = try fixture.request(text: "existing must not reset bad accounting")
        let bytes = try request.encoded()
        let file = try make(request, fixture, budget: .appIntent())
        let url = try #require(file.fileURL)
        var object = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: ledgerURL(fixture))) as? [String: Any])
        var artifacts = try #require(object["artifacts"] as? [String: Any])
        let ref = try reference(request, fixture)
        switch change {
        case "schema": object["schemaVersion"] = 2
        case "foreignReference":
            artifacts = [ref.replacingOccurrences(of: fixture.identity.installedPackageID.rawValue, with: "installed.foreign"): bytes.count]
        case "negativeBytes": artifacts[ref] = -1
        case "sumOverflow":
            artifacts[ref] = Int64.max
            let other = "Packages/\(fixture.identity.installedPackageID.rawValue)/generations/2/artifacts/" + String(repeating: "b", count: 64)
            artifacts[other] = 1
        case "wrongExistingCount": artifacts[ref] = bytes.count - 1
        default: break
        }
        object["artifacts"] = artifacts
        var corrupt = try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys, .withoutEscapingSlashes])
        if change == "duplicateKey" {
            corrupt.removeLast()
            corrupt.append(Data(",\"schemaVersion\":1}".utf8))
        }
        if change == "noncanonical" { corrupt.append(0x20) }
        if change == "oversized" { corrupt = Data(repeating: 0x20, count: HanlinValueLimits.canonical.maximumPayloadBytes + 1) }
        try corrupt.write(to: ledgerURL(fixture), options: .atomic)
        #expect(throws: HanlinScriptExtensionStoreError.invalidPreparedRequestAccounting) {
            try make(request, fixture, budget: .appIntent())
        }
        #expect(try Data(contentsOf: ledgerURL(fixture)) == corrupt)
        #expect(try Data(contentsOf: url) == bytes)
        #expect(try fixture.store.pendingCommands().isEmpty)
    }

    @Test func aRealArtifactWriteFailureRetainsItsReservationAcrossReopenAndExactRetry() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let request = try fixture.request(text: "reserve before actual filesystem failure")
        let bytes = try request.encoded()
        let budget = try HanlinPreparedRequestStorageBudget(maximumStorageBytes: Int64(bytes.count), maximumArtifacts: 1)
        let artifactDirectory = try artifactURL(request, fixture).deletingLastPathComponent()
        let permissions = try #require(FileManager.default.attributesOfItem(atPath: artifactDirectory.path)[.posixPermissions])
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: artifactDirectory.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: permissions], ofItemAtPath: artifactDirectory.path) }
        do {
            _ = try make(request, fixture, budget: budget)
            Issue.record("Expected the real artifact write to fail under its read-only directory.")
        } catch {
            let cocoa = error as NSError
            let underlying = cocoa.userInfo[NSUnderlyingErrorKey] as? NSError
            #expect((cocoa.domain == NSCocoaErrorDomain && cocoa.code == CocoaError.fileWriteNoPermission.rawValue) ||
                    (cocoa.domain == NSPOSIXErrorDomain && cocoa.code == Int(EACCES)) ||
                    (underlying?.domain == NSPOSIXErrorDomain && underlying?.code == Int(EACCES)))
        }
        try FileManager.default.setAttributes([.posixPermissions: permissions], ofItemAtPath: artifactDirectory.path)
        let reservedURL = try artifactURL(request, fixture)
        #expect(!FileManager.default.fileExists(atPath: reservedURL.path))
        let charged = try reservations(fixture)
        let expectedReference = try reference(request, fixture)
        #expect(charged == [expectedReference: Int64(bytes.count)])
        let retainedLedger = try Data(contentsOf: ledgerURL(fixture))
        let reopened = HanlinScriptExtensionStore(root: fixture.root)
        let different = try fixture.request(text: "must not spend the reserved budget")
        #expect(throws: HanlinScriptExtensionStoreError.preparedRequestBudgetExceeded) {
            try HanlinSharedMiniAppRequestFile.make(different, store: reopened, now: fixture.now, storageBudget: budget)
        }
        let retry = try HanlinSharedMiniAppRequestFile.make(request, store: reopened, now: fixture.now, storageBudget: budget)
        let url = try #require(retry.fileURL)
        #expect(try Data(contentsOf: url) == bytes)
        #expect(try Data(contentsOf: ledgerURL(fixture)) == retainedLedger)
        #expect(try reopened.pendingCommands().isEmpty)
        #expect(try reopened.receipt(for: request.invocationID) == nil)
    }

    @Test(arguments: ["markerOnly", "directoryOnly"])
    func anInterruptedInitializationRequiresExplicitFutureReconciliation(state: String) throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let request = try fixture.request(text: "ambiguous initialization must stay closed")
        if state == "markerOnly" {
            try Data("{\"schemaVersion\":1}".utf8).write(to: markerURL(fixture), options: .atomic)
        } else {
            try FileManager.default.createDirectory(at: ledgerURL(fixture).deletingLastPathComponent(),
                                                   withIntermediateDirectories: true)
        }
        #expect(throws: HanlinScriptExtensionStoreError.invalidPreparedRequestAccounting) {
            try make(request, fixture, budget: .appIntent())
        }
        let reservedURL = try artifactURL(request, fixture)
        #expect(!FileManager.default.fileExists(atPath: reservedURL.path))
        #expect(!FileManager.default.fileExists(atPath: ledgerURL(fixture).path))
    }


    @Test(arguments: ["marker", "ledger"])
    func directoryAccountingLeavesAreRejectedWithoutChangingRetainedRequests(leaf: String) throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let request = try fixture.request(text: "retained request before input-kind rejection")
        let bytes = try request.encoded()
        let budget = try HanlinPreparedRequestStorageBudget(maximumStorageBytes: Int64(bytes.count), maximumArtifacts: 1)
        let file = try make(request, fixture, budget: budget)
        let url = try #require(file.fileURL)
        let beforeMarker = try Data(contentsOf: markerURL(fixture))
        let beforeLedger = try Data(contentsOf: ledgerURL(fixture))
        let next = try fixture.request(text: "must not reset existing accounting")
        let nextURL = try artifactURL(next, fixture)
        let replaced = leaf == "marker" ? markerURL(fixture) : ledgerURL(fixture)
        let retained = leaf == "marker" ? beforeMarker : beforeLedger
        let other = leaf == "marker" ? ledgerURL(fixture) : markerURL(fixture)
        let otherBytes = leaf == "marker" ? beforeLedger : beforeMarker

        try FileManager.default.removeItem(at: replaced)
        try FileManager.default.createDirectory(at: replaced, withIntermediateDirectories: false)
        let sentinel = replaced.appending(path: "private-fixture.txt")
        let sentinelBytes = Data("retain the rejected directory".utf8)
        try sentinelBytes.write(to: sentinel, options: .atomic)
        #expect(throws: HanlinScriptExtensionStoreError.invalidArtifactReference) {
            try make(next, fixture, budget: budget)
        }
        #expect(try replaced.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true)
        #expect(try Data(contentsOf: sentinel) == sentinelBytes)
        #expect(try Data(contentsOf: other) == otherBytes)
        #expect(try Data(contentsOf: url) == bytes)
        #expect(!FileManager.default.fileExists(atPath: nextURL.path))
        #expect(try fixture.store.pendingCommands().isEmpty)
        #expect(try fixture.store.receipt(for: next.invocationID) == nil)

        // Restore only this private fixture's exact original bytes, then prove
        // ordinary reuse and its retained admission charge still have their contract.
        try FileManager.default.removeItem(at: replaced)
        try retained.write(to: replaced, options: .atomic)
        let reuse = try make(request, fixture,
            budget: .init(maximumStorageBytes: 0, maximumArtifacts: 0))
        #expect(reuse.fileURL == url)
        #expect(throws: HanlinScriptExtensionStoreError.preparedRequestBudgetExceeded) {
            try make(next, fixture, budget: budget)
        }
        #expect(try Data(contentsOf: markerURL(fixture)) == beforeMarker)
        #expect(try Data(contentsOf: ledgerURL(fixture)) == beforeLedger)
        #expect(try Data(contentsOf: url) == bytes)
        #expect(!FileManager.default.fileExists(atPath: nextURL.path))
        #expect(try fixture.store.pendingCommands().isEmpty)
        #expect(try fixture.store.receipt(for: request.invocationID) == nil)
        #expect(try fixture.store.receipt(for: next.invocationID) == nil)
    }

    private func make(_ request: HanlinSharedMiniAppRequest, _ fixture: Fixture,
                      budget: HanlinPreparedRequestStorageBudget) throws -> IntentFile {
        try HanlinSharedMiniAppRequestFile.make(request, store: fixture.store,
                                               now: fixture.now, storageBudget: budget)
    }

    private func ledgerURL(_ fixture: Fixture) -> URL {
        fixture.root.appending(path: "Packages/\(fixture.identity.installedPackageID.rawValue)/PreparedShareAdmission/reservations-v1.json")
    }

    private func markerURL(_ fixture: Fixture) -> URL {
        fixture.root.appending(path: "Packages/\(fixture.identity.installedPackageID.rawValue)/prepared-share-admission-v1.json")
    }

    private func reference(_ request: HanlinSharedMiniAppRequest, _ fixture: Fixture) throws -> String {
        let bytes = try request.encoded()
        let digest = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
        let identity = request.command.invocation.identity
        return "Packages/\(identity.installedPackageID.rawValue)/generations/\(identity.generation)/artifacts/\(digest)"
    }

    private func artifactURL(_ request: HanlinSharedMiniAppRequest, _ fixture: Fixture) throws -> URL {
        fixture.root.appending(path: try reference(request, fixture))
    }

    private func reservations(_ fixture: Fixture) throws -> [String: Int64] {
        let object = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: ledgerURL(fixture))) as? [String: Any])
        let map = try #require(object["artifacts"] as? [String: NSNumber])
        return map.mapValues(\.int64Value)
    }

    private enum Outcome: Sendable {
        case admitted(UUID, URL)
        case rejected(UUID, HanlinScriptExtensionStoreError)
    }

    private actor PairGate {
        private var first: CheckedContinuation<Void, Never>?
        func arrive() async {
            if let first {
                self.first = nil
                first.resume()
            } else {
                await withCheckedContinuation { first = $0 }
            }
        }
    }
}
