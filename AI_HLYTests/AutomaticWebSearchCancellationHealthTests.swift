import Foundation
import Testing
#if canImport(HanlinCacheProof)
@testable import HanlinCacheProof
#else
@testable import AI_Hanlin
#endif

@Suite("Automatic search cancelled-provider health", .timeLimit(.minutes(1)))
struct AutomaticWebSearchCancellationHealthTests {
    private typealias SearchTask = Task<(ParsedSearchResult, String), any Error>
    private static let query = "זמני תפילה ירושלים"
    private static let fixedDate = Date(timeIntervalSince1970: 1_000_000)

    enum Completion: String, CaseIterable, Sendable {
        case empty, irrelevant, valid

        var results: [WebSearchResult] {
            switch self {
            case .empty:
                return []
            case .irrelevant:
                return [
                    WebSearchResult(
                        title: "Grand Hotel Jerusalem",
                        url: "https://hotels.example/jerusalem",
                        snippet: "Book luxury rooms, suites, and vacation packages in Jerusalem.",
                        sourceBackend: "controlled"
                    )
                ]
            case .valid:
                return [
                    WebSearchResult(
                        title: "זמני תפילה בירושלים",
                        url: "https://prayer.example/jerusalem",
                        snippet: "זמני תפילה הלכתיים בירושלים: שחרית, מנחה, ערבית, נץ החמה ושקיעה.",
                        sourceBackend: "controlled"
                    )
                ]
            }
        }
    }

    /// Deliberately returns a response after cancellation. This models the
    /// original provider boundary when a response/decoding completion arrives
    /// after cancellation; it does not replace the coordinator or its policy.
    private actor ControlledProvider: WebSearchProvider {
        let providerID = "controlled"
        let displayName = "Controlled"
        private let rateLimitSecondCall: Bool
        private var pending: CheckedContinuation<[WebSearchResult], any Error>?
        private var discarded = false
        private(set) var calls = 0
        private(set) var observedCancellation = false

        init(rateLimitSecondCall: Bool = false) {
            self.rateLimitSecondCall = rateLimitSecondCall
        }

        func search(query: String, count: Int, timeout: TimeInterval) async throws -> [WebSearchResult] {
            calls += 1
            if discarded { throw CancellationError() }
            if rateLimitSecondCall, calls == 2 {
                throw AutomaticSearchError.rateLimited(retryAfter: 120)
            }
            return try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { continuation in
                    if discarded {
                        continuation.resume(throwing: CancellationError())
                    } else {
                        precondition(pending == nil, "Only one controlled response may be pending")
                        pending = continuation
                    }
                }
            } onCancel: {
                Task { await self.recordCancellation() }
            }
        }

        var hasPendingResponse: Bool { pending != nil }

        func finish(with completion: Completion) {
            let continuation = pending
            pending = nil
            continuation?.resume(returning: completion.results)
        }

        func discard() {
            discarded = true
            let continuation = pending
            pending = nil
            continuation?.resume(throwing: CancellationError())
        }

