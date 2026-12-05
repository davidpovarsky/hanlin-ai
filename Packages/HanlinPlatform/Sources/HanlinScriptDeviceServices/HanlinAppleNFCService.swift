import Foundation
#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(CoreNFC) && canImport(UIKit)
import CoreNFC
import UIKit
#endif

/// One shared native implementation. Each explicit operation owns its original
/// Core NFC session; Apple's system UI owns scanning and the session queue.
@MainActor
public enum HanlinAppleNFCService {
    public static func capabilities() -> HanlinAppleNFCCapabilities {
        #if os(iOS) && !targetEnvironment(macCatalyst) && canImport(CoreNFC) && canImport(UIKit)
        return .init(platformSupported: true, readingAvailable: NFCNDEFReaderSession.readingAvailable,
                     usageDescriptionPresent: usageDescriptionPresent)
        #else
        return .init(platformSupported: false, readingAvailable: false, usageDescriptionPresent: false)
        #endif
    }

    public static func execute(
        _ request: HanlinAppleNFCRequest,
        presentation: HanlinAppleNFCPresentation,
        budget: HanlinAppleNFCBudget = .standard
    ) async throws -> HanlinAppleNFCResult {
        try request.validate(budget: budget)
        guard request.operation != .capabilities else {
            throw HanlinAppleNFCError.invalidRequest("use_passive_capabilities")
        }
        try Task.checkCancellation()
        try presentation.requireCurrent()
        #if os(iOS) && !targetEnvironment(macCatalyst) && canImport(CoreNFC) && canImport(UIKit)
        try requireForeground(starting: true)
        let available = capabilities()
        guard available.readingAvailable else { throw HanlinAppleNFCError.unavailable }
        guard available.usageDescriptionPresent else { throw HanlinAppleNFCError.missingUsageDescription }
        let message = try request.message.map { try makeNativeMessage($0, budget: budget) }
        try Task.checkCancellation()
        try presentation.requireCurrent()
        let invocation = HanlinAppleNFCInvocation(request: request, message: message,
                                                  presentation: presentation, budget: budget)
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                invocation.begin(continuation)
            }
        } onCancel: {
            Task { @MainActor in invocation.cancel() }
        }
        #else
        throw HanlinAppleNFCError.unsupportedPlatform
        #endif
    }

    #if os(iOS) && !targetEnvironment(macCatalyst) && canImport(CoreNFC) && canImport(UIKit)
    static var usageDescriptionPresent: Bool {
        guard let value = Bundle.main.object(forInfoDictionaryKey: "NFCReaderUsageDescription") as? String else {
            return false
        }
        return !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    static func requireForeground(starting: Bool = false) throws {
        let state = UIApplication.shared.applicationState
        guard Bundle.main.bundleURL.pathExtension != "appex",
              starting ? state == .active : state != .background else {
            throw HanlinAppleNFCError.requiresForeground
        }
    }

    nonisolated static func makeNativeMessage(_ message: HanlinAppleNFCMessage,
                                             budget: HanlinAppleNFCBudget) throws -> NFCNDEFMessage {
        try message.validate(budget: budget, writing: true)
        let records = try message.records.map { record -> NFCNDEFPayload in
            let fields = try record.decodedFields(budget: budget, writing: true)
            guard let format = NFCTypeNameFormat(rawValue: record.typeNameFormat) else {
                throw HanlinAppleNFCError.invalidRequest("native_type_name_format")
            }
            return NFCNDEFPayload(format: format, type: fields.type, identifier: fields.identifier,
                                  payload: fields.payload, chunkSize: 0)
        }
        let native = NFCNDEFMessage(records: records)
        guard native.length <= budget.maximumMessageBytes else {
            throw HanlinAppleNFCError.invalidRequest("native_encoded_message_budget")
        }
        return native
    }

    /// Synchronously copies the native value into the shared immutable DTO on
    /// the native callback queue. No non-Sendable NFC object crosses an actor.
    nonisolated static func projectNativeMessage(_ message: NFCNDEFMessage,
                                                budget: HanlinAppleNFCBudget) throws
        -> HanlinAppleNFCNativeMessageProjection {
        guard message.records.count <= budget.maximumRecords,
              message.length <= budget.maximumMessageBytes else {
            throw HanlinAppleNFCError.invalidRequest("native_response_budget")
        }
        var remaining = budget.maximumMessageBytes
        var records: [HanlinAppleNFCRecord] = []
        for record in message.records {
            let type = record.type, identifier = record.identifier, payload = record.payload
            guard type.count <= 255, identifier.count <= 255 else {
                throw HanlinAppleNFCError.invalidRequest("native_record_field_length")
            }
            for count in [type.count, identifier.count, payload.count] {
                guard count <= remaining else {
                    throw HanlinAppleNFCError.invalidRequest("native_response_budget")
                }
                remaining -= count
            }
            records.append(.init(typeNameFormat: record.typeNameFormat.rawValue,
                                 typeBase64: type.base64EncodedString(),
                                 identifierBase64: identifier.base64EncodedString(),
                                 payloadBase64: payload.base64EncodedString()))
        }
        let value = HanlinAppleNFCMessage(records: records)
        try value.validate(budget: budget, writing: false)
        return .init(message: value, length: message.length)
    }

    static func terminationForInvalidation(_ error: any Error) -> HanlinAppleNFCTermination {
        let value = error as NSError
        guard value.domain == NFCErrorDomain else { return .nativeFailure }
        switch value.code {
        case NFCReaderError.Code.readerSessionInvalidationErrorUserCanceled.rawValue: return .cancelled
        case NFCReaderError.Code.readerSessionInvalidationErrorSessionTimeout.rawValue: return .timedOut
        default: return .nativeFailure
        }
    }
    #endif
}

