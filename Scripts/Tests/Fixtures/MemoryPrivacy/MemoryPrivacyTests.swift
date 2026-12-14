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
        print("RESULT_JSON:" + String(decoding: try JSONSerialization.data(withJSONObject: results, options: [.sortedKeys]), as: UTF8.self))
        if results.contains(where: { $0["status"] != "EXECUTED_PASS" }) { exit(1) }
    }
}
