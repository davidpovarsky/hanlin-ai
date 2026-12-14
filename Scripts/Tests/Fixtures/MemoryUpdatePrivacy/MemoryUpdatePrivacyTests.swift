import Foundation
import Darwin

private struct FixtureAccess: Equatable {
    let namespace = "synthetic-authorized-memory"
}

private struct FixtureRequest {
    let conversationID = "synthetic-conversation"
}

private struct FixtureScope {
    let request = FixtureRequest()
}

private enum HanlinAgentProfileContext {
    static let current: String? = "synthetic-agent"
}

private enum FixtureFailure: Error, LocalizedError {
    case sensitiveDetail

    var errorDescription: String? {
        "SYNTHETIC_PRIVATE_DETAIL: /synthetic/account/private-memory.sqlite?token=fixture-only"
    }
}

private final class MemoryArchive {
    var content: String?
    var timestamp: Date
    let visible: Bool

    init(_ content: String, timestamp: Date, visible: Bool = true) {
        self.content = content
        self.timestamp = timestamp
        self.visible = visible
    }

    func isVisible(namespace: String, conversationID: String, profile: String?) -> Bool {
        visible && namespace == "synthetic-authorized-memory"
            && conversationID == "synthetic-conversation" && profile == "synthetic-agent"
    }
}

private struct FetchDescriptor<Model> {
    let predicate: Predicate<Model>
    let sortBy: [SortDescriptor<Model>]
}

@MainActor
private final class MemoryContextFixture {
    var fetchResults: [MemoryArchive] = []
    var fetches = 0
    var failFetch = false

    func fetch(_ descriptor: FetchDescriptor<MemoryArchive>) throws -> [MemoryArchive] {
        fetches += 1
        if failFetch { throw FixtureFailure.sensitiveDetail }
        return fetchResults
    }
}

@MainActor
private final class MemoryFixture {
    let context = MemoryContextFixture()
    var accessChecks = 0
    var scopeChecks = 0
    var rejectAccessCheck: Int?
    var staleScope = false

    func requireMemoryAccess(crossSession: Bool) throws -> FixtureAccess {
        accessChecks += 1
        guard crossSession, accessChecks != rejectAccessCheck else {
            throw FixtureFailure.sensitiveDetail
        }
        return FixtureAccess()
    }

    func originalDataScope(expected: FixtureAccess) throws -> FixtureScope {
        scopeChecks += 1
        if staleScope { throw FixtureFailure.sensitiveDetail }
        return FixtureScope()
    }

    // ORIGINAL_UPDATE_METHOD
}

private enum AssertionFailure: Error {
    case unexpected(String)
}

