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
    private let richAppID: String?
    @Published private(set) var richPresentation: HanlinMiniAppOpenUIPresentation?
    private var preparation: Task<HanlinPreparedRichPresentation, any Error>?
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

    init(request: HanlinNativePresentationRequest, store: HanlinScriptExtensionStore, richAppID: String? = nil) {
        self.request = request
        self.store = store
        self.richAppID = richAppID
    }

    var canConfirm: Bool {
        (usesRichPresentation ? richPresentation?.canAcknowledge == true : revision != nil)
            && !isLoading && !isConfirming && !isClosing && outcome == nil
    }


    var usesRichPresentation: Bool { richAppID != nil }

    func prepareRich(generation: UUID) async {
        guard generation == self.generation, let appID = richAppID,
              outcome == nil, !cancellationStarted, richPresentation == nil, preparation == nil else { return }
        let request = self.request
        let store = self.store
        let worker = Task.detached(priority: .userInitiated) {
            try HanlinNativePresentationExecutor.prepareRich(request, store: store)
        }
        preparation = worker
        defer {
            if generation == self.generation {
                preparation = nil
                isLoading = false
            }
        }
        do {
            let prepared = try await withTaskCancellationHandler {
                try await worker.value
            } onCancel: { worker.cancel() }
            try Task.checkCancellation()
            guard generation == self.generation, outcome == nil, !cancellationStarted else { return }
            richPresentation = try HanlinMiniAppOpenUIPresentation(prepared: prepared, store: store, appID: appID)
            revision = prepared.revision
        } catch is CancellationError {
            return
        } catch {
            guard generation == self.generation, outcome == nil, !cancellationStarted else { return }
            errorMessage = error.localizedDescription
        }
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
        richPresentation?.retireMount()
        richPresentation = nil
        generation = UUID()
    }

    func confirm(endingInput: @escaping @MainActor () throws -> Void = {}) {
        guard canConfirm, let revision = richPresentation?.prepared.revision ?? revision else { return }
        isConfirming = true
        errorMessage = nil
        let request = self.request
        let store = self.store
        let worker: Task<HanlinValue, any Error>
        if let richPresentation {
            worker = Task { @MainActor in
                let values = try await richPresentation.acknowledgedValues(endingInput: endingInput)
                try Task.checkCancellation()
                let prepared = richPresentation.prepared
                let durable = Task.detached(priority: .userInitiated) {
                    let staged = try HanlinNativePresentationExecutor.stageRich(prepared, values: values, store: store)
                    try Task.checkCancellation()
                    return try HanlinNativePresentationExecutor.confirm(request, revision: staged.revision, store: store,
                        validateOutput: HanlinMiniAppOutputSchemaValidation.validate)
                }
                return try await withTaskCancellationHandler {
                    try await durable.value
                } onCancel: { durable.cancel() }
            }
        } else {
            worker = Task.detached(priority: .userInitiated) {
                try Task.checkCancellation()
                return try HanlinNativePresentationExecutor.confirm(request, revision: revision, store: store,
                    validateOutput: HanlinNativePresentationOutputSchemaValidation.validateNative)
            }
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
        richPresentation?.retireMount()
        isClosing = true
        let pending = Task { await performCancellation(reporting: error) }
        cancellation = pending
        await pending.value
        cancellation = nil
    }

    private func performCancellation(reporting requestedError: any Error) async {
        if let preparing = preparation {
            preparing.cancel()
            _ = await preparing.result
            preparation = nil
        }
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
        richPresentation?.retireMount()
        isClosing = true
        revision = nil
        confirmation = nil
        let pending = continuation
        continuation = nil
        pending?.resume(with: result)
    }
}
#endif
