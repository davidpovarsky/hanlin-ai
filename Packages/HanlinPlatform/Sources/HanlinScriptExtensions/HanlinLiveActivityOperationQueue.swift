import Foundation

/// Serializes mutations of one system activity across asynchronous preparation
/// and ActivityKit calls. Independent activities remain concurrent. A canceled
/// waiter never invokes its operation or cancels the previous activity mutation.
actor HanlinLiveActivityOperationQueue {
    static let shared = HanlinLiveActivityOperationQueue()

    struct Key: Hashable, Sendable {
        let installation: String
        let activity: String
    }

    private struct Entry {
        let id: UUID
        let completion: Task<Void, Never>
    }

    private var entries: [Key: Entry] = [:]

    func perform<Value: Sendable>(
        key: Key, operation: @escaping @Sendable () async throws -> Value
    ) async throws -> Value {
        try Task.checkCancellation()
        let predecessor = entries[key]?.completion
        let id = UUID()
        let result = QueuedMutationResult<Value>()
        let task = Task {
            await predecessor?.value
            do {
                try Task.checkCancellation()
                guard result.begin() else { throw CancellationError() }
                result.finish(.success(try await operation()))
            } catch {
                result.finish(.failure(error))
            }
            // A canceled waiter may already have returned to its caller.
            // Keep its tail until the actual predecessor/operation has drained,
            // so a later mutation cannot bypass the still-active one.
            if entries[key]?.id == id { entries[key] = nil }
        }
        entries[key] = Entry(id: id, completion: task)
        return try await withTaskCancellationHandler {
            try await result.value()
        } onCancel: {
            result.cancelBeforeStarting()
            task.cancel()
        }
    }
}

/// Separates waiting-caller cancellation from an operation that has already
/// started and must deliver its actual outcome. Every continuation is resumed
/// outside the lock, and only the first terminal result is delivered.
private final class QueuedMutationResult<Value: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var started = false
    private var result: Result<Value, Error>?
    private var continuation: CheckedContinuation<Value, Error>?

    func begin() -> Bool {
        lock.withLock {
            guard result == nil else { return false }
            started = true
            return true
        }
    }

    func value() async throws -> Value {
        try await withCheckedThrowingContinuation { continuation in
            let existing: Result<Value, Error>? = lock.withLock {
                if let result { return result }
                self.continuation = continuation
                return nil
            }
            if let existing { continuation.resume(with: existing) }
        }
    }

    func finish(_ result: Result<Value, Error>) {
        resolve(result, onlyBeforeStarting: false)
    }

    func cancelBeforeStarting() {
        resolve(.failure(CancellationError()), onlyBeforeStarting: true)
    }

    private func resolve(_ result: Result<Value, Error>, onlyBeforeStarting: Bool) {
        let continuation = lock.withLock {
            guard self.result == nil, !onlyBeforeStarting || !started else {
                return nil as CheckedContinuation<Value, Error>?
            }
            self.result = result
            let pending = self.continuation
            self.continuation = nil
            return pending
        }
        continuation?.resume(with: result)
    }
}