        private func recordCancellation() {
            observedCancellation = true
        }
    }

    private func coordinator(_ provider: ControlledProvider) -> AutomaticWebSearchCoordinator {
        AutomaticWebSearchCoordinator(
            providers: [provider],
            clock: { Self.fixedDate },
            overallSearchDeadline: 20
        )
    }

    private func waitUntil(
        _ message: String,
        _ condition: @escaping @Sendable () async -> Bool
    ) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(10))
        while !(await condition()), ContinuousClock.now < deadline {
            try Task.checkCancellation()
            await Task.yield()
        }
        try #require(await condition(), Comment(rawValue: message))
    }

    private func requireCancellation(_ task: SearchTask) async throws {
        do {
            _ = try await task.value
            Issue.record("The cancelled original search returned a successful result")
        } catch is CancellationError {
            return
        } catch let error as AutomaticSearchError where error == .cancelled {
            return
        }
    }

    private func cleanUp(_ task: SearchTask, provider: ControlledProvider) async {
        task.cancel()
        await provider.discard()
        _ = try? await task.value
    }

    @Test(arguments: Completion.allCases)
    func cancelledLateCompletionDoesNotChangeProviderHealth(_ completion: Completion) async throws {
        let provider = ControlledProvider()
        let search = coordinator(provider)
        let task = Task {
            try await search.search(query: Self.query, bypassCache: true)
        }
        do {
            try await waitUntil("The original provider must be awaiting its controlled response") {
                await provider.hasPendingResponse
            }
            task.cancel()
            try await waitUntil("Cancellation must reach the original provider task before it returns") {
                await provider.observedCancellation
            }
            await provider.finish(with: completion)
            // The bypass uses the original structured task group. Awaiting its
            // parent joins the provider child before reading the health table.
            try await requireCancellation(task)

            let health = try #require(await search.getProviderHealth(providerID: provider.providerID))
            #expect(health.failureCount == 0)
            #expect(health.cooldownUntil == nil)
            #expect(health.lastError == nil)
            #expect(health.lastLatency == nil)
            #expect(health.isAvailable(at: Self.fixedDate))
            let cache = await search.cacheStatistics()
            #expect(cache.entries == 0)
            #expect(cache.inFlightRequests == 0 && cache.waitingCallers == 0)
            #expect(cache.bypasses == 1)
            #expect(await provider.calls == 1)
        } catch {
            await cleanUp(task, provider: provider)
            throw error
        }
    }

    @Test
    func cancelledLateSuccessDoesNotEraseNewerProviderFailure() async throws {
        let provider = ControlledProvider(rateLimitSecondCall: true)
        let search = coordinator(provider)
        let older = Task {
            try await search.search(query: Self.query, bypassCache: true)
        }
        do {
            try await waitUntil("The older provider response must remain pending") {
                await provider.hasPendingResponse
            }
            do {
                _ = try await search.search(query: Self.query, bypassCache: true)
                Issue.record("The newer rate-limited request unexpectedly succeeded")
            } catch let error as AutomaticSearchError {
                guard case .allProvidersFailed(let reasons) = error else { throw error }
                #expect(reasons.count == 1)
            }
            let before = try #require(await search.getProviderHealth(providerID: provider.providerID))
            #expect(before.failureCount == 1)
            #expect(before.cooldownUntil == Self.fixedDate.addingTimeInterval(120))
            #expect(before.lastError != nil)
            #expect(before.lastLatency == nil)

            older.cancel()
            try await waitUntil("Cancellation must precede the older valid completion") {
                await provider.observedCancellation
            }
            await provider.finish(with: .valid)
            try await requireCancellation(older)

            let after = try #require(await search.getProviderHealth(providerID: provider.providerID))
            #expect(after.failureCount == before.failureCount)
            #expect(after.cooldownUntil == before.cooldownUntil)
            #expect(after.lastError == before.lastError)
            #expect(after.lastLatency == before.lastLatency)
            #expect(!after.isAvailable(at: Self.fixedDate))
            #expect(await provider.calls == 2)
            #expect(await search.cacheStatistics().entries == 0)
        } catch {
            await cleanUp(older, provider: provider)
            throw error
        }
    }

    @Test(arguments: Completion.allCases)
    func uncancelledProviderCompletionsRetainOriginalHealthSemantics(_ completion: Completion) async throws {
        let provider = ControlledProvider()
        let search = coordinator(provider)
        let task = Task {
            try await search.search(query: Self.query)
        }
        do {
            try await waitUntil("The original provider must receive the noncancelled request") {
                await provider.hasPendingResponse
            }
            await provider.finish(with: completion)
            switch completion {
            case .valid:
                let (result, backend) = try await task.value
                #expect(result.links == ["https://prayer.example/jerusalem"])
                #expect(backend == "Automatic (Controlled)")
            case .empty, .irrelevant:
                do {
                    _ = try await task.value
                    Issue.record("The original coordinator accepted an invalid provider result")
                } catch let error as AutomaticSearchError {
                    guard case .allProvidersFailed(let reasons) = error else { throw error }
                    #expect(reasons.count == 1)
                }
            }

            let health = try #require(await search.getProviderHealth(providerID: provider.providerID))
            let cache = await search.cacheStatistics()
            switch completion {
            case .valid:
                #expect(health.failureCount == 0 && health.cooldownUntil == nil)
                #expect(health.lastError == nil && health.lastLatency == 0)
                #expect(cache.entries == 1)
            case .empty, .irrelevant:
                #expect(health.failureCount == 1)
                #expect(health.cooldownUntil == Self.fixedDate.addingTimeInterval(60))
                #expect(health.lastError != nil && health.lastLatency == nil)
                #expect(cache.entries == 0)
            }
            #expect(cache.inFlightRequests == 0 && cache.waitingCallers == 0)
            #expect(!Task.isCancelled)
            #expect(await provider.calls == 1)
        } catch {
            await cleanUp(task, provider: provider)
            throw error
        }
    }
}
