import Foundation
import IOSSystemLite
import Synchronization

@_silgen_name("HanlinPythonSetResourceBundle")
private func HanlinPythonSetResourceBundle(_ bundlePath: UnsafePointer<CChar>)

@_silgen_name("HanlinPythonVersion")
private func HanlinPythonVersion() -> UnsafePointer<CChar>?

@_silgen_name("HanlinPythonExecute")
private func HanlinPythonExecute(_ requestJSON: UnsafePointer<CChar>) -> UnsafeMutablePointer<CChar>?

@_silgen_name("HanlinPythonFree")
private func HanlinPythonFree(_ value: UnsafeMutablePointer<CChar>)

@_silgen_name("HanlinPythonRegisterExecution")
private func HanlinPythonRegisterExecution(_ executionID: UnsafePointer<CChar>) -> Int32
@_silgen_name("HanlinPythonCancelExecution")
private func HanlinPythonCancelExecution(_ executionID: UnsafePointer<CChar>)
@_silgen_name("HanlinPythonUnregisterExecution")
private func HanlinPythonUnregisterExecution(_ executionID: UnsafePointer<CChar>)

enum PythonRuntimeBridge {
    private static let executionQueue = DispatchQueue(label: "hanlin.python.execution", qos: .userInitiated)
    private struct Entry: Sendable {
        let operation: PythonQueuedExecution
        let apple: HanlinRuntimeAppleBinding?
    }
    private static let pending = Mutex<[UUID: Entry]>([:])

    nonisolated static func cancel(id: UUID) {
        id.uuidString.withCString(HanlinPythonCancelExecution)
        let entry = pending.withLock { $0[id] }
        entry?.apple?.cancel()
        entry?.operation.cancelBeforeStarting()
    }

    static func register(id: UUID, apple: HanlinRuntimeAppleBinding? = nil) throws {
        try pending.withLock { value in
            guard value[id] == nil else {
                throw RuntimeCoreError.invalidRequest("This Python execution identity is already registered.")
            }
            guard id.uuidString.withCString(HanlinPythonRegisterExecution) == 1 else {
                throw RuntimeCoreError.invalidRequest("The original Python execution identity could not be registered.")
            }
            value[id] = Entry(operation: PythonQueuedExecution(), apple: apple)
        }
    }
    static func unregister(id: UUID) {
        id.uuidString.withCString(HanlinPythonUnregisterExecution)
        pending.withLock { $0.removeValue(forKey: id) }?.apple?.cancel()
    }

    static func execute(requestJSON: String, id: UUID, onStart: @escaping @Sendable () -> Void) async throws -> Data {
        try Task.checkCancellation()
        guard let entry = pending.withLock({ $0[id] }) else { throw RuntimeCoreError.invalidIdentifier }
        let operation = entry.operation
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                guard operation.bind(continuation, input: requestJSON) else { return }
                executionQueue.async {
                    do {
                        try IOSSystemRunner.withProcessCurrentDirectoryLock {
                            guard let payload = operation.takeForRunning() else { return }
                            onStart()
                            operation.complete(.success(try execute(requestJSON: payload)))
                        }
                    } catch { operation.complete(.failure(error)) }
                }
            }
        } onCancel: { cancel(id: id) }
    }
    nonisolated static func appleTransport(id: UUID, operation: String, payloadJSON: String) -> String {
        guard let apple = pending.withLock({ $0[id]?.apple }) else {
            return #"{"error":"The original Python host context is no longer available.","errorType":"invalidCallerContext"}"#
        }
        return apple.transport(operation: operation, payloadJSON: payloadJSON)
    }

    static func version() throws -> String {
        HanlinApplicationResources.bundle.bundlePath.withCString(HanlinPythonSetResourceBundle)
        guard let pointer = HanlinPythonVersion() else { throw RuntimeCoreError.runtimeUnavailable(.localPython) }
        return String(cString: pointer).split(separator: " ").first.map(String.init) ?? String(cString: pointer)
    }

    static func execute(requestJSON: String) throws -> Data {
        HanlinApplicationResources.bundle.bundlePath.withCString(HanlinPythonSetResourceBundle)
        let pointer = requestJSON.withCString(HanlinPythonExecute)
        guard let pointer else { throw RuntimeCoreError.runtimeUnavailable(.localPython) }
        defer { HanlinPythonFree(pointer) }
        return Data(String(cString: pointer).utf8)
    }
}

@_cdecl("HanlinPythonInvokeApple")
nonisolated func hanlinPythonInvokeApple(_ executionID: UnsafePointer<CChar>?,
                                         _ operation: UnsafePointer<CChar>?,
                                         _ payloadJSON: UnsafePointer<CChar>?) -> UnsafeMutablePointer<CChar>? {
    guard let executionID, let operation, let payloadJSON,
          let id = UUID(uuidString: String(cString: executionID)) else { return nil }
    return strdup(PythonRuntimeBridge.appleTransport(id: id, operation: String(cString: operation),
                                                     payloadJSON: String(cString: payloadJSON)))
}