#if os(iOS) && !targetEnvironment(macCatalyst) && canImport(CoreNFC) && canImport(UIKit)
struct HanlinAppleNFCNativeMessageProjection: Sendable {
    let message: HanlinAppleNFCMessage
    let length: Int
}

/// Delegate and completion callbacks use the explicitly supplied main queue.
/// Isolated protocol conformance protects native reference objects; completion
/// handlers copy non-Sendable messages into immutable DTOs before actor use.
@MainActor
private final class HanlinAppleNFCInvocation: NSObject, @MainActor NFCNDEFReaderSessionDelegate {
    let request: HanlinAppleNFCRequest
    let writeMessage: NFCNDEFMessage?
    let presentation: HanlinAppleNFCPresentation
    let budget: HanlinAppleNFCBudget
    var continuation: CheckedContinuation<HanlinAppleNFCResult, any Error>?
    var session: NFCNDEFReaderSession?
    var tag: (any NFCNDEFTag)?
    var terminal = HanlinAppleNFCTerminalState()
    var startedAt = Date()
    var sessionBegan = false
    var sessionBecameActive = false
    var invalidationRequested = false
    var nativeInvalidationObserved = false
    var nativeInvalidationError: HanlinAppleNFCNativeError?
    var statusRawValue: UInt?
    var capacity: Int?
    var tagAvailable: Bool?
    var readMessage: HanlinAppleNFCNativeMessageProjection?
    var finishing = false
    var deadline: Task<Void, Never>?
    var invalidationDeadline: Task<Void, Never>?
    var foregroundObserver: (any NSObjectProtocol)?

    init(request: HanlinAppleNFCRequest, message: NFCNDEFMessage?,
         presentation: HanlinAppleNFCPresentation, budget: HanlinAppleNFCBudget) {
        self.request = request; self.writeMessage = message
        self.presentation = presentation; self.budget = budget
        super.init()
    }

