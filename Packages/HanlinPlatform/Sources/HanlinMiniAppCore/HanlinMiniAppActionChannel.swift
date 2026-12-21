import Foundation
import HanlinPlatformContracts

/// One request/reply channel owned by one running MiniApp session. The native
/// invocation receipt completes only after the JavaScript handler returns.
/// Registration and transport do not create another JavaScript engine.
public actor HanlinMiniAppActionChannel {
    public struct Request: Sendable, Equatable {
        public let id: UUID
        /// Present only for the sequential runtime read/acknowledgement path.
        public let deliveryID: UUID?
        public let action: String
        public let caller: String
        public let parameters: HanlinValue

        public func jsonData() throws -> Data {
            var object: HanlinObject<HanlinJSONValue> = [
                "id": .string(id.uuidString),
                "action": .string(action),
                "caller": .string(caller),
                "parameters": try parameters.jsonValue(destination: .javaScriptBinary64)
            ]
            if let deliveryID { object["deliveryID"] = .string(deliveryID.uuidString) }
            return try HanlinJSONValue.object(object).canonicalJSONData(limits: .unbounded)
        }
    }

    public enum CompletionAcknowledgement: Sendable, Equatable {
        case completed
        /// The caller still receives CancellationError; no result is published.
        case cancelled
    }

    public enum ChannelError: Error, Equatable, Sendable {
        case closed
        case actionNotRegistered(String)
        case duplicateInvocation
        case duplicateReader
        case unknownInvocation
        case executionFailed(String)
    }

    private struct Pending {
        let request: Request
        let deliveryID: UUID
        let continuation: CheckedContinuation<HanlinValue, any Error>
        var delivered = false
    }
    private struct RuntimeDelivery {
        let id: UUID
        let deliveryID: UUID
        var cancelled = false
    }
    private var actions: Set<String>?
    private var pending: [UUID: Pending] = [:]
    private var order: [UUID] = []
    private var reader: (id: UUID, runtime: Bool, continuation: CheckedContinuation<Request, any Error>)?
    // serveMiniAppActions awaits one handler and its ACK before reading again.
    // Only this opt-in path holds a slot, from delivery until exact ACK or close.
    // Generic next/complete callers may still have multiple delivered requests.
    private var runtimeDelivery: RuntimeDelivery?
    private var isClosed = false

    public init() {}

    public func register(actions: Set<String>) throws {
        guard !isClosed else { throw ChannelError.closed }
        self.actions = actions
        // Registering a complete handler table is also an explicit readiness
        // signal. Missing implementations are errors, never silent successes.
        for id in order {
            guard let item = pending[id], !item.delivered,
                  !actions.contains(item.request.action) else { continue }
            pending.removeValue(forKey: id)
            item.continuation.resume(throwing: ChannelError.actionNotRegistered(item.request.action))
        }
        order.removeAll { pending[$0] == nil }
        deliverNext()
    }

    public func invoke(id: UUID = UUID(), action: String, caller: String,
                       parameters: HanlinValue) async throws -> HanlinValue {
        guard !isClosed else { throw ChannelError.closed }
        guard pending[id] == nil else { throw ChannelError.duplicateInvocation }
        if let actions, !actions.contains(action) { throw ChannelError.actionNotRegistered(action) }
        let deliveryID = UUID()
        return try await withTaskCancellationHandler {
            try Task.checkCancellation()
            return try await withCheckedThrowingContinuation { continuation in
                pending[id] = Pending(request: Request(id: id, deliveryID: nil, action: action, caller: caller,
                    parameters: parameters), deliveryID: deliveryID, continuation: continuation)
                order.append(id)
                deliverNext()
            }
        } onCancel: {
            Task { await self.cancel(id, deliveryID: deliveryID) }
        }
    }

    public func next() async throws -> Request {
        try await next(runtime: false)
    }

    /// Reads one runtime delivery. Another runtime read must wait for its ACK,
    /// including after cancellation. This does not restrict generic next().
    public func nextForRuntime() async throws -> Request {
        try await next(runtime: true)
    }

    private func next(runtime: Bool) async throws -> Request {
        guard !isClosed else { throw ChannelError.closed }
        guard reader == nil else { throw ChannelError.duplicateReader }
        guard !runtime || runtimeDelivery == nil else { throw ChannelError.duplicateReader }
        let readerID = UUID()
        return try await withTaskCancellationHandler {
            try Task.checkCancellation()
            return try await withCheckedThrowingContinuation { continuation in
                reader = (readerID, runtime, continuation)
                deliverNext()
            }
        } onCancel: {
            Task { await self.cancelReader(readerID) }
        }
    }

    public func complete(id: UUID, result: Result<HanlinValue, ChannelError>) throws {
        guard let item = pending[id], item.delivered else { throw ChannelError.unknownInvocation }
        pending.removeValue(forKey: id)
        order.removeAll { $0 == id }
        if runtimeDelivery?.id == id, runtimeDelivery?.deliveryID == item.deliveryID {
            runtimeDelivery = nil
        }
        item.continuation.resume(with: result.mapError { $0 as any Error })
    }

    /// Completes only the exact delivery issued by nextForRuntime in this channel.
    /// A delivered cancellation is acknowledged once without publishing its value.
    /// Unknown, queued, stale and duplicate deliveries retain a throwing boundary.
    /// Legacy complete(id:result:) still rejects every cancelled invocation.
    public func acknowledgeCompletion(id: UUID, deliveryID: UUID,
                                      result: Result<HanlinValue, ChannelError>) throws -> CompletionAcknowledgement {
        guard let delivery = runtimeDelivery, delivery.id == id,
              delivery.deliveryID == deliveryID else { throw ChannelError.unknownInvocation }
        if delivery.cancelled {
            runtimeDelivery = nil
            return .cancelled
        }
        guard let item = pending[id], item.delivered,
              item.deliveryID == deliveryID else { throw ChannelError.unknownInvocation }
        try complete(id: id, result: result)
        return .completed
    }

    public func close() {
        isClosed = true
        let requests = Array(pending.values)
        pending.removeAll()
        order.removeAll()
        runtimeDelivery = nil
        let previousReader = reader
        reader = nil
        previousReader?.continuation.resume(throwing: ChannelError.closed)
        for item in requests { item.continuation.resume(throwing: ChannelError.closed) }
    }

    private func deliverNext() {
        guard let actions, let reader,
              let id = order.first(where: { id in
                  guard let item = pending[id] else { return false }
                  return !item.delivered && actions.contains(item.request.action)
              }), var item = pending[id] else { return }
        item.delivered = true
        pending[id] = item
        self.reader = nil
        if reader.runtime {
            runtimeDelivery = RuntimeDelivery(id: id, deliveryID: item.deliveryID)
            reader.continuation.resume(returning: Request(id: id, deliveryID: item.deliveryID,
                action: item.request.action, caller: item.request.caller, parameters: item.request.parameters))
        } else {
            reader.continuation.resume(returning: item.request)
        }
    }

    private func cancel(_ id: UUID, deliveryID: UUID) {
        // An older task's scheduled cancellation must not remove a reused UUID.
        guard let item = pending[id], item.deliveryID == deliveryID else { return }
        pending.removeValue(forKey: id)
        order.removeAll { $0 == id }
        if item.delivered, runtimeDelivery?.id == id, runtimeDelivery?.deliveryID == deliveryID {
            runtimeDelivery?.cancelled = true
        }
        item.continuation.resume(throwing: CancellationError())
    }

    private func cancelReader(_ id: UUID) {
        guard let reader, reader.id == id else { return }
        self.reader = nil
        reader.continuation.resume(throwing: CancellationError())
    }
}
