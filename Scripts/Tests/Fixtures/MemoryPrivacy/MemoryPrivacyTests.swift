import Foundation

// Synthetic boundary values only. The complete production retrieval method is
// inserted below unchanged; this fixture does not implement its ranking logic.
private struct FixtureAccess: Equatable { let namespace = "synthetic-authorized-memory" }
@MainActor
private protocol HanlinMemoryStore {
    func read(namespace: String) async throws -> [String]
}
private enum FixtureFailure: Error, LocalizedError {
    case sensitiveDetail
    var errorDescription: String? { "SYNTHETIC_PRIVATE_DETAIL: fixture-only store/access failure" }
}
@MainActor
private final class MemoryFixture: HanlinMemoryStore {
    var accessChecks = 0
    var reads = 0
    var rejectAccessCheck: Int?
    var failRead = false
    var memories: [String] = ["  orchid grows here  "]

    func requireMemoryAccess(crossSession: Bool, expected: FixtureAccess? = nil) throws -> FixtureAccess {
        accessChecks += 1
        if accessChecks == rejectAccessCheck { throw FixtureFailure.sensitiveDetail }
        return FixtureAccess()
    }
    func read(namespace: String) async throws -> [String] {
        reads += 1
        if failRead { throw FixtureFailure.sensitiveDetail }
        return memories
    }

    // ORIGINAL_RETRIEVAL_METHOD
}
private enum AssertionFailure: Error { case unexpected(String) }