    func begin(_ continuation: CheckedContinuation<HanlinAppleNFCResult, any Error>) {
        guard self.continuation == nil, !finishing else {
            continuation.resume(throwing: HanlinAppleNFCError.invalidRequest("session_already_used"))
            return
        }
        do {
            try Task.checkCancellation()
            try HanlinAppleNFCService.requireForeground(starting: true)
            try presentation.requireCurrent()
        } catch {
            continuation.resume(throwing: error)
            return
        }
        self.continuation = continuation
        startedAt = Date()
        let session = NFCNDEFReaderSession(delegate: self, queue: .main, invalidateAfterFirstRead: false)
        self.session = session
        session.alertMessage = request.alertMessage ??
            (request.operation == .writeNDEF ? "Hold your iPhone near the NDEF tag to write." :
                "Hold your iPhone near the NDEF tag to read.")
        foregroundObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.contextFailed(HanlinAppleNFCError.requiresForeground)
            }
        }
        let seconds = request.effectiveTimeout(budget: budget)
        deadline = Task { @MainActor [weak self] in
            do { try await Task.sleep(for: .seconds(seconds)) } catch { return }
            guard let self else { return }
            self.deadline = nil
            self.terminate(.timedOut)
        }
        sessionBegan = true
        session.begin()
    }

    func cancel() { terminate(.cancelled) }

    func requireCurrent() throws {
        try HanlinAppleNFCService.requireForeground()
        try presentation.requireCurrent()
    }

    func canContinue() -> Bool {
        guard continuation != nil, !finishing, terminal.termination == nil else { return false }
        do { try requireCurrent(); return true }
        catch { contextFailed(error); return false }
    }

    func contextFailed(_ error: any Error) {
        guard continuation != nil, !finishing else { return }
        terminal.contextFailed(.init(error))
        requestInvalidation()
    }

    func terminate(_ cause: HanlinAppleNFCTermination, error: (any Error)? = nil) {
        guard continuation != nil, !finishing else { return }
        terminal.select(cause, error: error.map(HanlinAppleNFCNativeError.init))
        requestInvalidation()
    }

    func requestInvalidation() {
        guard !finishing else { return }
        if nativeInvalidationObserved { finish(); return }
        guard !invalidationRequested else { return }
        invalidationRequested = true
        // The original native invalidation callback is authoritative. If it is
        // not delivered within this bounded cleanup wait, report it as absent;
        // an attempted write remains unknown, never failed-with-no-effect.
        let seconds = budget.invalidationWaitSeconds
        invalidationDeadline = Task { @MainActor [weak self] in
            do { try await Task.sleep(for: .seconds(seconds)) } catch { return }
            guard let self else { return }
            self.invalidationDeadline = nil
            self.finish()
        }
        session?.invalidate()
    }

    func readerSessionDidBecomeActive(_ session: NFCNDEFReaderSession) {
        guard self.session === session, !finishing else { return }
        sessionBecameActive = true
        _ = canContinue()
    }

    func readerSession(_ session: NFCNDEFReaderSession, didInvalidateWithError error: any Error) {
        guard self.session === session, !finishing else { return }
        nativeInvalidationObserved = true
        nativeInvalidationError = .init(error)
        terminal.select(HanlinAppleNFCService.terminationForInvalidation(error),
                        error: HanlinAppleNFCService.terminationForInvalidation(error) == .nativeFailure
                            ? .init(error) : nil)
        finish()
    }

    func readerSession(_ session: NFCNDEFReaderSession, didDetectNDEFs messages: [NFCNDEFMessage]) {
        guard self.session === session, canContinue() else { return }
        // Implementing didDetect(tags:) selects the native read/write session.
        // A different callback must not be mistaken for a chosen writable tag.
        _ = messages
        terminate(.invalidNativeResponse)
    }

    func readerSession(_ session: NFCNDEFReaderSession, didDetect tags: [any NFCNDEFTag]) {
        guard self.session === session, canContinue(), tag == nil else { return }
        guard tags.count == 1, let selected = tags.first else {
            terminate(.ambiguousTags); return
        }
        tagAvailable = selected.isAvailable
        guard selected.isAvailable else { terminate(.tagUnavailable); return }
        tag = selected
        session.connect(to: selected) { [weak self] error in
            MainActor.assumeIsolated { self?.connected(error: error) }
        }
    }

    func connected(error: (any Error)?) {
        guard canContinue(), let tag else { return }
        if let error { terminate(.nativeFailure, error: error); return }
        tagAvailable = tag.isAvailable
        guard tag.isAvailable else { terminate(.tagUnavailable); return }
        tag.queryNDEFStatus { [weak self] status, capacity, error in
            MainActor.assumeIsolated {
                self?.receivedStatus(status, capacity: capacity, error: error)
            }
        }
    }

    func receivedStatus(_ status: NFCNDEFStatus, capacity: Int, error: (any Error)?) {
        guard canContinue(), let tag else { return }
        if let error { terminate(.nativeFailure, error: error); return }
        self.statusRawValue = status.rawValue; self.capacity = capacity
        guard capacity >= 0 else { terminate(.invalidNativeResponse); return }
        tagAvailable = tag.isAvailable
        guard tag.isAvailable else { terminate(.tagUnavailable); return }
        switch status {
        case .notSupported: terminate(.unsupportedTag); return
        case .readOnly:
            if request.operation == .writeNDEF { terminate(.readOnly); return }
        case .readWrite: break
        @unknown default: terminate(.unsupportedTag); return
        }
        guard canContinue() else { return }
        if request.operation == .writeNDEF {
            guard let writeMessage else { terminate(.invalidNativeResponse); return }
            guard writeMessage.length <= capacity else { terminate(.messageTooLarge); return }
            terminal.submittedWrite()
            tag.writeNDEF(writeMessage) { [weak self] error in
                MainActor.assumeIsolated { self?.written(error: error) }
            }
        } else {
            let budget = self.budget
            tag.readNDEF { [weak self] message, error in
                let projection: Result<HanlinAppleNFCNativeMessageProjection, any Error>?
                if let message {
                    projection = Result { try HanlinAppleNFCService.projectNativeMessage(message, budget: budget) }
                } else { projection = nil }
                MainActor.assumeIsolated { self?.read(projection, error: error) }
            }
        }
    }

    func written(error: (any Error)?) {
        // A real native write completion is retained even after cancellation,
        // timeout or context failure won the termination race.
        guard continuation != nil, !finishing else { return }
        terminal.observedWrite(error: error.map(HanlinAppleNFCNativeError.init))
        do { try requireCurrent() } catch { terminal.contextFailed(.init(error)) }
        requestInvalidation()
    }

    func read(_ projection: Result<HanlinAppleNFCNativeMessageProjection, any Error>?,
              error: (any Error)?) {
        guard canContinue() else { return }
        if let error { terminate(.nativeFailure, error: error); return }
        guard let projection else { terminate(.invalidNativeResponse); return }
        do {
            readMessage = try projection.get()
            terminate(.completed)
        } catch {
            terminate(.invalidNativeResponse)
        }
    }

    func finish() {
        guard !finishing, let continuation, let cause = terminal.termination else { return }
        finishing = true
        self.continuation = nil
        if let foregroundObserver { NotificationCenter.default.removeObserver(foregroundObserver) }
        foregroundObserver = nil
        let deadline = self.deadline, invalidationDeadline = self.invalidationDeadline
        self.deadline = nil; self.invalidationDeadline = nil
        deadline?.cancel(); invalidationDeadline?.cancel()
        session = nil; tag = nil
        Task { @MainActor in
            await deadline?.value
            await invalidationDeadline?.value
            // Do not replace the first terminal cause or discard a native
            // write receipt when the host becomes invalid during cleanup.
            do { try self.requireCurrent() } catch { self.terminal.contextFailed(.init(error)) }
            let result = HanlinAppleNFCResult(
                operation: self.request.operation, termination: cause,
                startedAt: self.startedAt, finishedAt: Date(),
                sessionBegan: self.sessionBegan, sessionBecameActive: self.sessionBecameActive,
                nativeInvalidationObserved: self.nativeInvalidationObserved,
                writeState: self.terminal.writeState, writeCallbackObserved: self.terminal.writeCallbackObserved,
                nativeStatusRawValue: self.statusRawValue, capacityBytes: self.capacity,
                tagAvailable: self.tagAvailable, message: self.readMessage?.message,
                nativeMessageLength: self.readMessage?.length ?? self.writeMessage?.length,
                nativeError: self.terminal.nativeError, nativeInvalidationError: self.nativeInvalidationError,
                contextError: self.terminal.contextError)
            continuation.resume(returning: result.redactingReadAfterContextFailure())
        }
    }
}
#endif