@main @MainActor
private struct MemoryUpdatePrivacyTests {
    static func main() throws {
        var results: [[String: String]] = []

        func run(_ name: String, _ body: () throws -> Void) {
            do {
                try body()
                results.append(["name": name, "status": "EXECUTED_PASS"])
            } catch {
                results.append(["name": name, "status": "FAILED", "error": String(describing: error)])
            }
        }

        let publicFailure = "更新过程中出现错误 / Error during memory update."
        let original = "העדפה מקורית 🌿"
        let updated = "העדפה מעודכנת 📚"
        let oldDate = Date(timeIntervalSince1970: 1_234)

        run("fetchFailureReturnsPublicMessageWithoutStoreDetail") {
            let fixture = MemoryFixture()
            let record = MemoryArchive(original, timestamp: oldDate)
            fixture.context.fetchResults = [record]
            fixture.context.failFetch = true
            let result = fixture.updateMemory(originalContent: original, updatedContent: updated)
            guard result == publicFailure, !result.contains("SYNTHETIC_PRIVATE_DETAIL"),
                  fixture.context.fetches == 1, fixture.accessChecks == 2,
                  record.content == original, record.timestamp == oldDate else {
                throw AssertionFailure.unexpected("Fetch failure projection changed: \(result)")
            }
        }

        run("initialAccessDenialRetainsOriginalMessageAndDoesNotFetch") {
            let fixture = MemoryFixture()
            let record = MemoryArchive(original, timestamp: oldDate)
            fixture.context.fetchResults = [record]
            fixture.rejectAccessCheck = 1
            let result = fixture.updateMemory(originalContent: original, updatedContent: updated)
            guard result == "Memory access is unavailable for this request.",
                  fixture.accessChecks == 1, fixture.scopeChecks == 0,
                  fixture.context.fetches == 0, record.content == original,
                  record.timestamp == oldDate else {
                throw AssertionFailure.unexpected("Initial denial crossed a boundary: \(result)")
            }
        }

        run("recheckedAccessDenialDoesNotDiscloseOrUpdate") {
            let fixture = MemoryFixture()
            let record = MemoryArchive(original, timestamp: oldDate)
            fixture.context.fetchResults = [record]
            fixture.rejectAccessCheck = 2
            let result = fixture.updateMemory(originalContent: original, updatedContent: updated)
            guard result == publicFailure, !result.contains("SYNTHETIC_PRIVATE_DETAIL"),
                  fixture.accessChecks == 2, fixture.scopeChecks == 0,
                  fixture.context.fetches == 0, record.content == original,
                  record.timestamp == oldDate else {
                throw AssertionFailure.unexpected("Rechecked denial projection changed: \(result)")
            }
        }

        run("staleOriginalScopeDoesNotDiscloseOrUpdate") {
            let fixture = MemoryFixture()
            let record = MemoryArchive(original, timestamp: oldDate)
            fixture.context.fetchResults = [record]
            fixture.staleScope = true
            let result = fixture.updateMemory(originalContent: original, updatedContent: updated)
            guard result == publicFailure, !result.contains("SYNTHETIC_PRIVATE_DETAIL"),
                  fixture.accessChecks == 2, fixture.scopeChecks == 1,
                  fixture.context.fetches == 0, record.content == original,
                  record.timestamp == oldDate else {
                throw AssertionFailure.unexpected("Stale scope projection changed: \(result)")
            }
        }

        run("authorizedUpdatePreservesVisibleFilteringAndOriginalSuccessText") {
            let fixture = MemoryFixture()
            let first = MemoryArchive(original, timestamp: oldDate)
            let second = MemoryArchive(original, timestamp: oldDate)
            let hidden = MemoryArchive(original, timestamp: oldDate, visible: false)
            fixture.context.fetchResults = [first, hidden, second]
            let result = fixture.updateMemory(originalContent: original, updatedContent: updated)
            guard result == "成功将 2 条记忆从 “\(original)” 更新为 “\(updated)”",
                  first.content == updated, second.content == updated,
                  first.timestamp > oldDate, second.timestamp > oldDate,
                  hidden.content == original, hidden.timestamp == oldDate,
                  fixture.accessChecks == 2, fixture.scopeChecks == 1,
                  fixture.context.fetches == 1 else {
                throw AssertionFailure.unexpected("Authorized update semantics changed: \(result)")
            }
        }

        run("noMatchPreservesOriginalMessageAndDoesNotUpdateHiddenRecord") {
            let fixture = MemoryFixture()
            let hidden = MemoryArchive(original, timestamp: oldDate, visible: false)
            fixture.context.fetchResults = [hidden]
            let result = fixture.updateMemory(originalContent: original, updatedContent: updated)
            guard result == "未找到与原记忆 “\(original)” 完全匹配的记录",
                  hidden.content == original, hidden.timestamp == oldDate,
                  fixture.context.fetches == 1 else {
                throw AssertionFailure.unexpected("No-match semantics changed: \(result)")
            }
        }

        let data = try JSONSerialization.data(withJSONObject: results, options: [.sortedKeys])
        print("RESULT_JSON:" + String(decoding: data, as: UTF8.self))
        exit(results.allSatisfy { $0["status"] == "EXECUTED_PASS" } ? 0 : 1)
    }
}
