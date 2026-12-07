#if canImport(UIKit)
import Combine
import Foundation
import HanlinPlatformContracts
import HanlinScriptExtensions
import HanlinTranslationUI
import SwiftUI

/// Transient UI coordination only. The original presentation and invocation
/// stores own all durable state, leases, revisions and terminal receipts.
@MainActor
final class HanlinMiniAppShareSession: ObservableObject {
    let request: HanlinNativePresentationRequest
    let store: HanlinScriptExtensionStore
    @Published private(set) var revision: UInt64?
    @Published private(set) var isLoading = true
    @Published private(set) var isConfirming = false
    @Published private(set) var isClosing = false
    @Published private(set) var errorMessage: String?
    @Published private(set) var generation = UUID()
    private var continuation: CheckedContinuation<HanlinValue, any Error>?
    private var outcome: Result<HanlinValue, any Error>?
    private var confirmation: Task<HanlinValue, any Error>?
    private var cancellationStarted = false
    private var cancellation: Task<Void, Never>?

    init(request: HanlinNativePresentationRequest, store: HanlinScriptExtensionStore) {
        self.request = request
        self.store = store
    }

    var canConfirm: Bool {
        revision != nil && !isLoading && !isConfirming && !isClosing && outcome == nil
    }

    func wait(present: () throws -> Void) async throws -> HanlinValue {
        try await withCheckedThrowingContinuation { continuation in
            if let outcome {
                continuation.resume(with: outcome)
                return
            }
            precondition(self.continuation == nil, "A Share session has one consumer")
            self.continuation = continuation
            do { try present() }
            catch {
                // Even cancellation during presentation must seal the original
                // session before the handler and extension are allowed to drain.
                Task { await finishCancellation(reporting: error) }
            }
        }
    }

    func received(_ execution: HanlinNativePresentationExecution, generation: UUID) {
        guard generation == self.generation, outcome == nil,
              !isConfirming, !cancellationStarted else { return }
        revision = execution.hasOutput ? execution.revision : nil
    }

    func loadingChanged(_ loading: Bool, generation: UUID) {
        guard generation == self.generation, outcome == nil,
              !isConfirming, !cancellationStarted else { return }
        isLoading = loading
        if loading { revision = nil }
    }

    func refresh() {
        guard !isLoading, !isConfirming, !isClosing, outcome == nil else { return }
        revision = nil
        errorMessage = nil
        isLoading = true
        generation = UUID()
    }

    func confirm() {
        guard canConfirm, let revision else { return }
        isConfirming = true
        errorMessage = nil
        let request = self.request
        let store = self.store
        let worker = Task.detached(priority: .userInitiated) {
            try Task.checkCancellation()
            return try HanlinNativePresentationExecutor.confirm(request, revision: revision, store: store)
        }
        confirmation = worker
        Task {
            let result = await worker.result
            guard !cancellationStarted, outcome == nil else { return }
            confirmation = nil
            isConfirming = false
            switch result {
            case .success(let value):
                finish(.success(value))
            case .failure(let error):
                // A failed/stale confirmation never substitutes another revision.
                self.revision = nil
                errorMessage = error.localizedDescription
            }
        }
    }

    func cancel() async {
        await finishCancellation(reporting: CancellationError())
    }

    private func finishCancellation(reporting error: any Error) async {
        if let pending = cancellation {
            await pending.value
            return
        }
        guard outcome == nil, !cancellationStarted else { return }
        cancellationStarted = true
        isClosing = true
        let pending = Task { await performCancellation(reporting: error) }
        cancellation = pending
        await pending.value
        cancellation = nil
    }

    private func performCancellation(reporting requestedError: any Error) async {
        if let worker = confirmation {
            worker.cancel()
            // A durable confirmation that won the race remains the real result.
            // The original invocation executor has the same completed-result rule.
            if case .success(let value) = await worker.result {
                finish(.success(value))
                return
            }
        }
        let request = self.request
        let store = self.store
        let worker = Task.detached(priority: .userInitiated) {
            try HanlinNativePresentationExecutor.cancel(request, store: store)
        }
        do {
            try await worker.value
            finish(.failure(requestedError))
        } catch {
            // A persistence failure is an actual failure, never an acknowledged
            // cancellation. The invocation executor records that failure.
            finish(.failure(error))
        }
    }

    private func finish(_ result: Result<HanlinValue, any Error>) {
        guard outcome == nil else { return }
        outcome = result
        isClosing = true
        revision = nil
        confirmation = nil
        let pending = continuation
        continuation = nil
        pending?.resume(with: result)
    }
}
#endif