@main @MainActor
private struct MemoryPrivacyTests {
    static func main() async throws {
        var results: [[String: String]] = []
        func run(_ name: String, _ body: () async throws -> Void) async {
            do {
                try await body()
                results.append(["name": name, "status": "EXECUTED_PASS"])
            } catch {
                results.append(["name": name, "status": "FAILED", "error": String(describing: error)])
            }
        }
        let publicFailure = "检索过程中出现了错误 / Error during memory retrieval."
        await run("storeFailureReturnsBoundedPublicMessage") {
            let fixture = MemoryFixture()
            fixture.failRead = true
            let result = await fixture.retrieveMemory(keyword: "orchid")
            guard result == publicFailure, !result.contains("SYNTHETIC_PRIVATE_DETAIL"),
                  fixture.reads == 1 else {
                throw AssertionFailure.unexpected("Store failure returned non-public detail: \(result)")
            }
        }
        await run("revokedAccessAfterReadDoesNotReturnPrivateErrorOrMemory") {
            let fixture = MemoryFixture()
            fixture.rejectAccessCheck = 2
            let result = await fixture.retrieveMemory(keyword: "orchid")
            guard result == publicFailure, !result.contains("SYNTHETIC_PRIVATE_DETAIL"),
                  !result.contains("grows here"), fixture.reads == 1, fixture.accessChecks == 2 else {
                throw AssertionFailure.unexpected("Post-read access failure projection: \(result)")
            }
        }
        await run("initialAccessDenialReadsNothing") {
            let fixture = MemoryFixture()
            fixture.rejectAccessCheck = 1
            let result = await fixture.retrieveMemory(keyword: "orchid")
            guard result.isEmpty, fixture.reads == 0 else {
                throw AssertionFailure.unexpected("Initial access denial must stop before the store")
            }
        }
        await run("authorizedSuccessfulReadRetainsOriginalMemory") {
            let fixture = MemoryFixture()
            let result = await fixture.retrieveMemory(keyword: "orchid")
            guard result == "orchid grows here", fixture.reads == 1, fixture.accessChecks == 2 else {
                throw AssertionFailure.unexpected("Allowed memory changed: \(result)")
            }
        }
        await run("emptyQueryRetainsOriginalNoReadBehavior") {
            let fixture = MemoryFixture()
            let result = await fixture.retrieveMemory(keyword: "   ")
            guard result == "请输入有效关键词 / Please enter valid keywords.", fixture.reads == 0 else {
                throw AssertionFailure.unexpected("Empty query behavior changed: \(result)")
            }
        }
        // Conservative automatic recall policy: whole records, original rank,
        // at most eight records and 16 KiB UTF-8 including original separators.
        await run("recallCapsWholeRecordsAtEight") {
            let fixture = MemoryFixture()
            fixture.memories = (0..<12).map { "orchid note \(String(format: "%02d", $0))" }
            let result = await fixture.retrieveMemory(keyword: "orchid")
            guard result == fixture.memories.prefix(8).joined(separator: "\n\n") else {
                throw AssertionFailure.unexpected("Recall did not retain exactly the first eight ranked records")
            }
        }
        await run("recallCountsExactUTF8BoundaryAndSeparators") {
            let fixture = MemoryFixture()
            let first = "orchid " + String(repeating: "x", count: 8_184)
            let second = "orchid " + String(repeating: "y", count: 8_184)
            fixture.memories = [first, second, "orchid tail"]
            let result = await fixture.retrieveMemory(keyword: "orchid")
            guard result == [first, second].joined(separator: "\n\n"),
                  result.utf8.count == 16_384 else {
                throw AssertionFailure.unexpected("Exact UTF-8 boundary must include both separators")
            }
        }
        await run("recallPreservesHebrewAndEmojiAsWholeRecords") {
            let fixture = MemoryFixture()
            let first = "סחלב " + String(repeating: "אב🍎", count: 1_000)
            let second = "סחלב " + String(repeating: "גד🍐", count: 1_000)
            let third = "סחלב " + String(repeating: "וז🍋", count: 100)
            fixture.memories = [first, second, third]
            let result = await fixture.retrieveMemory(keyword: "סחלב")
            guard result == [first, second].joined(separator: "\n\n"),
                  result.utf8.count <= 16_384,
                  result.utf8.count + 2 + third.utf8.count > 16_384 else {
                throw AssertionFailure.unexpected("Hebrew/emoji records were cut or the byte budget was exceeded")
            }
        }
        await run("recallSkipsOversizedRecordAndRetainsValidOne") {
            let fixture = MemoryFixture()
            fixture.memories = ["orchid " + String(repeating: "x", count: 16_384), "orchid safe record"]
            let result = await fixture.retrieveMemory(keyword: "orchid")
            guard result == "orchid safe record" else {
                throw AssertionFailure.unexpected("An oversized record must not displace a complete eligible record")
            }
        }
        await run("recallFitsLaterRecordWithoutTruncatingSkippedOne") {
            let fixture = MemoryFixture()
            let first = "orchid " + String(repeating: "x", count: 15_993)
            let middle = "orchid " + String(repeating: "y", count: 493)
            let last = "orchid " + String(repeating: "z", count: 93)
            fixture.memories = [first, middle, last]
            let result = await fixture.retrieveMemory(keyword: "orchid")
            guard result == [first, last].joined(separator: "\n\n"),
                  result.utf8.count == 16_102 else {
                throw AssertionFailure.unexpected("Whole-record selection did not preserve order across a skipped record")
            }
        }
        await run("recallReturnsNoContextWhenEveryRecordExceedsBudget") {
            let fixture = MemoryFixture()
            fixture.memories = ["orchid " + String(repeating: "x", count: 16_384),
                                "orchid " + String(repeating: "y", count: 16_384)]
            let result = await fixture.retrieveMemory(keyword: "orchid")
            guard result.isEmpty, fixture.reads == 1, fixture.accessChecks == 2 else {
                throw AssertionFailure.unexpected("An oversized record must never be cut into a partial memory")
            }
        }
        await run("recallTrimsBeforeBudgetingWholeRecord") {
            let fixture = MemoryFixture()
            let wholeRecord = "orchid " + String(repeating: "x", count: 16_377)
            fixture.memories = ["  " + wholeRecord + " \n", "orchid tail"]
            let result = await fixture.retrieveMemory(keyword: "orchid")
            guard result == wholeRecord, result.utf8.count == 16_384 else {
                throw AssertionFailure.unexpected("Whitespace trimming changed the original whole-record budget")
            }
        }
        await run("recallSmallResultsPreserveRankingAndSeparator") {
            let fixture = MemoryFixture()
            fixture.memories = ["orchid", "orchid garden"]
            let result = await fixture.retrieveMemory(keyword: "orchid garden")
            guard result == "orchid garden\n\norchid" else {
                throw AssertionFailure.unexpected("The existing ranking or original separator changed")
            }
        }
        print("RESULT_JSON:" + String(decoding: try JSONSerialization.data(withJSONObject: results, options: [.sortedKeys]), as: UTF8.self))
        if results.contains(where: { $0["status"] != "EXECUTED_PASS" }) { exit(1) }
    }
}
