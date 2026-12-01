import Foundation
import Synchronization

/// A job-owned adapter for synchronous embedded runtimes. It blocks only their
/// dedicated native execution thread; Swift actors and the main thread remain
/// free to handle OS UI and cancellation. All effects use the original command
/// receipt and host-service paths, with no retry or substitute service.
final class HanlinRuntimeAppleBinding: Sendable {
    private struct State: Sendable {
        var closed = false
        var calls: [UUID: Task<Void, Never>] = [:]
    }
    private let state = Mutex(State())
    private let context: HanlinHostCallContext?
    private let owner: RuntimeUserOperation?
    private let request: RuntimeExecutionRequest
    private let directory: URL
    private let fileLayout: RuntimeFileLayout

    init(context: HanlinHostCallContext?, owner: RuntimeUserOperation?,
         request: RuntimeExecutionRequest, directory: URL, fileLayout: RuntimeFileLayout) {
        self.context = context; self.owner = owner; self.request = request
        self.directory = directory; self.fileLayout = fileLayout
    }

    func cancel() {
        let calls = state.withLock { value in
            value.closed = true
            return Array(value.calls.values)
        }
        calls.forEach { $0.cancel() }
    }

    /// Native adapters return an ordinary JSON envelope. JS/Python decode the
    /// original response themselves; failures remain failures in either language.
    func transport(operation: String, payloadJSON: String) -> String {
        do {
            let value = try invoke(operation: operation, payloadJSON: payloadJSON)
            return Self.envelope(["resultJSON": value])
        } catch let error as RuntimeNativeReceiptPersistenceError {
            return Self.envelope(["error": error.localizedDescription,
                                  "errorType": "receiptPersistence",
                                  "nativeResponseJSON": error.nativeResponseJSON,
                                  "receiptDirectory": error.receiptDirectory,
                                  "commandID": error.executionID.uuidString.lowercased(),
                                  "requiresReconciliation": true])
        } catch {
            return Self.envelope(["error": error.localizedDescription,
                                  "errorType": String(describing: type(of: error)),
                                  "cancelled": error is CancellationError])
        }
    }

    private func invoke(operation: String, payloadJSON: String) throws -> String {
        guard !Thread.isMainThread else {
            throw RuntimeCoreError.invalidRequest("A synchronous Apple adapter must run on its embedded runtime execution queue.")
        }
        guard let context, ["apple.invoke", "apple.catalog", "agent.workspace"].contains(operation) else {
            throw RuntimeCoreError.invalidRequest("Host API calls require the original live host execution context.")
        }
        try owner?.checkInterruption()
        let callID = UUID()
        let commandDirectory = try fileLayout.validatedDescendant(
            directory.appending(path: "commands/\(callID.uuidString.lowercased())"), of: fileLayout.root)
        let semaphore = DispatchSemaphore(value: 0)
        let output = Mutex<Result<String, any Error>?>(nil)
        let dispatcher = RuntimeCommandDispatcher(fileLayout: fileLayout, python: nil, shell: nil)
        let owner = self.owner
        let request = self.request
        let task = try state.withLock { value in
            guard !value.closed else { throw CancellationError() }
            let task = Task.detached(priority: .userInitiated) {
                defer { semaphore.signal() }
                let result: Result<String, any Error>
                do {
                    try Task.checkCancellation()
                    try owner?.checkInterruption()
                    try FileManager.default.createDirectory(at: commandDirectory, withIntermediateDirectories: true)
                    // Persist intent before dispatch. A recovered unfinished call
                    // is uncertain and is never implicitly submitted again.
                    let intent: [String: Any] = [
                        "id": callID.uuidString.lowercased(),
                        "parentExecutionID": request.id.uuidString.lowercased(),
                        "command": operation.hasPrefix("apple.") ? "hanlin-apple" : "hanlin-host",
                        "engine": operation.hasPrefix("apple.") ? "apple-service" : "host-service",
                        "arguments": [operation, AgentDiagnosticsRedactor.sanitize(payloadJSON)],
                        "cwd": request.workspace.path, "environment": [:],
                        "standardInputPath": commandDirectory.appending(path: "stdin").path,
                        "cancellationRequested": false
                    ]
                    try Data().write(to: commandDirectory.appending(path: "stdin"), options: .atomic)
                    try JSONSerialization.data(withJSONObject: intent, options: .sortedKeys)
                        .write(to: commandDirectory.appending(path: "request.json"), options: .atomic)
                    let response = try await RuntimeUserOperation.$current.withValue(owner) {
                        try await HanlinHostCallContext.$current.withValue(context) {
                            try await dispatcher.invokeHost(
                                operation: operation, payloadJSON: payloadJSON, context: context,
                                directory: commandDirectory, executionID: callID)
                        }
                    }
                    // Preserve an actual acknowledged mutation after late cancellation.
                    result = .success(response)
                } catch {
                    if FileManager.default.fileExists(atPath: commandDirectory.path) {
                        try? dispatcher.recordFailure(error, directory: commandDirectory)
                    }
                    result = .failure(error)
                }
                output.withLock { $0 = result }
            }
            value.calls[callID] = task
            return task
        }
        let interruption = owner?.registerInterruption { _ in task.cancel() }
        defer {
            if let interruption { owner?.unregisterInterruption(interruption) }
            _ = state.withLock { $0.calls.removeValue(forKey: callID) }
        }
        semaphore.wait()
        return try output.withLock { result in
            guard let result else { throw RuntimeCoreError.runtimeFailure("The native Apple adapter returned no receipt.") }
            return try result.get()
        }
    }

    private static func envelope(_ value: [String: Any]) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: value, options: .sortedKeys),
              let json = String(data: data, encoding: .utf8) else {
            return #"{"error":"The native Apple response could not be encoded.","errorType":"encoding"}"#
        }
        return json
    }
}
